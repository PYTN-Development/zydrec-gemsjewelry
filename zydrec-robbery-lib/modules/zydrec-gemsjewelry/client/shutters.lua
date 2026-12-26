-- Client-owned shutter visuals. Server events decide state; this file only creates and moves props.
-- Each table is keyed by normalized location and shutter names to match server snapshots.
local shutterEntities = {}
local shutterStates = {}
local stateVersions = {}
local activeAnimations = {}
local resyncThreadStarted = false

-- Supports both string model names and pre-hashed model values.
local function resolveModel(model)
    if type(model) == 'string' then
        return joaat(model)
    end

    return model
end

-- Builds the local composite key used for versions and animation tokens.
local function getStateKey(locationKey, shutterName)
    return ('%s:%s'):format(locationKey, shutterName)
end

-- Temporary shutters are hidden when open because their open position can clip through the MLO.
local function isTemporaryShutter(shutter)
    return type(shutter.spawn) == 'table' and shutter.spawn.deleteWhenOpen ~= false
end

-- Keeps progress thresholds inside the interpolation range.
local function clamp01(value, fallback)
    value = tonumber(value)
    if value == nil then return fallback end
    if value < 0.0 then return 0.0 end
    if value > 1.0 then return 1.0 end

    return value
end

-- Converts millisecond timing into animation progress, with a config fallback for compatibility.
local function getTimedProgress(delay, progress, duration, fallback)
    delay = tonumber(delay)
    if delay and delay >= 0 then
        return clamp01(delay / duration, fallback)
    end

    return clamp01(progress, fallback)
end

-- Mirrors the server state bag naming for late-join initial state reads.
local function getStateBagName(locationKey, shutterName)
    return ('JewelryShutter:%s:%s'):format(locationKey, shutterName)
end

-- Mirrors the server version bag naming so stale updates can be rejected client-side.
local function getVersionBagName(locationKey, shutterName)
    return ('JewelryShutter:%s:%s:version'):format(locationKey, shutterName)
end

-- Loads a shutter prop model with a timeout to avoid permanently blocked client threads.
local function loadModel(model)
    local hash = resolveModel(model)
    if not hash then return nil end
    if HasModelLoaded(hash) then return hash end

    RequestModel(hash)

    local deadline = GetGameTimer() + 5000
    while not HasModelLoaded(hash) do
        if GetGameTimer() > deadline then return nil end
        Wait(10)
    end

    return hash
end

-- Deletes a local object if it still exists in the game world.
local function deleteEntity(entity)
    if entity and DoesEntityExist(entity) then
        DeleteObject(entity)
    end
end

-- Removes one cached shutter entity from the local registry.
local function deleteShutterEntity(locationKey, shutterName)
    local cached = shutterEntities[locationKey] and shutterEntities[locationKey][shutterName]
    if not cached then return end

    deleteEntity(cached.entity)
    shutterEntities[locationKey][shutterName] = nil
end

-- Accepts only current or newer server versions for a shutter part.
local function acceptStateVersion(locationKey, shutterName, version)
    local stateKey = getStateKey(locationKey, shutterName)
    local currentVersion = stateVersions[stateKey] or 0

    version = tonumber(version) or currentVersion
    if version < currentVersion then return false end

    stateVersions[stateKey] = version
    return true
end

-- Reads replicated state first, then falls back to the configured default.
local function getInitialOpenState(locationKey, shutterName)
    local state = GlobalState[getStateBagName(locationKey, shutterName)]
    if type(state) ~= 'boolean' then
        local location = JewelryShutters.normalizeLocation(locationKey)
        state = not location or location.defaultOpen == true
    end

    return state, tonumber(GlobalState[getVersionBagName(locationKey, shutterName)]) or 0
end

-- Returns the normalized open or closed coordinate for one shutter.
local function getTargetCoords(shutter, open)
    return open and shutter.openCoords or shutter.closedCoords
end

