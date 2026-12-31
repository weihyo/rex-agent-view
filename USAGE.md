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
| `q` | Go back from help or the menu. From the task list, exit the sidebar and keep all terminals running. |

Each task has its own Rex terminal. Starting the same program twice creates a second instance, such as `Pi 2`. Use **Rename Pane** in Rex to change its label. Closing the selected pane brings another task forward if one is available.

**Exit with `q` before you close the sidebar or tab.** Agent View detaches background terminals to keep them running. A normal exit restores them as visible panes. If you started Agent View from a shell, that shell returns. Force-closing the sidebar can leave detached terminals in the session. A new view will not adopt them. Closing the entire session ends its programs, including those in other tabs.

## Task status

Agent View uses [OSC 7501](https://www.superlogical.com/rex/docs/build/program-status) for task titles and status. A dot (`·`) means the process is running but has not reported a status.

- **Waiting**: a task needs input or reported an error.
- **Working**: the agent reported that it is working.
- **Unread**: a background task finished. Select it to clear the unread mark.
- **Recent** and **Older**: other tasks, grouped by their last update. After an hour, a task moves to **Older**, which starts collapsed.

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

To add **Open Agent View in a New Tab** to the command palette, load [plugin.lua](plugin.lua) once from your Rex `init.lua`. Adjust the path to your checkout.

```lua
local register = dofile(os.getenv('HOME') .. '/Projects/rex-agent-view/plugin.lua')
local command = register()
```

The action opens a new tab in the current directory. The plugin does not bind shortcuts or create a workbench. If the host already registers `agent_view`, reuse its command rather than registering the action again.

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
