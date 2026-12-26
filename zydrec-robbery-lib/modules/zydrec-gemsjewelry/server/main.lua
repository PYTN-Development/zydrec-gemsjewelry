if not ZydrecGemsJewelryEnabled then return end

SetConvarReplicated(
    'zydrec_robbery_lib_jewelry_debug',
    (ZydrecGemsJewelryEnabled and ServerConfig.Debug == true) and 'true' or 'false'
)

-- Cache hashed weapon names once so repeated smash checks stay cheap.
local allowedWeaponHashes = {}
local weaponValidationEnabled = ServerConfig.AllowedWeapons ~= false
local playerStateCheckEnabled = ServerConfig.CheckPlayerState == true
local nextAnimatedSmashRequestId = 0
local pendingAnimatedSmashes = {}

local blockedPlayerStateKeys = {
    'dead',
    'isDead',
    'laststand',
    'inlaststand',
    'inLaststand',
    'cuffed',
    'isCuffed',
    'handcuffed',
    'isHandcuffed',
    'escorted',
    'isEscorted',
}

if weaponValidationEnabled then
    for _, weapon in ipairs(ServerConfig.AllowedWeapons or {}) do
        allowedWeaponHashes[joaat(weapon)] = true
    end
end

-- Sends server-only config data to a client after its local scripts are ready.
local function sendClientConfig(target)
    TriggerClientEvent(
        'zydrec-robbery-lib:client:configure',
        target,
        ServerConfig.Locations,
        ServerConfig.Debug == true,
        playerStateCheckEnabled
    )
end

-- Reads replicated player state bags for framework-specific blocked states.
local function hasBlockedStateBag(source)
    local player = Player(source)
    local state = player and player.state
    if not state then return false end

    for _, key in ipairs(blockedPlayerStateKeys) do
        if state[key] == true then
            return true
        end
    end

    return false
end

-- Optional server-side player state gate before weapon, distance or smash state checks.
local function canPlayerAct(source)
    if not playerStateCheckEnabled then return true end
    if type(source) ~= 'number' or source <= 0 then return false end

    local ped = GetPlayerPed(source)
    if not ped or ped == 0 then return false end

    local health = type(GetEntityHealth) == 'function' and tonumber(GetEntityHealth(ped)) or nil
    if health and health <= 0 then return false end
    if hasBlockedStateBag(source) then return false end

    return true
end

-- Validates the selected weapon server-side before any smash state can change.
local function isHoldingAllowedWeapon(source)
    if not weaponValidationEnabled then return true end

    local ped = GetPlayerPed(source)
    if not ped or ped == 0 then return false end

    return allowedWeaponHashes[GetSelectedPedWeapon(ped)] == true
end

-- Generates small monotonic ids for animation requests that wait for client completion.
local function getNextAnimatedSmashRequestId()
    nextAnimatedSmashRequestId = nextAnimatedSmashRequestId + 1

    return nextAnimatedSmashRequestId
end

-- Resolves a pending animated export call exactly once.
local function resolveAnimatedSmash(requestId, success)
    local pending = pendingAnimatedSmashes[requestId]
    if not pending then return end

    pendingAnimatedSmashes[requestId] = nil
    pending.result:resolve(success == true)
end

-- Matches a client callback to the original server-side animation request.
local function getPendingAnimatedSmash(source, id, requestId)
    requestId = tonumber(requestId)
    if not requestId then return nil end

    local pending = pendingAnimatedSmashes[requestId]
    if not pending then return nil end
    if pending.source ~= source then return nil end
    if pending.id ~= Cabinets.normalizeId(id) then return nil end

    return pending, requestId
end

-- Runs every player-facing validation without changing state.
local function canSmashCabinet(source, id)
    if type(source) ~= 'number' or source <= 0 then return false end
    if not canPlayerAct(source) then return false end
    if not isHoldingAllowedWeapon(source) then return false end

    return JewelryCaseState.canPlayerReachCabinet(source, id)
end

-- Applies a smash through authoritative state, then broadcasts the visual update to all clients.
local function applySmash(source, id)
    local success, normalizedId, version

    -- A player source means the call must pass server-side distance validation.
    if source then
        if not canPlayerAct(source) then return false end
        if not isHoldingAllowedWeapon(source) then return false end

        success, normalizedId, version = JewelryCaseState.smashCabinetForPlayer(source, id)
    else
        -- Trusted server-side callers may smash a cabinet without player proximity.
        success, normalizedId, version = JewelryCaseState.smashCabinet(id)
    end

    if not success then return false end

    TriggerClientEvent('zydrec-robbery-lib:client:applySmash', -1, normalizedId, version)
    return true
end

-- Resets one cabinet and tells every client to restore the intact prop variant.
local function applyReset(id)
    local success, normalizedId, version = JewelryCaseState.resetCabinet(id)
    if not success then return false end

    TriggerClientEvent('zydrec-robbery-lib:client:applyReset', -1, normalizedId, version)
    return true
end

-- Resets one configured location and broadcasts the normalized location index.
local function applyResetLocation(locationRef)
    local success, locationIndex, versions = JewelryCaseState.resetLocation(locationRef)
    if not success then return false end

    TriggerClientEvent('zydrec-robbery-lib:client:applyResetLocation', -1, locationIndex, versions)
    return true
