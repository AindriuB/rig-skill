# Creating or changing a workflow

Contents: steps · choosing a start · file shape · gates · holding agents to it ·
design advice

## Steps

1. Start from a file (next section), saved at `~/.rig/workflows/<name>.json`.
   It is outside the checkout, so agents working there and `git clean -xfd`
   leave it alone.
2. Edit it, then check it. All three are read-only:
   ```bash
   rig workflow validate F   # format; names the line and suggests fixes
   rig workflow try F        # exit 1: a move, state or exit cannot be reached
   rig workflow explain F    # plain words: use this to confirm with the user
   ```
3. Put it in use for this repository:
   ```bash
   scripts/use-workflow.sh F            # check, and show the entry and programs
   scripts/use-workflow.sh F --apply    # write ~/.rig/config.json, keep a .bak
   ```
   Without a usable `origin`, the helper refuses a repository-specific setup.
   Only use `--global` on both commands if the user requested a global default.
4. Show that it refuses:
   ```bash
   scripts/prove.sh F
   ```
   It walks the file in a throwaway repo and prints each refusal, what cleared
   it, what a new commit does and where the retry cap bites. Quote its lines to
   the user. Don't test in the real repo: tasks there are permanent, and a relay
   sends them on to the team.

## Choosing a start

| The user wants | Start from |
|---|---|
| Light tracking, no rules | the built-in `basic`; no file needed |
| Tests and review proven at the current commit, PR, human merge | `assets/gated.json` (tested; needs rig 1.2) |
| A PR recorded, no evidence gates | `rig init --template pr-gated --out F` |
| Planner, reviewer, tester and scribe agents | `rig init --template kit-loop --out F` |

Copy `assets/gated.json` and edit it rather than writing one from nothing. The
`rig init` templates predate 1.2 and use none of `evals`, `claim` or `budgets`.
`kit-loop` has no drop state, so `rig task drop` is refused there.

## File shape

Unknown keys are errors. The top level takes `$schema`, `name`, `version`,
`initial`, `branch`, `states`, `onNewCommit`, `transitions`, `evals`,
`counters`, `budgets`, `fields`, `findings`, `hooks` and `tracker`.

- **State:** `{action, who, final, drop, shaBound}`. `action` is free text
  shown by `rig next`; `who: "human"` puts it on a person's list. `shaBound`
  means that when the branch gets a new commit, the task counts as being in
  `onNewCommit` again. That needs no event and no one to notice.
- **Transition:** `{from, to, takes, count, gates}`. `from` is a state, a list
  or `"*"` (all non-final). `takes` is `sha`, `pr` or `reason`, and the move
  then requires that flag. `count` adds one to a counter. `to` may be
  `"$previous"`.
- **Fields:** `string text int bool list enum paths tasks`. `context: true`
  shows it in `rig context`. One `paths` field may have `owns: true`, which
  `rig task start` needs.
- **Placeholders** in `command` gates and hooks (`{slug}`, `{short}`, `{id}`,
  `{state}`, `{sha}`, `{reason}`) must be a whole argument: `"--to={state}"` is
  refused.

## Gates

| Gate | Passes when |
|---|---|
| `{"evals": ["tests"]}` | the stage's newest record at the branch head passes |
| `{"shaIsHead": true}` | the given `--sha` is the branch head (move must take `sha`) |
| `{"shaIs": "verified"}` | the given `--sha` is the one recorded on entering that state |
| `{"noOpenFindings": {"severity": ["blocking"]}}` | no open finding of those severities |
| `{"dependsIn": ["merged"]}` | every task in the `depends` field is in those states |
| `{"claim": true}` | the task is unclaimed, or the move carries the current claim |
| `{"fieldSet": "spec"}` | the field has a value |
| `{"counterBelow": {"counter": "rounds", "max": 4}}` | the counter is below max |
| `{"command": ["prog", "{sha}"]}` | the program exits 0 within 30 s; no shell |

An `evals` stage: `{"actors": ["tester"], "verdicts": ["pass","fail"], "pass":
["pass"]}`, optionally `fenced`, `criteria`, `failSkips`
(`scripts/docs.sh workflows '^### evals'`).

To prove a merge landed, gate `merged` with
`{"command": ["rig","task","landed","{slug}","--sha","{sha}","--online"]}`.
Without `--online` it refuses every squash merge.

## Require a spec revision and criteria (1.4+)

Check `rig features` for `eval-requirements` on every reader, including CI.
Keep the default template compatible with older clients. To opt in, merge
these entries into the workflow and add `acceptance` to the required stages
of each applicable `evals` gate.

