# Hooks and trackers

## Hooks: run a program when something happens

Entries in the workflow's `hooks`. rig runs the program directly, with no
shell, after the event is written. A failure never undoes the write.

```json
{ "name": "chat", "on": ["enter:stopped", "enter:ready"], "timeout": "5s",
  "run": ["notify-chat", "{slug}", "{state}"] },
{ "name": "report", "mode": "queued", "on": "enter:stopped", "maxDepth": 2,
  "env": ["GH_TOKEN"], "run": ["rig-report", "{slug}"] }
```

- `on`: `transition`, `enter:<state>`, `leave:<state>`, `final`,
  `kind:<kind>` or `kind:*`. `stopped` is not `final`, so cleanup lists both.
  `kind:usage` needs rig 1.5; an older rig refuses the whole workflow file.
- The program gets JSON on stdin: `{format, event, task, effective}`.
- It does **not** get rig's environment. `GH_TOKEN`, cloud keys and
  `SSH_AUTH_SOCK` are dropped unless listed in `env`.
- `{reason}` and `{sha}` are allowed only when every selector is a transition.
- `"when": "linked"` skips tasks with no tracker issue.
- To start an agent or another long job, run
  `["rig","hooks","start","--","run-agent","{slug}"]`; otherwise it dies with
  the hook.

**Inline** (default): the command waits, 30 s at most, and a failure is only
reported. **Queued**: delivered at least once and in order per task, by a runner
the user must start. rig never starts it.

```bash
rig hooks init report            # when adding the hook, or earlier events are skipped
rig hooks deliver --follow       # the runner; keep it alive with systemd or launchd
rig hooks status                 # runner, pending and parked events
rig hooks retry report           # after fixing the cause of a parked event
```

- After 5 failed tries an event is parked, and that task's later events wait
  behind it.
- Programs may run twice for one event; deduplicate on `RIG_HOOK_EVENT`.
- Since 1.3, relative programs resolve from their launch directory. Upgrade
  both host and container runners sharing a repo. A dead runner on another
  machine can take about three minutes to replace. Check runner output for
  skipped events from tasks under a previous workflow name.
- Renaming a hook, or the workflow, starts its cursor again.
- Set `maxDepth` on a queued hook that itself writes with rig, or it can loop.

Unit files: `scripts/docs.sh hooks '^### the runner'`. They set `RIG_WORKFLOW`,
which is not needed when `use-workflow.sh` wrote the config entry.

## Trackers: link tasks to issues

Off until a repository opts in. A `tracker.kind` set `--global` does nothing.

```bash
rig config set tracker.kind github --repo     # or gitlab, jira
rig tracker status                            # connection, login, trust
rig tracker pull 42                           # or --label ready --children
rig task link fix-login 43
rig tracker refresh --all --dry-run
rig tracker report fix-login --if-linked
rig tracker push fix-login --tree --dry-run   # then without --dry-run
```

- GitHub and GitLab use the `gh` or `glab` login. Jira also needs `tracker.url`
  and `tracker.project` (`--repo`), and the user runs `rig login jira` in their
  own terminal, because it prompts for a token.
- `report`, `push` and `pull` act on a shared system. Show the `--dry-run`
  first, unless the user already asked for exactly that write.
- Once linked, the tracker owns the title and body. `rig task set` is refused
  for them, and a refresh overwrites local edits.
- Since 1.3, `task link --json` returns displaced values in `replaced`.
  Preview refreshes after upgrading. Newly pushed fields that were never
  sent stay editable locally. Refresh can fill an unset parent and warns
  about conflicting parents. Lookup errors exit 2, distinct from `gone`.
- On a repeat report, a newer tracker change can win when the task has
  stayed put. Inspect `trackerStatus` in JSON before retrying. A moved task
  already at the target status can emit a same-status `tracker-report` event.
- The workflow's `tracker` key maps states to issue statuses (`report.status`),
  fields (`map`) and issue types (`push.levels`):
  `scripts/docs.sh workflows 'the .tracker. key'`.
- `--repo` writes to the user's `~/.rig/config.json`; `--local` writes
  `.rig/config.json` in the checkout. rig ignores a `tracker.url` in a
  committed file, because it decides where a token goes.
