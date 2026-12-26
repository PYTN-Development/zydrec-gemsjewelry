-- Client-owned visual entities. Server state decides what should exist, the client creates it.
local startProps = {}
local endProps = {}
local rootProps = {}
local smashingProps = {}
local stateVersions = {}
local transitionTokens = {}

-- Loads a streamed prop model with a timeout so broken assets cannot hang the client.
local function loadModel(hash)
    if HasModelLoaded(hash) then return true end

    RequestModel(hash)

    local deadline = GetGameTimer() + 5000
    while not HasModelLoaded(hash) do
        if GetGameTimer() > deadline then return false end
        Wait(10)
    end

    return true
end

-- Deletes a local prop entity if it still exists.
local function deleteProp(entity)
    if entity and DoesEntityExist(entity) then
        DeleteObject(entity)
    end
end

-- Creates one frozen local display prop at the configured MLO coordinates.
local function spawnProp(model, coords, heading)
    local hash = joaat(model)
    if not loadModel(hash) then return nil end

    local entity = CreateObject(hash, coords.x, coords.y, coords.z, false, false, false)
    if not entity or entity == 0 then
        SetModelAsNoLongerNeeded(hash)
        return nil
    end

    SetEntityCoordsNoOffset(entity, coords.x, coords.y, coords.z, false, false, false)
    SetEntityHeading(entity, heading)
    FreezeEntityPosition(entity, true)

    -- The entity now owns the model reference; release the streaming request.
    SetModelAsNoLongerNeeded(hash)

    return entity
end

-- Loads a prop animation dictionary with the same timeout pattern as model loading.
local function loadAnimDict(dict)
    if HasAnimDictLoaded(dict) then return true end

    RequestAnimDict(dict)

    local deadline = GetGameTimer() + 5000
    while not HasAnimDictLoaded(dict) do
        if GetGameTimer() > deadline then return false end
        Wait(10)
    end

    return true
end

-- Mirrors the server state bag naming so initial spawn can read broken/intact state.
local function getStateBagName(id)
    return ('JewelryCase:%s'):format(id)
end

-- Mirrors the server version state bag so initial spawn starts from the latest known state.
local function getVersionBagName(id)
    return ('JewelryCase:%s:version'):format(id)
end

-- Accepts only fresh server updates. Older events are ignored when they arrive late.
local function acceptStateVersion(id, version)
    local currentVersion = stateVersions[id] or 0

    if type(version) ~= 'number' then
        version = currentVersion + 1
    end

    if version < currentVersion then return false end

    stateVersions[id] = version
    return true
end

-- Advances the local transition token so existing delayed threads know they are stale.
local function bumpTransitionToken(id)
    transitionTokens[id] = (transitionTokens[id] or 0) + 1
    return transitionTokens[id]
end

-- Reads version maps defensively in case network serialization changes key types.
local function getMappedVersion(versions, id)
    if type(versions) ~= 'table' then return nil end

    return versions[id] or versions[tostring(id)]
end

-- Replaces the intact prop with the animated root and final smashed/end prop.
local function applySmashState(id, version)
    id = Cabinets.normalizeId(id)
    if not id or not acceptStateVersion(id, version) or smashingProps[id] or endProps[id] then return false end

    local cabinet = Cabinets.get(id)
    local variant = Cabinets.getVariant(cabinet.model)
    if not variant then return false end

    local transitionToken = bumpTransitionToken(id)
    smashingProps[id] = true

    local coords = cabinet.coords
    local heading = cabinet.coords.w
    local startEntity = startProps[id]

    -- Preserve the actual current prop transform in case the streamed model settled differently.
    if startEntity and DoesEntityExist(startEntity) then
        local entityCoords = GetEntityCoords(startEntity)
        coords = vector4(entityCoords.x, entityCoords.y, entityCoords.z, GetEntityHeading(startEntity))
        heading = coords.w
        deleteProp(startEntity)
        startProps[id] = nil
    end

    CreateThread(function()
        local rootEntity
        local waited = 0
        local smashDuration = 667
        local finalDelay = 2900

        -- Shelf models use separate swap timings because their root animations do not finish equally.
        if cabinet.model:find('displayshelf_01', 1, true) then
            finalDelay = 1600
        elseif cabinet.model:find('displayshelf_02', 1, true) then
            finalDelay = 2400
        end

        -- The root prop contains the smash animation; the end prop is spawned after the delay.
        if loadAnimDict(variant.animDict) then
            rootEntity = spawnProp(variant.root, coords, heading)
            if rootEntity then
                rootProps[id] = rootEntity
                PlayEntityAnim(rootEntity, variant.animClip, variant.animDict, 1.0, false, true, false, 0.0, 0)
                Wait(smashDuration)
                waited = smashDuration
            end

            RemoveAnimDict(variant.animDict)
        end

        local remainingDelay = math.max(finalDelay - waited, 0)
        if remainingDelay > 0 then Wait(remainingDelay) end

        -- A newer reset/smash arrived while this transition was waiting; do not overwrite it.
        if transitionTokens[id] ~= transitionToken then
            deleteProp(rootEntity)
            if rootProps[id] == rootEntity then rootProps[id] = nil end
            return
        end

        -- Guard against duplicate end props if another event already completed the same cabinet.
        if not endProps[id] then
            endProps[id] = spawnProp(variant.ending, coords, heading)
        end

        deleteProp(rootEntity)
        if rootProps[id] == rootEntity then rootProps[id] = nil end
        smashingProps[id] = nil
    end)

    return true
