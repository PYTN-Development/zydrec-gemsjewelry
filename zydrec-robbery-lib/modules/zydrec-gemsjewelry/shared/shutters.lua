-- Shared shutter registry for the zydrec-gemsjewelry module.
-- Server owns state; client uses this normalized data to spawn and move visual props.
JewelryShutters = {
    settings = {},
    all = {},
    byName = {},
    locations = {},
    locationsByName = {},
    ready = false,
}

-- Normalizes user-facing location and shutter names for case-insensitive lookups.
local function normalizeLocationName(name)
    if type(name) ~= 'string' then return nil end

    return name:match('^%s*(.-)%s*$'):lower()
end

-- Accepts vector3/vector4-style values while keeping callers on a vector3 result.
local function normalizeVec3(value, fallback)
    if type(value) == 'vector3' then return value end
    if type(value) == 'vector4' then return vec3(value.x, value.y, value.z) end

    if type(value) == 'table' and type(value.x) == 'number' and type(value.y) == 'number' and type(value.z) == 'number' then
        return vec3(value.x, value.y, value.z)
    end

    return fallback
end

-- Direct shutter placement needs heading, so only vector4-compatible values are accepted.
local function normalizeVec4(value, fallback)
    if type(value) == 'vector4' then return value end

    if type(value) == 'table'
        and type(value.x) == 'number'
        and type(value.y) == 'number'
        and type(value.z) == 'number'
        and type(value.w) == 'number' then
        return vector4(value.x, value.y, value.z, value.w)
    end

    return fallback
end

-- Returns a copy of model-specific spawn rules so normalized shutter data is self-contained.
local function getTemporaryShutterConfig(model)
    if model ~= 'zydrec_gj_prop_shutter_02' then return nil end

    return {
        spawnDelay = 2250,
        despawnDelay = 3600,
        deleteWhenOpen = true,
    }
end

-- Converts a local offset from an anchor heading to world coordinates.
local function rotateOffset(offset, heading)
    local radians = math.rad(heading)
    local sinHeading = math.sin(radians)
    local cosHeading = math.cos(radians)

    return vec3(
        (offset.x * cosHeading) - (offset.y * sinHeading),
        (offset.x * sinHeading) + (offset.y * cosHeading),
        offset.z
    )
end

local function resolveOffsetCoords(anchorCoords, offset)
    local rotatedOffset = rotateOffset(offset, anchorCoords.w)

    return vec3(anchorCoords.x, anchorCoords.y, anchorCoords.z) + rotatedOffset
end

local function getConfiguredLocations(sourceLocations)
    -- Shutter config lives inside each jewelry location so placement and cabinet data stay together.
    local locations = {}

    for _, location in ipairs(sourceLocations or {}) do
        if type(location.shutters) == 'table' then
            local shutterConfig = location.shutters

            locations[#locations + 1] = {
                name = location.name,
                label = shutterConfig.label or location.label or location.name,
                enabled = shutterConfig.enabled,
                defaultOpen = shutterConfig.defaultOpen,
                anchorCabinetId = shutterConfig.anchorCabinetId,
                coords = shutterConfig.coords,
                shutters = shutterConfig.parts or shutterConfig.shutters or shutterConfig,
            }
        end
    end

    return locations
end

