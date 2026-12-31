local root = debug.getinfo(1, 'S').source:gsub('^@', ''):match('^(.+)/tests/')
dofile(root .. '/plugin.lua')({ profile = root .. '/examples/demo.lua' })
