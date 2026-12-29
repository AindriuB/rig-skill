#!/usr/bin/env bash
# Checks the scripts, the workflow asset and the doc pointers against the rig
# on PATH and the live docs. Runs in a throwaway home. Needs git, jq, network.
set -u
root=$(cd "$(dirname "$0")/.." && pwd)
k=$root/skills/rig s=$root/skills/rig/scripts
tmp=$(mktemp -d); export HOME=$tmp/home XDG_CONFIG_HOME=$tmp/home/.config
unset RIG_WORKFLOW RIG_ACTOR
mkdir -p "$HOME" "$tmp/repo"; cd "$tmp/repo" || exit 1
git init -q -b main .; git config user.name t; git config user.email t@example.com
git commit -q --allow-empty -m init
fail=0
ok() { if [ "$2" = "$3" ]; then echo "ok    $1"; else echo "FAIL  $1: want [$2] got [$3]"; fail=1; fi; }
code() { "$@" > "$tmp/out" 2>&1; echo $?; }

for f in "$s"/*.sh; do ok "syntax $(basename "$f")" 0 "$(code bash -n "$f")"; done

# Both plugin manifests ship the same skill and release.
ok "plugin identity" 0 "$(code jq -es '.[0].name == "rig" and .[0].version != null and
  .[0].name == .[1].name and .[0].version == .[1].version and .[1].skills == "./skills"'   "$root/.claude-plugin/plugin.json" "$root/.codex-plugin/plugin.json")"

# A standalone ZIP import can lose executable bits. Run from a different repo.
imported="$tmp/imported skills/rig"
mkdir -p "$imported"
cp -R "$k/." "$imported/"
chmod -x "$imported"/scripts/*.sh "$imported/assets/pre-push"
(
  export HOME="$tmp/import home"
  mkdir -p "$HOME"
  git init -q -b main "$tmp/import repo" && cd "$tmp/import repo" || exit 1
  git config user.name test; git config user.email test@example.com
  git commit -q --allow-empty -m init || exit 1
  apply_import() { bash "$imported/scripts/use-workflow.sh" "$imported/assets/gated.json" --apply "$@"; }
  ok "no implicit global" 1 "$(code apply_import)"
  ok "missing origin wrote nothing" no "$([ -e "$HOME/.rig/config.json" ] && echo yes || echo no)"
  ok "explicit global" 0 "$(code apply_import --global)"
  git remote add origin https://user:secret@example.com/org/import.git
  ok "imported apply" 0 "$(code apply_import)"
  ok "imported key" "$imported/assets/gated.json" "$(jq -r '.repos["example.com/org/import"].workflow' "$HOME/.rig/config.json")"
  ok "offline import" 0 "$(code bash "$imported/scripts/snapshot.sh" --offline)"
  ok "origin credentials hidden" 0 "$(grep -c secret "$tmp/out")"
  ok "imported workflow" 1 "$(grep -c '^workflow  gated v1' "$tmp/out")"
  git remote set-url origin https://example.com/Org/Import.git
  ok "reuse case variant" 0 "$(code apply_import)"
  ok "no shadow section" 1 "$(jq '.repos | length' "$HOME/.rig/config.json")"
  git remote set-url origin https://example.com/org/ambiguous@path.git
  ok "reject ambiguous origin" 1 "$(code apply_import)"
  exit "$fail"
) || { echo "FAIL  import"; fail=1; }

# The template loads, and every move in it can be taken.
ok "asset try" 0 "$(code rig workflow try "$k/assets/gated.json")"

# The repo key matches the one rig itself prints.
for u in git@github.com:Acme/demo.git https://u:p@GitLab.com/a/b/c.git/ https://example.com/a%40b/demo.git https://example.com/org/repo.git?x=1 ssh://git@h.example:2222/x/y /srv/demo.git; do
  git remote remove origin 2>/dev/null; git remote add origin "$u"; n=$((${n:-0}+1))
  want=$(rig init --template minimal --out "$tmp/m$n.json" --json | jq -r '.next[0]' | sed -n 's/^add "repos": {"\([^"]*\)".*/\1/p')
  got=$("$s/use-workflow.sh" "$k/assets/gated.json" | sed -n 's/.*repos\["\(.*\)"\].*/\1/p')
  ok "key $u" "$want" "$got"
