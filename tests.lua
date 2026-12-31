-- Run with rex do ./tests.lua. No config installation or model access required.
local root = debug.getinfo(1, 'S').source:gsub('^@', ''):match('^(.+)/')
local tty = dofile(root .. '/terminal.lua')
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

local register = dofile(root .. '/plugin.lua')
local command = register({ profile = root .. '/examples/demo.lua' })
local function pane(label, cmd)
    return rex.layout.block({
        label = label,
        flavor = 'com.superlogical.terminal.shell',
        options = { cwd = root, command = cmd },
    })
end

local function expect(description, ready)
    for _ = 1, 120 do
        local value = ready()
        if value then
            return value
        end
        rex.sleep(0.025)
    end
    error('Timed out: ' .. description)
end

-- An unrelated terminal with the same name as an agent is deliberately first.
local name = 'agent-view-test-' .. assert(rex.exec({ '/usr/bin/uuidgen' })).stdout:gsub('%s', '')
local session = assert(rex.call('session.create', {
    label = name,
    initial_windows = {
        { layout = rex.layout.vertical(0.38, pane('Pi', { '/bin/sh' }), pane('A', command)) },
    },
}))
local win = session.initial_windows[1]
local other, a = win.block_ids[1], win.block_ids[2]
local function call(method, args)
    args.session_id = session.session_id
    return assert(rex.call(method, args))
end

local function window()
    local w = call('session.view', {}).windows[1]
    assert(w.window_id == win.window_id and #w.layers == 1, 'Unexpected window or floating layer')
    return w
end

local function blocks()
    local result = {}
    for _, b in ipairs(call('session.list_blocks', {}).blocks) do
        result[b.block_id] = b
    end
    return result
end

local function term(block, method, args)
    return call('com.superlogical.terminal.' .. method, { block_id = block, args = args })
end
local function row(block, text)
    local content = term(block, 'format', { trim = true }).content
    local y = 0
    for line in (content .. '\n'):gmatch('([^\n]*)\n') do
        y = y + 1
        if line:find(text, 1, true) then
            return y
        end
    end
end
local function send(id, data)
    term(id, 'write', { data = data })
end
local function click(id, text, x)
    local y = assert(row(id, text), text)
    local pos = ('\27[<0;%d;%d'):format(x or 6, y)
    send(id, pos .. 'M' .. pos .. 'm')
end

local function exercise()
    call('session.attach', {})
    term(a, 'resize', { columns = 36, rows = 20 })
    expect('initial states', function()
        return row(a, 'Fix CSV export') and row(a, 'Waiting') and row(a, 'Unread')
    end)
    local first = window()
    assert(first.focused_block_id == other, 'Starting a background view stole focus')
    local split = first.layers[1].layout.split
    local slot = split.after.split
    assert(slot.before.block_id == a and slot.ratio == 0.18)
    local pi = slot.after.block_id
    local original = blocks()
    local codex
    for id, b in pairs(original) do
        assert(b.label ~= 'Review', 'Menu-only commands must not start in the background')
        if b.label == 'Codex' then
            codex = id
        end
    end
    assert(original[pi].label == 'Pi' and original[codex].placement == 'detached')

    -- A second view in a sibling pane must stay independent even with the same profile.
    local b = call('session.new_split', {
        anchor_id = other,
        direction = 'horizontal',
        side = 'after',
        layout = pane('B', command),
        focus = false,
    }).block_ids[1]
    expect('second sidebar', function()
        return row(b, 'Test report') and row(b, 'Fix CSV export') and row(b, 'Unread')
    end)
    local second = window().layers[1].layout.split.before.split
    local bpi = second.after.split.after.block_id
    assert(second.before.block_id == other and not original[bpi])
    local function selected(id)
        local w = window()
        local layout = w.layers[1].layout.split
        assert(layout.split_id == split.split_id and layout.ratio == 0.38)
        assert(
            layout.before.split.before.block_id == other
                and layout.before.split.after.split.after.block_id == bpi
        )
        local active = layout.after.split
        return active
            and active.before.block_id == a
            and active.after.block_id == id
            and w.focused_block_id == id
    end

    click(a, 'Working')
    expect('fold tasks', function()
        return not row(a, 'Fix CSV export')
    end)
    click(a, 'Working')
    expect('expand tasks', function()
        return row(a, 'Fix CSV export')
    end)
    click(a, 'Test report')
    expect('open own unread task', function()
        return selected(codex) and not row(a, 'Unread')
    end)
    assert(row(b, 'Unread') and blocks()[pi].placement == 'detached')
    send(pi, "printf '\\033]7501;state=done:app=pi\\007'\r")
    expect('background completion', function()
        return row(a, 'Unread') and row(a, 'Pi')
    end)
    assert(row(b, 'Fix CSV export') and not row(a, 'Fix CSV export'))
    click(a, 'Pi')
    expect('original terminal', function()
        return selected(pi) and not row(a, 'Unread')
    end)
    send(a, '?')
    expect('shortcuts', function()
        return row(a, 'Shortcuts') and row(a, 'Enter')
    end)
    send(a, '1?')
    expect('return without switching tasks', function()
        return row(a, 'Pi') and selected(pi)
    end)
    local width = term(a, 'size', {}).columns
    click(a, '+', width - 1)
    expect('new menu', function()
        return row(a, '1  Pi') and row(a, '4  Review')
    end)
    click(a, '?', width - 4)
    expect('menu help', function()
        return row(a, 'Shortcuts')
    end)
    send(a, 'q')
    expect('q returns to menu', function()
        return row(a, '4  Review') and selected(pi)
    end)
    click(a, '1  Pi')
    local new = expect('new instance', function()
        local id = window().focused_block_id
        return row(a, 'Pi 2') and not original[id] and selected(id) and id
    end)
    call('block.close', { block_id = new })
    expect('promote own task after close', function()
        return selected(pi) and not row(a, 'Pi 2')
    end)
    send(a, 'n4')
    local review = expect('custom command on demand', function()
        local id = window().focused_block_id
        return row(a, 'Review') and selected(id) and blocks()[id].label == 'Review' and id
    end)
    send(a, 'q')
    expect('release only the first group', function()
        local live = blocks()
        if live[a] then
            return false
        end
        for id in pairs(original) do
            if id ~= a then
                assert(live[id] and live[id].placement == 'placed')
            end
        end
        return live[review]
            and live[review].placement == 'placed'
            and live[b]
            and live[bpi]
            and row(b, 'Unread')
    end)
    click(b, 'Test report')
    expect('second view still works', function()
        local id = window().focused_block_id
        return id ~= bpi and not original[id] and blocks()[id].label == 'Codex'
    end)
end

local ok, err = pcall(exercise)
call('session.destroy', {})
assert(ok, err)
return 'Agent View tests passed'
