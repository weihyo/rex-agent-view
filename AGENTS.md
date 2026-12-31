# rex-agent-view

An MIT-licensed Lua plugin for Rex on macOS. It turns one pane into a task list and shows the selected agent in a neighboring terminal. Use English for documentation, comments, examples, and UI text. Preserve user-provided text in any language.

## Entry points

- [README.md](README.md) covers installation and first use. [USAGE.md](USAGE.md) covers controls, profiles, and optional Rex integration.
- `agent_view.lua` runs in the foreground. It loads `agents.lua` by default and tracks only the terminals it creates. `sidebar.lua` groups and renders tasks. `terminal.lua` handles input, text clipping, and status reports.
- `plugin.lua` registers a command palette action and returns a command that the host can embed in a layout.
- [tests.lua](tests.lua) exercises terminal input and isolation between views. It uses [examples/demo.lua](examples/demo.lua) to simulate agents without contacting a model.

## Local checks

Run these from the repository root with the Rex server running. Rex supplies the Lua runtime. StyLua uses [stylua.toml](stylua.toml).

```sh
stylua --check .
rex config check examples/init.lua
rex do ./tests.lua
```

The example must register one action and no key bindings. When changing entry points or path resolution, repeat the checks in a separate copy. The example must load that copy, not an installed plugin. Run `stylua .` separately to format files and review the diff.

## Boundaries

- Check Git status and read the relevant implementation before editing. Preserve existing changes. Do not stage, commit, push, publish releases, or change personal Rex settings, resume rules, or Remote Control without permission.
- Leave shortcuts and workbench layouts to the host. Do not require a specific pane position or caller-supplied block ID.
- Use the actual layout and full Rex block IDs. Never infer identity from a title or treat missing status reports as evidence that an agent is idle.
- Send test input only to temporary sessions created by the test. Clean them up by the IDs returned at creation, never by name. Do not close a session that may still contain live user work after a launch error.
- Report server layout, simulated input, and desktop testing separately. CLI actions and mouse escape sequences do not prove that desktop clicks or physical shortcuts work.
