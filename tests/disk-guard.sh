#!/usr/bin/env bash
set -euo pipefail

hook=$(cd "$(dirname "$0")/.." && pwd)/home/dot_claude/hooks/executable_disk-guard
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
fail() { printf 'disk guard: %s\n' "$1" >&2; exit 1; }

mkdir "$tmp/bin" "$tmp/run"
# shellcheck disable=SC2016
printf '#!/bin/sh\n[ "$2" != "$HOME" ] || exit 1\necho header\ncase "$2" in /tmp) echo "${TMP_FS:-tmpfs} 1 1 1 ${TMP_PCT:-10}%% /tmp" ;; *) echo "disk 1 1 $((FREE_GB * 1048576)) 1%% /" ;; esac\n' > "$tmp/bin/df"
chmod +x "$tmp/bin/df"

# usage: guard <free GB> <event> <session> [command] [input field]
guard() {
  jq -n --arg e "$2" --arg s "$3" --arg c "${4:-}" --arg f "${5:-command}" \
    '{hook_event_name: $e, session_id: $s, tool_input: {($f): $c}}' |
    env -u AGENT_DISK_WARN_GB -u AGENT_DISK_BLOCK_GB PATH="$tmp/bin:$PATH" HOME="$tmp" \
      XDG_CACHE_HOME="$tmp/cache" XDG_RUNTIME_DIR="$tmp/run" FREE_GB="$1" bash "$hook"
}
denied() { jq -e '.hookSpecificOutput.permissionDecision == "deny"' >/dev/null 2>&1; }

[ -z "$(guard 100 SessionStart a)" ] || fail 'a session with enough space got a warning'
[ -d "$tmp/cache/agent" ] || fail 'the scratch folder was not created'
[ -z "$(guard 100 PreToolUse a 'docker build .')" ] || fail 'a command with enough space was touched'
[[ $(guard 40 SessionStart a) == *'40 GB free'* ]] || fail 'no warning at session start'

guard 40 PreToolUse b 'docker build .' | jq -e '.hookSpecificOutput | .additionalContext and (has("permissionDecision") | not)' >/dev/null ||
  fail 'low space did not warn without blocking'
[ -z "$(guard 40 PreToolUse b 'ls')" ] || fail 'the warning was repeated within 10 minutes'
[ -n "$(guard 40 PreToolUse c 'ls')" ] || fail 'another session got no warning'

for command in 'docker build -t x .' 'docker compose up -d' 'cd app && pnpm install' 'cargo build --release' \
  'wget https://example.org/a' 'curl -fLo a.pbf https://example.org/a' 'curl -O https://example.org/a' \
  'git clone https://example.org/a' 'nice -n 19 make all' 'uv sync' $'cd x\ngo test ./...' \
  'git -C /x clone https://example.org/a' 'gh repo clone a/b' 'docker buildx bake' 'make -j8' 'cd x && make; ls' \
  'curl https://example.org/a > a.pbf' './gradlew :app:build'; do
  guard 10 PreToolUse d "$command" | denied || fail "not refused: $command"
done
guard 10 PreToolUse d 'docker pull x' code | denied || fail 'a context-mode command was not refused'

for command in 'rm -rf ~/.cache/agent/x' 'docker system prune' 'docker image rm x' 'df -h' 'git status' 'dev-clean --apply' \
  'curl -s https://example.org' 'curl --proto =https -sSf https://example.org' 'pnpm store prune' 'go clean -cache' 'cat Makefile' \
  'curl -so /dev/null -w %{http_code} https://example.org' 'curl -s https://example.org >/dev/null 2>&1' \
  'go run ./cmd/firewall' 'make clean'; do
  ! guard 10 PreToolUse e "$command" | denied || fail "refused: $command"
done

export TMP_PCT=70
[[ $(guard 100 SessionStart f) == *'/tmp is 70% full'* ]] || fail 'a full /tmp gave no warning at session start'
guard 100 PreToolUse f 'ls' | jq -e '.hookSpecificOutput | (.additionalContext | test("/tmp is 70% full")) and (has("permissionDecision") | not)' >/dev/null ||
  fail 'a full /tmp did not warn without blocking'
[ -z "$(guard 100 PreToolUse f 'ls')" ] || fail 'the /tmp warning was repeated within 10 minutes'
guard 10 PreToolUse g 'docker build .' | denied || fail 'a full /tmp hid the refusal for the home drive'
[ -z "$(TMP_FS=disk guard 100 PreToolUse h 'ls')" ] || fail 'a /tmp that is not in RAM gave a warning'
unset TMP_PCT

printf '%s\n' 'disk guard: warning, throttling and blocking checks passed'
