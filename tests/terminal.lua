-- Run with Lua 5.1 or as part of the Rex integration suite.
local dir = debug.getinfo(1, 'S').source:gsub('^@', ''):match('^(.+)/') or '.'
local tty = dofile(dir .. '/../lua/terminal.lua')

local clicks = {}
local input = tty.input(function(x, y)
    table.insert(clicks, { x, y })
end)
input('\27[<0;2')
input('5;8M\27[<0;25;8m\27[200~q+1\27[201~')
assert(#clicks == 1 and clicks[1][1] == 25 and clicks[1][2] == 8)

local clipped, truncated = tty.clip('中文\27]a', 5)
assert(clipped == '中文]' and truncated)
local clean, cleanTruncated = tty.clip('foo\tbar\27x', 10)
assert(clean == 'foobarx' and not cleanTruncated)
local symbols, symbolsTruncated = tty.clip('a→b—c…▏', 7)
assert(symbols == 'a→b—c…▏' and not symbolsTruncated)
local wide, wideTruncated = tty.clip('中文', 3)
assert(wide == '中' and wideTruncated)

local commands = {}
local stream = tty.input(function(key)
    table.insert(commands, key)
end, function(code)
    table.insert(commands, code)
end)
stream('/\228')
stream('\184\173\27[200~xy\27[>7501;10~\27[201~\27[>75')
stream('01;11~')
assert(#commands == 3 and commands[1] == '/' and commands[2] == '中' and commands[3] == 11)

-- Semantic navigation keys, SS3 sequences, malformed CSI recovery, and C1 filtering.
local keys = {}
local nav = tty.input(function(key)
    table.insert(keys, key)
end)
nav('\27[D\27[C\27[<64;5;3M\27[<65;5;3M\27O')
nav('A\27OP\27[\ra\194\128\195\169')
local expected = { 'left', 'right', 'scroll_up', 'scroll_down', 'up', '\r', 'a', 'é' }
assert(#keys == #expected)
for i, want in ipairs(expected) do
    assert(keys[i] == want, ('expected %q at %d, got %q'):format(want, i, tostring(keys[i])))
end

assert(tty.status({}) == 'unknown')
assert(tty.status({ { state = 'blocked' }, { state = 'working' } }) == 'blocked')
