-- Emit OSC 7501 from interactive shells, without starting any models.
local function task(label, status)
    local script = "printf '\\033]7501;" .. status .. '\\007' .. label .. " demo\\n'; exec /bin/sh -i"
    return { label = label, command = { '/bin/sh', '-c', script }, autostart = true }
end

return {
    programs = {
        task('Pi', 'state=working:app=pi:title=Rml4IENTViBleHBvcnQ='),
        task('Claude', 'state=blocked:app=claude:title=UmV2aWV3IGNoYW5nZXM='),
        task('Codex', 'state=done:app=codex:title=VGVzdCByZXBvcnQ='),
        { label = 'Review', command = { '/bin/sh', '-i' } },
    },
}
