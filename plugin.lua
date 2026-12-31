-- Optional Rex integration. The view is also an ordinary foreground command.
local root = debug.getinfo(1, 'S').source:gsub('^@', ''):match('^(.+)/')

return function(options)
    options = options or {}
    local command = { options.rex or 'rex', '--autostart=false', 'do', root .. '/agent_view.lua' }
    if options.profile then
        table.insert(command, 'profile=' .. options.profile)
    end
    rex.action({
        name = 'agent_view',
        title = 'Open Agent View in a New Tab',
        category = 'Agent View',
        description = 'Start Agent View in the current directory and leave this tab unchanged.',
        keywords = 'rex-agent-view agent view pi codex agy claude tasks switch',
        run = function(ctx)
            assert(ctx.session_id and ctx.block_id, 'Run this action from a Rex terminal.')
            local proc =
                assert(rex.block.call('com.superlogical.terminal', 'process', { block_id = ctx.block_id }))
            local cwd =
                assert(proc.foreground and proc.foreground.cwd, 'Cannot determine the working directory.')
            return assert(rex.session.new_window({
                window_label = 'Agent View',
                layout = rex.layout.block({
                    label = 'Agent View',
                    flavor = 'com.superlogical.terminal.shell',
                    options = { cwd = cwd, command = command },
                }),
            }))
        end,
    })
    return command
end
