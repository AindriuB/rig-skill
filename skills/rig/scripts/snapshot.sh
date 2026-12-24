#!/usr/bin/env bash
# One compact picture of rig on this machine and in one repository.
# usage: snapshot.sh [repo-dir] [--offline]     read-only, always exits 0
. "$(dirname "$0")/lib.sh"
dir=. offline=
for a in "$@"; do case $a in --offline) offline=1;; *) dir=$a;; esac; done
row() { printf '%-9s %s\n' "$1" "$2"; }

news=
[ -n "$offline" ] || news=$(for m in rig rig-hq rig-crew; do echo "$m $(latest $m)" & done; wait)
component() { # binary module known-version
  local have new note=
  have=$(installed "$1"); new=$(printf '%s\n' "$news" | awk -v m="$2" '$1==m{print $2}')
  if [ -n "$have" ] && [ -n "$new" ] && [ "$have" != dev ] && ver_gt "$new" "$have"; then note="  << UPDATE"; fi
  [ -n "$3" ] && [ -n "$new" ] && ver_gt "$new" "$3" &&
    note="$note  (newer than this skill's notes, $3: run whats-new.sh)"
  row "$1" "${have:-not installed}, latest ${new:-unknown}$note"
}
component rig rig "$KNOWN_RIG"
component rig-relay rig-hq "$KNOWN_HQ"
command -v rig-hq >/dev/null && component rig-hq rig-hq "$KNOWN_HQ"
command -v rig-crew >/dev/null && component rig-crew rig-crew ""

command -v rig >/dev/null || { row next "rig is not installed: references/install.md"; exit 0; }
{ cd "$dir" && git rev-parse --git-dir; } >/dev/null 2>&1 || { row repo "not a git repository: $dir"; exit 0; }
# Avoid printing credentials embedded in remote URLs.
origin=$(git remote get-url origin 2>/dev/null | sed -E 's|^([a-zA-Z0-9+.-]+://)[^/]*@|\1|; s/[?#].*$//')
row repo "${origin:-no origin remote}"
rig workflow show 2>&1 | awk '/^name:/{n=$2} /^version:/{v=$2} /^source:/{sub(/^source: /,"");s=$0}
  NR==1{first=$0} END{printf "%-9s %s\n","workflow", n?n" v"v", "s:first}'
[ -n "$RIG_WORKFLOW" ] && row "" "RIG_WORKFLOW is set in this shell; services will not see it"
rig task list 2>/dev/null | awk -F'  +' 'NF>1{c[$2]++;n++} END{
  printf "%-9s %d open","tasks",n; for(s in c) printf "%s%s %d", (k++?", ":": "), s, c[s]; print ""}'
t=$(rig config get tracker.kind 2>/dev/null); [ "${t:-local}" = local ] || row tracker "$t"
rig hooks status 2>/dev/null | sed 's/^/hooks     /' | head -5
if command -v rig-relay >/dev/null; then
  j=$(rig-relay status --json 2>/dev/null)
  st=$(printf '%s' "$j" | sed -n 's/^{"state":"\([^"]*\)".*/\1/p')
  srv=$(printf '%s' "$j" | sed -n 's/.*"server":"\([^"]*\)".*/\1/p')
  hv=; [ -n "$srv" ] && [ -z "$offline" ] && hv=$(fetch "$srv/healthz" 3 | sed -n 's/.*"version":"\([^"]*\)".*/\1/p')
  [ "$st" != usage ] || st="not set up (no server configured)"
  row relay "${st:-unknown}${srv:+, server $srv${hv:+ ($hv)}}"
fi
exit 0