-- Creates one frozen local shutter object at its current target position.
local function spawnShutter(shutter, open)
    local hash = loadModel(shutter.model)
    if not hash then return nil end

    local coords = getTargetCoords(shutter, open)
    local entity = CreateObjectNoOffset(hash, coords.x, coords.y, coords.z, false, false, false)

    if not entity or entity == 0 or not DoesEntityExist(entity) then
        SetModelAsNoLongerNeeded(hash)
        return nil
    end

    SetEntityAsMissionEntity(entity, true, true)
    SetEntityHeading(entity, shutter.heading)
    FreezeEntityPosition(entity, true)
    SetModelAsNoLongerNeeded(hash)

    return entity
end

-- Reuses an existing local shutter entity or creates one when the part should be visible.
local function getOrCreateShutter(location, shutter, open)
    shutterEntities[location.key] = shutterEntities[location.key] or {}

    local cached = shutterEntities[location.key][shutter.name]
    if cached and DoesEntityExist(cached.entity) then
        return cached.entity
    end

    if isTemporaryShutter(shutter) and open == true then
        deleteShutterEntity(location.key, shutter.name)
        return nil
    end

    local entity = spawnShutter(shutter, open)
    if not entity then return nil end

    shutterEntities[location.key][shutter.name] = {
        entity = entity,
    }

    return entity
end

-- Keeps local spawning and resync work limited to nearby jewelry locations.
local function isPlayerNearLocation(playerCoords, location)
    return #(playerCoords - location.coords) <= (JewelryShutters.settings.searchRadius or 55.0)
end

-- Stores the last known server state for future proximity resync.
local function setStoredState(locationKey, shutterName, open)
    shutterStates[locationKey] = shutterStates[locationKey] or {}
    shutterStates[locationKey][shutterName] = open == true
end

-- Applies one shutter state immediately without animation, used for initial spawn and resync.
local function setSingleShutterInstant(locationKey, shutterName, open, version)
    local location = JewelryShutters.normalizeLocation(locationKey)
    local shutter = JewelryShutters.normalizePart(locationKey, shutterName)
    if not location or not shutter then return false end
    if not acceptStateVersion(location.key, shutter.name, version) then return false end

    local animationKey = getStateKey(location.key, shutter.name)
    if activeAnimations[animationKey] then return true end

    setStoredState(location.key, shutter.name, open)

    local entity = getOrCreateShutter(location, shutter, open == true)
    if not entity then
        if isTemporaryShutter(shutter) and open == true then
            deleteShutterEntity(location.key, shutter.name)
            return true
        end

        return false
    end

    local targetCoords = getTargetCoords(shutter, open == true)
    local currentCoords = GetEntityCoords(entity)

    if #(currentCoords - targetCoords) > 0.01 then
        SetEntityCoordsNoOffset(entity, targetCoords.x, targetCoords.y, targetCoords.z, false, false, false)
    end

    SetEntityHeading(entity, shutter.heading)
    FreezeEntityPosition(entity, true)

    return true
end

