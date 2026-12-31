<h1 align="center">rex-agent-view</h1>

<p align="center">
  <a href="https://www.superlogical.com/rex/docs"><img alt="Rex for macOS" src="https://img.shields.io/badge/Rex-macOS-315c8a"></a>
  <a href="LICENSE"><img alt="License: MIT" src="https://img.shields.io/badge/license-MIT-27735b"></a>
</p>

<p align="center">Switch between coding agents in one Rex tab. Each agent keeps its own running terminal.</p>

Agent View turns a terminal pane into a task list and shows the selected agent to its right. Start a second task while the first is running, then switch back when its result appears under **Unread**.

## Installation

You need [Rex for macOS](https://www.superlogical.com/rex/docs) with the `rex` CLI on your PATH. Rex provides the Lua runtime. No extra packages, global shortcuts, or Remote Control access are required.

```sh
git clone https://github.com/weihyo/rex-agent-view.git "$HOME/Projects/rex-agent-view"
```

## Quick start

Open a Rex terminal in the project you want to work on:

```sh
view="$HOME/Projects/rex-agent-view"
rex do "$view/agent_view.lua"
```

The [default profile](agents.lua) opens the **New Agent** menu. It lists the programs you have installed: Pi, Codex, agy, or Claude Code. Click an agent or press its number to start it in the current directory. If none are installed, [try the demo](#try-it-without-an-agent) instead.

- Click **+** to start another agent. You can run several instances of the same program.
- Click a task to focus its terminal. Other agents keep running in the background.
- Click **?** for shortcuts. Keyboard controls apply while the sidebar has focus.
- Press **q** in the task list to exit and restore all agent terminals as ordinary panes. Closing the sidebar directly can leave background terminals detached.

If the sidebar takes half the tab, turn off **Autobalance splits** in Rex under **Settings → Interface → Splits & Focus** before opening a new view.

## Try it without an agent

The [demo profile](examples/demo.lua) uses interactive shells to simulate task states. It does not contact a model. From the plugin directory, run:

```sh
rex do ./agent_view.lua profile="$PWD/examples/demo.lua"
```

## Configuration

Use `check=true` to check the configured programs without starting them:

```sh
rex do "$HOME/Projects/rex-agent-view/agent_view.lua" check=true
```

- [Configure agents and sidebar width](USAGE.md#agent-profiles)
- [Add a command palette action or embed the view in a layout](USAGE.md#rex-integration)
- [View all controls](USAGE.md#controls)

Agent View manages only the terminals it starts. [Task status](USAGE.md#task-status) depends on what each program reports through [OSC 7501](https://www.superlogical.com/rex/docs/build/program-status). A dot (`·`) means the process is running without a status report.

## License

[MIT](LICENSE)
