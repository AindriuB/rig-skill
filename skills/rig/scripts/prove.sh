#!/usr/bin/env bash
# Show that a workflow's gates refuse, by walking it for real in a throwaway repo.
# usage: prove.sh FILE       exit 0 walked to the end, 1 stuck, 2 cannot run
#
# Each move on the main path is tried first with nothing in place, then with what
# the refusal asked for. Nothing touches the user's repository or its tasks.
# Hooks and `command` gates are taken out first, so no program of theirs runs.
file=$1
command -v jq >/dev/null || { echo "needs jq"; exit 2; }
[ -f "$file" ] || { sed -n '3p' "$0"; exit 2; }
file=$(cd "$(dirname "$file")" && pwd)/$(basename "$file")
rig workflow validate "$file" >/dev/null || { rig workflow validate "$file"; exit 1; }
work=$(mktemp -d) && mkdir "$work/repo" && cd "$work/repo" || exit 2
export RIG_WORKFLOW=$work/workflow.json RIG_ACTOR=prove
unset RIG_CLAIM_PID RIG_CLAIM_SESSION
jq 'del(.hooks) | .transitions |= map(if .gates then .gates |= map(select(.command|not)) else . end)' "$file" > "$RIG_WORKFLOW"
skipped=$(jq -r '[.transitions[].gates[]?|select(.command)]|length' "$file")
wf() { jq -r "$@" "$RIG_WORKFLOW"; }
git init -q . && git config user.name prove && git config user.email prove@localhost && git commit -q --allow-empty -m base || exit 2
say() { printf '%-30s %s\n' "$1" "$2"; }

# Only the disposable task gets synthetic requirements. Seed shared fields once.
fields=()
while IFS= read -r field; do
  [ -z "$field" ] || fields+=(--field "$field")
done < <(wf '[.evals[]? | (.specField // empty | . + "=probe-rev"),
  (.criteriaField // empty | . + "=probe")] | unique[]')
rig task new --slug probe --title Probe ${fields[@]+"${fields[@]}"} --json > /dev/null || exit 2
branch=$(rig task situation probe --offline | jq -r .head.branch)
git switch -qc "${branch:-probe}" && git commit -q --allow-empty -m work

# The main path: the longest route to a final state that visits nothing twice
# and never uses a "*", $previous or drop move.
path=$(wf '. as $w | ($w.states | with_entries(select(.value.final and (.value.drop|not))) | keys) as $end
  | def go($s; $seen): if ($end|index($s)) then [] else
      $w.transitions[] | select(([.from]|flatten|index($s)) and .to != "$previous") | .to as $t
      | select(($seen|index($t)|not) and ($w.states[$t].drop|not))
      | [{from:$s, to:$t, takes:(.takes // ""), n:.count}] + go($t; $seen+[$t]) end;
  [go($w.initial; [$w.initial])] | max_by((map(select(.n|not))|length)*100 - length) // [] | .[] | "\(.from) \(.to) \(.takes)"')
[ -n "$path" ] || { echo "no route from the initial state to a final one without \"*\""; exit 1; }

supply() { # REFUSAL FROM TO: reads the refusal, provides what it asks for, prints what it did
  local out=$1 st a v e extra f h; h=$(git rev-parse HEAD)
  for st in $(printf '%s' "$out" | jq -r '.error.gates[]?|select(.ok==false)|.evidence[]?.stage' | sort -u); do
    a=$(wf --arg s "$st" '.evals[$s].actors[0]|if type=="object" then .name else . end')
    v=$(wf --arg s "$st" '.evals[$s].pass[0]'); extra=()
    e=$(wf --arg s "$st" '.evals[$s].actors[0]|if type=="object" then (.evidence // "") else "" end')
    [ -z "$e" ] || extra+=(--evidence "${e}probe")
    if wf --arg s "$st" '.evals[$s].specField != null' | grep -qx true; then
      extra+=(--spec probe-rev)
    fi
    if wf --arg s "$st" '.evals[$s] | .criteria or (.criteriaField != null)' | grep -qx true; then
      extra+=(--criterion "probe=$v")
    fi
    rig eval add probe --stage "$st" --verdict "$v" --actor "$a" --sha "$h" ${extra[@]+"${extra[@]}"} >/dev/null && printf '%s=%s by %s  ' "$st" "$v" "$a"
  done
  for f in $(wf --arg s "$2" --arg t "$3" '.transitions[]|select(.to==$t and ([.from]|flatten|index($s)))|.gates[]?.fieldSet // empty'); do
    # Keep seeded eval requirements intact when fieldSet shares the move.
    if wf --arg f "$f" 'any(.evals[]?; .specField == $f or .criteriaField == $f)' | grep -qx true; then continue; fi
    v=$(wf --arg f "$f" '.fields[$f]|if .type=="enum" then .values[0] elif .type=="int" then "1" elif .type=="bool" then "true" else "probe" end')
    rig task set probe --field "$f=$v" >/dev/null && printf 'field %s set  ' "$f"
  done
}

bound=
while read -r from to takes; do
  case $takes in sha) arg=(--sha "$(git rev-parse HEAD)");; pr) arg=(--pr 1);; reason) arg=(--reason probe);; *) arg=();; esac
  if out=$(rig task move probe "$to" ${arg[@]+"${arg[@]}"} --json 2>/dev/null); then say "$from -> $to" "ok"
  else
    say "$from -> $to" "REFUSED $(printf '%s' "$out" | jq -r '[.error.gates[]?|select(.ok==false)|"\(.gate): \(.code)" + (if .evidence then " ("+([.evidence[].stage]|join(", "))+")" else "" end)]|if length>0 then join("; ") else "no transition" end')"
    did=$(supply "$out" "$from" "$to")
    if rig task move probe "$to" ${arg[@]+"${arg[@]}"} >/dev/null 2>"$work/err"; then say "" "ok after: $did"
    else say "" "still refused: $(tr '\n' ' ' < "$work/err")"; exit 1; fi
  fi
  if [ "$(wf --arg s "$to" '.states[$s].shaBound // false')" = true ] && [ -z "$bound" ]; then
    bound=1; git commit -q --allow-empty -m later
    say "$to, then a new commit" "counts as $(rig task situation probe --offline | jq -r .state.effective) again"
    git reset -q --hard HEAD~1
  fi
done <<< "$path"

for c in $(wf '(.budgets // {})|keys[]'); do
  rig task new --slug "cap-$c" --title Cap >/dev/null; cap=$(wf --arg c "$c" '.budgets[$c]'); i=0
  while [ $i -lt "$cap" ]; do rig task spend "cap-$c" "$c" --reason probe >/dev/null; i=$((i+1)); done
  rig task spend "cap-$c" "$c" --reason probe >/dev/null 2>&1 && say "$c past $cap" "NOT refused" || say "$c past $cap" "REFUSED cap-reached"
done
[ "$skipped" = 0 ] || echo "not tried: $skipped command gate(s)"
wf '.states|to_entries[]|select(.value.who=="human")|"waits for a person: \(.key)"'
echo "(throwaway repo: $work)"
