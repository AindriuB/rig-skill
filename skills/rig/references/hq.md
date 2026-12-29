# Event flow to rig-hq

```text
rig (events in the clone) -> rig-relay (one service per clone) -> rig-hq (+ Postgres) -> rig-ui
```

Contents: is it needed · join a clone · no service manager · states ·
run the server · dashboard and OIDC · Flow page and task status

## Is it needed?

Only when someone must see work across clones, machines or people, or wants
flow metrics. For one clone, `rig status`, `rig next`, `rig events` and the
`rig-tasks` pane already show everything. If the user is alone on one machine,
say so before setting up a server. If a server exists, joining a clone takes a
minute.

What leaves the machine: task titles, bodies, findings, notes, states, shas and
a label for the machine. Not code. Mention it before the first sync.

## Join a clone to an existing server

Needs `rig-relay` (`install.md`), an `origin` remote and an invite of the form
`https://hq.example.com#rhqi_...` from an admin. Put the workflow in
`~/.rig/config.json` first: the service can't see `RIG_WORKFLOW`, and would
report `basic` to the server.

```bash
rig-relay install --repo . --invite - --json < invite.txt    # or paste on stdin
rig-relay status --repo . --json                             # exit 0 = done
```

**With no unlocked keychain** (a server, SSH, a container, or a service that must
survive a reboot), choose file storage first. Do it in the config, because the
`--store file` flag is not remembered and every later command would need it. The
folder must be private: otherwise the login can't be saved, and the invite is
used up anyway.

```bash
c=${XDG_CONFIG_HOME:-$HOME/.config}/rig-relay    # macOS: ~/Library/Application Support/rig-relay
mkdir -p -m 700 "$c"; [ -e "$c/config.json" ] || echo '{"store":"file"}' > "$c/config.json"
```

It signs in, registers the repo with the invite's team, creates a write token
for this clone alone, syncs history and starts a service (systemd user unit or
LaunchAgent). The invite works once. Keep it off the command line and out of
your output. Afterwards, more clones need only
`rig-relay install --repo DIR`; the login is stored per user.

- On Linux, `loginctl enable-linger` keeps the service up after logout. Tell
  the user; it is their machine's setting.
- `--environment LABEL` names the machine in HQ. Default: the hostname.
- Running `install` again is the repair for nearly every fault. It renews the
  token, syncs and restarts.
- `rig-relay uninstall --repo DIR` stops it and revokes the token.

## No service manager (containers, CI, WSL without systemd)

`install` does everything up to the service, then exits 1 with
`Failed to connect to bus`. The repo is registered and history is synced, but
nothing keeps sending. The unit file it wrote holds the right command:

```bash
unit=$(grep -l -- "\"$(git rev-parse --show-toplevel)\"" ~/.config/systemd/user/rig-relay-*.service)
run=~/.config/rig-relay/run-$(basename "$PWD").sh
{ echo '#!/bin/sh'; sed -n 's/^ExecStart=/exec /p' "$unit" | sed 's/$/ "$@"/'; } > "$run"; chmod 700 "$run"
timeout 60 "$run" --once                        # one pass, to test it
tmux new -d -s rig-relay "$run"                 # or a supervisor, or the container's entrypoint
```

Keep the `timeout`: with the server down, `--once` retries for ever rather than
failing. Tell the user that nothing restarts it after a reboot.

Keep its `--credential svc:...` argument. Without it the relay uses the
developer login, which cannot write, and fails with `INSUFFICIENT_SCOPE` and the
misleading advice to log in again.

`rig-relay status` also exits 1 here, because it asks systemd. Use
`scripts/hq-check.sh` instead: it reads the tasks back from the server and says
which are behind. Don't write a test note to prove delivery; the log is
append-only, so it would stay in the team's feed.

On Windows `install` is not supported (and does not use up the invite). An
admin makes a write-only token instead, and the user keeps `run` alive with
Task Scheduler:

```bash
rig-hq admin member add TEAM S && rig-hq admin repo map TEAM github.com/acme/app
rig-hq admin token create --subject S --scope rig.events:write --ttl 90d
rig-relay login --server https://hq.example.com --token     # reads the token on stdin
rig-relay run --repo . --server https://hq.example.com
```

## States and exit codes (`install`, `status`)

| State | Exit | Next |
|---|---|---|
| `ready`, `ready_empty` | 0 | nothing; `ready_empty` has no events yet |
| `usage` | 2 | usually no server configured: this clone never joined |
| `approval_required` | 3 | give the admin the commands in `next_action`, then `install` again |
| `sign_in_required` | 4 | login expired after 90 days: ask for a new invite |
| `sync_failed` | 5 | server down or service stopped; read the service log |
| `not_visible` | 6 | not registered or not synced; follow `next_action` |
| `not_installed` | 7 | run `install` |

