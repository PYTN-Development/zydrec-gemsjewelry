if not ZydrecGemsJewelryEnabled then return end

-- Authoritative shutter state. Clients only spawn and animate visuals from this state.
local configured = JewelryShutters.configure(ServerConfig.Locations)
local stateByLocation = {}
local versionByLocation = {}

JewelryShutterState = {}

-- GlobalState names are stable so late-joining clients can rebuild local shutter props.
local function getStateBagName(locationKey, shutterName)
    return ('JewelryShutter:%s:%s'):format(locationKey, shutterName)
end

-- Versions let clients ignore older animation events that arrive after newer state changes.
local function getVersionBagName(locationKey, shutterName)
    return ('JewelryShutter:%s:%s:version'):format(locationKey, shutterName)
end

-- Creates default state for one location and mirrors it to replicated GlobalState.
local function ensureLocationState(location)
    if stateByLocation[location.key] then return end

    stateByLocation[location.key] = {}
    versionByLocation[location.key] = {}

    JewelryShutters.eachLocationShutter(location, function(shutter)
        stateByLocation[location.key][shutter.name] = location.defaultOpen == true
        versionByLocation[location.key][shutter.name] = 0
        GlobalState[getStateBagName(location.key, shutter.name)] = stateByLocation[location.key][shutter.name]
        GlobalState[getVersionBagName(location.key, shutter.name)] = 0
    end)
end

-- Initializes every enabled shutter location.
local function ensureAllStates()
    JewelryShutters.eachLocation(function(location)
        ensureLocationState(location)
    end)
end

-- Reads a part version defensively before the location has been initialized.
local function getPartVersion(location, shutterName)
    return versionByLocation[location.key] and versionByLocation[location.key][shutterName] or 0
end

-- Updates one shutter part and optionally broadcasts the visual change to all clients.
local function setSingleShutterState(location, shutterName, open, broadcast)
    ensureLocationState(location)

    stateByLocation[location.key][shutterName] = open == true
    versionByLocation[location.key][shutterName] = getPartVersion(location, shutterName) + 1

    local version = versionByLocation[location.key][shutterName]
    GlobalState[getStateBagName(location.key, shutterName)] = open == true
    GlobalState[getVersionBagName(location.key, shutterName)] = version

    if broadcast ~= false then
        TriggerClientEvent('zydrec-robbery-lib:client:setShutter', -1, location.key, shutterName, open == true, version)
    end

    return true, version
end

-- Builds a full state snapshot for players that join or request a resync.
local function buildSnapshot()
    local snapshot = {}

    ensureAllStates()

    JewelryShutters.eachLocation(function(location)
        snapshot[location.key] = {}

        JewelryShutters.eachLocationShutter(location, function(shutter)
            snapshot[location.key][shutter.name] = {
                open = stateByLocation[location.key][shutter.name] == true,
                version = getPartVersion(location, shutter.name),
            }
        end)
    end)

    return snapshot
end

-- Applies the same state to every shutter part inside one location.
local function setLocationState(location, open)
    ensureLocationState(location)

    JewelryShutters.eachLocationShutter(location, function(shutter)
        setSingleShutterState(location, shutter.name, open == true)
    end)

    return true
end

-- Applies state to one named part, or the full location when no specific part is supplied.
local function setPartState(location, partRef, open)
    if partRef == nil or partRef == 'all' then
        return setLocationState(location, open)
    end

    local shutter = JewelryShutters.normalizePart(location.key, partRef)
    if not shutter then return false end

    return setSingleShutterState(location, shutter.name, open == true)
end

-- Toggles the full location; mixed states are treated as not fully open.
local function toggleLocationState(location)
    ensureLocationState(location)

    local allOpen = true

    JewelryShutters.eachLocationShutter(location, function(shutter)
        if stateByLocation[location.key][shutter.name] ~= true then
            allOpen = false
        end
    end)

    return setLocationState(location, not allOpen)
end

-- Toggles one named part, or falls back to location-level toggling.
local function togglePartState(location, partRef)
    if partRef == nil or partRef == 'all' then
        return toggleLocationState(location)
    end

    local shutter = JewelryShutters.normalizePart(location.key, partRef)
    if not shutter then return false end

    ensureLocationState(location)
    return setSingleShutterState(location, shutter.name, stateByLocation[location.key][shutter.name] ~= true)
end

-- Normalizes public export actions to the state operation used internally.
local function normalizeAction(action)
    if type(action) ~= 'string' then return nil end

    action = action:match('^%s*(.-)%s*$'):lower()

    if action == 'open' then return 'open' end
    if action == 'closed' or action == 'close' then return 'closed' end
    if action == 'toggle' then return 'toggle' end

    return nil
end

-- Matches the public all-locations selector without requiring exact casing.
local function isAllLocationRef(locationRef)
    return type(locationRef) == 'string' and locationRef:match('^%s*(.-)%s*$'):lower() == 'all'
end

-- Applies one action to every enabled shutter location.
local function applyAllLocations(action)
    local touched = false

    if action == 'toggle' then
        local allOpen = true

        ensureAllStates()

        JewelryShutters.eachLocation(function(location)
            JewelryShutters.eachLocationShutter(location, function(shutter)
                touched = true

                if stateByLocation[location.key][shutter.name] ~= true then
                    allOpen = false
                end
            end)
        end)

        if not touched then return false end

        JewelryShutters.eachLocation(function(location)
            setLocationState(location, not allOpen)
        end)

        return true
    end

    local open = action == 'open'

    JewelryShutters.eachLocation(function(location)
        touched = true
        setLocationState(location, open)
    end)

    return touched