```json
{
  "fields": {
    "specRev": {"type": "string"},
    "requiredCriteria": {"type": "list"}
  },
  "evals": {
    "acceptance": {
      "actors": ["acceptance"], "verdicts": ["pass", "fail"], "pass": ["pass"],
      "specField": "specRev", "criteriaField": "requiredCriteria"
    }
  }
}
```

Either key works alone. Use an immutable revision and a nonempty list of
unique, nonblank IDs without `=`. Keep these fields under the requirements
owner's control, including any tracker mapping. An example for a task with
two requirements, after checking the actual revision and running both checks:

```bash
rig task set T --field specRev=rev7 --field 'requiredCriteria=["AC1","AC2"]'
# Only record the following if both checks passed on this exact commit.
rig eval add T --stage acceptance --actor acceptance --sha "$sha" --spec rev7 \
  --verdict pass --criterion AC1=pass --criterion AC2=pass
```

The latest record at head must match the current revision byte for byte and
cover exactly the required IDs, each with a passing verdict. `criteriaField`
includes the `criteria` check. A requirements edit alone leaves a `shaBound`
state unchanged. Repeat the gate before opening a PR and before handoff.
Use `rig workflow explain F` to inspect the fields. To verify the report
behind an evidence reference, add a trusted `command` gate alongside `evals`
(`scripts/docs.sh workflows 'checking the report behind a record'`).

## Holding agents to it

A workflow refuses moves inside rig. An agent that skips rig and runs
`gh pr create` is not stopped by it. Say so, and offer what fits:

| Measure | Binds | Limits |
|---|---|---|
| `assets/AGENTS.md`, copied to the repo root (a `CLAUDE.md` with `@AGENTS.md` points Claude to it) | agents that read it | advice only |
| `assets/pre-push` in the clone's hooks folder | agents pushing in that clone: only `task/*`, only verified, never main | `--no-verify` skips it; other clones need their own copy |
| Branch protection and required checks on the forge | everyone | the only real boundary, and the only way to enforce "only I merge"; the user sets it up |

- Both assets match `assets/gated.json`. Fill in the test command, and change
  state and actor names if the workflow differs. If the repo already has an
  `AGENTS.md`, merge the rules into it. For Claude Code, add a single
  `@AGENTS.md` import to the root `CLAUDE.md` if needed. Preserve existing
  instructions in both files. New worktrees only inherit committed files.
- The hook acts only in an agent's shell (`CLAUDECODE`, `CODEX_THREAD_ID` or
  `RIG_ACTOR` is set), so the user's own pushes are free. `other=allow` lets
  agents push other branches; `who=everyone` binds the user too, which is theirs
  to choose. It can't stop `gh pr create` for a branch that is already pushed.
- Install it only when the user asked for PRs to be stopped, and tell them where
  it is. Check `git config --get core.hooksPath` and
  `git rev-parse --git-path hooks/pre-push`. Preserve existing hooks. For a new
  hook, use `install -m 755 "$skill/assets/pre-push" "$hook"` with the resolved
  destination so Git can run it even after a ZIP import.
- Since 1.3, `rig push` usually shows the hook refusal. It can suppress
  details for sensitive origin URLs. Check the hook locally before retrying.
  The sample hook checks state and commit only. It cannot detect a change
  to task requirements while the branch head stays the same.
- rig records what it is told. It catches stale results, not an agent that claims
  a pass; the tests as a required CI check close that.
- An agent using the user's own GitHub login can merge as them. Only a separate
  account without merge rights prevents it.

## Design advice

- **Bind evidence to commits.** Use `evals` + `shaIsHead` into a `shaBound`
  state, then `shaIs` that state on later moves. A `fieldSet` or a counter
  can't tell that a result has gone stale.
- **Cap loops where they can't be dodged.** A new commit moves a sha-bound task
  to `onNewCommit` without a recorded move, so nothing is counted. Make
  `onNewCommit` a `rework` state and put `count` on `rework -> in_review`, as
  `assets/gated.json` does; if it points at `implementing`, agents can loop for
  ever. Keep a way out at the cap, such as `* -> stopped`.
- **Give abandoned work an end:** one final state with `"drop": true` and
  `{"from":"*","to":"dropped","takes":"reason"}`.
- **Every route once.** `*` already covers each state, so an explicit
  `a -> stopped` beside `* -> stopped` is refused. For different rules, list
  the `from` states.
- **`gates` refuse, `hooks` react.** A hook runs after the write and can stop
  nothing.
- **Actors are labels, not logins.** A gate guides cooperating agents. Say so
  if the user expects a security boundary; for that they need branch
  protection.
- Raise `version` with every change. Tasks record it, and rig-hq stores one
  definition per name and version, so an unchanged number overwrites history.
