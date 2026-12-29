#!/usr/bin/env bash
# Has rig-hq received this clone's events? Reads them back; writes nothing.
# usage: hq-check.sh [repo-dir]     exit 0 in sync, 1 behind or missing, 2 cannot tell
#
# For machines where `rig-relay status` can't answer because there is no
# service manager. Needs jq and a login kept with "store": "file". The token is
# passed to curl on stdin and never printed.
here=$(cd "$(dirname "$0")" && pwd)
cd "${1:-.}" || exit 2
for d in "${XDG_CONFIG_HOME:-$HOME/.config}" "$HOME/Library/Application Support"; do
  [ -f "$d/rig-relay/credentials.json" ] && dir=$d/rig-relay && break
done
command -v jq >/dev/null || { echo "needs jq"; exit 2; }
[ -n "$dir" ] || { echo "no file-stored relay login; use: rig-relay status"; exit 2; }
server=${RIGHQ_RELAY_SERVER:-$(jq -r '.server // empty' "$dir/config.json" 2>/dev/null)}
[ -n "$server" ] || { echo "no server in $dir/config.json"; exit 2; }
get() {
  jq -r --arg s "$server" '"Authorization: Bearer " + (.[$s] | fromjson | .token // .access)' "$dir/credentials.json" 2>/dev/null |
    curl -sS --max-time 10 -H @- "$server$1" 2>&1
}
key=$(bash "$here/repo-key.sh") || { echo "cannot determine repository key" >&2; exit 2; }
[ -n "$key" ] || { echo "no usable repository key for origin"; exit 2; }
me=$(get "/v1/me?repo=$key")
state=$(printf '%s' "$me" | jq -r '.repo.state // .detail // "unknown"' 2>/dev/null) || { echo "no answer from $server: $me"; exit 2; }
echo "server $server, repo $key: $state"
[ "$state" = visible ] || exit 1

tasks=$(get "/v1/tasks?repo=$key&limit=200" | jq -c '[.items[] | {id, updated}]')
rig task list --all --json | jq -r --argjson hq "$tasks" '
  (.tasks? // .) as $l | def t: .[0:23];
  [$l[] | . as $x | ($hq[] | select(.id==$x.id) | .updated) // "" | {slug: $x.slug, ok: (. != "" and (. | t) >= ($x.updated | t))}] |
  "\(map(select(.ok)) | length) of \(length) tasks up to date in HQ",
  (map(select(.ok | not)) | if length > 0 then "behind: " + (map(.slug) | join(", ")) else empty end)' |
  { r=0; while read -r l; do echo "$l"; case $l in behind*) r=1;; esac; done; exit $r; }
