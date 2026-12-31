-- Cell-safe text and terminal input for the sidebar.
local M = {}

function M.status(records)
    local priority = { idle = 1, done = 2, working = 3, error = 4, blocked = 5 }
    local best = 'unknown'
    for _, record in ipairs(records) do
        if (priority[record.state] or 0) > (priority[best] or 0) then
            best = record.state
        end
    end
    return best
end

-- Rex 1.0.1's Lua has no utf8 module. Keep complete code points, count
-- wide East Asian and emoji glyphs as two cells, and strip control characters.
local function cellWidth(ch)
    local b1, b2, b3, b4 = ch:byte(1, 4)
    if not b1 or b1 < 128 then
        return 1
    end
    local cp
    if b1 < 224 and b2 then
        cp = (b1 - 192) * 64 + (b2 - 128)
    elseif b1 < 240 and b2 and b3 then
        cp = ((b1 - 224) * 64 + (b2 - 128)) * 64 + (b3 - 128)
    elseif b2 and b3 and b4 then
        cp = (((b1 - 240) * 64 + (b2 - 128)) * 64 + (b3 - 128)) * 64 + (b4 - 128)
    else
        return 1
    end
    if
        (cp >= 0x1100 and cp <= 0x115F)
        or cp == 0x2329
        or cp == 0x232A
        or (cp >= 0x2E80 and cp <= 0xA4CF and cp ~= 0x303F)
        or (cp >= 0xAC00 and cp <= 0xD7A3)
        or (cp >= 0xF900 and cp <= 0xFAFF)
        or (cp >= 0xFE10 and cp <= 0xFE19)
        or (cp >= 0xFE30 and cp <= 0xFE6F)
        or (cp >= 0xFF00 and cp <= 0xFF60)
        or (cp >= 0xFFE0 and cp <= 0xFFE6)
        or (cp >= 0x1F300 and cp <= 0x1FAFF)
        or (cp >= 0x20000 and cp <= 0x3FFFD)
    then
        return 2
    end
    return 1
end

function M.clip(text, remaining)
    local result, truncated = '', false
    for ch in text:gmatch('[^\128-\191][\128-\191]*') do
        local b1, b2 = ch:byte(1, 2)
        if b1 >= 32 and b1 ~= 127 and not (b1 == 194 and b2 and b2 < 160) then
            local size = cellWidth(ch)
            if size > remaining then
                truncated = true
                break
            end
            result = result .. ch
            remaining = remaining - size
        end
    end
    return result, truncated
end

-- SGR mouse reports may be split across reads. Ignore releases and pastes.
function M.input(press, action)
    local pending, pasting, escape = '', false

    return function(bytes)
        if escape then
            escape:cancel()
            escape = nil
        end
        pending = pending .. bytes
        while #pending > 0 do
            if pending:sub(1, 1) ~= '\27' then
                local b = pending:byte()
                local length = (b < 194 or b > 244) and 1 or b < 224 and 2 or b < 240 and 3 or 4
                if #pending < length then
                    return
                end
                local key = pending:sub(1, length)
                pending = pending:sub(length + 1)
                if
                    not pasting
                    and (b >= 32 or b == 13 or b == 8)
                    and (
                        b < 128
                        or (
                            length > 1
                            and key:sub(2):match('^[\128-\191]+$')
                            and not (b == 194 and key:byte(2) < 160)
                        )
                    )
                then
                    press(key)
                end
            elseif #pending == 1 then
                if rex and not pasting then
                    escape = rex.after(0.06, function()
                        escape, pending = nil, ''
                        press('escape')
                    end)
                end
                return
            elseif pending:sub(2, 2) == 'O' then
                if #pending < 3 then
                    return
                end
                local seq = pending:sub(1, 3)
                pending = pending:sub(4)
                if not pasting then
                    if seq == '\27OA' or seq == '\27OB' then
                        press(seq == '\27OA' and 'up' or 'down')
                    elseif seq == '\27OD' or seq == '\27OC' then
                        press(seq == '\27OD' and 'left' or 'right')
                    end
                end
            elseif pending:sub(2, 2) ~= '[' then
                pending = pending:sub(3)
            else
                local seq = pending:match('^\27%[[0-?]*[ -/]*[@-~]')
                if not seq then
                    if #pending > 64 then
                        pending = ''
                        return
                    end
                    if pending:match('^\27%[[0-?]*[ -/]*$') then
                        return
                    end
                    pending = pending:sub(3)
                else
                    pending = pending:sub(#seq + 1)
                    if seq == '\27[200~' then
                        pasting = true
                    end
                    if seq == '\27[201~' then
                        pasting = false
                    end
                    if not pasting then
                        local col, row = seq:match('^\27%[<0;(%d+);(%d+)M$')
                        local code = seq:match('^\27%[>7501;(%d+)~$')
                        if code and action then
                            action(tonumber(code))
                        elseif col then
                            press(tonumber(col), tonumber(row))
                        elseif seq == '\27[A' or seq == '\27[B' then
                            press(seq == '\27[A' and 'up' or 'down')
                        elseif seq == '\27[D' or seq == '\27[C' then
                            press(seq == '\27[D' and 'left' or 'right')
                        elseif seq:match('^\27%[<64;') then
                            press('scroll_up')
                        elseif seq:match('^\27%[<65;') then
                            press('scroll_down')
                        end
                    end
                end
            end
        end
    end
end

return M
