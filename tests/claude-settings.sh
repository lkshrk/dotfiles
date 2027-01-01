#!/bin/sh
set -eu

repo=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM

fail() {
  printf 'claude settings: %s\n' "$1" >&2
  exit 1
}

render() {
  chezmoi --source "$repo" --override-data '{"host":"towerr"}' execute-template --with-stdin \
    "$(cat "$repo/home/dot_claude/modify_settings.json")"
}

if grep -Eq 'sk-[A-Za-z0-9]{8,}|gh[pousr]_[A-Za-z0-9]{20,}|eyJ[A-Za-z0-9_-]{20,}|BEGIN [A-Z ]*PRIVATE KEY' \
  "$repo/home/.chezmoitemplates/claude-settings.json"; then
  fail 'the tracked settings contain a key-shaped string'
fi

# Claude Code rewrites the file with non-ASCII escaped; staying ASCII keeps chezmoi quiet.
if LC_ALL=C grep -q '[^ -~]' "$repo/home/.chezmoitemplates/claude-settings.json"; then
  fail 'the tracked settings contain a non-ASCII character'
fi

cat > "$tmp/live.json" <<'JSON'
{
  "model": "sonnet",
  "theme": "light",
  "includeCoAuthoredBy": false,
  "env": {"STALE": "1"},
  "attribution": {"commit": "x", "pr": "y"},
  "autoMode": {"allow": ["mine"]},
  "permissions": {"allow": ["Bash(clicked:*)", "Bash(git:*)", "Bash(git status:*)", "mcp__plugin_context-mode_context-mode__*"], "ask": ["mine", "mcp__litellm-tools__flux_write-*", "mcp__litellm-tools__kube_debug-*"], "deny": ["Bash(nope)"]},
  "hooks": {
    "PreToolUse": [{"matcher": "Bash", "hooks": [{"type": "command", "command": "other-tool", "_apm_source": "pkg"}]}],
    "Stop": [{"hooks": [{"type": "command", "command": "bell"}]}]
  },
  "enabledPlugins": {"p@m": true},
  "extraKnownMarketplaces": {"own": {"source": {"source": "github", "repo": "a/b"}}},
  "remote": {"defaultEnvironmentId": "env_x"}
}
JSON

render < "$tmp/live.json" > "$tmp/out.json"
jq -e . "$tmp/out.json" >/dev/null || fail 'the result is not JSON'
q() { jq -e "$1" "$tmp/out.json" >/dev/null || fail "$2"; }

q '.model == "sonnet" and .theme == "light"' 'a preference set in the app was overwritten'
q '.effortLevel == "high"' 'a missing preference was not seeded'
q '.askUserQuestionTimeout == "10m"' 'the question timeout was not seeded'
q '.autoCompactWindow == 800000' 'the hard compaction limit was not seeded'
q '.env | has("STALE") | not' 'env was not replaced'
q '.attribution == {"commit": "", "pr": ""}' 'attribution is not enforced'
q 'has("includeCoAuthoredBy") | not' 'a retired key was kept'
q '.autoMode.allow[0] == "$defaults" and (.autoMode.soft_deny | length) > 1' 'autoMode was not replaced'
q '.permissions.allow | index("Bash(clicked:*)")' 'an always-allow click was dropped'
q '[.permissions.allow[] | select(. == "Bash(git status:*)")] | length == 1' 'an allow rule was duplicated'
q '.permissions.allow | index("Bash(git:*)") | not' 'the blanket git rule was kept'
q '[.permissions.allow[] | select(test("context-mode__(\\*|ctx_(execute|batch))"))] == []' 'context-mode may run commands without review'
q '.permissions.ask | index("mine") and ([.[] | select(test("_debug-|flux_write-"))] | sort == ["mcp__litellm-tools__flux_write-resume_flux_reconciliation", "mcp__litellm-tools__flux_write-suspend_flux_reconciliation", "mcp__litellm-tools__kube_debug-pods_exec", "mcp__litellm-tools__kube_debug-resources_create_or_update", "mcp__litellm-tools__kube_debug-resources_scale"])' 'the cluster prompt rules are not the expected ones'
q '.permissions.deny | index("Bash(nope)")' 'a deny rule was dropped'
q '.permissions.deny | index("Read(~/.ssh/**)") and index("Edit(//run/user/*/vault/**)") and index("Read(//run/user/*/h-cloud/**)")' 'a tracked deny rule is missing'
q '.hooks.PreToolUse[0].hooks[0]._apm_source == "pkg"' "another writer's hook was dropped"
q '[.hooks.PreToolUse[].hooks[].command] | index("rtk hook claude")' 'the rtk hook is missing'
q '[.hooks.SessionStart[].hooks[].command] | index("~/.claude/hooks/knowledge-sync")' 'the knowledge-sync hook is missing'
q '[.hooks.SessionStart, .hooks.PreToolUse | [.[].hooks[].command] | index("~/.claude/hooks/disk-guard")] | all' 'the disk-guard hook is missing'
q '.hooks.Stop[0].hooks[0].command == "bell"' 'an unrelated hook event was dropped'
q '.extraKnownMarketplaces | has("own") and .["openai-codex"].autoUpdate' 'the marketplaces were not merged'
q '.enabledPlugins == {"p@m": true} and .remote.defaultEnvironmentId == "env_x"' 'machine-written keys changed'

[ "$(tail -c 1 "$tmp/out.json" | od -An -c | tr -d ' ')" = '\n' ] || fail 'the final newline of the input was dropped'
printf '%s' "$(cat "$tmp/out.json")" > "$tmp/bare.json"
render < "$tmp/bare.json" > "$tmp/bare.out"
cmp -s "$tmp/bare.json" "$tmp/bare.out" || fail 'a file without a final newline changes on apply'
render < "$tmp/out.json" > "$tmp/again.json"
cmp -s "$tmp/out.json" "$tmp/again.json" || fail 'a second apply changes the file'

jq -c 'to_entries | reverse | from_entries' "$tmp/out.json" > "$tmp/reordered.json"
render < "$tmp/reordered.json" > "$tmp/reordered.out"
cmp -s "$tmp/reordered.json" "$tmp/reordered.out" || fail 'a merged file in another key order or layout is rewritten'

: > "$tmp/empty.json"
render < "$tmp/empty.json" > "$tmp/fresh.json"
jq -e '.statusLine.command and (.hooks.PreToolUse | length == 2)' "$tmp/fresh.json" >/dev/null ||
  fail 'a missing file is not created with the tracked settings'

printf '%s\n' 'claude settings: merge, idempotence and secret checks passed'
