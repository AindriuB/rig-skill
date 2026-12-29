#!/usr/bin/env bash
# Point rig at a workflow file for one repository.
# usage: use-workflow.sh FILE [--repo DIR] [--apply] [--global]
# Without --apply it only checks the file and prints the entry it would write.
#
# `rig config set workflow` refuses on purpose: a workflow names programs that
# rig will run, so the choice belongs to the person. Show them this output, and
# use --apply once they have asked for this workflow to be put in use.
here=$(cd "$(dirname "$0")" && pwd)
file= dir=. apply= global=
while [ $# -gt 0 ]; do case $1 in
  --repo) dir=$2; shift;; --apply) apply=1;; --global) global=1;; -*) sed -n '3,4p' "$0"; exit 2;; *) file=$1;; esac; shift; done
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

key=$(bash "$here/repo-key.sh") || { echo "cannot determine repository key" >&2; exit 2; }
if [ -n "$global" ]; then
  key=
elif [ -z "$key" ]; then
  echo "no usable origin for a repository-specific workflow; set origin or use --global for every repository" >&2
  exit 1
fi
cfg=$HOME/.rig/config.json
# Since 1.3, rig reuses an existing case variant when there is no exact key.
# Creating a second section would shadow tracker and push settings.
. "$here/lib.sh"
if [ -n "$key" ] && [ -f "$cfg" ] && ! ver_gt 1.3.0 "$(installed rig)"; then
  if command -v jq >/dev/null; then
    key=$(jq -er --arg k "$key" '(.repos // {}) |
      if has($k) then $k else ([keys[] | select(ascii_downcase == ($k | ascii_downcase))][0] // $k) end' "$cfg") || exit 2
  elif command -v python3 >/dev/null; then
    key=$(python3 -c '
import json, sys
k = sys.argv[1]
repos = json.load(sys.stdin).get("repos", {})
print(k if k in repos else min((r for r in repos if r.casefold() == k.casefold()), default=k))' "$key" < "$cfg") || exit 2
  else echo "cannot check existing repository sections without jq or python3" >&2; exit 2; fi
fi
if [ -n "$key" ]; then echo "entry in $cfg: repos[\"$key\"].workflow = $file"
else echo "entry in $cfg: workflow = $file   (global default for EVERY repository)"; fi
[ -n "$apply" ] || { echo "not written; use --apply"; exit 0; }
[ -z "$bad" ] || { echo "not written: move or drop the stranded tasks first, or keep their states in the file"; exit 1; }

mkdir -p "$HOME/.rig" || exit 2
old='{}'; [ ! -f "$cfg" ] || { old=$(cat "$cfg") && cp "$cfg" "$cfg.bak" || exit 2; }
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
printf '%s\n' "$new" > "$cfg" || exit 2

src=$(rig workflow show | sed -n 's/^source: //p')
[ "$src" = "$file" ] && { echo "in use: $(rig workflow show | sed -n 's/^name: //p')"; exit 0; }
echo "written, but rig still uses: $src"
[ -z "$RIG_WORKFLOW" ] || echo "RIG_WORKFLOW=$RIG_WORKFLOW overrides the config; unset it"
exit 1
