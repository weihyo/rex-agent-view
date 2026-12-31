-- Optional Rex integration. The view is also an ordinary foreground command.
local root = debug.getinfo(1, 'S').source:gsub('^@', ''):match('^(.+)/') or '.'
local views = dofile(root .. '/lua/views.lua')

return function(options)
    options = options or {}
    local command = { options.rex or 'rex', '--autostart=false', 'do', root .. '/agent_view.lua' }
    if options.profile then
        table.insert(command, 'profile=' .. options.profile)
    end
    local function pane(id, restore, menu, missing)
        local proc = assert(rex.block.call('com.superlogical.terminal', 'process', { block_id = id }))
        local cwd = assert(proc.foreground and proc.foreground.cwd, 'Cannot determine the working directory.')
        local args = { unpack(command) }
        if restore then
            table.insert(args, 'restore=' .. restore.id)
            if restore.current then
                table.insert(args, (missing and 'missing=' or 'selected=') .. restore.current)
            end
        end
        if menu then
            table.insert(args, 'menu=true')
        end
        return rex.layout.block({
            label = 'Agent View',
            flavor = 'com.superlogical.terminal.shell',
            options = { cwd = cwd, command = args },
        })
    end
    rex.action({
        name = 'agent_view',
        title = 'Open Agent View in a New Tab',
        category = 'Agent View',
        description = 'Start Agent View in the current directory and leave this tab unchanged.',
        keywords = 'rex-agent-view agent view pi codex agy claude tasks switch',
        run = function(ctx)
            assert(ctx.session_id and ctx.block_id, 'Run this action from a Rex terminal.')
            return assert(
                rex.session.new_window({ window_label = 'Agent View', layout = pane(ctx.block_id) })
            )
        end,
    })
    local function control(ctx, action, code)
        local session = assert(ctx.session_id, 'Run this action from a Rex terminal.')
        local focus = assert(ctx.block_id, 'Focus a Rex terminal first.')
        local blocks = {}
        for _, block in ipairs(assert(rex.session.list_blocks({})).blocks) do
            blocks[block.block_id] = block
        end
        local registry = views(session)
        local state = registry.find(blocks, focus)
        if not state and action == 'focus' then
            return false
        end
        local anchor = focus
        local sidebar = state and blocks[state.id]
        local selected = state and blocks[state.current]
        if selected and selected.window_id ~= blocks[focus].window_id then
            selected = nil
        end
        if selected then
            anchor = state.current
        end
        local position = state and state.anchor
        if
            position
            and blocks[position.id]
            and blocks[position.id].window_id == blocks[focus].window_id
            and not selected
        then
            anchor = position.id
        else
            position = nil
        end
        local placement = {
            direction = position and position.direction or 'horizontal',
            side = position and position.side or 'before',
            ratio = position and position.ratio or state and state.ratio or 0.5,
        }
        if sidebar then
            -- Never send control sequences to a shell left behind by a crashed view.
            local process =
                assert(rex.block.call('com.superlogical.terminal', 'process', { block_id = state.id }))
            assert(
                state.owner and process.foreground and state.owner == process.foreground.pid,
                'Restart this sidebar to enable Agent View shortcuts.'
            )
            if sidebar.placement == 'placed' and action == 'toggle' then
                return registry.hide(state.id, state)
            end
            if action == 'switch' and sidebar.placement == 'detached' then
                assert(selected, 'No agent selected. Open Agent View first.')
            end
            if action ~= 'switch' then
                if sidebar.placement == 'detached' then
                    placement.block_id, placement.anchor_block_id = state.id, anchor
                    assert(rex.session.move_block(placement))
                end
                assert(rex.session.focus_block({ block_id = state.id }))
            end
            if code then
                return assert(rex.call('com.superlogical.terminal.write', {
                    session_id = session,
                    block_id = state.id,
                    args = { data = ('\27[>7501;%d~'):format(code) },
                }))
            end
            return true
        end
        assert(action ~= 'switch', 'Open Agent View first.')
        placement.anchor_id, placement.focus = anchor, true
        placement.layout = pane(anchor, state, action == 'new', not selected)
        return assert(rex.session.new_split(placement))
    end
    local function action(name, title, mode, code)
        rex.action({
            name = name,
            title = title,
            category = 'Agent View',
            run = function(ctx)
                return control(ctx, mode, code)
            end,
        })
    end
    action('toggle_agent_view', 'Toggle Agent View', 'toggle')
    action('agent_new', 'New Agent', 'new', 0)
    action('agent_previous', 'Previous Agent', 'switch', 10)
    action('agent_next', 'Next Agent', 'switch', 11)
    rex.action({
        name = 'agent_select',
        title = 'Select Agent by Number',
        category = 'Agent View',
        args = { index = 'integer?' },
        run = function(ctx, args)
            local index = args and args.index
            if not index then
                local input = rex.ui.input({ title = 'Agent number (1–9)' })
                if not input then
                    return
                end
                index = tonumber(input)
            end
            assert(index and index >= 1 and index <= 9 and index % 1 == 0, 'Enter a number from 1 to 9.')
            return control(ctx, 'switch', index)
        end,
    })
    return command, function(ctx)
        return control(ctx, 'focus')
    end
end
