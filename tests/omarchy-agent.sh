#!/usr/bin/env bash
set -euo pipefail

repo=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
fail() { printf 'omarchy-agent: %s\n' "$1" >&2; exit 1; }

mkdir -p "$tmp/bin" "$tmp/env/bin"
printf '#!/bin/sh\necho claude\n' >"$tmp/bin/omarchy-default-agent"
# shellcheck disable=SC2016
printf '#!/bin/sh\nprintf "%%s\\n" "sandbox=$AGENT_SANDBOX" "$@"\n' >"$tmp/env/bin/agent-run"
chmod +x "$tmp/bin/omarchy-default-agent" "$tmp/env/bin/agent-run"

got=$(env -u OMARCHY_AGENT_TMUX -u AGENT_SANDBOX PATH="$tmp/bin:$PATH" ENV_DIR="$tmp/env" \
  bash "$repo/home/dot_local/bin/executable_omarchy-agent" --inline --pick --prompt 'why did it crash')
want=$'sandbox=0\nclaude\n--via-agent-run\nCLAUDE_BIN\n--inline\n--pick\n--prompt\nwhy did it crash'
[[ $got == "$want" ]] || fail "unexpected launch: $got"
echo 'omarchy-agent: launches run unsandboxed with their arguments'
