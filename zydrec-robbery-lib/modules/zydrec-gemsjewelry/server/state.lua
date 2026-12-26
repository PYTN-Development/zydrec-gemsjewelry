if not ZydrecGemsJewelryEnabled then return end

-- State handling is split from server/main.lua so exports/events can stay thin wrappers.
Cabinets.configure(ServerConfig.Locations)

-- Server-owned cabinet state. Clients only receive visual updates derived from this table.
local stateById = {}
local versionById = {}

-- GlobalState mirrors the broken flag so late-joining clients can spawn the right prop variant.
local function getStateBagName(id)
    return ('JewelryCase:%s'):format(id)
end

-- GlobalState also carries a monotonic version so clients can reject stale visual events.
local function getVersionBagName(id)
    return ('JewelryCase:%s:version'):format(id)
end

-- Updates authoritative state, bumps the sync version, and mirrors both values to GlobalState.
local function setCabinetState(id, state, bumpVersion)
    stateById[id] = state
    versionById[id] = (versionById[id] or 0) + (bumpVersion and 1 or 0)
    GlobalState[getStateBagName(id)] = state == 'broken'
    GlobalState[getVersionBagName(id)] = versionById[id]
    return versionById[id]
end

-- Server-side player coordinate lookup used for distance validation.
local function getPlayerCoords(source)
    if type(source) ~= 'number' or source <= 0 then return nil end

    local ped = GetPlayerPed(source)
    if not ped or ped == 0 then return nil end

    return GetEntityCoords(ped)
end

-- Squared distance avoids a square-root in repeated nearest/range checks.
local function distanceSquared(a, b)
    local dx = a.x - b.x
    local dy = a.y - b.y
    local dz = a.z - b.z

    return dx * dx + dy * dy + dz * dz
end

-- Accepts vector3/vector4-style coords or plain tables with x, y and z fields.
local function normalizeCoords(coords)
    if type(coords) ~= 'vector3' and type(coords) ~= 'vector4' and type(coords) ~= 'table' then return nil end
    if type(coords.x) ~= 'number' or type(coords.y) ~= 'number' or type(coords.z) ~= 'number' then return nil end

    return coords
end

-- Final server-side proximity gate before a player can smash a cabinet.
local function isPlayerNearCabinet(source, cabinet, maxDistance)
    local playerCoords = getPlayerCoords(source)
    if not playerCoords then return false end

    return distanceSquared(playerCoords, cabinet.coords) <= (maxDistance * maxDistance)
end

JewelryCaseState = {}

-- Resets every configured cabinet to intact on resource start.
function JewelryCaseState.initialize()
    stateById = {}
    versionById = {}

    for _, cabinet in ipairs(Cabinets.all) do
        setCabinetState(cabinet.id, 'intact', false)
    end
end

-- Read helpers used by exports or future server scripts.
function JewelryCaseState.isIntact(id)
    id = Cabinets.normalizeId(id)
    return id ~= nil and stateById[id] == 'intact'
end

function JewelryCaseState.isBroken(id)
    id = Cabinets.normalizeId(id)
    return id ~= nil and stateById[id] == 'broken'
end

-- Smashes a cabinet without player validation. Intended for trusted server-side callers.
function JewelryCaseState.smashCabinet(id)
    id = Cabinets.normalizeId(id)
    if not id or stateById[id] ~= 'intact' then return false end

    local version = setCabinetState(id, 'broken', true)
    return true, id, version
end

-- Smashes a cabinet for a player after validating id, state and distance server-side.
function JewelryCaseState.smashCabinetForPlayer(source, id)
    id = Cabinets.normalizeId(id)
    if not id or stateById[id] ~= 'intact' then return false end

    local cabinet = Cabinets.get(id)
    if not isPlayerNearCabinet(source, cabinet, ServerConfig.SmashDistance or 2.25) then return false end

    return JewelryCaseState.smashCabinet(id)
end

-- Used before starting a client animation so invalid requests do not move the player.
function JewelryCaseState.canPlayerReachCabinet(source, id)
    id = Cabinets.normalizeId(id)
    if not id or stateById[id] ~= 'intact' then return false end

    local cabinet = Cabinets.get(id)
    return isPlayerNearCabinet(source, cabinet, ServerConfig.SmashDistance or 2.25)
end

-- Resets one broken cabinet to intact.
function JewelryCaseState.resetCabinet(id)
    id = Cabinets.normalizeId(id)
    if not id or stateById[id] ~= 'broken' then return false end

    local version = setCabinetState(id, 'intact', true)
    return true, id, version
end

-- Resets every cabinet inside a configured location.
function JewelryCaseState.resetLocation(locationRef)
    local location = Cabinets.getLocation(locationRef)
    if not location then return false end

    local versions = {}

    for _, id in ipairs(location.cabinetIds) do
        versions[id] = setCabinetState(id, 'intact', true)
    end

    return true, location.index, versions
end

-- Resets the full library state.
function JewelryCaseState.resetAll()
    local versions = {}

    for _, cabinet in ipairs(Cabinets.all) do
        versions[cabinet.id] = setCabinetState(cabinet.id, 'intact', true)
    end

    return versions
end

-- Resolves the nearest configured cabinet to a player, regardless of smashed state.
function JewelryCaseState.findNearestCabinet(source)
    local playerCoords = getPlayerCoords(source)
    if not playerCoords then return nil end

    return JewelryCaseState.findNearestCabinetFromCoords(playerCoords)
end

-- Resolves the nearest configured cabinet to explicit coordinates.
function JewelryCaseState.findNearestCabinetFromCoords(coords, maxDistance)
    coords = normalizeCoords(coords)
    if not coords then return nil end

    maxDistance = tonumber(maxDistance) or 10.0
    if maxDistance <= 0 then return nil end

    local bestId
    local bestDistance = maxDistance ^ 2

    for _, cabinet in ipairs(Cabinets.all) do
        local distance = distanceSquared(coords, cabinet.coords)
        if distance <= bestDistance then
            bestDistance = distance
            bestId = cabinet.id
        end
    end

    return bestId
end

-- Resolves the nearest intact cabinet to a player for smash exports.
function JewelryCaseState.findNearestIntact(source)
    local playerCoords = getPlayerCoords(source)
    if not playerCoords then return nil end

    local bestId
    local bestDistance = 10.0 ^ 2

    for _, cabinet in ipairs(Cabinets.all) do
        local distance = distanceSquared(playerCoords, cabinet.coords)
        if stateById[cabinet.id] == 'intact' and distance < bestDistance then
            bestDistance = distance
            bestId = cabinet.id
        end
    end

    return bestId
end

-- Returns a shallow copy so callers cannot mutate internal stateById directly.
function JewelryCaseState.getSnapshot()
    local snapshot = {}

    for id, state in pairs(stateById) do
        snapshot[id] = state
    end

    return snapshot
end

-- Shared helper for sorted state-specific id lists.
function JewelryCaseState.getIdsByState(targetState)
    local ids = {}

    for id, state in pairs(stateById) do
        if state == targetState then
            ids[#ids + 1] = id
        end
    end

    table.sort(ids)
    return ids
end

-- Returns sorted ids for cabinets that are currently broken.
function JewelryCaseState.getBrokenIds()
    return JewelryCaseState.getIdsByState('broken')
end

-- Returns sorted ids for cabinets that are currently intact.
function JewelryCaseState.getIntactIds()
    return JewelryCaseState.getIdsByState('intact')
end

JewelryCaseState.initialize()
