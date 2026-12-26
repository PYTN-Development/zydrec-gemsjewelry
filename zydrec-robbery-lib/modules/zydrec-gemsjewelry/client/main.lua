JewelryDebugEnabled = GetConvar('zydrec_robbery_lib_jewelry_debug', 'false') == 'true'
local propsSpawnStarted = false
local shuttersSpawnStarted = false

-- Runtime cabinet definitions come from the server-only config.
RegisterNetEvent('zydrec-robbery-lib:client:configure', function(locations, debugEnabled, playerStateCheckEnabled)
    JewelryDebugEnabled = debugEnabled
    Cabinets.configure(locations)
    JewelryShutters.configure(locations)
    JewelryCaseAnimation.setPlayerStateCheckEnabled(playerStateCheckEnabled == true)

    if not propsSpawnStarted then
        propsSpawnStarted = true
        CreateThread(JewelryCaseProps.spawnInitial)
    end

    if JewelryShutters.ready and not shuttersSpawnStarted then
        shuttersSpawnStarted = true
        CreateThread(JewelryShutterProps.spawnInitial)
    end
end)

-- Server broadcasts a smashed state; the client only applies the visual prop transition.
RegisterNetEvent('zydrec-robbery-lib:client:applySmash', function(id, version)
    JewelryCaseProps.applySmash(id, version)
end)

-- Server broadcasts a single-cabinet reset to restore the intact prop.
RegisterNetEvent('zydrec-robbery-lib:client:applyReset', function(id, version)
    JewelryCaseProps.applyReset(id, version)
end)

-- Location resets can touch many props, so run them in their own thread.
RegisterNetEvent('zydrec-robbery-lib:client:applyResetLocation', function(locationRef, versions)
    CreateThread(function()
        JewelryCaseProps.applyResetLocation(locationRef, versions)
    end)
end)

-- Full reset is threaded to avoid blocking the event handler while props are recreated.
RegisterNetEvent('zydrec-robbery-lib:client:applyResetAll', function(versions)
    CreateThread(function()
        JewelryCaseProps.applyResetAll(versions)
    end)
end)

-- The server chooses when a player may start the smash animation.
RegisterNetEvent('zydrec-robbery-lib:client:playSmashAnimation', function(id, requestId)
    JewelryCaseAnimation.playSmash(id, requestId)
end)

TriggerServerEvent('zydrec-robbery-lib:server:requestConfig')

-- Remove locally created props when the resource stops to avoid orphaned entities.
AddEventHandler('onResourceStop', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end

    JewelryCaseProps.cleanup()
    JewelryShutterProps.cleanup()
end)
