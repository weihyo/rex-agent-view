-- Run with rex do ./tests/run.lua. No config installation or model access required.
local root = debug.getinfo(1, 'S').source:gsub('^@', ''):match('^(.+)/tests/')
dofile(root .. '/tests/terminal.lua')
dofile(root .. '/tests/sidebar.lua')
local viewsFactory = dofile(root .. '/lua/views.lua')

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
local registry = viewsFactory(session.session_id)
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

local function action(id, name, arg)
    local result = assert(rex.exec({
        'rex',
        'do',
        '-s',
        session.session_id,
        '-b',
        id,
        root .. '/tests/init.lua',
        '--action',
        name,
        arg,
    }))
    assert(result.ok, result.stderr)
end

local function toggle(id)
    action(id, 'toggle_agent_view')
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
    toggle(codex)
    assert(blocks()[a].placement == 'detached' and window().layers[1].layout.split.after.block_id == codex)
    action(codex, 'agent_next')
    expect('switch while hidden', function()
        return window().focused_block_id == pi and blocks()[a].placement == 'detached'
    end)
    action(pi, 'agent_previous')
    expect('cycle back while hidden', function()
        return window().focused_block_id == codex and blocks()[pi].placement == 'detached'
    end)
    action(codex, 'agent_select', 'index=1')
    expect('first task in status order', function()
        return blocks()[window().focused_block_id].label == 'Claude'
    end)
    action(window().focused_block_id, 'agent_next')
    expect('cycle in launch order', function()
        return window().focused_block_id == codex
    end)
    toggle(codex)
    assert(window().layers[1].layout.split.after.split.before.block_id == a)
    assert(row(b, 'Unread') and blocks()[pi].placement == 'detached')
    call('session.focus_block', { block_id = codex })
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
    send(a, 'r测试jqr\r')
    expect('rename the selected terminal', function()
        return blocks()[new].label == '测试jqr' and row(a, '测试jqr')
    end)
    send(a, 'p')
    expect('pin the selected task', function()
        return row(a, '* 测试jqr')
    end)
    send(a, '/测试jqr')
    expect('filter by name', function()
        return row(a, '测试jqr') and not row(a, 'Codex')
    end)
    send(a, '\rxn')
    expect('cancel closing a task', function()
        return blocks()[new] and row(a, 'Codex')
    end)
    send(a, 'xy')
    expect('promote own task after close', function()
        return selected(pi) and not row(a, 'Pi 2')
    end)
    send(a, '\27')
    expect('escape hides without release', function()
        return blocks()[a].placement == 'detached'
    end)
    action(pi, 'agent_new')
    expect('new agent menu in the existing view', function()
        return window().focused_block_id == a and row(a, '4  Review')
    end)
    send(a, '4')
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
    local chosen = window().focused_block_id
    call('block.close', { block_id = b })
    toggle(chosen)
    local restored = window().focused_block_id
    expect('recover the closed sidebar', function()
        return row(restored, 'Fix CSV export') and row(restored, 'Test report')
    end)
    click(restored, 'Fix CSV export')
    expect('recover the original background terminal', function()
        return window().focused_block_id == bpi and blocks()[chosen].placement == 'detached'
    end)
    send(restored, 'q')
    expect('exit restored sidebar', function()
        return not blocks()[restored]
    end)
    toggle(other)
    local fresh = window().focused_block_id
    expect('start in the same window', function()
        return fresh ~= other and row(fresh, 'Fix CSV export') and blocks()[other].placement == 'placed'
    end)
    assert(#call('session.view', {}).windows == 1)
    -- Even if both visible panes disappear, only this view's detached tasks qualify.
    local detached = {}
    for id, block in pairs(blocks()) do
        if block.placement == 'detached' then
            detached[id] = true
        end
    end
    local function selectedBeside(node)
        local s = node.split
        if s then
            if s.before.block_id == fresh then
                return s.after.block_id
            end
            return selectedBeside(s.before) or selectedBeside(s.after)
        end
    end
    local agent = assert(selectedBeside(window().layers[1].layout))
    call('block.close', { block_id = fresh })
    call('block.close', { block_id = agent })
    toggle(other)
    local recovered = window().focused_block_id
    expect('recover without the selected terminal', function()
        return row(recovered, 'Review changes') and not row(recovered, 'Fix CSV export')
    end)
    click(recovered, 'Test report')
    expect('select surviving task', function()
        return detached[window().focused_block_id]
    end)
    send(recovered, 'q')
    expect('exit new sidebar', function()
        return not blocks()[recovered]
    end)

    -- A corrupt dead cache file must not break actions and should be pruned.
    local corrupt = registry.dir .. '/block:00000000-0000-0000-0000-000000000000'
    local mk = assert(rex.exec({ '/bin/mkdir', '-p', '-m', '700', registry.dir }))
    assert(mk.ok, mk.stderr)
    local file = assert(io.open(corrupt, 'w'))
    assert(file:write('{corrupt'))
    assert(file:close())

    -- Hiding a sidebar in a second window and closing that window must remain recoverable.
    local secondWin = call('session.new_window', {
        window_label = 'Temp',
        layout = pane('Temp', command),
    })
    local orphanSidebar = secondWin.block_ids[1]
    expect('temp window sidebar', function()
        return row(orphanSidebar, 'Fix CSV export') and row(orphanSidebar, 'Test report')
    end)
    toggle(orphanSidebar)
    expect('hide temp sidebar', function()
        return blocks()[orphanSidebar].placement == 'detached'
    end)
    call('session.close_window', { window_id = secondWin.window_id })
    expect('temp window closed', function()
        return #call('session.view', {}).windows == 1
    end)
    toggle(other)
    expect('recover orphaned sidebar in remaining window', function()
        local live = blocks()
        return live[orphanSidebar]
            and live[orphanSidebar].window_id == win.window_id
            and live[orphanSidebar].placement == 'placed'
            and row(orphanSidebar, 'Test report')
    end)
    assert(io.open(corrupt) == nil, 'Corrupt dead cache file should be pruned')
    send(orphanSidebar, 'q')
    expect('exit recovered orphan sidebar', function()
        return not blocks()[orphanSidebar]
    end)
    assert(not rex.exec({ '/bin/test', '-d', registry.dir }).ok, 'Empty session cache dir should be removed')
end

local ok, err = pcall(exercise)
call('session.destroy', {})
rex.exec({ '/bin/rm', '-rf', registry.dir })
assert(ok, err)
return 'Agent View tests passed'