-- Handles shutters that should exist only during part of the close/open animation.
local function animateTemporaryShutter(location, shutter, open)
    local animationKey = getStateKey(location.key, shutter.name)
    local animationId = (activeAnimations[animationKey] or 0) + 1
    activeAnimations[animationKey] = animationId

    local duration = math.max(tonumber(JewelryShutters.settings.animationTime) or 1, 1)
    local step = JewelryShutters.settings.animationStep or 15
    local startedAt = GetGameTimer()
    local entity
    local startCoords

    local cached = shutterEntities[location.key] and shutterEntities[location.key][shutter.name]
    if cached and cached.entity and DoesEntityExist(cached.entity) then
        entity = cached.entity
        startCoords = GetEntityCoords(entity)
        FreezeEntityPosition(entity, true)
    elseif open == true then
        deleteShutterEntity(location.key, shutter.name)
        activeAnimations[animationKey] = nil
        return true
    end

    local spawnConfig = shutter.spawn or {}
    local spawnProgress = getTimedProgress(spawnConfig.spawnDelay, spawnConfig.spawnProgress, duration, 0.35)
    local despawnProgress = getTimedProgress(spawnConfig.despawnDelay, spawnConfig.despawnProgress, duration, 0.40)

    CreateThread(function()
        while activeAnimations[animationKey] == animationId do
            local progress = math.min((GetGameTimer() - startedAt) / duration, 1.0)
            local easedProgress = progress * progress * (3.0 - (2.0 * progress))

            if open == true then
                -- Opening hides temporary parts once they have moved far enough upward.
                if progress >= despawnProgress then
                    deleteShutterEntity(location.key, shutter.name)
                    activeAnimations[animationKey] = nil
                    return
                end

                if entity and DoesEntityExist(entity) then
                    local coords = startCoords + ((shutter.openCoords - startCoords) * easedProgress)
                    SetEntityCoordsNoOffset(entity, coords.x, coords.y, coords.z, false, false, false)
                end
            else
                -- Closing recreates temporary parts after the permanent shutter has started moving.
                if (not entity or not DoesEntityExist(entity)) and progress >= spawnProgress then
                    entity = spawnShutter(shutter, true)

                    if entity then
                        shutterEntities[location.key] = shutterEntities[location.key] or {}
                        shutterEntities[location.key][shutter.name] = { entity = entity }
                        FreezeEntityPosition(entity, true)
                    end
                end

                if entity and DoesEntityExist(entity) then
                    local fromCoords = startCoords or shutter.openCoords
                    local coords = fromCoords + ((shutter.closedCoords - fromCoords) * easedProgress)
                    SetEntityCoordsNoOffset(entity, coords.x, coords.y, coords.z, false, false, false)
                end
            end

            if progress >= 1.0 then
                break
            end

            Wait(step)
        end

        if activeAnimations[animationKey] == animationId then
            if open == true then
                deleteShutterEntity(location.key, shutter.name)
            elseif entity and DoesEntityExist(entity) then
                SetEntityCoordsNoOffset(entity, shutter.closedCoords.x, shutter.closedCoords.y, shutter.closedCoords.z, false, false, false)
                SetEntityHeading(entity, shutter.heading)
                FreezeEntityPosition(entity, true)
            end

            activeAnimations[animationKey] = nil
        end
    end)

    return true
end

-- Animates a permanent shutter part between its configured closed and computed open coords.
local function animateSingleShutter(locationKey, shutterName, open, version)
    local location = JewelryShutters.normalizeLocation(locationKey)
    local shutter = JewelryShutters.normalizePart(locationKey, shutterName)
    if not location or not shutter then return false end
    if not acceptStateVersion(location.key, shutter.name, version) then return false end

    setStoredState(location.key, shutter.name, open)

    if isTemporaryShutter(shutter) then
        return animateTemporaryShutter(location, shutter, open == true)
    end

    local entity = getOrCreateShutter(location, shutter, open == true)
    if not entity then return false end

    local animationKey = getStateKey(location.key, shutter.name)
    local animationId = (activeAnimations[animationKey] or 0) + 1
    activeAnimations[animationKey] = animationId

    local startCoords = GetEntityCoords(entity)
    local targetCoords = getTargetCoords(shutter, open == true)
    local startedAt = GetGameTimer()
    local duration = math.max(tonumber(JewelryShutters.settings.animationTime) or 1, 1)
    local step = JewelryShutters.settings.animationStep or 15

    FreezeEntityPosition(entity, true)

    CreateThread(function()
        while activeAnimations[animationKey] == animationId do
            local progress = math.min((GetGameTimer() - startedAt) / duration, 1.0)
            local easedProgress = progress * progress * (3.0 - (2.0 * progress))
            local coords = startCoords + ((targetCoords - startCoords) * easedProgress)

            SetEntityCoordsNoOffset(entity, coords.x, coords.y, coords.z, false, false, false)

            if progress >= 1.0 then
                break
            end

            Wait(step)
        end

        if activeAnimations[animationKey] == animationId then
            SetEntityCoordsNoOffset(entity, targetCoords.x, targetCoords.y, targetCoords.z, false, false, false)
            SetEntityHeading(entity, shutter.heading)
            FreezeEntityPosition(entity, true)
            activeAnimations[animationKey] = nil
        end
    end)

    return true
end

-- Applies a server event, deferring actual entity work until the player is close enough.
local function setShutterFromServer(locationKey, shutterName, open, version, animate)
    local location = JewelryShutters.normalizeLocation(locationKey)
    if not location then return false end

    setStoredState(location.key, shutterName, open)

    if not isPlayerNearLocation(GetEntityCoords(PlayerPedId()), location) then
        acceptStateVersion(location.key, shutterName, version)
        return true
    end

    if animate == true then
        return animateSingleShutter(location.key, shutterName, open == true, version)
    end

    return setSingleShutterInstant(location.key, shutterName, open == true, version)
