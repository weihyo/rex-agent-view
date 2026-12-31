-- A foreground Rex command. Its own terminal becomes the sidebar; the caller
-- supplies neither a layout nor any block IDs.
local root = debug.getinfo(1, 'S').source:gsub('^@', ''):match('^(.+)/')
local sidebar = dofile(root .. '/sidebar.lua')
local tty = dofile(root .. '/terminal.lua')

local function run(argv)
    local result = assert(rex.exec(argv))
    assert(result.ok, result.stderr)
    return result.stdout:gsub('\n$', '')
end

local profile = rex.args.profile or root .. '/agents.lua'
local config = dofile(profile)
local ratio = config.sidebar or 0.18
assert(type(ratio) == 'number' and ratio > 0 and ratio < 1, 'Sidebar ratio must be between 0 and 1')
local cwd = run({ '/bin/pwd', '-P' })
local programs, startup, skipped = {}, {}, {}
for _, program in ipairs(config.programs) do
    local label, command = program.label, program.command
    assert(
        type(label) == 'string' and label:find('%S') and #label <= 100,
        'Expected a nonempty agent name of at most 100 bytes'
    )
    assert(type(command) == 'table' and #command > 0, label .. ': Missing launch command')
    for _, word in ipairs(command) do
        assert(type(word) == 'string' and not word:find('%z'), label .. ': Invalid command argument')
    end
    assert(command[1]:match('^[^-]') and not command[1]:find('[\r\n]'), 'Invalid executable path')
    local path = assert(rex.exec({ '/usr/bin/which', command[1] }))
    if path.ok then
        command[1] = path.stdout:gsub('\n$', '')
        table.insert(programs, program)
        if program.autostart == true then
            table.insert(startup, label)
        end
    else
        assert(program.optional, 'Command not found: ' .. command[1])
        table.insert(skipped, label)
    end
end
assert(#programs > 0, 'No agents found. Check your PATH or choose another profile.')
if rex.args.check then
    return { cwd = cwd, available = #programs, startup = startup, skipped = skipped }
end

local self = rex.block_id
assert(
    self and self == os.getenv('REX_BLOCK'),
    'Run this command in the Rex terminal that will host the sidebar.'
)
local tasks, byId = {}, {}
local current, lastFocus
local ui = { folded = { Older = true }, follow = true }

local function call(method, params)
    params.session_id = rex.session_id
    return assert(rex.call(method, params))
end

local function terminal(id, method)
    return call('com.superlogical.terminal.' .. method, { block_id = id, args = {} })
end

local size = terminal(self, 'size')
local frame
local function draw()
    local nextFrame = sidebar.draw(ui, tasks, current, programs, size, os.time())
    if nextFrame ~= frame then
        io.write(nextFrame)
        io.flush()
        frame = nextFrame
    end
end

local function report(task)
    local proc = terminal(task.id, 'process')
    local records = terminal(task.id, 'program_status').records or {}
    local state = tty.status(records)
    if proc.last_exit then
        state = proc.last_exit.exit_code == 0 and 'exited' or 'error'
    elseif state == 'unknown' and proc.child then
        state = 'online'
    end
    local title
    for _, record in ipairs(records) do
        if record.title and record.title ~= '' and record.title ~= task.label then
            title = record.title
            break
        end
    end
    sidebar.update(task, state, title, task.id == current, os.time())
end

-- The sidebar can start at any leaf, including the only pane of a tab.
local function locate(node)
    if not node then
        return
    end
    if node.block_id == self then
        return node
    end
    local split = node.split
    if split then
        if split.before.block_id == self then
            return split
        end
        return locate(split.before) or locate(split.after)
    end
end

local function sync(releasing)
    local view = call('session.view', {})
    local window, slot
    for _, win in ipairs(view.windows) do
        for _, layer in ipairs(win.layers) do
            local found = locate(layer.layout)
            if found then
                window, slot = win, found
                break
            end
        end
        if window then
            break
        end
    end
    assert(window, 'Sidebar pane not found')

    -- A window can contain several views. Only track our own new_block results.
    local active = view.active_window_id == window.window_id
    local focus = window.focused_block_id == self
    local live = {}
    for _, b in ipairs(call('session.list_blocks', {}).blocks) do
        if byId[b.block_id] then
            live[b.block_id] = b
        end
    end
    for i = #tasks, 1, -1 do
        local t = tasks[i]
        local b = live[t.id]
        local shown = t.id == current
        if
            not b
            or (shown and b.window_id ~= window.window_id)
            or (not shown and b.placement ~= 'detached')
        then
            if shown then
                -- Rex may have focused an unrelated pane as part of the close.
                -- Follow the replacement only if this view had focus beforehand.
                if not b and lastFocus == current then
                    focus = true
                end
                current = nil
            end
            byId[t.id] = nil
            table.remove(tasks, i)
        else
            t.label = b.label or t.label
            if not t.state then
                report(t)
            end
        end
    end
    lastFocus = active and window.focused_block_id or nil
    if current and not releasing then
        assert(
            slot.direction == 'horizontal' and slot.after.block_id == current,
            'Restore the side-by-side split with the sidebar on the left.'
        )
        ratio = slot.ratio
    end
    return active, focus
end

local function launch(program)
    local used = {}
    for _, task in ipairs(tasks) do
        used[task.label] = true
    end
    local label, n = program.label, 1
    while used[label] do
        n = n + 1
        label = program.label .. ' ' .. n
    end
    local block = call('session.new_block', {
        flavor = 'com.superlogical.terminal.shell',
        label = label,
        options = { cwd = cwd, command = program.command, exit = { on_completion = false } },
    })
    local task = { id = block.block_id, label = label, updated = os.time() }
    table.insert(tasks, task)
    byId[task.id] = task
    call('session.disown_block', { block_ids = { task.id } })
    return task.id
end

local function show(id, focus)
    local task = assert(byId[id], 'Task closed')
    if current ~= id then
        -- Split only the old terminal, then collapse that split. Never detach a
        -- sibling chosen by position, since it may belong to the user.
        call('session.move_block', {
            block_id = id,
            anchor_block_id = current or self,
            direction = current and 'vertical' or 'horizontal',
            side = 'after',
            ratio = current and 0.5 or ratio,
        })
        if current then
            call('session.detach_block', { block_id = current })
        end
        current = id
    end
    task.unread = false
    if task.state ~= 'working' and task.state ~= 'blocked' then
        task.updated = os.time()
    end
    ui.cursor, ui.follow = nil, true
    if focus then
        call('session.focus_block', { block_id = id })
        lastFocus = id
    end
end

local function refresh()
    local active, focused = sync()
    if not current and tasks[1] then
        show(tasks[1].id, active and focused)
    end
    draw()
end

local function guard(fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok then
        ui.error = tostring(err):gsub('^.-:%d+: ', '')
        draw()
    end
end

local function update(ctx)
    local task = byId[ctx.block_id]
    if task then
        guard(report, task)
        draw()
    end
end
rex.on('terminal.program_status_changed', update)
rex.on('terminal.program_status_removed', update)
rex.on('terminal.child_exited', update)
rex.on('session_view_changed', function()
    guard(refresh)
end)
rex.on('block_closed', function(_, event)
    if byId[event.block_id] then
        guard(refresh)
    end
end)
rex.on('terminal.size_changed', function(ctx, event)
    if ctx.block_id == self then
        size, ui.follow, frame = event, true, nil
        draw()
    end
end)
rex.every(30, draw)

local function stty(...)
    return run({ '/bin/sh', '-c', 'stty "$@" </dev/tty', 'stty', ... })
end
local original = stty('-g')

-- Give running terminals back to the user, not to an invisible orphan list.
local function release()
    assert(sync(true), 'Return to the Agent View tab first.')
    for _, task in ipairs(tasks) do
        if task.id ~= current then
            call('session.move_block', {
                block_id = task.id,
                anchor_block_id = self,
                direction = 'vertical',
            })
        end
    end
    io.write('\27[?2004l\27[?1006l\27[?1000l\27[?7h\27[?25h\27[?1049l')
    io.flush()
    stty(original)
    rex.stop()
end

local function press(key, row)
    local target = sidebar.input(ui, key, row)
    if target == 'release' then
        return release()
    end
    if target then
        assert(sync(), 'Return to the Agent View tab first.')
        if type(target) == 'number' then
            if not programs[target] then
                return draw()
            end
            target = launch(programs[target])
        end
        show(target, true)
    end
    draw()
end

sync()
local input = tty.input(function(key, row)
    guard(press, key, row)
end)
assert(rex.exec.start({ '/bin/cat', '/dev/tty' }, { stdout = input }))
stty('raw', '-echo')
-- Enter before rex do announces event listening so that message stays off the shell scrollback.
io.write('\27[?1049h\27[?25l\27[?7l\27[?1000h\27[?1006h\27[?2004h')
io.flush()
rex.after(0, function()
    for _, program in ipairs(programs) do
        if program.autostart == true then
            guard(launch, program)
        end
    end
    ui.adding = #tasks == 0
    guard(refresh)
end)
