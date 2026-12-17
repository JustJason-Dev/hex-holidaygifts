fx_version 'cerulean'
game 'gta5'

author 'JustJason Designs'
description 'Holiday gifts for QBCore, ox_inventory and ox_target'
version '1.0.0'

shared_script 'config.lua'
client_script 'client.lua'
server_scripts { 'gifts.lua', 'server.lua' }

dependencies { 'qb-core', 'ox_inventory', 'ox_target' }

ui_page 'ui/index.html'
files { 'ui/index.html', 'ui/style.css', 'ui/app.js' }
