#!/usr/bin/env bash
# The key rig and rig-hq use for the repository in the current directory:
# host/path of origin, host in lower case. Prints nothing with no such remote.
key=$(git remote get-url origin 2>/dev/null | sed -E \
  -e 's|^[A-Za-z+]+://([^@/]*@)?([^/:]+)(:[0-9]+)?/+|\2/|' -e 't' \
  -e 's|^([^@/]*@)?([^/:]{2,}):/*|\2/|' -e 't' -e 's|.*||' | sed -E -e 's|/+$||' -e 's|\.git$||')
[ -z "$key" ] || printf '%s/%s\n' "$(printf '%s' "${key%%/*}" | tr 'A-Z' 'a-z')" "${key#*/}"