`next_action` says `rig relay ...`; run it as `rig-relay ...`.

400 `MALFORMED_BODY` means the relay is newer than the server. Update the
server first, always. `curl -s https://hq.example.com/healthz` shows its version.

## Run the server

Needs Docker, or Postgres and the binary.

```bash
curl -fsSLO https://raw.githubusercontent.com/AindriuB/rig-hq/main/compose.yaml
cat > .env <<EOF
RIGHQ_DB_PASSWORD=$(openssl rand -hex 24)
RIGHQ_VERSION=0.11.1
RIGHQ_PUBLIC_URL=https://hq.example.com
EOF
chmod 600 .env
docker compose up -d && curl -s localhost:8080/readyz
hq() { docker compose exec -T rig-hq /rig-hq "$@"; }
hq admin team create platform
hq admin team invite platform --subject dev@example.com     # prints the invite once
```

- Set `RIGHQ_VERSION`, with no `v`. Unset, it is `dev` and compose tries to
  build from source.
- It listens on loopback. Relays accept plain `http` only for loopback, so
  anything shared needs TLS in front and `RIGHQ_PUBLIC_URL` set to that address.
- HQ counts work as closed only in `merged` or `done`. For any other final state,
  `dropped` included, set `RIGHQ_FINAL_STATES: merged,done,dropped` on the
  service in a `compose.override.yaml` (the shipped file does not pass it
  through), then run `hq admin reproject`.
- Pending requests: `hq admin repo pending` and `hq admin join pending`, then
  `approve TEAM KEY` or `approve TEAM SUBJECT`.
- Reading over the API needs a `rig.read` token; the contract is served at
  `/openapi.json`. Fetch only the path you need with `jq`.

## Dashboard and OIDC

rig-ui signs people in through OIDC, so the server must run with
`RIGHQ_AUTH_MODE=oidc`, `RIGHQ_OIDC_ISSUER` and `RIGHQ_OIDC_AUDIENCES` (add
rig-ui's client id if the issuer puts that in `aud`). Tell the user early: a
server in the default `builtin` mode can't serve the UI, and **invites do not
exist in OIDC mode**. Relays then join like this:

```bash
rig-relay login --server URL --device --issuer ISSUER --client-id ID \
  --scope rig.read --scope rig.events:write --scope rig.repos:register \
  --scope rig.teams:join --scope offline_access
rig-relay install --repo . --team platform
```

No scopes are sent by default. The UI container needs `OIDC_ISSUER`,
`OIDC_CLIENT_ID`, `PUBLIC_URL` and `RIGHQ_URL`, and the redirect URI
`$PUBLIC_URL/auth/callback` registered with the issuer. Details:
`scripts/docs.sh -r rig-ui README docker`.

## Flow page and task status (rig-hq 0.10+, rig-ui 0.3+)

rig-ui's `/flow` page shows what needs the viewer, what is stuck and who
carries the work; `/tasks?view=list` is the filtered list behind it. Both need
rig-hq 0.10.0 or later, so update the server before rig-ui.

- Over the API: `GET /v1/flow`, and `GET /v1/tasks` with `status` (`yours`,
  `stuck`, `unassessed`, `on_track`), `reason`, `waiting_on`, `workflow` or
  `with_status=true`.
- **Most tasks `unassessed`?** The relays are not sending workflow checks.
  They need `rig-relay run --workflow-checks`, and `rig-relay install` neither
  sets nor accepts that flag. With the user's agreement, add it to the
  arguments in the service file (the systemd unit's `ExecStart`, or
  `ProgramArguments` in the LaunchAgent plist) and reload the service. Running
  `install` again rewrites the file, so add it again after each repair or
  update. A report expires after 90 seconds.
- **Clones that share an OIDC login** need rig-relay 0.11.1 on every one of
  them. In 0.11.0 and earlier, when one relay renews the login the others
  can't, and their checks stop with only `workflow report failed` in the log.
  Since 0.11.1 they take turns, and a failed report says why. Watch each log
  for ten minutes before saying it works.
- Since 0.10.1 `GET /v1/workflows` returns one item per workflow name **and
  version**, with counts for that version only. A script that expects one item
  per name must pick a version.
- Since 0.11.0 `GET /v1/tasks/{id}` can also return `task.usage` (tokens spent,
  not summed or priced), `task.external.seenParents` and
  `findings[].resolution`. rig 1.5 records usage with `rig task usage`. Upgrade
  rig-hq and run its `reproject` first, then every rig, and only then record:
  `upgrade.md`, "Moving from 1.4 to 1.5".
