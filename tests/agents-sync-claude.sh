#!/usr/bin/env bash
# Runs agents/sync.py with the real claude CLI in a throwaway home: plugins, MCP servers and the migration from APM.
set -euo pipefail
repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)
for tool in uv claude git jq chezmoi; do
  command -v "$tool" >/dev/null 2>&1 || { echo "FAIL: $tool is required" >&2; exit 1; }
done
tmp=$(cd "$(mktemp -d)" && pwd -P)
trap 'rm -rf "$tmp"' EXIT
fail() { printf 'agents-sync-claude: %s\n' "$1" >&2; exit 1; }

home=$tmp/home
plugins=$tmp/repo/agents/plugins
catalog=$plugins/.claude-plugin/marketplace.json
mkdir -p "$tmp/bin" "$plugins/.claude-plugin" "$home/.claude" "$home/.config/opencode"
cp "$repo/agents/sync.py" "$tmp/repo/agents/"
for tool in uv claude; do
  printf '#!/bin/sh\nexec "%s" "$@"\n' "$(command -v "$tool")" > "$tmp/bin/$tool"
  chmod +x "$tmp/bin/$tool"
done
uv_cache=$(uv cache dir)
clean() {
  env -i HOME="$home" PATH="$tmp/bin:$(dirname "$(command -v git)"):/usr/bin:/bin" UV_CACHE_DIR="$uv_cache" \
    MISE_DATA_DIR="${MISE_DATA_DIR:-$HOME/.local/share/mise}" MISE_TRUSTED_CONFIG_PATHS=/ \
    GIT_CONFIG_GLOBAL="$tmp/gitconfig" GIT_TERMINAL_PROMPT=0 DISABLE_AUTOUPDATER=1 "$@"
}
git config --file "$tmp/gitconfig" protocol.file.allow always

plugin() {
  mkdir -p "$1/.claude-plugin" "$1/skills/s"
  printf '{"name": "%s", "version": "1.0.0", "description": "test"}\n' "$2" > "$1/.claude-plugin/plugin.json"
  printf -- '---\nname: s\ndescription: %s\n---\n' "$3" > "$1/skills/s/SKILL.md"
}
commit() {
  git -C "$tmp/upstream" add -A
  git -C "$tmp/upstream" -c user.name=t -c user.email=t@t -c commit.gpgsign=false commit -qm x
  git -C "$tmp/upstream" rev-parse HEAD
}
git init -q "$tmp/upstream"
plugin "$tmp/upstream" pinned first
first=$(commit)
plugin "$tmp/upstream" pinned second
second=$(commit)
plugin "$plugins/live" live live

write_catalog() {
  jq -n --arg url "file://$tmp/upstream" --arg sha "$1" '{name: "dotfiles", owner: {name: "t"}, plugins: [
    {name: "live", source: "./live"}, {name: "pinned", source: {source: "url", url: $url, sha: $sha}}]}' > "$catalog"
}
run() { printf '%s' "$1" | clean uv run --quiet --no-project --script "$tmp/repo/agents/sync.py"; }
plugin_names() { jq -r '.plugins | keys | join(" ")' "$home/.claude/plugins/installed_plugins.json"; }
installed_skill() { cat "$(jq -r '.plugins["pinned@dotfiles"][0].installPath' "$home/.claude/plugins/installed_plugins.json")/skills/s/SKILL.md"; }

# The state APM leaves: its marketplace, settings without an install record, a deployed skill, OpenCode servers, a lockfile.
old=$home/.agents/plugins
plugin "$old/legacy" legacy legacy
mkdir -p "$old/.claude-plugin"
printf '{"name": "apm-u-test", "owner": {"name": "t"}, "plugins": [{"name": "legacy", "source": "./legacy"}]}\n' \
  > "$old/.claude-plugin/marketplace.json"
clean claude plugin marketplace add "$old" >/dev/null
clean claude plugin install legacy@apm-u-test >/dev/null
settings=$home/.claude/settings.json
jq '.enabledPlugins["ghost@apm-u-gone"] = true | .enabledPlugins["own@elsewhere"] = false
  | .extraKnownMarketplaces["apm-u-gone"] = {source: {source: "directory", path: "/nowhere"}}' "$settings" > "$tmp/s"
cp "$tmp/s" "$settings"
mkdir -p "$home/.apm" "$home/.claude/skills/a" "$home/.local/share/agent-skills/r/skills/a"
echo old > "$home/.claude/skills/a/SKILL.md"
echo new > "$home/.local/share/agent-skills/r/skills/a/SKILL.md"
printf 'deployments:\n- kind: project-relative\n  value: .claude/skills/a\n' > "$home/.apm/apm.lock.yaml"
echo '{"theme": "x", "mcp": {"github": {}, "litellm-tools": {}, "mine": {"type": "local"}}}' > "$home/.config/opencode/opencode.json"
clean claude mcp add-json --scope user http '{"type":"http","url":"https://old.invalid","headers":{"k":"literal"}}' >/dev/null
clean claude mcp add-json --scope user mine '{"type":"stdio","command":"m"}' >/dev/null

