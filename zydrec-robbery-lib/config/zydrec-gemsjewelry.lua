-- Server-only configuration for the zydrec-gemsjewelry module.
-- Runtime script logic lives under modules/zydrec-gemsjewelry; this file only provides server settings.
ServerConfig = {}

-- Enables the zydrec-gemsjewelry module. When false, server runtime logic, state and exports stay disabled.
ServerConfig.Enabled = true

-- Maximum distance from a player to a cabinet before the server rejects a smash request.
ServerConfig.SmashDistance = 2.25

-- Debug mode enables test commands and 3D cabinet labels.
ServerConfig.Debug = false

-- When enabled, player-triggered smash actions reject dead, laststand, handcuffed or escorted players.
ServerConfig.CheckPlayerState = true

-- Weapons accepted for smash validation. Set to false to allow smashing without a selected weapon check.
ServerConfig.AllowedWeapons = {
    'WEAPON_CROWBAR',
    'WEAPON_HAMMER',
    'WEAPON_BAT',
    'WEAPON_SLEDGE',
    'WEAPON_GOLFCLUB',
    'WEAPON_WRENCH',
    'WEAPON_SHOVEL',
    'WEAPON_STONE_HATCHET',
    'WEAPON_PISTOL',
}

-- Zydrec MLO location definitions. Cabinet coordinates intentionally match the streamed props.
-- Shutter coordinates are direct world positions; enabled and defaultOpen are controlled per location.
ServerConfig.Locations = {
    -- {
    --     name = 'vinewood',
    --     shutters = {
    --         -- Disable this location to skip shutter state and client-side visual spawning.
    --         enabled = true,
    --         -- Initial shutter state for this location after resource start or restart.
    --         defaultOpen = true,
    --         parts = {
    --             {
    --                 name = 'main_01',
    --                 label = 'Main shutter 01',
    --                 model = 'zydrec_gj_prop_shutter_01',
    --                 coords = vec4(232.3760, 365.7985, 105.1256, 70.7601),
    --             },
    --             {
    --                 name = 'main_02',
    --                 label = 'Main shutter 02',
    --                 model = 'zydrec_gj_prop_shutter_02',
    --                 coords = vec4(232.3760, 365.7985, 105.1256, 70.7601),
    --             },
    --         },
    --     },
    --     cabinets = {
    --         { id = 1, model = 'zydrec_gj_prop_displaycab02', coords = vector4(233.2657, 368.3477, 105.7756, 160.7601) },
    --         { id = 2, model = 'zydrec_gj_prop_displaycab03', coords = vector4(234.0149, 368.3789, 105.7756, 160.7601) },
    --         { id = 3, model = 'zydrec_gj_prop_displaycab03', coords = vector4(232.7002, 368.8377, 105.7756, 160.7601) },
    --         { id = 4, model = 'zydrec_gj_prop_displaycab01', coords = vector4(232.5905, 369.6847, 105.7756, 70.7601) },
    --         { id = 5, model = 'zydrec_gj_prop_displaycab01', coords = vector4(232.6594, 370.7432, 105.7756, 70.7601) },
    --         { id = 6, model = 'zydrec_gj_prop_displaycab03', coords = vector4(233.2705, 371.3377, 105.7756, 340.7601) },
    --         { id = 7, model = 'zydrec_gj_prop_displaycab02', coords = vector4(231.0031, 371.3806, 105.7756, 250.7602) },
    --         { id = 8, model = 'zydrec_gj_prop_displaycab02', coords = vector4(230.6311, 370.3147, 105.7756, 250.7602) },
    --         { id = 9, model = 'zydrec_gj_prop_displaycab02', coords = vector4(234.1370, 372.9276, 105.7756, 160.7601) },
    --         { id = 10, model = 'zydrec_gj_prop_displaycab03', coords = vector4(234.7945, 372.6964, 105.7756, 160.7601) },
    --         { id = 11, model = 'zydrec_gj_prop_displaycab02', coords = vector4(235.4516, 372.4688, 105.7756, 160.7601) },
    --         { id = 12, model = 'zydrec_gj_prop_displaycab03', coords = vector4(235.1237, 370.6908, 105.7756, 340.7601) },
    --         { id = 13, model = 'zydrec_gj_prop_displaycab01', coords = vector4(235.2320, 369.8445, 105.7756, 250.7601) },
    --         { id = 14, model = 'zydrec_gj_prop_displaycab01', coords = vector4(234.6260, 368.9734, 105.7756, 250.7601) },
    --         { id = 15, model = 'zydrec_gj_prop_displaycab02', coords = vector4(236.5662, 368.2433, 105.7756, 70.7601) },
    --         { id = 16, model = 'zydrec_gj_prop_displaycab02', coords = vector4(236.9382, 369.3092, 105.7756, 70.7601) },
    --         { id = 17, model = 'zydrec_gj_prop_displayshelf_01', coords = vector4(231.6829, 372.8954, 106.8735, 160.7601) },
    --         { id = 18, model = 'zydrec_gj_prop_displayshelf_01', coords = vector4(232.5689, 373.3229, 106.8735, 70.7601) },
    --         { id = 19, model = 'zydrec_gj_prop_displayshelf_02', coords = vector4(236.9254, 371.8024, 106.8735, 70.7601) },
    --         { id = 20, model = 'zydrec_gj_prop_displayshelf_02', coords = vector4(237.3529, 370.9164, 106.8735, 340.7601) },
    --     },
    -- },
    {
        name = 'grapeseed',
        shutters = {
            -- Disable this location to skip shutter state and client-side visual spawning.
            enabled = true,
            -- Initial shutter state for this location after resource start or restart.
            defaultOpen = true,
            parts = {
                {
                    name = 'main_01',
                    label = 'Main shutter 01',
                    model = 'zydrec_gj_prop_shutter_01',
                    coords = vec4(1655.8607, 4850.8689, 40.9878, 186.9330),
                },
                {
                    name = 'main_02',
                    label = 'Main shutter 02',
                    model = 'zydrec_gj_prop_shutter_02',
                    coords = vec4(1655.8607, 4850.8689, 40.9878, 186.9330),
                },
            },
        },
        cabinets = {
            { id = 21, model = 'zydrec_gj_prop_displaycab02', coords = vector4(1653.1804, 4850.5430, 41.6378, 276.9330) },
            { id = 22, model = 'zydrec_gj_prop_displaycab03', coords = vector4(1652.9901, 4849.8198, 41.6378, 276.9330) },
            { id = 23, model = 'zydrec_gj_prop_displaycab03', coords = vector4(1652.8220, 4851.2017, 41.6378, 276.9330) },
            { id = 24, model = 'zydrec_gj_prop_displaycab01', coords = vector4(1652.0189, 4851.4878, 41.6378, 6.9330) },
            { id = 25, model = 'zydrec_gj_prop_displaycab01', coords = vector4(1650.9698, 4851.6479, 41.6378, 6.9330) },
            { id = 26, model = 'zydrec_gj_prop_displaycab03', coords = vector4(1650.2581, 4851.1772, 41.6378, 96.9330) },
            { id = 27, model = 'zydrec_gj_prop_displaycab03', coords = vector4(1650.4949, 4849.2285, 41.6378, 96.9330) },
            { id = 28, model = 'zydrec_gj_prop_displaycab01', coords = vector4(1651.2981, 4848.9424, 41.6378, 186.9330) },
            { id = 29, model = 'zydrec_gj_prop_displaycab01', coords = vector4(1652.2783, 4849.3477, 41.6378, 186.9330) },
            { id = 30, model = 'zydrec_gj_prop_displaycab02', coords = vector4(1652.5773, 4847.3115, 41.6378, 6.9330) },
            { id = 31, model = 'zydrec_gj_prop_displaycab02', coords = vector4(1651.4565, 4847.1748, 41.6378, 6.9330) },
            { id = 32, model = 'zydrec_gj_prop_displaycab02', coords = vector4(1648.6858, 4849.3047, 41.6378, 276.9330) },
            { id = 33, model = 'zydrec_gj_prop_displaycab03', coords = vector4(1648.6034, 4849.9976, 41.6378, 276.9330) },
            { id = 34, model = 'zydrec_gj_prop_displaycab02', coords = vector4(1648.5177, 4850.6870, 41.6378, 276.9330) },
            { id = 35, model = 'zydrec_gj_prop_displaycab02', coords = vector4(1650.6978, 4853.4146, 41.6378, 186.9330) },
            { id = 36, model = 'zydrec_gj_prop_displaycab02', coords = vector4(1651.8185, 4853.5513, 41.6378, 186.9330) },
            { id = 37, model = 'zydrec_gj_prop_displayshelf_01', coords = vector4(1649.0723, 4853.0786, 42.7357, 96.9330) },
            { id = 38, model = 'zydrec_gj_prop_displayshelf_01', coords = vector4(1648.4658, 4852.3042, 42.7357, 186.9330) },
            { id = 39, model = 'zydrec_gj_prop_displayshelf_02', coords = vector4(1649.0228, 4847.7236, 42.7357, 186.9330) },
            { id = 40, model = 'zydrec_gj_prop_displayshelf_02', coords = vector4(1649.7972, 4847.1172, 42.7357, 276.9330) },
        },
    },
    {
        name = 'paleto',
        shutters = {
            -- Disable this location to skip shutter state and client-side visual spawning.
            enabled = true,
            -- Initial shutter state for this location after resource start or restart.
            defaultOpen = true,
            parts = {
                {
                    name = 'main_01',
                    label = 'Main shutter 01',
                    model = 'zydrec_gj_prop_shutter_01',
                    coords = vec4(-275.5015, 6238.6457, 30.4976, 315.1411),
                },
                {
                    name = 'main_02',
                    label = 'Main shutter 02',
                    model = 'zydrec_gj_prop_shutter_02',
                    coords = vec4(-275.5015, 6238.6457, 30.4976, 315.1411),
                },
            },
        },
        cabinets = {
            { id = 41, model = 'zydrec_gj_prop_displaycab02', coords = vector4(-273.5876, 6236.7412, 31.1476, 45.1411) },
            { id = 42, model = 'zydrec_gj_prop_displaycab03', coords = vector4(-273.8834, 6236.0522, 31.1476, 45.1411) },
            { id = 43, model = 'zydrec_gj_prop_displaycab03', coords = vector4(-272.9012, 6237.0391, 31.1476, 45.1411) },
            { id = 44, model = 'zydrec_gj_prop_displaycab01', coords = vector4(-272.0901, 6236.7715, 31.1476, 315.1411) },
            { id = 45, model = 'zydrec_gj_prop_displaycab01', coords = vector4(-271.1655, 6236.2520, 31.1476, 315.1411) },
            { id = 46, model = 'zydrec_gj_prop_displaycab03', coords = vector4(-270.8936, 6235.4438, 31.1476, 225.1411) },
            { id = 47, model = 'zydrec_gj_prop_displaycab03', coords = vector4(-272.2782, 6234.0527, 31.1476, 225.1411) },
            { id = 48, model = 'zydrec_gj_prop_displaycab01', coords = vector4(-273.0882, 6234.3208, 31.1476, 135.1410) },
            { id = 49, model = 'zydrec_gj_prop_displaycab01', coords = vector4(-273.6116, 6235.2441, 31.1476, 135.1410) },
            { id = 50, model = 'zydrec_gj_prop_displaycab02', coords = vector4(-275.1088, 6233.8105, 31.1476, 315.1411) },
            { id = 51, model = 'zydrec_gj_prop_displaycab02', coords = vector4(-274.3085, 6233.0142, 31.1476, 315.1411) },
            { id = 52, model = 'zydrec_gj_prop_displaycab02', coords = vector4(-270.8168, 6232.9883, 31.1476, 45.1411) },
            { id = 53, model = 'zydrec_gj_prop_displaycab03', coords = vector4(-270.3275, 6233.4824, 31.1476, 45.1411) },
            { id = 54, model = 'zydrec_gj_prop_displaycab02', coords = vector4(-269.8347, 6233.9751, 31.1476, 45.1411) },
            { id = 55, model = 'zydrec_gj_prop_displaycab02', coords = vector4(-269.8745, 6237.4697, 31.1476, 135.1411) },
            { id = 56, model = 'zydrec_gj_prop_displaycab02', coords = vector4(-270.6748, 6238.2661, 31.1476, 135.1411) },
            { id = 57, model = 'zydrec_gj_prop_displayshelf_01', coords = vector4(-268.8026, 6236.2017, 32.2455, 45.1410) },
            { id = 58, model = 'zydrec_gj_prop_displayshelf_01', coords = vector4(-268.8002, 6235.2188, 32.2455, 315.1411) },
            { id = 59, model = 'zydrec_gj_prop_displayshelf_02', coords = vector4(-273.0386, 6231.9448, 32.2455, 225.1411) },
            { id = 60, model = 'zydrec_gj_prop_displayshelf_02', coords = vector4(-272.0549, 6231.9478, 32.2455, 315.1411) },
        },
    },
}
