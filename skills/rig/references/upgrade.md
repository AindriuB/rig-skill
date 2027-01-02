# What's new, and upgrading

## Find out

```bash
scripts/snapshot.sh                   # installed against latest, all components
scripts/whats-new.sh                  # rig: changes since the installed version
scripts/whats-new.sh hq               # rig-hq and rig-relay: upgrade notes
scripts/whats-new.sh rig --since 0.6.0 --brief    # one line per change, for a long jump
```

Report what matters for this user's setup, not the list. A tracker fix is noise
to someone with no tracker.

Where releases are: rig's `CHANGELOG.md` is the real record (its GitHub release
notes are only PR titles). rig-hq has README "Upgrading to" sections. rig-ui
has tags only. rig-crew has no releases; `@latest` follows its main branch.

## Update the programs

| Component | How | Then |
|---|---|---|
| rig | `rig update` (signed; replaces a `go install` copy too) | `rig version`; restart any `rig hooks deliver --follow` |
| rig-hq | back up the database, raise `RIGHQ_VERSION`, `docker compose up -d` | `rig-hq admin reproject` if the notes say so |
| rig-relay | `go install ...@latest` or the release binary, same path | follow the switch below for older services, then restart once per user |
| rig-crew | `go install ...@latest` | run its `install` again |

- Check server compatibility before updating relays. A server that rejects
  new fields stops receiving events.
- After replacing a 0.12.x relay binary, restart the single machine service once
  so it picks up the new binary. Rule changes take effect without a restart.
- `rig update` updates rig only.
- `rig update` exits 1 for `--check` when an update exists; that is not an error.
- If the directory is not writable, or before 0.5.2 (unsigned), reinstall as in
  `install.md`.

## Does the workflow need upgrading?

Usually not. Since 1.0.0 a workflow file that loads keeps loading for the whole
major version. Change it only when a newer feature solves a problem the user
has, or when the setup dates from before 1.0:

| From before | Breaks | Fix |
|---|---|---|
| 1.0.0 | a global `tracker.kind` no longer turns the tracker on | `rig config set tracker.kind K --repo` in each repository |
| 0.7.0 | hooks lost rig's environment | list what they need: `"env": ["GH_TOKEN"]` |

What newer versions let a workflow replace:

| Since | Use | Instead of |
|---|---|---|
| 1.2 | `evals` stage + `evals` gate | `fieldSet` on a "tests passed" field, or a `command` gate that reads a results file |
| 1.2 | `budgets` | `counterBelow`; the spend also shows in `rig task situation` |
| 1.2 | `claim` gate | an "assignee" field to keep sessions apart |
| 1.1 | `command` gate on `rig task landed` | trusting that a merge happened |
| 1.1 | `"$schema"` | editing with no completion |
| 0.10 | a `"drop": true` state | parking dead tasks in `stopped` |
| 0.10 | `"when": "linked"` on a hook | a hook that fails on unlinked tasks |
| 0.8 | `"mode": "queued"` | an inline hook that must not lose events |

## Moving from 1.2 to 1.4

- **1.3** replaces comma splitting for list and path fields. Audit scripts
  and use repeated flags or JSON arrays. Existing stored values stay intact.
  Check task creation retries and duplicate slugs. See `operate.md` for
  waiting on a commit with the `wait-commit` feature.
- Review `rig config list --show-origin` locally. An exact repo key wins,
  then the first case-insensitive match in byte order. Previously inactive
  tracker or push rules may apply. An ambiguous origin with a literal `@`
  after the host or a `?` in its key has no usable key. Correct the URL and
  review old sections before applying a workflow. Check validation warnings
  for moves into SHA-bound states without a SHA and audit every rework route
  for a counted transition.
- **1.4** adds optional `specField` and `criteriaField` stage checks. Older
  readers reject the whole file. Upgrade every reader first and populate
  the required task fields before enabling the gates. Existing records may
  require a fresh evaluation. See `workflow.md` for the opt-in configuration.

## Moving from 1.4 to 1.5

Upgrading rig alone is safe: nothing records usage by itself, and no workflow
needs a change. Before anyone runs `rig task usage`, go in this order:

1. Update rig-hq to 0.11 and run its `reproject` (below), if there is one.
2. Update every rig that shares the task logs: other machines, containers, CI.
3. Only then record usage, or add a hook on `kind:usage`.

