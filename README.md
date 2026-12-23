# rig-skill

A Claude skill for [rig](https://github.com/AindriuB/rig), the CLI that tracks
coding agents' tasks and enforces workflow rules, and for the tools around it:
rig-hq, rig-relay, rig-ui, rig-crew and the rig-tasks pane.

With it, Claude can:

- install rig and whichever companions the job needs;
- write a workflow, check it, put it in use and show that its gates refuse;
- run tasks: claims, evals, findings, pull requests, and what to do when a move
  is refused;
- send a clone's events to rig-hq, or set the server up;
- tell you what is new since your version, update it, and modernise a workflow
  without stranding tasks in flight.

## Install

In Claude Code:

```bash
claude plugin marketplace add AindriuB/rig-skill
claude plugin install rig@rig-skill
```

Or copy the folder, for one user:

```bash
git clone https://github.com/AindriuB/rig-skill
mkdir -p ~/.claude/skills && cp -R rig-skill/skills/rig ~/.claude/skills/rig
```

The scripts need `bash`, `git` and `curl`. `prove.sh` and `hq-check.sh` also need
`jq`; the others use it where it is present.

## Use

Ask in your own words:

- "Set up rig here so nothing gets to a PR until tests and review pass on that commit."
- "What's new in rig since my version? Is my workflow worth upgrading?"
- "Here's an invite for our rig-hq. Get this repo's events flowing."

## How it stays small

rig's own docs are about 290 KB. A normal job with this skill loads `SKILL.md`
(about 5 KB) and one reference (3 to 7 KB). The rest comes from scripts that
print only what was asked for:

| Script | Prints |
|---|---|
| `snapshot.sh` | installed and latest versions, workflow, open tasks and relay state, in about ten lines |
| `whats-new.sh` | only the releases newer than the installed one |
| `docs.sh` | one section of an official doc, at the installed version |
| `prove.sh` | a workflow walked in a throwaway repo: each refusal and what cleared it |
| `hq-check.sh` | whether rig-hq holds this clone's latest events |
| `use-workflow.sh` | a check of a workflow file, the tasks it would strand, and with `--apply` the config entry |

They read public GitHub and Go proxy addresses and send nothing about you or
your repository; `hq-check.sh` asks only your own rig-hq. Only
`use-workflow.sh --apply` changes your setup: it writes `~/.rig/config.json` and
keeps the old one as `config.json.bak`.

`assets/` holds a workflow that needs passing tests and a review at the current
commit, an `AGENTS.md` that explains it to agents, and an optional git hook. The
hook lets agents push only `task/*` branches that rig holds as verified, and never
`main`. The skill offers it and does not install it unasked. By default it ignores
people: you can still push and open pull requests as you like.

## Maintain

The notes were checked against the versions at the top of
`skills/rig/scripts/lib.sh`. When a release goes past them, `snapshot.sh` says
so and Claude reads the difference with `whats-new.sh`, so the skill keeps
working while it is behind. To catch up:

1. `skills/rig/scripts/whats-new.sh rig --since <KNOWN_RIG>`
2. Update the references, the version line in `SKILL.md` and `KNOWN_*`.
3. Run `tests/test.sh`, which needs `rig` and `jq` on your PATH.
4. Raise `version` in `.claude-plugin/plugin.json`.

`evals/` holds the test prompts, in the format `claude plugin eval` reads. It
sits outside the skill so that Claude does not see the tests while using it.

## License

Apache License 2.0. See [LICENSE](LICENSE).
