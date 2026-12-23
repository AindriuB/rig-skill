---
tags: [skill-creator]
max_turns: 60
timeout_seconds: 900
allowed_tools: [Read, Glob, Grep, Skill, Write, Edit, Bash]
---

Claude and Codex both work in this repo and they keep opening PRs where the tests were last run three commits ago. Can you install rig and set it up here so a task can't get to a PR until tests AND a code review have both passed on the exact commit being shipped? Max 3 rounds of rework before it comes back to me, and only I merge. Show me that it actually refuses.
