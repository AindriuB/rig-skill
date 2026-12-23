#!/usr/bin/env bash
# Point rig at a workflow file for one repository.
# usage: use-workflow.sh FILE [--repo DIR] [--apply]
# Without --apply it only checks the file and prints the entry it would write.
#
# `rig config set workflow` refuses on purpose: a workflow names programs that
# rig will run, so the choice belongs to the person. Show them this output, and
# use --apply once they have asked for this workflow to be put in use.
here=$(cd "$(dirname "$0")" && pwd)
file= dir=. apply=
while [ $# -gt 0 ]; do case $1 in
  --repo) dir=$2; shift;; --apply) apply=1;; -*) sed -n '3,4p' "$0"; exit 2;; *) file=$1;; esac; shift; done
[ -n "$file" ] || { sed -n '3,4p' "$0"; exit 2; }
[ -f "$file" ] || { echo "no such file: $file"; exit 2; }
file=$(cd "$(dirname "$file")" && pwd)/$(basename "$file")
cd "$dir" || exit 2

try=$(rig workflow try "$file" 2>&1) || { rig workflow validate "$file"; printf '%s\n' "$try" | grep -v ': ok'; exit 1; }
echo "$(printf '%s\n' "$try" | tail -1)"
bad=
stranded=$(rig workflow diff "$file" 2>&1); case $? in
  0) ;;
  1) bad=1; echo "it would strand these tasks:"; echo "$stranded";;
  *) echo "$stranded"; exit 1;; esac
if command -v jq >/dev/null; then
  progs=$(jq -r '([.transitions[].gates[]?.command? // empty] + [.hooks[]?.run])[] | "  " + join(" ")' "$file")
  [ -z "$progs" ] || { echo "programs it runs:"; echo "$progs"; }
fi

key=$("$here/repo-key.sh")
cfg=$HOME/.rig/config.json
if [ -n "$key" ]; then echo "entry in $cfg: repos[\"$key\"].workflow = $file"
else echo "entry in $cfg: workflow = $file   (no origin remote, so it applies to EVERY repository)"; fi
[ -n "$apply" ] || { echo "not written; use --apply"; exit 0; }
[ -z "$bad" ] || { echo "not written: move or drop the stranded tasks first, or keep their states in the file"; exit 1; }

mkdir -p "$HOME/.rig"
old='{}'; [ ! -f "$cfg" ] || { old=$(cat "$cfg"); cp "$cfg" "$cfg.bak"; }
if command -v jq >/dev/null; then
  new=$(printf '%s' "$old" | jq --arg k "$key" --arg f "$file" \
    'if $k=="" then .workflow=$f else .repos[$k].workflow=$f end')
elif command -v python3 >/dev/null; then
  new=$(printf '%s' "$old" | python3 -c '
import json, sys
c = json.load(sys.stdin); k, f = sys.argv[1:]
(c.setdefault("repos", {}).setdefault(k, {}) if k else c)["workflow"] = f
print(json.dumps(c, indent=2))' "$key" "$file")
else false; fi || { echo "not written: needs jq or python3, and valid JSON in $cfg"; exit 1; }
printf '%s\n' "$new" > "$cfg"

src=$(rig workflow show | sed -n 's/^source: //p')
[ "$src" = "$file" ] && { echo "in use: $(rig workflow show | sed -n 's/^name: //p')"; exit 0; }
echo "written, but rig still uses: $src"
[ -z "$RIG_WORKFLOW" ] || echo "RIG_WORKFLOW=$RIG_WORKFLOW overrides the config; unset it"
exit 1
