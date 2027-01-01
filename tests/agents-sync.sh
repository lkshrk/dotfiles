#!/usr/bin/env bash
# Checks the agent pins and runs agents/sync.py in a throwaway home without a claude binary.
set -euo pipefail
repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
fail() { printf 'agents-sync: %s\n' "$1" >&2; exit 1; }

pins=$("$repo/scripts/agent-pins.sh")
! grep -vE '^[^ /]+/[^ /]+ [0-9a-f]{40}$' <<<"$pins" || fail 'a repository is not pinned to a full commit'
[ -z "$(cut -d' ' -f1 <<<"$pins" | uniq -d)" ] || fail 'a repository is pinned to two commits'

command -v uv >/dev/null 2>&1 || { echo 'PASS: agent pins (sync skipped, uv is not installed)'; exit 0; }
home=$tmp/home
mkdir -p "$tmp/bin" "$home/.codex" "$home/.claude/skills/own" "$home/.local/share/agent-skills/r/skills/"{a,b}
touch "$home/.local/share/agent-skills/r/skills/"{a,b}/SKILL.md
ln -s "$(command -v uv)" "$tmp/bin/uv"
printf '#!/bin/sh\n' > "$tmp/bin/codex"; chmod +x "$tmp/bin/codex"
config=$home/.codex/config.toml
cat > "$config" <<'EOF'
# a note
[mcp_servers.one]
command = "old"
tool_timeout_sec = 9

[mcp_servers.one.tools.x]
approval_mode = "approve"

[mcp_servers.gone]
command = "x"

[mcp_servers.mine]
command = "m"
EOF
run() {
  printf '%s' "$1" | env -i HOME="$home" PATH="$tmp/bin:/usr/bin:/bin" UV_CACHE_DIR="$(uv cache dir)" \
    uv run --quiet --no-project --script "$repo/agents/sync.py"
}
spec='{"skills":{"r":{"dir":"skills","names":["*"],"clients":["claude"]}},"retired_mcp":["gone"],"mcp":{
  "one":{"clients":["codex"],"command":"new","codex_defaults":{"tool_timeout_sec":1}},
  "two":{"clients":["codex"],"url":"https://x.invalid","header_env":{"k":"VAR"}}}}'
run "$spec" >/dev/null
python3 -I - "$config" <<'EOF' || fail 'the Codex config is wrong'
import sys, tomllib
text = open(sys.argv[1]).read()
s = tomllib.loads(text)["mcp_servers"]
assert "# a note" in text and set(s) == {"one", "two", "mine"}
assert s["one"] == {"command": "new", "tool_timeout_sec": 9, "tools": {"x": {"approval_mode": "approve"}}}
assert s["two"] == {"url": "https://x.invalid", "env_http_headers": {"k": "VAR"}}
EOF
[ -f "$home/.claude/skills/a/SKILL.md" ] && [ -d "$home/.claude/skills/own" ] || fail 'skills were not linked'
[ -z "$(run "$spec")" ] || fail 'a second run changed something'
run "${spec/'["*"]'/'["a"]'}" >/dev/null
[ ! -L "$home/.claude/skills/b" ] && [ -L "$home/.claude/skills/a" ] || fail 'a dropped skill was kept'
rm "$home/.claude/skills/a"; mkdir "$home/.claude/skills/a"
! run "$spec" >/dev/null 2>&1 && [ ! -L "$home/.claude/skills/a" ] || fail 'a hand-made skill was replaced'
echo 'PASS: agent pins, skill links and the Codex merge'
