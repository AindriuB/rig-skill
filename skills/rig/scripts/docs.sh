#!/usr/bin/env bash
# Read one section of the official docs, at the version that is installed.
# usage: docs.sh [-r rig|rig-hq|rig-ui|rig-crew] FILE            list its sections and sizes
#        docs.sh [-r REPO] FILE 'HEADING'                        print the sections that match
#   FILE: README, CHANGELOG, or a name under docs/ (workflows, hooks, commands,
#         design, json-errors, release ...). HEADING: case-insensitive regex.
. "$(dirname "$0")/lib.sh"
repo=rig
[ "$1" = -r ] && { repo=$2; shift 2; }
[ -n "$1" ] || { sed -n '2,6p' "$0"; exit 2; }
f=${1%.md}; f=${f#docs/}
case $f in README|CHANGELOG|CONTRIBUTING) f=$f.md;; *) f=docs/$f.md;; esac
case $repo in rig) v=$(installed rig);; rig-hq) v=$(installed rig-relay);; *) v=;; esac
ref=main; [ -z "$v" ] || [ "$v" = dev ] || ref=v$v
page() { fetch "$RAW/$repo/$1/$f"; }
text=$(page "$ref") || { ref=main; text=$(page main); } || { echo "cannot fetch $repo $f"; exit 1; }

# Fences are tracked so that a "# comment" in a code block is not a heading,
# and mermaid diagrams are dropped: the prose beside them says the same.
if [ -z "$2" ]; then
  printf '%s\n' "$text" | awk '
    /^[ ]*```/{fence=!fence}
    !fence && /^#+ /{ if(h!="") printf "%6d  %s\n", n, h; h=$0; n=0 }
    { n+=length($0)+1 }
    END{ printf "%6d  %s\n", n, h }'
  echo "(bytes, heading; from $ref)"; exit 0
fi
section() {
  awk -v want="$1" '
    BEGIN{ want=tolower(want) }
    /^[ ]*```/{ fence=!fence; if(fence && /mermaid/) skip=1; else if(skip && !fence){ skip=0; next } }
    !fence && /^#+ /{ match($0,/^#+/); d=RLENGTH
      if(on && d<=depth) on=0
      if(!on && tolower($0) ~ want){ on=1; depth=d; hit=1 } }
    on && !skip
    END{ exit !hit }'
}
printf '%s\n' "$text" | section "$2" && exit 0
# A feature newer than the installed version is documented only on main.
if [ "$ref" != main ] && new=$(page main | section "$2"); then
  echo "(not in the installed $ref; from main)"; printf '%s\n' "$new"; exit 0
fi
echo "no heading matches; run without a heading to list them"; exit 1
