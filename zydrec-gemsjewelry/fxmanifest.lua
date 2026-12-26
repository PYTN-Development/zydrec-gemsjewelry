fx_version 'cerulean'
games {'gta5'}
this_is_a_map 'yes'
lua54 'yes'

author 'Zydrec' -- discord for support: https://discord.gg/zhjdFVVAWG
version '1.1.2' -- upped version for portal.cfx.re but no changes
description 'Gems Jewelry interior'

data_file 'DLC_ITYP_REQUEST' 'stream/zydrec_gemsjewelry_interior.ytyp'
data_file 'DLC_ITYP_REQUEST' 'stream/zydrec_gemsjewelry_props.ytyp'
data_file 'DLC_ITYP_REQUEST' 'stream/zydrec_gj_animations.ytyp'

server_script 'version_check.lua'

-- hopefully i opensourced it right, if not then just get it from github.
escrow_ignore {
    '**'
}