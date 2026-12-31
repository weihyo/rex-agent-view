-- No session discovery: every row belongs to a block started by this view.
local terminal = dofile(debug.getinfo(1, 'S').source:match('^(.+)/') .. '/terminal.lua')
local M = {}
local groups = { 'Waiting', 'Working', 'Unread', 'Recent', 'Older' }
local colors = { Waiting = 33, Working = 36, Unread = 34, Recent = 39, Older = 2 }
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

local function group(task, now)
    if task.state == 'blocked' or task.state == 'error' then
        return 'Waiting'
    end
    if task.state == 'working' then
        return 'Working'
    end
    if task.unread then
        return 'Unread'
    end
    if now - task.updated >= 3600 then
        return 'Older'
    end
    return 'Recent'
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
    for _, name in ipairs(groups) do
        local members = {}
        for _, t in ipairs(tasks) do
            if group(t, now) == name then
                table.insert(members, t)
            end
        end
        if #members > 0 then
            table.sort(members, function(a, b)
                if a.updated == b.updated then
                    return a.id < b.id
                end
                return a.updated > b.updated
            end)
            local folded = ui.folded[name]
            table.insert(rows, {
                key = name,
                heading = true,
                color = colors[name],
                text = name,
                count = tostring(#members),
                symbol = folded and '▸' or '▾',
            })
            if not folded then
                for _, t in ipairs(members) do
                    table.insert(rows, {
                        key = t.id,
                        text = t.label,
                        title = t.title,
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
    local part = terminal.clip(text, width)
    if #part < #text then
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
    { '←→ []', 'Scroll' },
    { '?', 'Toggle help', 'Help' },
    { 'q', 'Go back', 'Back' },
    { '', 'q exits the list', 'q exits list' },
    { '', 'Tasks stay open', 'Tasks stay' },
}

function M.draw(ui, tasks, selected, launch, size, now)
    local w, h = size.columns, size.rows
    local out = { '\27[0m\27[2J' }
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
    if ui.help then
        button(last, '×', '?')
    else
        if w >= 6 then
            button(last - 3, '?', '?')
        end
        button(last, ui.adding and '×' or '+', '+')
    end
    put(1, 2, '1', fit(title, w - (ui.help and 4 or 7)))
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
        return table.concat(out)
    end

    local rows = M.rows(ui, tasks, launch, now)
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
    local subtitles = #rows + details <= available
    local spaced = #rows + details + headings - 1 <= available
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
    return table.concat(out)
end

-- Resolve a mouse hit against the frame actually drawn, not a newly sorted list.
function M.input(ui, key, y)
    ui.error = nil
    if y == 1 then
        key, y = ui.buttons[key], nil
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
            ui.help = math.min(ui.helpLimit, ui.help + 1)
        end
        if key == 'k' or key == '[' then
            ui.help = math.max(0, ui.help - 1)
        end
        return
    end
    if y then
        key = ui.hit[y]
    elseif key == '[' or key == ']' then
        local limit = math.max(0, #ui.rows - ui.capacity)
        ui.offset = math.max(0, math.min(limit, ui.offset + (key == '[' and -2 or 2)))
        return
    elseif key == 'j' or key == 'k' then
        if #ui.rows > 0 then
            local next = (ui.index - 1 + (key == 'j' and 1 or -1)) % #ui.rows + 1
            ui.cursor, ui.follow = ui.rows[next].key, true
        end
        return
    elseif key == '\r' or key == ' ' then
        key = ui.rows[ui.index] and ui.rows[ui.index].key
    elseif key == 'q' then
        if not ui.adding then
            return 'release'
        end
        key = '+'
    elseif tonumber(key) then
        key = tonumber(key)
        if not ui.adding then
            for _, row in ipairs(ui.rows) do
                if not row.heading then
                    key = key - 1
                    if key == 0 then
                        return row.key
                    end
                end
            end
            return
        end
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
