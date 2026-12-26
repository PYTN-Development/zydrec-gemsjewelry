fx_version 'cerulean'
game 'gta5'
lua54 'yes'

author 'Python - Cylix Development'
description 'A library for Zydrec his robbery MLOs'
version '1.1.2' -- upped version for portal.cfx.re but no changes

shared_scripts {
    'modules/zydrec-gemsjewelry/shared/cabinets.lua',
    'modules/zydrec-gemsjewelry/shared/shutters.lua',
}

client_scripts {
    'modules/zydrec-gemsjewelry/client/animation.lua',
    'modules/zydrec-gemsjewelry/client/props.lua',
    'modules/zydrec-gemsjewelry/client/shutters.lua',
    'modules/zydrec-gemsjewelry/client/main.lua',
    'modules/zydrec-gemsjewelry/client/debug.lua',
}

server_scripts {
    'config/zydrec-gemsjewelry.lua',
    'core/resource.lua',
    'modules/zydrec-gemsjewelry/server/state.lua',
    'modules/zydrec-gemsjewelry/server/shutters.lua',
    'modules/zydrec-gemsjewelry/server/main.lua',
    'version_check.lua',
}

-- hopefully i opensourced it right, if not then just get it from github.
escrow_ignore {
    '**'
}