end

-- Restores one cabinet to its intact/start prop variant.
local function applyResetState(id, version)
    id = Cabinets.normalizeId(id)
    if not id or not acceptStateVersion(id, version) then return false end

    local cabinet = Cabinets.get(id)
    local variant = Cabinets.getVariant(cabinet.model)
    if not variant then return false end

    bumpTransitionToken(id)
    deleteProp(startProps[id])
    deleteProp(endProps[id])
    deleteProp(rootProps[id])
    startProps[id] = nil
    endProps[id] = nil
    rootProps[id] = nil
    smashingProps[id] = nil

    startProps[id] = spawnProp(variant.start, cabinet.coords, cabinet.coords.w)
    return startProps[id] ~= nil
end

-- Restores all cabinets in a location. Wait(0) keeps long loops frame-friendly.
local function applyResetLocation(locationRef, versions)
    local location = Cabinets.getLocation(locationRef)
    if not location then return false end

    for _, id in ipairs(location.cabinetIds) do
        applyResetState(id, getMappedVersion(versions, id))
        Wait(0)
    end

    return true
end

-- Restores all configured cabinets.
local function applyResetAll(versions)
    for _, cabinet in ipairs(Cabinets.all) do
        applyResetState(cabinet.id, getMappedVersion(versions, cabinet.id))
        Wait(0)
    end
end

-- Initial local spawn uses replicated server state so late joiners see the correct variant.
local function spawnInitialProps()
    while not NetworkIsPlayerActive(PlayerId()) do
        Wait(500)
    end

    while not Cabinets.ready do
        Wait(100)
    end

    -- Pre-request unique model hashes to reduce visible pop-in while creating all props.
    local hashes = {}
    for _, cabinet in ipairs(Cabinets.all) do
        local variant = Cabinets.getVariant(cabinet.model)
        local broken = GlobalState[getStateBagName(cabinet.id)] == true
        hashes[joaat(broken and variant.ending or variant.start)] = true
    end

    for hash in pairs(hashes) do
        RequestModel(hash)
    end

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

    for _, cabinet in ipairs(Cabinets.all) do
        -- Clear stale local entities before rebuilding the visual state.
        deleteProp(startProps[cabinet.id])
        deleteProp(endProps[cabinet.id])
        deleteProp(rootProps[cabinet.id])
        startProps[cabinet.id] = nil
        endProps[cabinet.id] = nil
        rootProps[cabinet.id] = nil
        smashingProps[cabinet.id] = nil
        transitionTokens[cabinet.id] = bumpTransitionToken(cabinet.id)
        stateVersions[cabinet.id] = GlobalState[getVersionBagName(cabinet.id)] or 0

        local variant = Cabinets.getVariant(cabinet.model)
        local broken = GlobalState[getStateBagName(cabinet.id)] == true
        local model = broken and variant.ending or variant.start
        local entity = spawnProp(model, cabinet.coords, cabinet.coords.w)

        if broken then
            endProps[cabinet.id] = entity
        else
            startProps[cabinet.id] = entity
        end

        Wait(0)
    end
end

-- Client-side nearest helper is only used for debug visuals; public gameplay uses server exports.
local function getNearestIntactId()
    local origin = GetEntityCoords(PlayerPedId())
    local bestId
    local bestDistance = 10.0 ^ 2

    for _, cabinet in ipairs(Cabinets.all) do
        if startProps[cabinet.id] and not endProps[cabinet.id] then
            local dx = origin.x - cabinet.coords.x
            local dy = origin.y - cabinet.coords.y
            local dz = origin.z - cabinet.coords.z
            local distance = dx * dx + dy * dy + dz * dz

            if distance < bestDistance then
                bestDistance = distance
                bestId = cabinet.id
            end
        end
    end

    return bestId
end

-- Resource stop cleanup for all local entities created by this module.
local function cleanup()
    for _, entity in pairs(startProps) do
        deleteProp(entity)
    end

    for _, entity in pairs(endProps) do
        deleteProp(entity)
    end

    for _, entity in pairs(rootProps) do
        deleteProp(entity)
    end

    startProps = {}
    endProps = {}
    rootProps = {}
    smashingProps = {}
    stateVersions = {}
    transitionTokens = {}
end

-- Returns the currently visible local prop for debug tooling.
local function getEntity(id)
    id = Cabinets.normalizeId(id)
    if not id then return nil end

    return endProps[id] or rootProps[id] or startProps[id]
end

-- Global module table used by the other client files in this resource.
JewelryCaseProps = {
    spawnInitial = spawnInitialProps,
    applySmash = applySmashState,
    applyReset = applyResetState,
    applyResetLocation = applyResetLocation,
    applyResetAll = applyResetAll,
    getNearestIntactId = getNearestIntactId,
    getEntity = getEntity,
    -- Debug helper for checking whether the final smashed prop is visible locally.
    hasBrokenProp = function(id) return endProps[id] ~= nil end,
    cleanup = cleanup,
}
