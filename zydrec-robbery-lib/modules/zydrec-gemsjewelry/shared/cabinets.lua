-- Shared cabinet registry for the zydrec-gemsjewelry module, built from config once per runtime.
-- Both client and server use this module so ids, locations and model variants stay identical.
Cabinets = {
    all = {},
    byId = {},
    locations = {},
    locationsByName = {},
    ready = false,
}

-- Normalizes location names for case-insensitive lookup by export/debug helpers.
local function normalizeLocationName(name)
    if type(name) ~= 'string' then return nil end

    return name:match('^%s*(.-)%s*$'):lower()
end

-- Cabinet props need heading as well as position, so config must use vector4.
local function validateCoords(locationIndex, cabinetIndex, coords)
    if type(coords) ~= 'vector4' then
        error(('Jewelry location %s cabinet %s must use vector4 coords.'):format(locationIndex, cabinetIndex))
    end
end

-- Validate location data and build fast lookup tables for runtime use.
function Cabinets.configure(locations)
    Cabinets.all = {}
    Cabinets.byId = {}
    Cabinets.locations = {}
    Cabinets.locationsByName = {}
    Cabinets.ready = false

    for locationIndex, location in ipairs(locations or {}) do
        if type(location.name) ~= 'string' or location.name == '' then
            error(('Jewelry location %s is missing a valid name.'):format(locationIndex))
        end

        local key = normalizeLocationName(location.name)
        if Cabinets.locationsByName[key] then
            error(('Duplicate jewelry location name in config: %s'):format(location.name))
        end

        local normalizedLocation = {
            index = locationIndex,
            key = key,
            name = location.name,
            cabinets = {},
            cabinetIds = {},
        }

        Cabinets.locations[locationIndex] = normalizedLocation
        Cabinets.locationsByName[key] = normalizedLocation

        for cabinetIndex, cabinet in ipairs(location.cabinets or {}) do
            if type(cabinet.id) ~= 'number' then
                error(('Jewelry location %s cabinet %s is missing a numeric id.'):format(locationIndex, cabinetIndex))
            end

            local id = math.floor(cabinet.id)
            if Cabinets.byId[id] then
                error(('Duplicate jewelry cabinet id in config: %s'):format(id))
            end

            if type(cabinet.model) ~= 'string' or cabinet.model == '' then
                error(('Jewelry location %s cabinet %s is missing a valid model.'):format(locationIndex, cabinetIndex))
            end

            validateCoords(locationIndex, cabinetIndex, cabinet.coords)

            -- Store only normalized runtime data so other modules do not read raw config tables directly.
            local normalizedCabinet = {
                id = id,
                model = cabinet.model,
                coords = cabinet.coords,
                locationIndex = locationIndex,
                locationName = location.name,
            }

            Cabinets.all[#Cabinets.all + 1] = normalizedCabinet
            Cabinets.byId[id] = normalizedCabinet
            normalizedLocation.cabinets[#normalizedLocation.cabinets + 1] = normalizedCabinet
            normalizedLocation.cabinetIds[#normalizedLocation.cabinetIds + 1] = id
        end
    end

    Cabinets.ready = true
end

-- Returns a valid integer cabinet id or nil when the input is invalid/unknown.
function Cabinets.normalizeId(id)
    if type(id) ~= 'number' then return nil end

    id = math.floor(id)
    return Cabinets.byId[id] and id or nil
end

-- Fetches one cabinet definition by id.
function Cabinets.get(id)
    id = Cabinets.normalizeId(id)
    return id and Cabinets.byId[id] or nil
end

-- Supports numeric location indexes, numeric strings and configured location names.
function Cabinets.getLocation(locationRef)
    if type(locationRef) == 'number' then
        return Cabinets.locations[math.floor(locationRef)]
    end

    if type(locationRef) == 'string' then
        local locationIndex = tonumber(locationRef)
        if locationIndex then
            return Cabinets.locations[math.floor(locationIndex)]
        end

        return Cabinets.locationsByName[normalizeLocationName(locationRef)]
    end

    return nil
end

-- Converts a base MLO prop name into the streamed start/root/end animation model names.
function Cabinets.getVariant(baseModel)
    if type(baseModel) ~= 'string' then return nil end

    -- Shelf models use a slightly different naming convention than display cabinets.
    if baseModel:find('displayshelf', 1, true) then
        return {
            start = baseModel .. '_start',
            root = baseModel .. '_root',
            ending = baseModel .. '_end',
            animDict = 'anim@' .. baseModel,
            animClip = baseModel .. '_root',
        }
    end

    return {
        start = baseModel .. '_a_start',
        root = baseModel .. '_a_root',
        ending = baseModel .. '_a_end',
        animDict = 'anim@' .. baseModel,
        animClip = baseModel .. '_a_root',
    }
end
