# Installing rig and its companions

Install only what the job needs. rig alone is enough for one clone.

| Component | What for | Install |
|---|---|---|
| `rig` | everything | below |
| `rig-relay` | send this clone's events to rig-hq | `go install github.com/AindriuB/rig-hq/cmd/rig-relay@latest` |
| `rig-hq` | the team server (needs Postgres) | image `ghcr.io/aindriub/rig-hq:<version>`, see `hq.md` |
| `rig-ui` | dashboard for rig-hq (needs OIDC) | image `ghcr.io/aindriub/rig-ui:<version>`, see `hq.md` |
| `rig-crew` | agent roles for Claude Code or Codex | `go install github.com/AindriuB/rig-crew/cmd/rig-crew@latest` |
| `rig-tasks` | live task pane in Claude Code | `claude plugin install rig-tasks --marketplace AindriuB/rig-claude-plugin` |

## rig

Needs `git`, plus a logged-in `gh` or `glab` for the PR and tracker commands.

With Go (1.27, or any from 1.21, which fetches the newer toolchain itself):

```bash
go install github.com/AindriuB/rig/cmd/rig@latest
```

If `rig` is then not found, `$(go env GOPATH)/bin` is missing from PATH.

Without Go, take the release binary. Assets are `rig-<os>-<arch>` for linux and
darwin on amd64 and arm64, and `rig-windows-amd64.exe`:

```bash
os=$(uname -s | tr A-Z a-z); arch=$(uname -m | sed 's/x86_64/amd64/;s/aarch64/arm64/')
base=https://github.com/AindriuB/rig/releases/latest/download
cd "$(mktemp -d)" && curl -fsSLO "$base/rig-$os-$arch" && curl -fsSLO "$base/SHA256SUMS" &&
  grep " rig-$os-$arch\$" SHA256SUMS | { sha256sum -c - 2>/dev/null || shasum -a 256 -c -; } &&
  mkdir -p ~/.local/bin && install -m 755 "rig-$os-$arch" ~/.local/bin/rig
```

`rig version` proves it. Later, `rig update` checks the release signature as
well as the checksum.

`rig-relay` and `rig-hq` binaries are on rig-hq's releases, named the same way
(`rig-relay-linux-amd64`). Those releases are published by hand, so just after
a new tag the download can 404; `go install` works from the tag at once.

A `rig-relay` built with `go install` says its version is `dev`. The real one
is in `go version -m "$(command -v rig-relay)"`, which the snapshot reads.

## After installing

With no setup, rig uses the built-in `basic` workflow (open, active, done, no
gates). If the user wants rules enforced, go on to `workflow.md`.

## rig-crew

Set `harness` to `codex` or `claude` for the requested host. Check the installed
version supports it and review the dry run before writing.

```bash
rig-crew list
rig-crew install --help
rig-crew install --role developer --harness "$harness" --workflow solo --project . --dry-run
```

Drop `--dry-run` to write, or use `--global` in place of `--project`. The Claude harness sets
`RIG_WORKFLOW` in Claude's settings, which overrides a `~/.rig/config.json`
entry inside Claude sessions, so do not mix the two in one repository. It never
overwrites a file it did not write; it exits 1 and names the file.
