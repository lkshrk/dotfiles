#!/bin/sh
# Runs the chezmoi-installed peon-ping; does nothing on hosts without it.
dir="$HOME/.local/share/peon-ping"
[ -x "$dir/peon.sh" ] || exit 0
here="$(cd "$(dirname "$0")" && pwd)"
input=$(cat)
event=$(printf '%s' "$input" | jq -c -f "$here/stop-filter.jq" 2>/dev/null) || event=$input
[ -n "$event" ] || exit 0
printf '%s' "$event" | PATH="$here/bin:$PATH" CLAUDE_PEON_DIR="$dir" bash "$dir/peon.sh"
