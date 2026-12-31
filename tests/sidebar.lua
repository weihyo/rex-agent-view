-- Run with Lua 5.1 or as part of the Rex integration suite.
local dir = debug.getinfo(1, 'S').source:gsub('^@', ''):match('^(.+)/') or '.'
local sidebar = dofile(dir .. '/../lua/sidebar.lua')

local programs = {
    { label = 'Pi' },
    { label = 'Codex' },
}

-- Input arriving before the first draw must not error on uninitialized UI fields.
local early = { folded = {}, follow = true }
assert(sidebar.input(early, 1, 1) == nil)
assert(sidebar.input(early, 5, 3) == nil)
assert(sidebar.input(early, 'j') == nil)
assert(sidebar.input(early, '1') == nil)
assert(sidebar.input(early, 'r') == nil)
assert(sidebar.input(early, '[') == nil)
sidebar.input(early, '?')
assert(sidebar.input(early, 'j') == nil)

-- Unread state transitions, shared group counts, and nth-row lookup.
local tasks = {
    { id = 'block:1', label = 'Pi', updated = 100 },
    { id = 'block:2', label = 'Codex', updated = 100 },
    { id = 'block:3', label = 'Claude', updated = 100 },
}
sidebar.update(tasks[1], 'working', 'Fix\tCSV', true, 101)
sidebar.update(tasks[2], 'working', 'Test report', false, 101)
sidebar.update(tasks[2], 'done', 'Test report', false, 102)
assert(tasks[2].unread == true)
sidebar.update(tasks[2], 'idle', 'Test report', false, 103)
assert(tasks[2].unread == true, 'Unread must persist when a completed background task becomes idle')
sidebar.update(tasks[3], 'blocked', 'Review', false, 102)
local waiting, unread, working = sidebar.counts(tasks)
assert(waiting == 1 and unread == 1 and working == 1)

local ui = { folded = { Waiting = true }, follow = true }
local rows = sidebar.rows(ui, tasks, programs, 105)
assert(sidebar.nth(rows, 1) == 'block:1', 'nth must skip headings and folded groups')
assert(sidebar.nth(rows, 2) == 'block:2')
assert(sidebar.nth(rows, 3) == nil)

-- Control characters in titles must not cause spurious ellipses, and identical
-- renamed labels must not duplicate the subtitle.
ui = { folded = {}, follow = true }
local frame = sidebar.draw(ui, tasks, 'block:1', programs, { columns = 26, rows = 20 }, 105)
assert(frame:find('FixCSV', 1, true) and not frame:find('FixCS…', 1, true))
tasks[1].label, tasks[1].title, tasks[1].named = 'Same', 'Same', true
local dedup = sidebar.rows(ui, { tasks[1] }, programs, 105)
assert(dedup[2].text == 'Same' and dedup[2].title == nil)

-- Narrow panes without subtitles still use blank group separators when height allows.
local narrow = { folded = {}, follow = true }
sidebar.draw(narrow, tasks, 'block:1', programs, { columns = 18, rows = 12 }, 105)
assert(
    narrow.hit[3] == 'Waiting'
        and narrow.hit[4] == 'block:3'
        and narrow.hit[5] == nil
        and narrow.hit[6] == 'Working'
)

-- Navigation keys and scroll events must not corrupt edit buffers or cancel Close on wheel.
sidebar.draw(ui, tasks, 'block:1', programs, { columns = 26, rows = 20 }, 105)
sidebar.input(ui, 'r')
sidebar.input(ui, 'a')
sidebar.input(ui, 'left')
sidebar.input(ui, 'right')
sidebar.input(ui, 'scroll_up')
sidebar.input(ui, 'scroll_down')
sidebar.input(ui, 'b')
sidebar.input(ui, '\127')
sidebar.input(ui, '2')
local action, id, text = sidebar.input(ui, '\r')
assert(action == 'rename' and id == 'block:1' and text == 'a2')

sidebar.input(ui, '/')
sidebar.input(ui, 'c')
sidebar.input(ui, 'left')
sidebar.input(ui, 'scroll_down')
assert(ui.edit and ui.edit.text == 'c')
sidebar.input(ui, 'escape')
assert(ui.edit == nil)

sidebar.input(ui, 'x')
sidebar.input(ui, 'scroll_up')
assert(ui.edit and ui.edit.kind == 'Close', 'Mouse wheel must not cancel Close confirmation')
local closeAction, closeId = sidebar.input(ui, 'y')
assert(closeAction == 'close' and closeId == 'block:1')

-- Out-of-range digit in the New Agent menu must keep the menu open.
ui.adding = true
sidebar.draw(ui, tasks, 'block:1', programs, { columns = 26, rows = 20 }, 105)
assert(sidebar.input(ui, '5') == nil and ui.adding == true)
assert(sidebar.input(ui, '2') == 2 and ui.adding == false)
