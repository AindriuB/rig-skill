# Running tasks

`rig help task` has every flag. This is what the help does not say.

## The loop

```bash
rig next --json --limit 5             # what is ready, and which gates block each move
rig task new --slug fix-login --title "Fix login" --field 'owns=src/auth/**'
rig task start fix-login              # worktree .worktrees/<repo>/<slug> on the task's branch
# Change to the worktree directory printed by task start.
rig context fix-login --budget 2000   # a brief capped in tokens
rig task move fix-login implementing
# Commit the change in this worktree before requesting review.
rig task move fix-login in_review --sha "$(git rev-parse HEAD)"
# Run tests on the clean commit. Only record pass if they passed.
rig eval add fix-login --stage tests --verdict pass --actor tester --sha "$(git rev-parse HEAD)"
# A separate reviewer must also record approval on this commit.
rig task move fix-login verified --sha "$(git rev-parse HEAD)"
rig push fix-login                    # own branch only; can never force or hit main
rig pr open --head task/fix-login --title "Fix login"
rig pr wait 42                        # 0 green, 1 red, 2 error or timeout
```

- State names come from the workflow in use; the ones above are from
  `assets/gated.json`. `rig next` lists the moves this one allows.
- Pass a full commit ID from `git rev-parse HEAD`. Since 1.3, `task move`
  expands short IDs where possible. It may store a literal branch or tag with
  a warning. Check stderr for unused `--sha`, `--pr` and `--reason` flags.
- Since 1.3, a slug starting with `-` or matching any task identifier (even a
  closed task) exits 2. Reuse the same `--once` key for retries of one creation.
  In a bare repo, check out the default branch in a linked worktree first.
- For `list` and `paths`, 1.3 keeps commas inside one item. Repeat `--field`
  or pass a JSON array, e.g. `--field 'owns=["src/**","tests/**"]'`. Only
  `tasks` still splits on commas. This also applies to findings and edits.
- `rig task start` needs an `owns` field or a `<slug>.md` task file.
- `rig pr open` does not push. Push first.
- `rig pr wait` takes at least 10 s when green, and up to an hour. Run it in
  the background, and keep `CI_WAIT_TIMEOUT` (seconds) above 30.
- `--actor NAME`, or `RIG_ACTOR`, labels who did it. An `evals` stage accepts
  only the actors it lists.
- `rig task drop <t> --reason ...` ends work that won't merge. It is final.
- `rig clean` previews stale worktrees and branches; `--apply` removes them.

## Wait for CI by commit (1.3+)

With `wait-commit` in `rig features`, use the pushed SHA even without a PR.
Choose the command for the forge and substitute the actual workflow and branch.

```bash
rig pr wait --commit "$sha" --workflow ci.yml --event push --branch task/fix-login  # GitHub
rig pr wait --commit "$sha"                                                      # GitLab
```

GitHub requires the workflow name or filename. Event and branch narrow the
match. GitLab looks up the pipeline by commit and takes no workflow. Allow up
to three minutes for a run to appear before the usual run wait. On older rig
use `rig pr wait --run "$run_id"` or the PR number.

## When a move is refused

Exit 1, and nothing was written. With `--json`, parse `.error.gates[]`
from stdout alone. Keep stderr separate for the human-readable refusal.

| `code` | Do |
|---|---|
| `evidence-missing`, `evidence-stale` | run that check at the current head, then record the result |
| `evidence-failed` | inspect the latest verdict and requirements below, fix the cause and rerun the affected check |
| `head-moved` | the branch moved on; use its new head |
| `sha-mismatch` | use the sha recorded at the state the gate names (`rig task situation`: `.shas`) |
| `findings-open` | fix them, then `rig finding set <t> <f> --status fixed` |
| `depends-waiting` | finish the tasks it names first |
| `cap-reached` | the retry budget is spent; stop and ask the person |
| `claim-held`, `claim-superseded` | another session owns the task; see Claims |

`no-transition` often means a new commit put a sha-bound task back in
`onNewCommit`. `rig task situation` shows `recorded` and `effective`.

On 1.4, inspect each failing stage’s `reason` in `rig task situation T --offline`.
For requirements failures, read `details.spec` (expected and recorded) and
`details.criteria` (missing, unexpected or failed IDs), also available under
`.error.gates[].evidence[].details` on a refused move. A field fault or blank
or repeated ID needs an authoritative correction to the task. Re-evaluate
against the current requirements even if the commit is unchanged. See
[workflow.md](workflow.md#require-a-spec-revision-and-criteria-14) for an example.

## Claims

A claim says which session is working a task, so two never do the same work.

```bash
rig task claim fix-login --pid <pid> --session <id> --json    # .claim.id
rig task move fix-login in_review --sha <sha> --claim <claim id>
rig task claim release fix-login --claim <claim id>
```

- Give the pid of a process that lives as long as the session, such as the
  agent's own. With a short-lived shell's `$$`, the holder is dead by the next
  command and any session may take the claim.
- A claim never expires by age. It ends by release, by the holder's death or by
  `take-over --expect <id>`.
- A `claim` gate passes when the task has no claim, so it protects only tasks
  that sessions do claim.

## Findings, notes and events

```bash
rig finding add T --severity blocking --summary "..." --path src/a.go:42 --sha <sha>
rig finding list T --blocking --json
rig note add T --kind decision --text "why"
rig events --cursor mine --json       # only what is new since this cursor last ran
```

`--once <key>` makes any of these writes safe to repeat.
