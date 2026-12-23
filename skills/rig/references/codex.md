# rig inside Codex

Tested with Codex CLI 0.180 on Linux. Only for sessions running in Codex; in other
agents skip this file.

## "read-only file system" from rig

rig keeps its log in `.git/rig` and `.git/refs/rig`. Codex's default sandbox makes
`.git` read-only, so every rig command that writes exits 2, and `git commit` fails
too. Reads such as `rig next` and `rig task list` still work. The sandbox also has
no network, so `whats-new.sh`, `docs.sh`, installs and `rig pr` fail, and the
snapshot shows "latest unknown".

For one command, ask to run it outside the sandbox. For regular use, offer the user
this permission profile for `~/.codex/config.toml`. It widens what Codex may write,
so it is theirs to add: show it, say what it opens, and don't edit that file unless
they agree.

```toml
default_permissions = "rig"

[permissions.rig]
description = "Workspace, plus what rig needs"
extends = ":workspace"

[permissions.rig.filesystem]
"~/.rig" = "write"          # only to change which workflow is used

[permissions.rig.filesystem.":workspace_roots"]
".git" = "write"
".git/hooks" = "read"       # keep these two: a writable hook or config
".git/config" = "read"      # lets a command run code outside the sandbox

[permissions.rig.network]   # leave out to keep the network off
enabled = true
```

- Permission profiles are in beta and are ignored when `sandbox_mode` is set in any
  loaded config, or `--sandbox` is passed.
- `default_permissions` applies to every repository. If one is already set, add the
  rules to that profile instead of replacing it.
- **Start Codex at the repository root, not inside a task worktree.** There `.git`
  is a file, and with this profile every command fails with "error building
  bubblewrap command: Not a directory". From the root, working in `.worktrees/...`
  is fine.
- Restart Codex after changing the file.

## Other differences

- Codex sets `CODEX_THREAD_ID` in its shells, so `assets/pre-push` treats it as an
  agent with no extra setup.
- Codex reads `AGENTS.md` by itself; `CLAUDE.md` is only for Claude Code.
- `rig-tasks`, the live task pane, is for Claude Code only. `rig next` and `rig task
  list` show the same facts.