-- Rebuilds the normalized shutter registry from server config for both client and server use.
function JewelryShutters.configure(locations)
    JewelryShutters.settings = {}
    JewelryShutters.all = {}
    JewelryShutters.byName = {}
    JewelryShutters.locations = {}
    JewelryShutters.locationsByName = {}
    JewelryShutters.ready = false

    JewelryShutters.settings = {
        searchRadius = 55.0,
        animationTime = 6500,
        animationStep = 15,
        resyncInterval = 500,
        offsetState = 'closed',
        closedOffset = vec3(0.0, 0.0, 0.0),
        openOffset = vec3(0.0, 0.0, 3.15),
    }

    locations = getConfiguredLocations(locations)

    for locationConfigIndex, location in ipairs(locations) do
        -- Disabled locations are left out completely so exports and clients ignore them.
        if location.enabled ~= false then
            local locationIndex = #JewelryShutters.locations + 1

            if type(location.name) ~= 'string' or location.name == '' then
                error(('Jewelry shutter location %s is missing a valid name.'):format(locationConfigIndex))
            end

            local locationKey = normalizeLocationName(location.name)
            if JewelryShutters.locationsByName[locationKey] then
                error(('Duplicate jewelry shutter location name in config: %s'):format(location.name))
            end

            local anchorCabinet
            if location.anchorCabinetId ~= nil then
                -- Offset-based placement is kept for compatibility with earlier configs.
                anchorCabinet = Cabinets.get(location.anchorCabinetId)
                if not anchorCabinet then
                    error(('Jewelry shutter location %s uses unknown anchor cabinet id %s.'):format(
                        location.name,
                        tostring(location.anchorCabinetId)
                    ))
                end
            end

            local normalizedLocation = {
                index = locationIndex,
                key = locationKey,
                name = location.name,
                label = location.label or location.name,
                defaultOpen = location.defaultOpen ~= false,
                anchorCabinetId = anchorCabinet and anchorCabinet.id or nil,
                coords = anchorCabinet and vec3(anchorCabinet.coords.x, anchorCabinet.coords.y, anchorCabinet.coords.z) or normalizeVec3(location.coords, nil),
                shutters = {},
                shutterNames = {},
            }

            JewelryShutters.locations[locationIndex] = normalizedLocation
            JewelryShutters.locationsByName[locationKey] = normalizedLocation

            for shutterIndex, shutter in ipairs(location.shutters or {}) do
                if type(shutter.name) ~= 'string' or shutter.name == '' then
                    error(('Jewelry shutter location %s part %s is missing a valid name.'):format(location.name, shutterIndex))
                end

                local shutterKey = normalizeLocationName(shutter.name)
                local fullName = ('%s:%s'):format(locationKey, shutterKey)

                if JewelryShutters.byName[fullName] then
                    error(('Duplicate jewelry shutter name in config: %s'):format(fullName))
                end

                if type(shutter.model) ~= 'string' or shutter.model == '' then
                    error(('Jewelry shutter %s is missing a valid model.'):format(fullName))
                end

                local directCoords = normalizeVec4(shutter.coords, nil)
                local offset = normalizeVec3(shutter.offset, nil)
                -- Direct world coords are preferred; offsets remain available for old data.
                if not directCoords and not offset then
                    error(('Jewelry shutter %s is missing valid vector4 coords or a vec3 offset.'):format(fullName))
                end

                if offset and not anchorCabinet then
                    error(('Jewelry shutter %s uses offset placement but location %s has no anchor cabinet.'):format(fullName, location.name))
                end

                local closedOffset = JewelryShutters.settings.closedOffset
                local openOffset = JewelryShutters.settings.openOffset
                local offsetState = JewelryShutters.settings.offsetState
                local offsetCoords = directCoords and vec3(directCoords.x, directCoords.y, directCoords.z) or resolveOffsetCoords(anchorCabinet.coords, offset)
                local heading = directCoords and directCoords.w or anchorCabinet.coords.w
                local openCoords = offsetCoords
                local closedCoords = openOffset and (openCoords - openOffset) or (openCoords + closedOffset)

                if offsetState == 'closed' then
                    closedCoords = offsetCoords
                    openCoords = openOffset and (closedCoords + openOffset) or (closedCoords - closedOffset)
                end

                local normalizedShutter = {
                    name = shutterKey,
                    fullName = fullName,
                    label = shutter.label or shutter.name,
                    model = shutter.model,
                    spawn = getTemporaryShutterConfig(shutter.model),
                    locationIndex = locationIndex,
                    locationName = location.name,
                    locationKey = locationKey,
                    anchorCabinetId = anchorCabinet and anchorCabinet.id or nil,
                    offset = offset,
                    coords = directCoords,
                    offsetState = offsetState,
                    openCoords = openCoords,
                    closedCoords = closedCoords,
                    heading = heading % 360.0,
                    closedOffset = closedOffset,
                    openOffset = openOffset,
                }

                JewelryShutters.all[#JewelryShutters.all + 1] = normalizedShutter
                JewelryShutters.byName[fullName] = normalizedShutter
                normalizedLocation.coords = normalizedLocation.coords or offsetCoords
                normalizedLocation.shutters[shutterKey] = normalizedShutter
                normalizedLocation.shutterNames[#normalizedLocation.shutterNames + 1] = shutterKey
            end
        end
    end

    JewelryShutters.ready = true
    return true
end

-- Resolves a location by numeric index, numeric string, or configured name.
function JewelryShutters.normalizeLocation(locationRef)
    if type(locationRef) == 'number' then
        return JewelryShutters.locations[math.floor(locationRef)]
    end

    if type(locationRef) == 'string' then
        local locationIndex = tonumber(locationRef)
        if locationIndex then
            return JewelryShutters.locations[math.floor(locationIndex)]
        end

        return JewelryShutters.locationsByName[normalizeLocationName(locationRef)]
    end

    return nil
end

-- Resolves one shutter part inside a normalized location.
function JewelryShutters.normalizePart(locationRef, partRef)
    local location = JewelryShutters.normalizeLocation(locationRef)
    if not location or type(partRef) ~= 'string' then return nil end

    return location.shutters[normalizeLocationName(partRef)]
end

-- Iterates only enabled and normalized shutter locations.
function JewelryShutters.eachLocation(callback)
    for _, location in ipairs(JewelryShutters.locations) do
        callback(location)
    end
end

-- Iterates shutters in config order for stable state snapshots and broadcasts.
function JewelryShutters.eachLocationShutter(location, callback)
    for _, shutterName in ipairs(location.shutterNames) do
        callback(location.shutters[shutterName])
    end
end
