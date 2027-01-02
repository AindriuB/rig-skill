#!/usr/bin/env bash
# What changed between two releases, without loading a whole changelog.
# usage: whats-new.sh [rig|hq|ui|crew] [--since X.Y.Z] [--brief]
#   --since  default: the installed version, else the version the notes know
#   --brief  cut each bullet to one line, for a jump of many releases
. "$(dirname "$0")/lib.sh"
what=rig since= brief=0
while [ $# -gt 0 ]; do case $1 in
  --since) since=$2; shift;; --brief) brief=1;;
  rig|hq|ui|crew) what=$1;; *) sed -n '2,5p' "$0"; exit 2;; esac; shift; done

case $what in
  rig)  mod=rig;      have=$(installed rig);       known=$KNOWN_RIG;;
  hq)   mod=rig-hq;   have=$(installed rig-relay); known=$KNOWN_HQ;;
  ui)   mod=rig-ui;   have=;                       known=$KNOWN_UI;;
  crew) mod=rig-crew; have=$(installed rig-crew);  known=;;
esac
[ "$have" = dev ] && have=
since=$(plain "${since:-${have:-$known}}")
new=$(latest $mod)
[ -n "$new" ] || { echo "cannot reach the Go proxy or GitHub for $mod"; exit 1; }
echo "$mod: from ${since:-?} to latest $new"

if [ $what = crew ]; then
  echo "no tagged releases; history: https://github.com/AindriuB/rig-crew/commits/main"; exit 0
fi
ver_gt "$new" "$since" || { echo "nothing newer"; exit 0; }

case $what in
rig)
  fetch "$RAW/rig/main/CHANGELOG.md" | awk -v since="$since" -v brief=$brief '
    function gt(a,b,  x,y,i){split(a,x,".");split(b,y,".");for(i=1;i<=3;i++){if(x[i]+0!=y[i]+0)return x[i]+0>y[i]+0}return 0}
    /^## \[/ { v=$2; gsub(/[\[\]]/,"",v); on=(v ~ /^[0-9]/ && gt(v,since)) }
    /^\[[^]]*\]: /{next}
    on && NF { if(brief && length($0)>150) print substr($0,1,147) "..."; else print }';;
hq)
  if ver_gt 0.12.1 "$since" && ! ver_gt 0.12.1 "$new"; then
    echo "0.12.1 validates relay receipts, bounds gap summaries and speeds up task status pages."
    echo "From 0.12.0, update HQ first, then replace the relay and restart the shared service. No reproject needed."
  fi
  if ver_gt 0.12.0 "$since" && ! ver_gt 0.12.0 "$new"; then
    echo "0.12.0 switches to one relay service per user on a machine."
    echo "Servers on 0.11.0 or later need no migration or reproject for 0.12.0."
    echo "https://github.com/AindriuB/rig-hq/blob/v0.12.0/README.md#switch-from-older-relays"
  fi
  fetch "$RAW/rig-hq/main/README.md" | awk -v since="$since" '
    function gt(a,b,  x,y,i){split(a,x,".");split(b,y,".");for(i=1;i<=3;i++){if(x[i]+0!=y[i]+0)return x[i]+0>y[i]+0}return 0}
    /^## /{on=0}
    /^## Upgrading to [0-9]/{on=gt($4,since)}
    /^## Upgrading the /{on=1}
    # These two projection upgrades predate the relay-only releases.
    /^## Upgrading the task projection to rig-eventlog v0\.(3|6)\.0$/{on=gt("0.11.0",since)}
    on'
  echo "all changes: https://github.com/AindriuB/rig-hq/compare/v$since...v$new";;
ui)
  echo "no changelog; all changes: https://github.com/AindriuB/rig-ui/compare/v$since...v$new";;
esac
