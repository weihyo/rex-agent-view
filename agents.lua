-- Only autostart entries run at launch. The + menu lists all installed programs.
return {
    sidebar = 0.18,
    programs = {
        { label = 'Pi', command = { 'pi' }, autostart = true, optional = true },
        { label = 'Codex', command = { 'codex' }, optional = true },
        { label = 'agy', command = { 'agy' }, optional = true },
        { label = 'Claude', command = { 'claude' }, optional = true },
    },
}
