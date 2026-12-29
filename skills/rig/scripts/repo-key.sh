#!/usr/bin/env bash
# The key rig and rig-hq use for the repository in the current directory:
# host/path of origin, host in lower case. Prints nothing with no such remote.
key=$(git remote get-url origin 2>/dev/null | sed -E \
  -e '/^[A-Za-z+]+:\/\//s/[?#].*$//' \
  -e 's|^[A-Za-z+]+://([^@/]*@)?([^/:]+)(:[0-9]+)?/+|\2/|' -e 't' \
  -e 's|^([^@/]*@)?([^/:]{2,}):/*|\2/|' -e 't' -e 's|.*||' | sed -E -e 's|/+$||' -e 's|\.git$||')
# Reject ambiguous paths before displaying a key or sending it to HQ.
case "$key" in *'@'*|*'?'*|*'%3F'*|*'%3f'*|*://*|*/|*$'\n'*) exit 0;; esac
key=${key//%40/@}
[ -z "$key" ] || printf '%s/%s\n' "$(printf '%s' "${key%%/*}" | tr 'A-Z' 'a-z')" "${key#*/}"
