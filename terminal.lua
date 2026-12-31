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

-- Rex 1.0.1's Lua has no utf8 module. Keep complete code points, reserve
-- two cells for CJK, and never copy control characters from pane labels.
function M.clip(text, remaining)
    local result, limit = '', remaining
    for ch in text:gmatch('[^\128-\191][\128-\191]*') do
        if ch:byte() >= 32 and ch:byte() ~= 127 and not (ch:byte() == 194 and ch:byte(2) < 160) then
            local size = #ch >= 3 and 2 or 1
            if size > remaining then
                break
            end
            result = result .. ch
            remaining = remaining - size
        end
    end
    return result, limit - remaining
end

-- SGR mouse reports may be split across reads. Ignore releases and pastes.
function M.input(press)
    local pending, pasting = '', false
    return function(bytes)
        pending = pending .. bytes
        while #pending > 0 do
            if pending:sub(1, 1) ~= '\27' then
                local key = pending:sub(1, 1)
                pending = pending:sub(2)
                if not pasting and key:match('[1-9+?%[%]\rjknq ]') then
                    press(key)
                end
            elseif #pending == 1 then
                return
            elseif pending:sub(2, 2) ~= '[' then
                pending = pending:sub(3)
            else
                local seq = pending:match('^\27%[[0-?]*[ -/]*[@-~]')
                if not seq then
                    if #pending > 64 then
                        pending = ''
                    end
                    return
                end
                pending = pending:sub(#seq + 1)
                if seq == '\27[200~' then
                    pasting = true
                end
                if seq == '\27[201~' then
                    pasting = false
                end
                if not pasting then
                    local col, row = seq:match('^\27%[<0;(%d+);(%d+)M$')
                    if col then
                        press(tonumber(col), tonumber(row))
                    elseif seq == '\27[A' or seq == '\27[B' then
                        press(seq == '\27[A' and 'k' or 'j')
                    elseif seq == '\27[D' or seq:match('^\27%[<64;') then
                        press('[')
                    elseif seq == '\27[C' or seq:match('^\27%[<65;') then
                        press(']')
                    end
                end
            end
        end
    end
end

return M
