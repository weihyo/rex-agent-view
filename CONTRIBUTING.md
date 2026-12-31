# Contributing to rex-agent-view

Open a pull request from a task branch. You don’t need an issue first. If one already exists, link it in the PR description. Maintainers use rebase merges only.

## Local checks

From the repository root on macOS, with [Rex](https://www.superlogical.com/rex/docs) running and [StyLua](https://github.com/JohnnyMorganz/StyLua) on your PATH, run:

```sh
stylua --check .
rex config check examples/init.lua
rex do ./tests/run.lua
```

The example must register six actions and no key bindings. The tests run the [demo profile](examples/demo.lua) in a temporary Rex session. They simulate terminal input without contacting a model. If you change an entry point or how files are located, repeat the checks in a separate copy to make sure it loads its own plugin.

Without Rex, you can still run `lua5.1 tests/terminal.lua` and `lua5.1 tests/sidebar.lua` to test terminal input, text clipping, task status and sidebar logic. CI runs these tests, checks Lua syntax and runs hk and Actions lint. It does not run a Rex server.

In your PR, say which checks you ran and distinguish simulated input from clicks or shortcuts you tried in the desktop app.

## Git hooks

To run the same file checks locally, install [hk](https://hk.jdx.dev/) 2.19.0 or later, [uv](https://docs.astral.sh/uv/), Python 3, StyLua, [arbitre](https://github.com/jdx/arbitre) and ShellCheck. Run `hk check --all` for a read-only check. Run `hk install` once to enable the pre-commit hook. If it fixes files, review the diff and stage the fixes yourself before retrying.

See the [contribution workflow](.agents/skills/contribute/SKILL.md) for commit and review conventions and the [project rules](AGENTS.md#contributions) for changelog and merge requirements.
