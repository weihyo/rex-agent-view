# Using Agent View

See the [quick start](README.md#quick-start) to run Agent View. The examples below use `view` for the absolute path to your checkout.

## Controls

Click a task to focus its terminal. Click a group heading to collapse or expand it. Keyboard shortcuts apply only while the sidebar has focus.

| Key | Action |
| --- | --- |
| `?` | Show shortcuts or return to the previous screen. |
| `n` or `+` | Open or close the new agent menu. |
| `↑` / `↓` or `k` / `j` | Move through tasks and group headings. |
| Enter or Space | Select a task or program, or toggle a group. |
| `1`–`9` | Pick a task in list order, skipping collapsed groups. In the menu, launch the numbered program. |
| `←` / `→` or `[` / `]` | Scroll the list. The mouse wheel also works. |
| `/` | Search names and titles, including folded groups. Use the arrow keys and Enter to select a match. |
| `r` | Type a new task name and press Enter. |
| `p` | Pin or unpin a task within its status group. |
| `x` | Close the task and stop its program. Press `y` to confirm or any other key to cancel. |
| Esc | Cancel, go back, or hide the sidebar from the task list. |
| `q` | Go back from help or the menu. From the task list, exit the sidebar and keep all terminals running. |

Each task has its own Rex terminal. Starting the same program twice creates a second instance, such as `Pi 2`. The task title appears above the program label unless you rename the task. Narrow panes use a single line. You can also use **Rename Pane** in Rex. Closing the selected pane brings another task forward if one is available.

**Exit with `q` before you close the sidebar or tab.** Agent View detaches background terminals to keep them running. A normal exit restores them as visible panes. If you started Agent View from a shell, that shell returns. If you accidentally close the sidebar, focus the selected agent and use [Toggle Agent View](#rex-integration). Starting a separate view will not recover detached terminals. Closing the entire session ends its programs, including those in other tabs.

## Task status

Agent View uses [OSC 7501](https://www.superlogical.com/rex/docs/build/program-status) for task titles and status. A dot (`·`) means the process is running but has not reported a status.

- **Waiting**: a task needs input or reported an error.
- **Working**: the agent reported that it is working.
- **Unread**: a background task finished. Select it to clear the unread mark.
- **Other**: all remaining tasks, most recently updated first. Tasks stay visible regardless of age.

While hidden, the sidebar sends an OSC 9 notification with task counts when a task needs attention or becomes unread. Delivery depends on Rex and macOS notification settings. Set `notify = false` in your profile to disable it.

## Agent profiles

[agents.lua](agents.lua) lists the default programs. To keep your choices separate, copy it outside the repository and pass its path to `profile`. A profile is executable Lua. Load only files you trust.

```sh
view="$HOME/Projects/rex-agent-view"
profile="$HOME/.config/rex/my-agents.lua"
rex do "$view/agent_view.lua" profile="$profile" check=true
rex do "$view/agent_view.lua" profile="$profile"
```

Use `check=true` to see which agents will start and which programs Rex will skip. Omit it to open the view in the current directory. Profile changes apply to new views.

For example, this profile starts Pi and offers a separate agy instance in plan mode:

```lua
return {
    sidebar = 0.18,
    programs = {
        { label = 'Pi', command = { 'pi' }, autostart = true },
        { label = 'Plan', command = { 'agy', '--mode', 'plan' }, optional = true },
    },
}
```

- `sidebar` is the fraction of the view’s width reserved for the task list. Use a number between 0 and 1, exclusive.
- `command` is an argument list. Start with an executable name or absolute path, then put each argument in its own string.
- `autostart = true` launches the program when the view opens. If no available program starts automatically, the menu opens instead.
- `optional = true` skips a missing program. A missing required program or an empty list of available programs stops startup.

If Rex makes the panes equal, turn off **Settings → Interface → Splits & Focus → Autobalance splits**. This setting affects the whole client. It does not restore existing split ratios. You can still use **Balance Splits** to even out a tab manually.

## Rex integration

To add the Agent View actions to the command palette, load [plugin.lua](plugin.lua) once from your Rex `init.lua`. Adjust the path to your checkout.

```lua
local register = dofile(os.getenv('HOME') .. '/Projects/rex-agent-view/plugin.lua')
local command = register()
```

- **Toggle Agent View** (`toggle_agent_view`) hides or restores the sidebar in the current tab. Agents keep running and the selection stays the same. If the tab has several views, focus the sidebar or its selected agent first. If the sidebar is the only pane, start an agent before hiding it.
- If there is no view, **Toggle Agent View** opens one beside the focused terminal in its working directory. It does not take over that terminal.
- **New Agent** (`agent_new`) opens the menu, restoring the sidebar if necessary.
- **Previous Agent** and **Next Agent** (`agent_previous`, `agent_next`) cycle in launch order. **Select Agent by Number** (`agent_select`) uses list order, skipping folded groups. All three work while the sidebar is hidden.
- **Open Agent View in a New Tab** (`agent_view`) starts a separate view in the current directory.

If you close the sidebar instead of hiding it, **Toggle Agent View** can recover tasks in the same tab while the selected agent or a detached background task survives. Recovery uses the registered profile and skips autostart. It requires the block IDs and split ratio saved by this version under `~/Library/Caches/rex-agent-view/`. Exiting with `q` removes the record.

The plugin does not bind keys. To assign a shortcut, add a binding after registration in `init.lua`, for example:

```lua
rex.bind('cmd+shift+b', 'toggle_agent_view')
rex.bind('alt+n', 'agent_new')
rex.bind('alt+[', 'agent_previous')
rex.bind('alt+]', 'agent_next')
for i = 1, 9 do
    rex.bind('alt+' .. i, 'agent_select', { index = i })
end
```

To reuse a sidebar before opening a layout, capture the second return value with `local command, focus = register()`. In your action, call `focus(ctx)`. It returns `false` if this tab has no view. Otherwise, it restores or focuses the sidebar and returns a truthy result.

To embed the view in a layout, pass the returned command to a terminal block:

```lua
local pane = rex.layout.block({
    flavor = 'com.superlogical.terminal.shell',
    label = 'Agent View',
    options = { cwd = os.getenv('HOME'), command = command },
})
```

`register` accepts an optional table with `rex` (the absolute path to the Rex CLI) and `profile` (the absolute path to an agent profile). Keep the default login shell so it can find your agents.

[examples/init.lua](examples/init.lua) loads the plugin relative to its own location. Run `rex config check examples/init.lua` from the checkout to validate it. Do not copy that file into your Rex config directory unchanged.
