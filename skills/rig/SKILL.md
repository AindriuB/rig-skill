---
name: rig
description: Install, configure, operate and upgrade rig (github.com/AindriuB/rig), the CLI that tracks coding agents' tasks in git and enforces workflow gates, and its ecosystem - rig-hq, rig-relay, rig-ui, rig-crew and the rig-tasks plugin. Use this whenever the user mentions rig in that sense, a rig workflow or workflow.json with states, gates or evals, `rig task`, `rig next`, a "refused by its gates" error, .rig/ or refs/rig, sending rig events to HQ, a rig invite (rhqi_), what's new in rig, or updating rig. Also use it when they want agents stopped from opening a PR or merging until tests or review passed on the current commit in a repo that uses rig, even if they don't name it. Not for the Rust "rig" LLM library, 3D character rigging or PC rigs.
---

# rig

A **task** is an append-only event log in the clone's own git directory
(`refs/rig/`), never pushed. A **workflow**, one JSON file named by the user's
own config, says which states a task passes through and which gates each move
must pass. **rig-relay** can forward a clone's events to a **rig-hq** server,
which **rig-ui** displays. **rig-crew** installs agent roles. rig alone is
complete; the rest is optional.

## Start

Script and reference paths below are relative to this file's directory.

1. Run `scripts/snapshot.sh [repo]`. In about ten lines it shows what is
   installed, what is out of date, the workflow in effect and where it came
   from, open tasks and the relay's state. It answers most "what is the
   situation" questions, so run it before any other probing.
2. Read the one reference for the job:

| Job | Read |
|---|---|
| Install rig or another component | `references/install.md` |
| Create or change a workflow, make gates | `references/workflow.md` |
| Run tasks: claims, evals, findings, PRs, refusals | `references/operate.md` |
| Run programs on events, link Jira/GitHub/GitLab issues | `references/hooks-trackers.md` |
| Send events to rig-hq, run the server or dashboard | `references/hq.md` |
| What's new, update binaries, modernise a workflow | `references/upgrade.md` |

In Codex, rig's writes fail with "read-only file system" until its sandbox allows
them. Read `references/codex.md` when that happens, or before setting rig up there.

## Spend few tokens

rig's docs run to about 290 KB. These get the same answers for far less:

- **Scripts:** run them without reading them; the source is longer than the
  output. All are read-only or work in a throwaway folder, except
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

These notes were checked against rig 1.2.2, rig-hq and rig-relay 0.9.0 and
rig-ui 0.2.0. If the snapshot reports something newer, run `whats-new.sh` for
that component before relying on them.

## Traps

- **It is `rig-relay install`, not `rig relay install`.** rig-hq's docs, its
  invites and the relay's own `next_action` print `rig relay ...`, but rig
  1.2.2 has no such command and exits 2. Translate it when you pass it on.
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
