#!/usr/bin/env bash
# Exercise both installed clients without touching the user's plugin settings.
set -eu
root=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export HOME="$tmp/home" CODEX_HOME="$tmp/codex" CLAUDE_CONFIG_DIR="$tmp/claude" XDG_CONFIG_HOME="$tmp/config"
mkdir -p "$HOME" "$CODEX_HOME" "$CLAUDE_CONFIG_DIR" "$tmp/source"
cd "$root"
cp -R .claude-plugin .codex-plugin skills README.md LICENSE "$tmp/source/"
version=$(jq -er .version .codex-plugin/plugin.json)
cd "$tmp"
codex plugin marketplace add "$tmp/source"
codex plugin add rig@rig-skill
claude plugin validate "$tmp/source" --strict
claude plugin marketplace add "$tmp/source"
claude plugin install rig@rig-skill

git init -q -b main target
cd target
git remote add origin https://example.com/org/target.git
for client in codex claude; do
  skill="$tmp/$client/plugins/cache/rig-skill/rig/$version/skills/rig"
  diff -r "$tmp/source/skills/rig" "$skill"
  bash "$skill/scripts/snapshot.sh" --offline | grep -F 'https://example.com/org/target.git'
  echo "$client installed rig $version and inspected the target repository"
done