servers='"http":{"clients":["claude"],"url":"https://new.invalid","header_env":{"k":"VAR"}}'
spec='{"skills":{"r":{"dir":"skills","names":["a"],"clients":["claude"]}},"retired_mcp":[],"mcp":{'$servers',
  "stdio":{"clients":["claude"],"command":"c","args":["-y"],"env":{"E":"1"}},"other":{"clients":["codex"],"command":"x"}}}'
write_catalog "$first"
run "$spec" >/dev/null || fail 'the migration failed'

[ "$(plugin_names)" = 'live@dotfiles pinned@dotfiles' ] || fail "wrong plugins after the migration: $(plugin_names)"
jq -e '.enabledPlugins == {"own@elsewhere": false, "live@dotfiles": true, "pinned@dotfiles": true}
  and (.extraKnownMarketplaces | keys == ["dotfiles"])' "$settings" >/dev/null || fail "APM entries are left in settings.json: $(jq -c . "$settings")"
[ ! -e "$old" ] || fail "APM's marketplace was kept"
[ "$(cat "$home/.claude/skills/a/SKILL.md")" = new ] && [ -L "$home/.claude/skills/a" ] || fail "APM's skill copy was not replaced"
jq -e '. == {theme: "x", mcp: {mine: {type: "local"}}}' "$home/.config/opencode/opencode.json" >/dev/null || fail 'opencode.json is wrong'
# shellcheck disable=SC2016
jq -e '.mcpServers | keys == ["http", "mine", "stdio"] and .http.url == "https://new.invalid" and .http.headers == {k: "${VAR}"}
  and .stdio.command == "c" and .stdio.args == ["-y"] and .stdio.env == {E: "1"} and .mine.command == "m"' "$home/.claude.json" >/dev/null \
  || fail "Claude's MCP servers are wrong: $(jq -c .mcpServers "$home/.claude.json")"
grep -q first <<<"$(installed_skill)" || fail 'the pinned commit was not installed'
[ -z "$(run "$spec")" ] || fail 'a second run changed something'

write_catalog "$second"
run "$spec" >/dev/null
grep -q second <<<"$(installed_skill)" || fail 'a new pin with an unchanged version was not installed'

jq 'del(.plugins[] | select(.name == "pinned"))' "$catalog" > "$tmp/c"
cp "$tmp/c" "$catalog"
run '{"skills":{},"retired_mcp":["stdio"],"mcp":{'"$servers"'}}' >/dev/null
[ "$(plugin_names)" = live@dotfiles ] || fail "a dropped plugin was kept: $(plugin_names)"
jq -e '.mcpServers | keys == ["http", "mine"]' "$home/.claude.json" >/dev/null || fail 'a retired MCP server was kept or a foreign one removed'
[ ! -e "$home/.claude/skills/a" ] || fail 'a dropped skill was kept'

# The chezmoi script around it, with a fake uv: ~/.apm may only go once the sync succeeded.
cat > "$tmp/bin/uv" <<'EOF'
#!/bin/sh
echo "$*" >> "$HOME/uv-calls"
case "$1 $2" in
  'run '*) cat >/dev/null; exit "${SYNC_EXIT:-0}" ;;
  'tool list') printf 'apm-cli v1.0.0\n- apm\n' ;;
esac
EOF
wrapper() {
  : > "$home/uv-calls"
  chezmoi --source "$repo" --override-data "{\"host\":\"$1\"}" execute-template \
    < "$repo/home/.chezmoiscripts/run_onchange_after_50-agents.sh.tmpl" > "$tmp/wrapper"
  # The script puts mise's shims first, which would bypass the fake uv.
  clean MISE_DATA_DIR="$tmp/no-mise" SYNC_EXIT="$2" bash "$tmp/wrapper"
}
! wrapper topaz 1 || fail 'a failed sync was reported as success'
[ -d "$home/.apm" ] && ! grep -q uninstall "$home/uv-calls" || fail 'APM was removed although the sync failed'
wrapper apm3ljhmvg7xgcf 0
grep -qx 'tool uninstall apm-cli' "$home/uv-calls" && ! grep -q '^run' "$home/uv-calls" || fail 'the work Mac must only lose the apm command'
[ -d "$home/.apm" ] || fail "the work Mac's own APM state was deleted"
wrapper topaz 0
[ ! -e "$home/.apm" ] && grep -qx 'tool uninstall apm-cli' "$home/uv-calls" || fail 'APM was not removed after a successful sync'

echo 'PASS: Claude plugins, MCP servers and the APM migration'
