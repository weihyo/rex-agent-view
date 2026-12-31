-- Load the plugin from this checkout, not from the user's installed config.
local dir = debug.getinfo(1, 'S').source:gsub('^@', ''):match('^(.+)/')
local register = dofile(dir .. '/../plugin.lua')
register()
