#!/usr/bin/env bash
set -euo pipefail

repo=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

mkdir -p "$tmp/.local/share/peon-ping"
# shellcheck disable=SC2016
printf '#!/bin/sh\ncat >"$HOME/out"\n' >"$tmp/.local/share/peon-ping/peon.sh"
chmod +x "$tmp/.local/share/peon-ping/peon.sh"

fail=0
check() {
  local name=$1 want=$2 input=$3 got
  rm -f "$tmp/out"
  printf '%s' "$input" | HOME=$tmp "$repo/agents/plugins/peon-hooks/hooks/peon.sh"
  got=$(jq -r '[.hook_event_name, .notification_type // empty] | join("/")' "$tmp/out" 2>/dev/null) || got=silent
  if [[ $got == "$want" ]]; then
    echo "ok: $name"
  else
    echo "FAIL: $name: want $want, got $got"
    fail=1
  fi
}

stop() {
  jq -nc --arg m "$1" --argjson t "${2:-[]}" --argjson c "${3:-[]}" \
    '{hook_event_name: "Stop", session_id: "s", last_assistant_message: $m, background_tasks: $t, session_crons: $c}'
}

task='[{"id":"a","type":"subagent","status":"running"}]'
cron='[{"id":"c","schedule":"*/5 * * * *","recurring":true}]'
question=Notification/elicitation_dialog

check "finished" Stop "$(stop 'All tests pass.')"
check "waiting on a task" silent "$(stop 'Waiting for the agent.' "$task")"
check "waiting on a timer" silent "$(stop 'Checking again later.' '[]' "$cron")"
check "question" "$question" "$(stop $'Found it.\n\nShould I fix it?')"
check "question while a task runs" "$question" "$(stop $'Running.\n\n**Merge it now?**' "$task")"
check "question followed by a recommendation" "$question" "$(stop $'Report.\n\nMerge now or wait? I would wait.')"
check "numbered questions with blank lines" "$question" "$(stop $'Report.\n\n1. Merge now? I would wait.\n\n2. Branch name: reply with one.')"
check "question only earlier in the reply" Stop "$(stop $'Why did it fail? A typo.\n\nFixed and pushed.')"
check "question mark in code" Stop "$(stop $'Done.\n\nThe pattern is now `a? b`.')"
check "question mark in a URL" Stop "$(stop $'Done.\n\nSee https://example.com/?a=1 for details.')"
check "missing fields" Stop '{"hook_event_name":"Stop"}'
check "other events unchanged" PermissionRequest '{"hook_event_name":"PermissionRequest"}'
check "unreadable input is passed on" silent 'not json'
[[ $(cat "$tmp/out") == 'not json' ]] || { echo "FAIL: unreadable input was dropped"; fail=1; }

matcher=$(jq -r '.hooks.Notification[0].matcher' "$repo/agents/plugins/peon-hooks/hooks/hooks.json")
[[ $matcher == 'permission_prompt|elicitation_dialog' ]] || { echo "FAIL: Notification matcher is $matcher"; fail=1; }

exit "$fail"