end

-- Periodically repairs local shutter placement while the player is near a configured location.
local function startResyncThread()
    if resyncThreadStarted then return end

    resyncThreadStarted = true

    CreateThread(function()
        while true do
            local sleep = 1500

            if JewelryShutters.ready then
                local playerCoords = GetEntityCoords(PlayerPedId())

                for locationKey, state in pairs(shutterStates) do
                    local location = JewelryShutters.normalizeLocation(locationKey)

                    if location and isPlayerNearLocation(playerCoords, location) then
                        sleep = JewelryShutters.settings.resyncInterval or 500

                        for shutterName, open in pairs(state) do
                            local version = stateVersions[getStateKey(location.key, shutterName)]
                            setSingleShutterInstant(location.key, shutterName, open == true, version)
                        end
                    end
                end
            end

            Wait(sleep)
        end
    end)
end

-- Spawns initial shutter visuals from replicated server state after the player is active.
local function spawnInitialShutters()
    while not NetworkIsPlayerActive(PlayerId()) do
        Wait(500)
    end

    while not JewelryShutters.ready do
        Wait(100)
    end

    TriggerServerEvent('zydrec-robbery-lib:server:requestShutterStates')

    local hashes = {}
    for _, shutter in ipairs(JewelryShutters.all) do
        hashes[resolveModel(shutter.model)] = true
    end

    for hash in pairs(hashes) do
        RequestModel(hash)
    end

    -- Wait for all unique shutter models once so the per-part spawn loop stays smooth.
    local deadline = GetGameTimer() + 10000
    repeat
        local loaded = true

        for hash in pairs(hashes) do
            if not HasModelLoaded(hash) then
                loaded = false
                break
            end
        end

        if loaded then break end
        Wait(10)
    until GetGameTimer() > deadline

    for _, shutter in ipairs(JewelryShutters.all) do
        local open, version = getInitialOpenState(shutter.locationKey, shutter.name)
        local stateKey = getStateKey(shutter.locationKey, shutter.name)

        deleteShutterEntity(shutter.locationKey, shutter.name)

        stateVersions[stateKey] = version
        setStoredState(shutter.locationKey, shutter.name, open)
        setSingleShutterInstant(shutter.locationKey, shutter.name, open, version)

        Wait(0)
    end

    for hash in pairs(hashes) do
        SetModelAsNoLongerNeeded(hash)
    end

    startResyncThread()
end

-- Applies a full shutter state snapshot from the server.
local function syncShutters(states)
    if type(states) ~= 'table' then return false end

    for locationKey, locationState in pairs(states) do
        if type(locationState) == 'table' then
            for shutterName, state in pairs(locationState) do
                if type(state) == 'table' then
                    setShutterFromServer(locationKey, shutterName, state.open == true, state.version, false)
                else
                    setShutterFromServer(locationKey, shutterName, state == true, nil, false)
                end
            end
        end
    end

    return true
end

-- Deletes every local shutter entity and resets transient client caches.
local function cleanup()
    for _, locationEntities in pairs(shutterEntities) do
        for _, cached in pairs(locationEntities) do
            deleteEntity(cached.entity)
        end
    end

    shutterEntities = {}
    shutterStates = {}
    stateVersions = {}
    activeAnimations = {}
end

-- Server broadcasts one authoritative shutter part change.
RegisterNetEvent('zydrec-robbery-lib:client:setShutter', function(locationKey, shutterName, open, version)
    if not JewelryShutters.ready then return end
    if type(locationKey) ~= 'string' or type(shutterName) ~= 'string' then return end

    setShutterFromServer(locationKey, shutterName, open == true, version, true)
end)

-- Server sends a full snapshot on join or resource restart.
RegisterNetEvent('zydrec-robbery-lib:client:syncShutters', function(states)
    if not JewelryShutters.ready then return end

    syncShutters(states)
end)

-- Global module table used by client/main.lua for lifecycle management.
JewelryShutterProps = {
    spawnInitial = spawnInitialShutters,
    sync = syncShutters,
    cleanup = cleanup,
}
