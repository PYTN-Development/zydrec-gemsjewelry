-- Debug helpers are registered only when the server enables jewelry debug mode.
if not JewelryDebugEnabled then return end

-- Tracks outlines created by this file so cleanup does not touch unrelated entities.
local outlinedEntities = {}
local debugThreadStarted = false
local DebugColor = {
    r = 170,
    g = 85,
    b = 255,
    a = 255,
}

-- Draws compact 3D debug labels near configured cabinet coordinates.
local function drawText3d(x, y, z, text, r, g, b)
    local onScreen, screenX, screenY = World3dToScreen2d(x, y, z)
    if not onScreen then return end

    local camX, camY, camZ = table.unpack(GetGameplayCamCoord())
    local distance = #(vector3(camX, camY, camZ) - vector3(x, y, z))
    local scale = math.min((1.0 / distance) * 2.0 * ((1.0 / GetGameplayCamFov()) * 100.0), 0.8)

    SetTextScale(0.0, 0.55 * scale)
    SetTextFont(0)
    SetTextProportional(true)
    SetTextColour(r or 255, g or 255, b or 255, 255)
    SetTextDropshadow(0, 0, 0, 0, 255)
    SetTextEdge(2, 0, 0, 0, 150)
    SetTextDropShadow()
    SetTextOutline()
    SetTextEntry('STRING')
    SetTextCentre(true)
    AddTextComponentString(text)
    DrawText(screenX, screenY)
end

-- Toggles the purple debug outline on the currently spawned cabinet prop.
local function setCabinetOutline(cabinetId, enabled)
    local entity = JewelryCaseProps.getEntity(cabinetId)
    if not entity or not DoesEntityExist(entity) then return end

    SetEntityDrawOutlineColor(DebugColor.r, DebugColor.g, DebugColor.b, DebugColor.a)
    SetEntityDrawOutline(entity, enabled == true)

    if enabled then
        outlinedEntities[entity] = true
    else
        outlinedEntities[entity] = nil
    end
end

-- Clears outlines that were enabled by this debug script.
local function clearCabinetOutlines()
    for entity in pairs(outlinedEntities) do
        if DoesEntityExist(entity) then
            SetEntityDrawOutline(entity, false)
        end

        outlinedEntities[entity] = nil
    end
end

-- Removes deleted entities from the outline registry.
local function pruneCabinetOutlines()
    for entity in pairs(outlinedEntities) do
        if not DoesEntityExist(entity) then
            outlinedEntities[entity] = nil
        end
    end
end

-- Debug overlay loop. It sleeps when the player is away from all configured cabinets.
local function startDebugThread()
    if debugThreadStarted then return end

    debugThreadStarted = true

    CreateThread(function()
        while true do
            local sleep = 1000

            if JewelryDebugEnabled then
                pruneCabinetOutlines()

                local visibleCabinets = {}
                local playerCoords = GetEntityCoords(PlayerPedId())

                for _, cabinet in ipairs(Cabinets.all) do
                    local coords = cabinet.coords
                    local distance = #(playerCoords - vec3(coords.x, coords.y, coords.z))

                    if distance < 15.0 then
                        sleep = 0
                        visibleCabinets[cabinet.id] = true
                        setCabinetOutline(cabinet.id, true)

                        local text = ('[%s]\nID: %s\n%s\nvec3(%.2f, %.2f, %.2f)'):format(
                            cabinet.locationName,
                            cabinet.id,
                            cabinet.model,
                            coords.x,
                            coords.y,
                            coords.z
                        )

                        drawText3d(coords.x, coords.y, coords.z + 0.4, text, DebugColor.r, DebugColor.g, DebugColor.b)
                    end
                end

                for _, cabinet in ipairs(Cabinets.all) do
                    if not visibleCabinets[cabinet.id] then
                        setCabinetOutline(cabinet.id, false)
                    end
                end
            else
                clearCabinetOutlines()
            end

            Wait(sleep)
        end
    end)
end

RegisterNetEvent('zydrec-robbery-lib:client:configure', function(_, debugEnabled)
    if debugEnabled ~= true then
        clearCabinetOutlines()
    end
end)

startDebugThread()

AddEventHandler('onResourceStop', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end

    clearCabinetOutlines()
end)
