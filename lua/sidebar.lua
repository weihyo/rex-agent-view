-- No session discovery: every row belongs to a block started by this view.
local dir = debug.getinfo(1, 'S').source:gsub('^@', ''):match('^(.+)/') or '.'
local terminal = dofile(dir .. '/terminal.lua')
local M = {}
local groups = { 'Waiting', 'Working', 'Unread', 'Other' }
local colors = { Waiting = 33, Working = 36, Unread = 34, Other = 39 }
local symbols = {
    blocked = '!',
    error = '×',
    working = '●',
    done = '✓',
    online = '·',
    idle = '○',
    exited = '–',
}

function M.update(task, state, title, selected, now)
    if state ~= task.state then
        if state == 'working' or state == 'blocked' or state == 'error' or selected then
            task.unread = false
        elseif state == 'done' or (task.state == 'working' and (state == 'idle' or state == 'exited')) then
            task.unread = true
        end
        task.updated = now
    end
    if title ~= task.title then
        task.updated = now
    end
    task.state, task.title = state, title
end

function M.group(task)
    if task.state == 'blocked' or task.state == 'error' then
        return 'Waiting'
    end
    if task.state == 'working' then
        return 'Working'
    end
    if task.unread then
        return 'Unread'
    end
    return 'Other'
end

function M.counts(tasks)
    local waiting, unread, working = 0, 0, 0
    for _, task in ipairs(tasks) do
        local kind = M.group(task)
        if kind == 'Waiting' then
            waiting = waiting + 1
        elseif kind == 'Working' then
            working = working + 1
        elseif kind == 'Unread' then
            unread = unread + 1
        end
    end
    return waiting, unread, working
end

function M.nth(rows, n)
    for _, row in ipairs(rows) do
        if not row.heading then
            n = n - 1
            if n == 0 then
                return row.key
            end
        end
    end
end

local function age(seconds)
    if seconds < 60 then
        return ''
    end
    if seconds < 3600 then
        return math.floor(seconds / 60) .. 'm'
    end
    if seconds < 86400 then
        return math.floor(seconds / 3600) .. 'h'
    end
    return math.floor(seconds / 86400) .. 'd'
end

