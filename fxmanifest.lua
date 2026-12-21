fx_version 'cerulean'
game 'gta5'

author 'jonathan0626'
description 'ESX portable bikes with selectable paint and ride durability'

dependencies { 'es_extended', '/onesync', '/native:0x6AE51D4B' }
shared_scripts { '@es_extended/imports.lua', 'config.lua', 'shared/rules.lua' }
server_script 'server/main.lua'
client_script 'client/main.lua'

ui_page 'html/index.html'
nui_callback_strict_mode 'true'
files { 'html/index.html', 'html/script.js', 'html/style.css' }