end

-- Resets every cabinet in state and on every connected client.
local function applyResetAll()
    local versions = JewelryCaseState.resetAll()
    TriggerClientEvent('zydrec-robbery-lib:client:applyResetAll', -1, versions)
end

-- Starts the player animation and optionally waits until the client confirms it has finished.
local function startAnimatedSmash(source, id, waitForResult)
    if type(source) ~= 'number' or source <= 0 then return false end
    id = Cabinets.normalizeId(id)
    if not id then return false end
    if not canPlayerAct(source) then return false end
    if not JewelryCaseState.canPlayerReachCabinet(source, id) then return false end
    if not isHoldingAllowedWeapon(source) then return false end

    if waitForResult ~= true then
        TriggerClientEvent('zydrec-robbery-lib:client:playSmashAnimation', source, id)
        return true
    end

    local requestId = getNextAnimatedSmashRequestId()
    local result = promise.new()

    pendingAnimatedSmashes[requestId] = {
        source = source,
        id = id,
        result = result,
        smashSuccess = false,
    }

    SetTimeout(12000, function()
        resolveAnimatedSmash(requestId, false)
    end)

    TriggerClientEvent('zydrec-robbery-lib:client:playSmashAnimation', source, id, requestId)

    return Citizen.Await(result) == true
end

-- Ensure server state is clean when this resource starts or restarts.
AddEventHandler('onServerResourceStart', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end

    JewelryCaseState.initialize()
    if JewelryShutterState then
        JewelryShutterState.initialize()
    end

    sendClientConfig(-1)
    applyResetAll()

    if JewelryShutterState then
        JewelryShutterState.syncAll()
    end
end)

-- Clients request cabinet definitions after their local scripts finish loading.
RegisterNetEvent('zydrec-robbery-lib:server:requestConfig', function()
    sendClientConfig(source)
end)

-- Client-origin smash requests use FiveM's source as trusted player identity.
RegisterNetEvent('zydrec-robbery-lib:server:requestSmash', function(id, requestId)
    local pending = getPendingAnimatedSmash(source, id, requestId)
    if requestId ~= nil and not pending then return end

    local success = applySmash(source, id)

    if pending then
        pending.smashSuccess = success == true
    end
end)

-- Animated smash exports resolve after the client reports the animation has finished.
RegisterNetEvent('zydrec-robbery-lib:server:finishAnimatedSmash', function(id, requestId)
    local pending, normalizedRequestId = getPendingAnimatedSmash(source, id, requestId)
    if not pending then return end

    resolveAnimatedSmash(normalizedRequestId, pending.smashSuccess == true)
end)

-- Client-side animation setup failures resolve pending animated exports as failed.
RegisterNetEvent('zydrec-robbery-lib:server:failAnimatedSmash', function(id, requestId)
    local _, normalizedRequestId = getPendingAnimatedSmash(source, id, requestId)
    if not normalizedRequestId then return end

    resolveAnimatedSmash(normalizedRequestId, false)
end)

-- Client-origin animation requests are validated before the client is moved/animated.
RegisterNetEvent('zydrec-robbery-lib:server:requestAnimatedSmash', function(id)
    startAnimatedSmash(source, id)
end)

AddEventHandler('playerDropped', function()
    local droppedSource = source

    -- Prevent pending exports from waiting until timeout when the player disconnects.
    for requestId, pending in pairs(pendingAnimatedSmashes) do
        if pending.source == droppedSource then
            resolveAnimatedSmash(requestId, false)
        end
    end
end)

-- Public server exports. Keep source first whenever a player context is required.

exports('getNearestCabinetId', function(source)
    return JewelryCaseState.findNearestCabinet(source)
end)

exports('getNearestCabinetIdFromCoords', function(coords, maxDistance)
    return JewelryCaseState.findNearestCabinetFromCoords(coords, maxDistance)
end)

exports('isCabinetSmashed', function(id)
    return JewelryCaseState.isBroken(id)
end)

exports('canSmashCabinet', function(source, id)
    return canSmashCabinet(source, id)
end)

exports('smashCabinet', function(source, id, playAnimation)
    if playAnimation == true then
        return startAnimatedSmash(source, id, true)
    end

    return applySmash(source, id)
end)

exports('smashNearestCabinet', function(source, playAnimation)
    if not canPlayerAct(source) then return nil end

    local id = JewelryCaseState.findNearestIntact(source)
    if not id then return nil end

    if playAnimation == true then
        return startAnimatedSmash(source, id, true) and id or nil
    end

    return applySmash(source, id) and id or nil
end)

exports('resetCabinet', function(id)
    return applyReset(id)
end)

exports('resetCabinetsInLocation', function(locationRef)
    return applyResetLocation(locationRef)
end)

exports('resetAllCabinets', function()
    applyResetAll()
    return true
end)

exports('shutters', function(locationRef, action)
    return JewelryShutterState and JewelryShutterState.apply(locationRef, action) or false
end)

exports('isShutterOpen', function(locationRef)
    return JewelryShutterState and JewelryShutterState.isOpen(locationRef) or nil
end)