end

-- Returns whether every enabled shutter location is fully open.
local function areAllLocationsOpen()
    local touched = false
    local allOpen = true

    ensureAllStates()

    JewelryShutters.eachLocation(function(location)
        JewelryShutters.eachLocationShutter(location, function(shutter)
            touched = true

            if stateByLocation[location.key][shutter.name] ~= true then
                allOpen = false
            end
        end)
    end)

    return touched and allOpen or nil
end

-- Public state guard used by exports and request handlers.
function JewelryShutterState.isEnabled()
    return configured == true and JewelryShutters.ready == true
end

-- Public export entrypoint for location or global shutter control.
function JewelryShutterState.apply(locationRef, action)
    if not JewelryShutterState.isEnabled() then return false end

    action = normalizeAction(action)
    if not action then return false end

    if isAllLocationRef(locationRef) then
        return applyAllLocations(action)
    end

    local location = JewelryShutters.normalizeLocation(locationRef)
    if not location then return false end

    if action == 'open' then
        return setLocationState(location, true)
    end

    if action == 'closed' then
        return setLocationState(location, false)
    end

    return toggleLocationState(location)
end

-- Resets in-memory state from normalized shutter config.
function JewelryShutterState.initialize()
    if not JewelryShutterState.isEnabled() then return false end

    stateByLocation = {}
    versionByLocation = {}
    ensureAllStates()

    return true
end

-- Sends the current snapshot to one player.
function JewelryShutterState.syncPlayer(source)
    if not JewelryShutterState.isEnabled() or type(source) ~= 'number' or source <= 0 then
        return false
    end

    TriggerClientEvent('zydrec-robbery-lib:client:syncShutters', source, buildSnapshot())
    return true
end

-- Sends the current snapshot to all connected players.
function JewelryShutterState.syncAll()
    if not JewelryShutterState.isEnabled() then return false end

    TriggerClientEvent('zydrec-robbery-lib:client:syncShutters', -1, buildSnapshot())
    return true
end

-- Sets every shutter part in one location.
function JewelryShutterState.set(locationRef, open)
    if not JewelryShutterState.isEnabled() then return false end

    local location = JewelryShutters.normalizeLocation(locationRef)
    if not location then return false end

    return setLocationState(location, open == true)
end

-- Sets one shutter part, or all parts when partRef is nil/all.
function JewelryShutterState.setPart(locationRef, partRef, open)
    if not JewelryShutterState.isEnabled() then return false end

    local location = JewelryShutters.normalizeLocation(locationRef)
    if not location then return false end

    return setPartState(location, partRef, open == true)
end

-- Convenience wrapper for opening all shutters in one location.
function JewelryShutterState.open(locationRef)
    return JewelryShutterState.set(locationRef, true)
end

-- Convenience wrapper for closing all shutters in one location.
function JewelryShutterState.close(locationRef)
    return JewelryShutterState.set(locationRef, false)
end

-- Toggles every shutter part in one location.
function JewelryShutterState.toggle(locationRef)
    if not JewelryShutterState.isEnabled() then return false end

    local location = JewelryShutters.normalizeLocation(locationRef)
    if not location then return false end

    return toggleLocationState(location)
end

-- Toggles one shutter part inside a location.
function JewelryShutterState.togglePart(locationRef, partRef)
    if not JewelryShutterState.isEnabled() then return false end

    local location = JewelryShutters.normalizeLocation(locationRef)
    if not location then return false end

    return togglePartState(location, partRef)
end

-- Returns whether every shutter part in one location, or every enabled location, is open.
function JewelryShutterState.isOpen(locationRef)
    if not JewelryShutterState.isEnabled() then return nil end

    if isAllLocationRef(locationRef) then
        return areAllLocationsOpen()
    end

    local location = JewelryShutters.normalizeLocation(locationRef)
    if not location then return nil end

    ensureLocationState(location)

    local allOpen = true

    JewelryShutters.eachLocationShutter(location, function(shutter)
        if stateByLocation[location.key][shutter.name] ~= true then
            allOpen = false
        end
    end)

    return allOpen
end

-- Returns a shallow state map for one location.
function JewelryShutterState.getState(locationRef)
    if not JewelryShutterState.isEnabled() then return nil end

    local location = JewelryShutters.normalizeLocation(locationRef)
    if not location then return nil end

    ensureLocationState(location)

    local state = {}

    JewelryShutters.eachLocationShutter(location, function(shutter)
        state[shutter.name] = stateByLocation[location.key][shutter.name] == true
    end)

    return state
end

-- Returns state maps for every enabled shutter location.
function JewelryShutterState.getAllStates()
    if not JewelryShutterState.isEnabled() then return nil end

    local states = {}

    JewelryShutters.eachLocation(function(location)
        states[location.key] = JewelryShutterState.getState(location.key)
    end)

    return states
end

-- Clients request the authoritative state after their local config is ready.
RegisterNetEvent('zydrec-robbery-lib:server:requestShutterStates', function()
    JewelryShutterState.syncPlayer(source)
end)

JewelryShutterState.initialize()
