---
name: rig
description: Install, configure, operate and upgrade the AindriuB rig CLI and its companions (rig-hq, rig-relay, rig-ui, rig-crew and rig-tasks). Use for rig task claims, workflow.json gates, spec and acceptance criteria checks, CI waits by commit, evals, findings, refused moves, refs/rig, HQ invites (rhqi_), event sync and release checks. Also use in rig repositories to require tests or review on the current commit before a PR or merge. Excludes the Rust rig library, 3D rigging and PC hardware.
---

# rig

A **task** is an append-only event log in the clone's own git directory
(`refs/rig/`), never pushed. A **workflow**, one JSON file named by the user's
own config, says which states a task passes through and which gates each move
must pass. **rig-relay** can forward a clone's events to a **rig-hq** server,
which **rig-ui** displays. **rig-crew** installs agent roles. rig alone is
complete; the rest is optional.

## Start

Keep the working directory in the user's target repository. Resolve all
`scripts/`, `references/` and `assets/` paths in these notes from the directory
containing this SKILL.md, including when installed in a plugin cache. Run
helpers with Bash even if the import dropped executable permissions. For example,
with `skill` set to that absolute directory, run `bash "$skill/scripts/snapshot.sh" --offline`.
Never point a persistent workflow at a temporary import or plugin cache.

1. Run `scripts/snapshot.sh [repo]` for local setup or task questions. Add
   `--offline` when network access is restricted or unnecessary. It shows what is
   installed, what is out of date, the workflow in effect and where it came
   from, open tasks and the relay's state. It answers most "what is the
   situation" questions, so start there.
2. Read the one reference for the job:

| Job | Read |
|---|---|
| Install rig or another component | `references/install.md` |
| Create workflows, bind evals to specs and criteria | `references/workflow.md` |
| Run tasks: claims, evals, findings, token usage, PRs, CI by commit, refusals | `references/operate.md` |
| Run programs on events, link Jira/GitHub/GitLab issues | `references/hooks-trackers.md` |
| Send events to rig-hq, run the server or dashboard | `references/hq.md` |
| What's new, update binaries, modernise a workflow | `references/upgrade.md` |

In Codex, read `references/codex.md` before setup or if sandbox permissions
block a command.

## Spend few tokens

rig's docs run to about 290 KB. These get the same answers for far less:

- **Scripts:** All are read-only or work in a throwaway folder, except
  `use-workflow.sh --apply`, which writes `~/.rig/config.json` and keeps a
  `.bak`.
- **Syntax:** `rig help <group>` (`task`, `workflow`, `eval`, `hooks`, ...) is
  under 1 KB, except `task` at 4 KB. It also matches the installed version.
- **One topic in depth:** `scripts/docs.sh workflows` lists a doc's sections
  with sizes; `scripts/docs.sh workflows 'evals'` prints one. Use it instead
  of fetching a whole file.
- **Release notes:** `scripts/whats-new.sh` prints only what is newer than the
  installed version. Do not open CHANGELOG.md.
- **A task's facts:** `rig task situation <task> --offline` is one small JSON
  with state, head, evals, blocking findings, claim, budgets and PR. It replaces
  `task show` + `eval list` + `finding list`.
- **Branch on exit codes:** 0 done, 1 refused with nothing written, 2 error.
  With `--json`, a failure prints `{"error":{"code",...}}`.

These notes were checked against rig 1.6.0, rig-hq and rig-relay 0.12.1 and
rig-ui 0.3.1. If the snapshot reports something newer, run `whats-new.sh` for
that component before relying on them.

Use `rig features` on the target machine. Look for `wait-commit` before
waiting for CI by commit, `eval-requirements` before adding `specField` or
`criteriaField` to a workflow, and `usage` before recording tokens or adding a
`kind:usage` hook. Check CI and collaborators too.

## Traps

- **It is `rig-relay install`, not `rig relay install`.** rig-hq's docs, its
  invites and the relay's own `next_action` print `rig relay ...`, but rig
  1.6.0 has no such command and exits 2. Translate it when you pass it on.
- **rig never reads a workflow from the repository**, and `rig config set
  workflow` is refused. `scripts/use-workflow.sh FILE --apply` writes the entry
  in `~/.rig/config.json`.
- **Prefer that entry to `RIG_WORKFLOW`.** The variable overrides it, but only
  in the shell that has it: the relay's service and a hook runner don't see it
  and fall back to `basic`.
- **Gates guard task states, not pull requests.** `rig pr open`, `rig push` and
  `gh pr create` never check the workflow. When the user wants PRs themselves
  stopped, see "Holding agents to it" in `references/workflow.md`.
- **A refused move is an answer, not an obstacle.** Read the gate's message and
  supply what it asks for. Don't record an eval nobody ran, loosen the workflow
  or edit `refs/rig` to get past one; stale results are what rig is there to
  catch.

## What needs the user's word

A workflow names programs rig runs, and `push.prefixes` and `tracker.command`
in the global config widen what agents can do unprompted. When the user asked
for that setup, do it and say what you wrote. When they did not, propose it. The
same goes for git hooks, services and anything that would also bind the user.
An invite (`rhqi_...`) or token (`righq_...`) is a password. Pipe it on stdin,
and don't open the file that holds it, because that prints it here.