done

# Applying keeps what is in the config, and a dry run writes nothing.
git remote remove origin; git remote add origin https://github.com/acme/demo
ok "dry run" 0 "$(code "$s/use-workflow.sh" "$k/assets/gated.json")"
ok "dry run wrote nothing" no "$([ -e "$HOME/.rig/config.json" ] && echo yes || echo no)"
mkdir -p "$HOME/.rig"; echo '{"update":{"auto":"off"}}' > "$HOME/.rig/config.json"
ok "apply" 0 "$(code "$s/use-workflow.sh" "$k/assets/gated.json" --apply)"
ok "apply keeps keys" off "$(jq -r .update.auto "$HOME/.rig/config.json")"

# The gate the skill promises: a result counts only at the current commit.
rig task new --slug t --title T >/dev/null; git switch -qc task/t
git commit -q --allow-empty -m one; h=$(git rev-parse HEAD)
rig task move t implementing >/dev/null; rig task move t in_review --sha "$h" >/dev/null
ok "refused with no evidence" 1 "$(code rig task move t verified --sha "$h")"
rig eval add t --stage tests --verdict pass --actor tester --sha "$h" >/dev/null
rig eval add t --stage review --verdict approve --actor code-reviewer --sha "$h" >/dev/null
git commit -q --allow-empty -m two
ok "refused when stale" 1 "$(code rig task move t verified --sha "$(git rev-parse HEAD)")"
git reset -q --hard "$h"
ok "accepted at the head" 0 "$(code rig task move t verified --sha "$h")"

# A reviewer who changes their mind on the same commit still stops the PR.
rig eval add t --stage review --verdict changes --actor code-reviewer --sha "$h" >/dev/null
ok "late rejection stops pr_open" 1 "$(code rig task move t pr_open --pr 1)"
rig eval add t --stage review --verdict approve --actor code-reviewer --sha "$h" >/dev/null

# prove.sh reports the refusal, the lapse on a new commit and the cap.
ok "prove" 0 "$(code "$s/prove.sh" "$k/assets/gated.json")"
ok "prove shows the refusal" 1 "$(grep -c 'REFUSED evals: evidence-missing (tests, review)' "$tmp/out")"
ok "prove shows the lapse" 1 "$(grep -c 'counts as rework again' "$tmp/out")"
ok "prove shows the cap" 1 "$(grep -c 'REFUSED cap-reached' "$tmp/out")"

# Opt into 1.4 requirements in a separate workflow. Changing only the
# requirements leaves the head unchanged but must block the next gated move.
jq '.fields.specRev = {"type":"string"} |
  .evals.tests += {"specField":"specRev","criteriaField":"acceptance"}' \
  "$k/assets/gated.json" > "$tmp/bound.json"
ok "prove bound evals" 0 "$(code "$s/prove.sh" "$tmp/bound.json")"
(
  export RIG_WORKFLOW="$tmp/bound.json"
  git init -q -b main "$tmp/bound" && cd "$tmp/bound" || exit 1
  git config user.name test; git config user.email test@example.com
  git commit -q --allow-empty -m base; git switch -qc task/bound
  sha=$(git rev-parse HEAD)
  rig task new --slug bound --title Bound --field specRev=rev7 --field 'acceptance=["AC1","AC2"]' >/dev/null || exit 1
  rig task move bound implementing >/dev/null || exit 1
  rig task move bound in_review --sha "$sha" >/dev/null || exit 1
  rig eval add bound --stage review --actor code-reviewer --verdict approve --sha "$sha" >/dev/null || exit 1
  record_tests() { rig eval add bound --stage tests --actor tester --verdict pass --sha "$sha" --criterion AC1=pass "$@" >/dev/null; }
  record_tests --spec rev6 || exit 1
  rig task move bound verified --sha "$sha" --json > "$tmp/refusal.json" 2> "$tmp/refusal.err"
  ok "wrong spec and incomplete criteria" 1 "$?"
  ok "both faults reported" 0 "$(code jq -e 'any(.error.gates[].evidence[]?.details; .spec.expected == "rev7" and .criteria.missing == ["AC2"])' "$tmp/refusal.json")"
  record_tests --spec rev7 --criterion AC2=pass || exit 1
  ok "exact requirements pass" 0 "$(code rig task move bound verified --sha "$sha")"
  rig task set bound --field specRev=rev8 >/dev/null || exit 1
  rig task situation bound --offline > "$tmp/situation.json" || exit 1
  ok "situation explains spec mismatch" 0 "$(code jq -e 'any(.evals[]; .stage == "tests" and .reason and .details.spec.expected == "rev8")' "$tmp/situation.json")"
  ok "changed spec blocks PR on same SHA" 1 "$(code rig task move bound pr_open --pr 1)"
  exit "$fail"
) || { echo "FAIL  bound evals"; fail=1; }