A rig before 1.5 refuses every gated move on a task that has usage ("log entries
could not be read; upgrade rig"), and its queued hooks hold that task's log
back. It also refuses a whole workflow file that names `kind:usage`. An older
rig-hq stops showing workflow checks for the task.

New commands are in `operate.md`: token usage, how a finding was closed, and
`rig eval stats`.

## Moving from 1.5 to 1.6

Nothing to do: no command, flag, JSON field or workflow key changed.

- `rig next` is much faster in a repository with many open tasks.
- After a write to a repository's tasks, rig leaves a small file in
  `~/.rig/repos` with the path of its git directory. It stays on the machine,
  rig-relay 0.12.0 uses it to discover repos. Where `~/.rig` is
  not writable, as in a sandbox, rig skips it silently.

## Moving rig-hq from 0.9 to 0.10

No new migration or relay field, and no `reproject`. Update rig-hq, then
rig-ui. 0.10.0 adds `/v1/flow` and task status; 0.10.1 changes the shape of
`/v1/workflows`. See `hq.md`, "Flow page and task status".

## Moving rig-hq from 0.10 to 0.11

No new migration, endpoint or command. Go in this order:

1. Update rig-hq on every instance.
2. Run `rig-hq admin reproject` once. It resets each task's `ingestedAt`.
3. Only then let any rig record token usage. An older rig-hq counts usage
   events as skipped and hides workflow checks and review requests for that task.

Afterwards a finding's `status`, a task's `updated`, `openFindings` and
`openBlocking` can differ, because an event that only amends a closed finding no
longer changes its status.

0.11.1 and 0.11.2 change only rig-relay, so a server on 0.11.0 can stay there:

- 0.11.1 fixes clones that share an OIDC login. Replace the binary and restart
  every relay on the machine, because an older one still running does not take
  turns.
- 0.11.2 cuts the relay's CPU use: it runs rig only when the repository or its
  rig config changes, and every five minutes. With `--workflow-checks`, a change
  in a large repository can take up to five minutes to show.

## Moving rig-hq from 0.11 to 0.12

0.12.0 changes only the relay. A server on 0.11.0 or later can stay
where it is. No migration or `admin reproject` is needed.

1. Unset `RIGHQ_RELAY_INVITE` and run `rig-relay install`. If an old
   service could run, install exits 1 before making changes. Save its
   label and path. Follow the printed commands to stop it and keep it
   disabled. Stop any senders started by hand or scripts too.
2. Run `rig-relay install` again. It leaves old files in place. Review
   the suggested `install --repo` commands and rules in `hq.md`. Each
   repo resumes at its saved position. Use `install --interval 30s`
   instead of the removed `install --timer`. Check `rig-relay status`.
3. To go back, remove the machine service with `rig-relay uninstall`,
   restore the old binary and re-enable the saved jobs. Follow
   [Switch from older relays](https://github.com/AindriuB/rig-hq/blob/v0.12.0/README.md#switch-from-older-relays)
   for the platform commands.

0.12.1 updates both HQ and the relay. From 0.12.0, upgrade HQ first to
bound gap summaries. No database migration or `admin reproject` is required.
Restart the shared service after replacing the relay. Large scans buffer
roughly 4 MiB in memory and use temporary disk space for the remainder.
On a malformed success reply, continuous runs retry with backoff and
`--once` exits 1. Both keep the cursor until delivery is confirmed.

## Upgrade a workflow

1. Find the file: the snapshot's `workflow` line. Copy it to a new name; the
   old one stays in force meanwhile.
2. Make the smallest edit that brings the feature, and raise `version`. Keep
   `name`: tasks, hook cursors and rig-hq's history hang on it.
3. `scripts/prove.sh NEW` walks it in a throwaway repo. `scripts/use-workflow.sh
   NEW` lists every open task the new file would strand.
4. For stranded tasks, prefer keeping the old state in the file, with no way in
   but its old exits, until they drain. Otherwise move or drop them under the
   old workflow first, with the user's agreement.
5. `scripts/use-workflow.sh NEW --apply`. The old entry is in
   `~/.rig/config.json.bak`.
6. Restart what read the old file at its start: any hook runner, and a relay
   before 0.11.2 (`rig-relay install --repo .`). Newer relays notice the change.

Watch for:

- A new `evals` gate applies at once to tasks in flight. They need a recorded
  result before their next move; that is expected, so say it.
- `budgets` counts what is already spent. A task at the cap is stuck until a
  person moves it out by another route.
- `counterBelow` guards the move you put it on; a budget guards every move that
  counts. Swapping them can move the refusal one step earlier.
- Keys newer than the oldest rig that reads the file make that rig exit 2. If
  machines share a workflow, update rig on all of them first. `rig features`
  shows what a rig supports.
