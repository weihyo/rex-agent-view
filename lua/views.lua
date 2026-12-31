-- The palette action and each foreground sidebar run in separate Lua VMs.
-- Cache IDs, flags and layout metadata, never titles or terminal contents.
return function(session)
    assert(session and session:match('^session:[%x%-]+$'))
    local home = assert(os.getenv('HOME'), 'HOME is not set.')
    local dir = home .. '/Library/Caches/rex-agent-view/' .. session
    local function path(id)
        assert(id:match('^block:[%x%-]+$'))
        return dir .. '/' .. id
    end
    local function read(id)
        local file = io.open(path(id))
        if not file then
            return nil
        end
        local data = file:read('*a')
        file:close()
        local ok, state = pcall(rex.json.decode, data)
        if ok and type(state) == 'table' then
            return state
        end
    end
    local views = {}
    views.dir = dir
    function views.writer(id)
        local result = assert(rex.exec({ '/bin/mkdir', '-p', '-m', '700', dir }))
        assert(result.ok, result.stderr)
        local dest = path(id)
        local tmp = dest .. '.tmp'
        local previous
        return function(state)
            local data = assert(rex.json.encode(state))
            if data ~= previous then
                local file = assert(io.open(tmp, 'w'))
                local ok, err = file:write(data)
                local closed, closeErr = file:close()
                if not ok or not closed then
                    os.remove(tmp)
                    error(err or closeErr)
                end
                assert(os.rename(tmp, dest))
                previous = data
            end
        end
    end
    function views.remove(id)
        local ok, err = os.remove(path(id))
        os.remove(dir)
        return ok, err
    end
    function views.claim(old, id, current, window, windows)
        local state = assert(read(old), 'No saved Agent View')
        local sameWindow = state.window == window or (windows and not windows[state.window])
        assert(state.current == current and sameWindow, 'Selection changed')
        assert(os.rename(path(old), path(id)), 'Agent View already restored')
        return state
    end
    function views.hide(id, state, view)
        state = state or assert(read(id), 'Agent View is starting.')
        view = view or assert(rex.call('session.view', { session_id = session }))
        local function contains(node, target)
            if not node then
                return false
            end
            return node.block_id == target
                or node.split
                    and (contains(node.split.before, target) or contains(node.split.after, target))
        end
        for _, window in ipairs(view.windows) do
            if window.window_id == state.window then
                for _, layer in ipairs(window.layers) do
                    if contains(layer.layout, id) then
                        assert(
                            layer.layout.split,
                            'Start an agent before hiding the only pane in this layer.'
                        )
                        if
                            window.focused_block_id == id
                            and state.current
                            and contains(layer.layout, state.current)
                        then
                            assert(
                                rex.call(
                                    'session.focus_block',
                                    { session_id = session, block_id = state.current }
                                )
                            )
                        end
                        return assert(
                            rex.call('session.detach_block', { session_id = session, block_id = id })
                        )
                    end
                end
            end
        end
        error('The sidebar moved. Try again.')
    end

    local function hasDetachedTask(state, blocks)
        for _, task in ipairs(state.tasks or {}) do
            if blocks[task] and blocks[task].placement == 'detached' then
                return true
            end
        end
        return false
    end

    local function alive(state, blocks)
        if state.current and blocks[state.current] then
            return true
        end
        for _, task in ipairs(state.tasks or {}) do
            if blocks[task] then
                return true
            end
        end
        return false
    end

    local function belongs(state, pane, blocks, window)
        if pane and pane.placement == 'placed' then
            return pane.window_id == window
        end
        if state.window ~= window then
            return false
        end
        if pane then
            return pane.placement == 'detached'
        end
        local selected = blocks[state.current]
        if selected then
            return selected.window_id == window
        end
        return hasDetachedTask(state, blocks)
    end

    local function orphaned(state, pane, blocks, windows)
        if not state.window or windows[state.window] then
            return false
        end
        if pane then
            return pane.placement == 'detached'
        end
        return not blocks[state.current] and hasDetachedTask(state, blocks)
    end

    function views.find(blocks, focus)
        local window = assert(blocks[focus] and blocks[focus].window_id, 'Focus a visible terminal first.')
        local list = assert(rex.exec({ '/bin/ls', '-1', dir }))
        if not list.ok then
            if list.stderr:find('No such file', 1, true) then
                return nil
            end
            error(list.stderr)
        end
        local windows = {}
        for _, block in pairs(blocks) do
            if block.window_id then
                windows[block.window_id] = true
            end
        end
        local match, orphan
        for id in list.stdout:gmatch('[^\n]+') do
            if id:match('^block:[%x%-]+$') then
                local state = read(id)
                local pane = blocks[id]
                if state and belongs(state, pane, blocks, window) then
                    state.id = id
                    if focus == id or focus == state.current then
                        return state
                    end
                    match = match == nil and state or false
                elseif state and orphaned(state, pane, blocks, windows) then
                    state.id = id
                    orphan = orphan == nil and state or false
                elseif not pane and (not state or not alive(state, blocks)) then
                    os.remove(path(id))
                end
            end
        end
        os.remove(dir)
        if match ~= nil then
            assert(match ~= false, 'Focus the sidebar or its selected task first.')
            return match
        end
        if orphan then
            return orphan
        end
    end
    return views
end