function M.rows(ui, tasks, launch, now)
    local rows = {}
    if ui.adding then
        for i, program in ipairs(launch) do
            table.insert(rows, { key = i, text = i .. '  ' .. program.label })
        end
        return rows
    end
    local query = ui.edit and ui.edit.kind == 'Find' and ui.edit.text:lower()
    for _, name in ipairs(groups) do
        local members = {}
        for _, t in ipairs(tasks) do
            if
                M.group(t) == name
                and (not query or (t.label .. ' ' .. (t.title or '')):lower():find(query, 1, true))
            then
                table.insert(members, t)
            end
        end
        if #members > 0 then
            table.sort(members, function(a, b)
                if (a.pinned or false) ~= (b.pinned or false) then
                    return a.pinned == true
                end
                if a.updated == b.updated then
                    return a.id < b.id
                end
                return a.updated > b.updated
            end)
            local folded = not query and ui.folded[name]
            if not query then
                table.insert(rows, {
                    key = name,
                    heading = true,
                    color = colors[name],
                    text = name,
                    count = tostring(#members),
                    symbol = folded and '▸' or '▾',
                })
            end
            if not folded then
                for _, t in ipairs(members) do
                    local detail = t.title and t.title ~= t.label and t.title or nil
                    table.insert(rows, {
                        key = t.id,
                        text = not t.named and detail or t.label,
                        title = detail and (t.named and detail or t.label),
                        pinned = t.pinned,
                        symbol = t.unread and '●' or symbols[t.state] or '?',
                        color = t.state == 'error' and 31 or colors[name],
                        age = age(now - t.updated),
                    })
                end
            end
        end
    end
    return rows
end

local function fit(text, width)
    if width < 1 then
        return ''
    end
    local part, truncated = terminal.clip(text, width)
    if truncated then
        return terminal.clip(text, width - 1) .. '…'
    end
    return part
end

local shortcuts = {
    { '↑↓ jk', 'Move' },
    { 'Enter', 'Select/fold', 'Pick' },
    { 'Space', 'Like Enter', 'Pick' },
    { '1-9', 'Quick pick', 'Pick' },
    { '+ n', 'New agent', 'New' },
    { '/', 'Find task' },
    { 'r', 'Rename' },
    { 'p', 'Pin/unpin' },
    { 'x', 'Close task' },
    { 'Esc', 'Hide/back' },
    { '←→ []', 'Scroll' },
    { '?', 'Toggle help', 'Help' },
    { 'q', 'Go back', 'Back' },
    { '', 'q exits the list', 'q exits list' },
    { '', 'Tasks stay open', 'Tasks stay' },
}

function M.draw(ui, tasks, selected, launch, size, now)
    local w, h = size.columns, size.rows
    local out = { '\27[?2026h\27[0m\27[2J' }
    local function put(y, x, style, text)
        if x <= w and y <= h then
            table.insert(out, ('\27[%d;%dH\27[%sm%s\27[0m'):format(y, x, style, text))
        end
    end

    -- Keep the controls in the header, even when the list scrolls.
    local buttons, hit = {}, {}
    ui.buttons, ui.hit = buttons, hit
    local function button(x, glyph, key)
        put(1, x, '1;34', glyph)
        for col = x - 1, x + 1 do
            buttons[col] = key
        end
    end
    local title = w >= 17 and 'Agent View' or w >= 13 and 'Agents' or 'AI'
    if ui.adding then
        title = w >= 16 and 'New Agent' or 'New'
    end
    if ui.help then
        title = w >= 13 and 'Shortcuts' or 'Help'
    end
    local last = math.max(1, w - 1)
    if ui.edit then
        local edit = ui.edit
        if edit.kind == 'Close' then
            title = 'Close? y/N ' .. edit.text
        else
            local text = edit.text
            local limit = math.max(1, w - #edit.kind - 4)
            while select(2, terminal.clip(text, limit)) do
                text = text:gsub('^[^\128-\191][\128-\191]*', '')
            end
            title = edit.kind .. ': ' .. text .. '▏'
        end
    elseif ui.help then
        button(last, '×', '?')
    else
        if w >= 6 then
            button(last - 3, '?', '?')
        end
        button(last, ui.adding and '×' or '+', '+')
    end
    put(1, 2, '1', fit(title, w - (ui.edit and 1 or ui.help and 4 or 7)))
    local top = h >= 6 and 2 or 1
    if top == 2 then
        put(2, 2, '2', string.rep('─', math.max(0, w - 2)))
    end

    local available = math.max(0, h - top - (ui.error and 1 or 0))
    if ui.error then
        put(h, 1, '31', fit(ui.error, w))
    end
    if ui.help then
        ui.helpLimit = math.max(0, #shortcuts - available)
        ui.help = math.min(ui.help, ui.helpLimit)
        for i = 1, available do
            local item = shortcuts[ui.help + i]
            if not item then
                break
            end
            local description = w < 18 and item[3] or item[2]
            if item[1] == '' then
                put(top + i, 2, '2', fit(description, w - 1))
            else
                put(top + i, 2, '1;34', item[1])
                put(top + i, 8, '39', fit(description, w - 7))
            end
        end
        table.insert(out, '\27[?2026l')
        return table.concat(out)
    end

    local rows = M.rows(ui, tasks, launch, now)
    if #rows == 0 and ui.edit and ui.edit.kind == 'Find' then
        put(top + 1, 2, '2', fit('No matches', w - 1))
    end
    local index, headings, details = 1, 0, 0
    for i, row in ipairs(rows) do
        if row.key == (ui.cursor or selected) then
            index = i
        end
        if row.heading then
            headings = headings + 1
        end
        if row.title then
            details = details + 1
        end
    end
    ui.offset = math.min(ui.offset or 0, math.max(0, #rows - available))
    if ui.follow then
        ui.offset = math.max(0, math.min(index - 1, math.max(ui.offset, index - available)))
        ui.follow = false
    end
    -- Drop blank lines first, then fold subtitles into their parent row.
    -- Each second line belongs to the same mouse target, not a keyboard stop.
    local subtitles = w >= 20 and #rows + details <= available
    local spaced = #rows + (subtitles and details or 0) + headings - 1 <= available
    local y = top
    for j = 1, available do
        local row = rows[j + ui.offset]
        if not row then
            break
        end
        y = y + (spaced and row.heading and j > 1 and 2 or 1)
        hit[y] = row.key
        local style = ui.cursor == row.key and '4;' or ''
        if row.heading then
            local showCount = w >= #row.text + #row.count + 6
            put(y, 2, row.color, row.symbol)
            put(y, 4, style .. '1;' .. row.color, fit(row.text, w - 3))
            if showCount then
                put(y, w - #row.count, '2', row.count)
            end
        elseif row.symbol then
            local active = row.key == selected
            local x = w < 15 and 4 or 5
            local label = row.text
            local age = w >= 18 and row.age or ''
            if row.title and not subtitles then
                label, age = label .. ' · ' .. row.title, ''
            end
            if row.pinned then
                label = '* ' .. label
            end
            if active then
                put(y, 1, '1;34', '▎')
            end
            put(y, x - 2, row.color, row.symbol)
            local right = age ~= '' and #age + 1 or 0
            put(y, x, style .. (active and '1;34' or '39'), fit(label, w - x - right))
            if age ~= '' then
                put(y, w - #age, '2', age)
            end
            if row.title and subtitles then
                y = y + 1
                hit[y] = row.key
                if active then
                    put(y, 1, '1;34', '▎')
                end
                local indent = w < 22 and 3 or x
                put(y, indent, '2', fit(row.title, w - indent))
            end
        else
            put(y, 2, j + ui.offset == index and '1;34' or '39', fit(row.text, w - 1))
        end
    end
    ui.rows, ui.index, ui.capacity = rows, index, available
    table.insert(out, '\27[?2026l')
    return table.concat(out)
end

-- Resolve a mouse hit against the frame actually drawn, not a newly sorted list.
function M.input(ui, key, y)
    ui.error = nil
    local rows = ui.rows or {}
    local index = ui.index or 1
    local buttons = ui.buttons or {}
    local hit = ui.hit or {}
    local edit = ui.edit
    if edit then
        if key == 'scroll_up' or key == 'scroll_down' then
            return
        end
        if key == 'escape' then
            ui.edit, ui.cursor, ui.follow = nil, nil, true
            return
        end
        if edit.kind == 'Close' then
            ui.edit = nil
            if key == 'y' and not y then
                return 'close', edit.id
            end
            return
        end
        if key == '\r' or (y and edit.kind == 'Find') then
            local id = y and hit[y] or (not y and rows[index] and rows[index].key)
            ui.edit, ui.cursor, ui.follow = nil, nil, true
            if edit.kind == 'Rename' then
                if edit.text:find('%S') then
                    return 'rename', edit.id, edit.text
                end
                return
            end
            return id or nil
        end
        if y or key == 'left' or key == 'right' then
            return
        elseif key == 'up' or key == 'down' then
            if edit.kind ~= 'Find' then
                return
            end
        else
            if key == '\127' or key == '\b' then
                edit.text = edit.text:gsub('[^\128-\191][\128-\191]*$', '')
            elseif #edit.text + #key <= 100 and key:byte() >= 32 then
                edit.text = edit.text .. key
            end
            if edit.kind == 'Find' then
                ui.cursor, ui.offset, ui.follow = nil, 0, true
            end
            return
        end
    end
    if key == 'up' then
        key = 'k'
    elseif key == 'down' then
        key = 'j'
    elseif key == 'left' or key == 'scroll_up' then
        key = '['
    elseif key == 'right' or key == 'scroll_down' then
        key = ']'
    end
    if key == 'escape' then
        if not ui.help and not ui.adding then
            return 'hide'
        end
        key = 'q'
    end
    if y == 1 then
        key, y = buttons[key], nil
        if not key then
            return
        end
    end
    if key == '?' or (ui.help and key == 'q') then
        if ui.help then
            ui.help = nil
        else
            ui.help = 0
        end
        return
    end
    if ui.help then
        if key == 'j' or key == ']' then
            ui.help = math.min(ui.helpLimit or 0, ui.help + 1)
        end
        if key == 'k' or key == '[' then
            ui.help = math.max(0, ui.help - 1)
        end
        return
    end
    if y then
        key = hit[y]
    elseif not ui.adding and key == '/' then
        ui.edit, ui.cursor, ui.offset = { kind = 'Find', text = '' }, nil, 0
        return
    elseif not ui.adding and (key == 'r' or key == 'p' or key == 'x') then
        local row = rows[index]
        if row and not row.heading then
            if key == 'p' then
                return 'pin', row.key
            end
            ui.edit = {
                kind = key == 'r' and 'Rename' or 'Close',
                id = row.key,
                text = key == 'r' and '' or row.text,
            }
        end
        return
    elseif key == '[' or key == ']' then
        local limit = math.max(0, #rows - (ui.capacity or 0))
        ui.offset = math.max(0, math.min(limit, (ui.offset or 0) + (key == '[' and -2 or 2)))
        return
    elseif key == 'j' or key == 'k' then
        if #rows > 0 then
            local next = (index - 1 + (key == 'j' and 1 or -1)) % #rows + 1
            ui.cursor, ui.follow = rows[next].key, true
        end
        return
    elseif key == '\r' or key == ' ' then
        key = rows[index] and rows[index].key
    elseif key == 'q' then
        if not ui.adding then
            return 'release'
        end
        key = '+'
    elseif key:match('^[1-9]$') then
        key = tonumber(key)
        if ui.adding then
            if not rows[key] then
                return
            end
        else
            return M.nth(rows, key)
        end
    elseif key ~= '+' and key ~= 'n' then
        return
    end
    if not key then
        return
    end
    ui.cursor, ui.follow = nil, true
    if key == '+' or key == 'n' then
        ui.adding = not ui.adding
        ui.offset = 0
    elseif colors[key] then
        ui.folded[key] = not ui.folded[key]
        ui.cursor = key
    else
        ui.adding = false
        return key
    end
end

return M
