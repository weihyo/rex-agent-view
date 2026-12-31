-- Choose an agent at startup, or set autostart = true to launch it automatically.
return {
    sidebar = 0.18,
    programs = {
        { label = 'Pi', command = { 'pi' }, optional = true },
        { label = 'Codex', command = { 'codex' }, optional = true },
        { label = 'agy', command = { 'agy' }, optional = true },
        { label = 'Claude', command = { 'claude' }, optional = true },
    },
}