# The push guard binds agents, not people, unless it is told to.
git init -q --bare "$tmp/o.git"; git remote set-url --push origin "$tmp/o.git"
install -m 755 "$imported/assets/pre-push" .git/hooks/pre-push
person="env -u CLAUDECODE -u CODEX_THREAD_ID -u RIG_ACTOR" agent="env RIG_ACTOR=codex"
ok "guard: agent, verified" 0 "$(code $agent git push -q origin task/t)"
git commit -q --allow-empty -m three
ok "guard: agent, unverified" 1 "$(code $agent git push -q origin task/t)"
ok "guard: Codex" 1 "$(code $person CODEX_THREAD_ID=test git push -q origin task/t)"
ok "guard: Claude" 1 "$(code $person CLAUDECODE=1 git push -q origin task/t)"
ok "guard: person, unverified" 0 "$(code $person git push -q origin task/t)"
ok "guard: agent, to main" 1 "$(code $agent git push -q origin task/t:main)"
git switch -qc feature
ok "guard: agent, other branch" 1 "$(code $agent git push -q origin feature)"
ok "guard: person, other branch" 0 "$(code $person git push -q origin feature)"
git tag v0; ok "guard: agent, tag" 0 "$(code $agent git push -q origin v0)"
sed 's/^who=agents /who=everyone /' "$k/assets/pre-push" > .git/hooks/pre-push
git switch -q task/t; git commit -q --allow-empty -m four
ok "guard: person, who=everyone" 1 "$(code $person git push -q origin task/t)"
git reset -q --hard "$h"; git remote set-url --delete --push origin "$tmp/o.git"

# A workflow that strands a task is not applied.
jq 'del(.states.verified) | .transitions |= map(select(.from!="verified" and .to!="verified"))
  | .transitions += [{"from":"in_review","to":"pr_open","takes":"pr"}] 
  | .transitions |= map(.from |= (if type=="array" then map(select(.!="verified")) else . end) | del(.gates))' \
  "$k/assets/gated.json" > "$tmp/strand.json"
ok "stranding is refused" 1 "$(code "$s/use-workflow.sh" "$tmp/strand.json" --apply)"

ok "snapshot" 0 "$(code "$s/snapshot.sh")"
ok "snapshot shows the workflow" 1 "$(grep -c '^workflow  gated v1' "$tmp/out")"
ok "hq-check with no login" 2 "$(code "$s/hq-check.sh")"
ok "whats-new" 0 "$(code "$s/whats-new.sh" rig --since 1.1.0)"
ok "whats-new has 1.2.0" 1 "$(grep -c '^## \[1.2.0\]' "$tmp/out")"

# Every docs.sh pointer in the notes still finds its section.
grep -rhoE "scripts/docs\.sh (-r [a-z-]+ )?[A-Za-z-]+ '[^']+'" "$k/SKILL.md" "$k/references" | sort -u > "$tmp/ptrs"
while read -r p; do ok "pointer: $p" 0 "$(cd "$k" && eval "code $p")"; done < "$tmp/ptrs"

exit $fail
