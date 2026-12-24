# rig inside Codex

## Working within the active permissions

Check the session's permissions. Workspace write access can still exclude
`.git` (rig writes logs and refs there), `~/.rig` (workflow configuration)
and the network. For local inspection, use `snapshot.sh --offline`, `rig next`
and `rig task situation <task> --offline`. Unknown latest versions mean the
release check was skipped or unavailable.

When access blocks a requested operation, use the host's approval mechanism
for the specific command if available. A sandbox denial is separate from a
workflow refusal. Never retry a failed gate with elevated permissions.
If access remains blocked, report the pending action and continue independent
checks. For linked worktrees, locate the shared Git directory with
`git rev-parse --git-common-dir`.

## Optional persistent permissions

The following example was tested with Codex CLI 0.180 on Linux. It widens
permissions across projects, including Git metadata and network access.
Offer it only for recurring setup requests. Explain its scope and get the
user's agreement before changing `~/.codex/config.toml`.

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
