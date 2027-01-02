# Event flow to rig-hq

```text
rig (events in the clone) -> rig-relay (one service per user on a machine) -> rig-hq (+ Postgres) -> rig-ui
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

If older relays are installed, follow the switch in `upgrade.md` first.
For a first login in builtin mode, get an invite from an admin. Keep it
off the command line and out of output. From the clone, run

```bash
rig-relay install --repo . --invite - --json < invite.txt    # or paste on stdin
rig-relay status --repo . --json                             # exit 0 = done
```

The invite supplies the server and signs you in. With a saved login, use
`rig-relay install --repo DIR --server URL --team TEAM`. The default store
is the keychain. For a private file store use `--store file --store-file PATH`.
Add `--review-heads` for branch observations. Set `RIGHQ_RELAY_ENVIRONMENT`
to override the machine label.

## Choose repos for the machine service

`install --repo` adds an exact rule. Check the prompts for other remotes.
Every fetch and push URL must be allowed for the destination after Git
rewrites. A deny on any remote blocks all destinations. Set exceptions
before allowing a whole owner.

```bash
rig-relay deny github.com/acme/private
rig-relay allow 'github.com/acme/*' --server https://hq.example.com --team tools
```

The service watches `~/.rig/repos/` with rig 1.6.0+. Clear
`RIGHQ_RELAY_INVITE` before using `rig-relay install --scan DIR` to find
older repos. Discovery alone grants no permission. A repo without a rule
stays local. Temporary repos need an explicit install.

- `rig-relay status` reads the local snapshot. Use `status --repo DIR`
  to check delivery. Rules in `machine.json` take effect while running.
- On Linux the unit is `rig-relay-machine.service`. Ask before enabling
  linger to keep it running after logout. On macOS the LaunchAgent is
  `io.github.aindriub.rig-relay.machine`.
- `rig-relay uninstall --repo DIR` turns off that repo and revokes tokens
  where safe. It keeps the service and event positions. An owner rule
  cannot turn the repo back on. If an unreadable folder leaves ownership
  uncertain, exit 1 lists the retained token. Retry on the old folder
  when readable. If another repo starts using the login during uninstall,
  the relay keeps the login and exits 1. Slow revocations can delay other
  commands that update machine settings. Plain `rig-relay uninstall` removes the shared service.
- A moved or copied folder stays on hold until `rig-relay new-id --repo DIR`.
  This keeps its position and leaves the original login alone. If the
  original is gone for good, stop old senders in all worktrees before
  using `rig-relay uninstall --repo OLD_DIR` to end that login.

## No service manager (containers, CI, WSL without systemd)

With a stored login, supervise `rig-relay serve` for all allowed repos.
For a single foreground sender use `rig-relay run --repo DIR`. Add
`--once` for one cycle. Confirm permission first. Foreground run needs
no allow rule and checks deny and off settings only when `machine.json`
supplies the server. An explicit server bypasses those checks.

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
| `sign_in_required` | 4 | sign in or obtain `rig.read` access |
| `sync_failed` | 5 | server down or service stopped; read the service log |
| `not_visible` | 6 | not registered or not synced; follow `next_action` |
| `not_installed` | 7 | check for an off, held or uninstalled repo |

`next_action` says `rig relay ...`; run it as `rig-relay ...`.

400 `MALFORMED_BODY` means the relay is newer than the server. Update the
server if it lacks the fields the relay sends. `curl -s https://hq.example.com/healthz` shows its version.

## Run the server

Needs Docker, or Postgres and the binary.

```bash
curl -fsSLO https://raw.githubusercontent.com/AindriuB/rig-hq/main/compose.yaml
cat > .env <<EOF
RIGHQ_DB_PASSWORD=$(openssl rand -hex 24)
RIGHQ_VERSION=0.12.1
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
- **Most tasks `unassessed`?** The 0.12.0 service sends workflow checks
  by default. Check for held repos with `rig-relay status`. After
  `new-id`, open tasks need another event before checks appear. For a
  foreground sender use `rig-relay run --repo DIR --workflow-checks`.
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
