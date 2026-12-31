# Changelog

## Unreleased

### New features

- Add sidebar hiding, restoration, and recovery through the **Toggle Agent View** (`toggle_agent_view`) action and the Esc key, plus a `focus` helper returned by plugin registration.
- Add command palette actions to open the new agent menu (`agent_new`), cycle tasks in launch order (`agent_previous`, `agent_next`), and select tasks by number (`agent_select`), including while the sidebar is hidden.
- Add inline task search (`/`), rename (`r`), pin (`p`), and confirmed close (`x`) controls in the sidebar.
- Add terminal notifications with task counts when a task needs attention or becomes unread while the sidebar is hidden, configurable with `notify = false`.

### Improvements

- Open the **New Agent** menu by default instead of starting `pi` automatically.
- Replace the **Recent** and **Older** task groups with a single **Other** group sorted by recent activity, and show task titles above program labels unless renamed.
- Improve sidebar rendering, wide-character clipping, and keyboard and mouse wheel input handling.
