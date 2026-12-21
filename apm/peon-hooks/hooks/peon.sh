#!/bin/sh
# Runs the chezmoi-installed peon-ping; does nothing on hosts without it.
dir="$HOME/.local/share/peon-ping"
[ -x "$dir/peon.sh" ] || exit 0
CLAUDE_PEON_DIR="$dir" exec bash "$dir/peon.sh"
