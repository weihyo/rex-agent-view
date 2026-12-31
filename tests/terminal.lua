-- Run with Lua 5.1 or as part of the Rex integration suite.
local dir = debug.getinfo(1, 'S').source:gsub('^@', ''):match('^(.+)/')
local tty = dofile(dir .. '/../terminal.lua')
local clicks = {}
local input = tty.input(function(x, y)
    table.insert(clicks, { x, y })
end)
input('\27[<0;2')
input('5;8M\27[<0;25;8m\27[200~q+1\27[201~')
assert(#clicks == 1 and clicks[1][1] == 25 and clicks[1][2] == 8)
assert(tty.clip('中文\27]a', 5) == '中文]')
assert(tty.status({}) == 'unknown')
assert(tty.status({ { state = 'blocked' }, { state = 'working' } }) == 'blocked')
