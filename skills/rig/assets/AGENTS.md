# Working in this repo

Every change is a rig task. No pull request until the tests and a code review have
both passed on the exact commit being shipped. `rig next` shows what is ready and
what blocks each move.

1. `rig task new --slug <slug> --title "..." --field 'owns=<paths it touches>'`,
   then `rig task start <slug>`. Work in the worktree it prints.
2. `rig task move <slug> implementing`. Make the change and commit it.
3. `rig task move <slug> in_review --sha "$(git rev-parse HEAD)"`
4. With nothing uncommitted, run `<TEST COMMAND>`. Record what happened, pass or
   fail:
   `rig eval add <slug> --stage tests --verdict pass --actor tester --sha "$(git rev-parse HEAD)"`
5. Have a session that did not write the code review that same commit. It records
   its own verdict, `approve` or `changes`:
   `rig eval add <slug> --stage review --verdict approve --actor code-reviewer --sha "$(git rev-parse HEAD)"`
6. `rig task move <slug> verified --sha "$(git rev-parse HEAD)"`
7. Only when that succeeds: `rig push <slug>`, open the pull request, then
   `rig task move <slug> pr_open --pr <number>`.
8. When CI is green: `rig task move <slug> ready --sha <verified sha>`. Stop there.
   A person merges.

Rules:

- A new commit makes both results stale and puts the task in `rework`. Go back to
  step 3.
- When rig refuses another round of rework, run
  `rig task move <slug> stopped --reason "..."` and tell the user. Don't reopen it
  or start a new task for the same work.
- Never record a result for a check that was not run on that commit.
- Never merge, and never push to the main branch. Move a task to `merged` only
  after the user has merged its pull request.
- When rig or the push hook refuses, do what the message asks. Don't use
  `--no-verify`, and don't edit the workflow, the hook or `refs/rig`.
