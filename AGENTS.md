# rex-agent-view

An MIT-licensed Lua plugin for Rex on macOS. It turns one pane into a task list and shows the selected agent in a neighboring terminal. Use English for documentation, comments, examples, and UI text. Preserve user-provided text in any language.

## Entry points

- [README.md](README.md) covers installation and first use. [USAGE.md](USAGE.md) covers controls, profiles, and optional Rex integration.
- `agent_view.lua` runs in the foreground. It loads `agents.lua` by default and tracks only the terminals it creates.
- `lua/sidebar.lua` groups and renders tasks. `lua/terminal.lua` handles input, text clipping, and status reports. `lua/views.lua` tracks sidebar ownership and recovery across Rex actions.
- `plugin.lua` registers command palette actions and returns a command that the host can embed in a layout.
- [tests/run.lua](tests/run.lua) exercises terminal input and isolation between views. It uses [examples/demo.lua](examples/demo.lua) to simulate agents without contacting a model.

## Local checks

Run `hk check --all` with the [hook dependencies](CONTRIBUTING.md#git-hooks) and the full [local checks](CONTRIBUTING.md#local-checks) with the Rex server running. Repeat the checks in a separate copy for entry point or path changes. `rex do ./tests/run.lua` includes the portable [terminal](tests/terminal.lua) and [sidebar](tests/sidebar.lua) tests. Run `stylua .` separately to format files and review the diff.

## Contributions

Before preparing a change for commit, read [contribute](.agents/skills/contribute/SKILL.md). Keep the [pinned copy](.agents/contribute.lock.json) unchanged except during a verified upgrade or rollback. Keep project policy here.

- Follow the [changelog rules](.agents/skills/contribute/references/changelog.md) for [CHANGELOG.md](CHANGELOG.md). User-facing changes include agent profiles, controls, task status, pane behavior and Rex integration.
- Before merging, require both [CI jobs](.github/workflows/ci.yml) (Actions lint and file checks with Lua tests) and the `CI` gate to pass on the latest PR head. CI does not run the Rex session tests.

## Boundaries

- Check Git status and read the relevant implementation before editing. Preserve existing changes. Do not stage, commit, push, publish releases, or change personal Rex settings, resume rules, or Remote Control without permission.
- Leave shortcuts and workbench layouts to the host. Do not require a specific pane position or caller-supplied block ID.
- Use the actual layout and full Rex block IDs. Never infer identity from a title or treat missing status reports as evidence that an agent is idle.
- Send test input only to temporary sessions created by the test. Clean them up by the IDs returned at creation, never by name. Do not close a session that may still contain live user work after a launch error.
- Report server layout, simulated input, and desktop testing separately. CLI actions and mouse escape sequences do not prove that desktop clicks or physical shortcuts work.
