# Shared by the scripts here. Bash 3.2 safe (macOS). Sourced, not run.

# The releases this skill's notes were checked against. Anything newer is
# unknown to the notes: read it with whats-new.sh. Bump these with the notes.
KNOWN_RIG=1.6.0
KNOWN_HQ=0.12.0
KNOWN_UI=0.3.1

RAW=https://raw.githubusercontent.com/AindriuB
fetch() { curl -fsSL --max-time "${2:-10}" "$1" 2>/dev/null; }

# strip a leading v
plain() { printf '%s' "${1#v}"; }

# ver_gt A B: is release A newer than release B (numeric x.y.z)?
ver_gt() {
  awk -v a="$(plain "$1")" -v b="$(plain "$2")" 'BEGIN{
    split(a,x,/[.-]/); split(b,y,/[.-]/)
    for(i=1;i<=3;i++){ if(x[i]+0>y[i]+0) exit 0; if(x[i]+0<y[i]+0) exit 1 }
    exit 1 }'
}

# latest REPO: newest version. The Go proxy needs no GitHub login and answers
# in one small line; tags are the fallback (rig-ui is not a Go module).
latest() {
  local v=""
  [ "$1" = rig-ui ] || v=$(fetch "https://proxy.golang.org/github.com/!aindriu!b/$1/@latest" 5 |
    sed -n 's/.*"Version":"\([^"]*\)".*/\1/p')
  [ -n "$v" ] || v=$(GIT_TERMINAL_PROMPT=0 git ls-remote --tags --refs "https://github.com/AindriuB/$1" 2>/dev/null |
    sed -n 's|.*refs/tags/v\([0-9][0-9.]*\)$|\1|p' | sort -t. -k1,1n -k2,2n -k3,3n | tail -1)
  plain "$v"
}

# installed BINARY: its version, or nothing. A rig-relay or rig-hq built with
# `go install` calls itself "dev", so ask the Go build info instead.
installed() {
  local p v
  p=$(command -v "$1" 2>/dev/null) || return 0
  v=$("$p" version 2>/dev/null | awk 'NR==1{print $NF}')
  if [ -z "$v" ] || [ "$v" = dev ]; then
    v=$(go version -m "$p" 2>/dev/null | awk '$1=="mod"{print $3; exit}')
    [ "$v" = "(devel)" ] && v=
  fi
  plain "${v:-dev}"
}
