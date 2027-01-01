#!/usr/bin/env bash
# Usage: scripts/agent-pins.sh   Print "<owner/repo> <commit>" for every pinned agent skill and Claude plugin repository.
set -euo pipefail
repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)
{
  awk '$1 == "repo:" { r = $2 } $1 == "ref:" { print r, $2 }' "$repo/home/.chezmoidata/agents.yaml"
  jq -r '.plugins[].source | select(type == "object") | "\(.url | ltrimstr("https://github.com/") | rtrimstr(".git")) \(.sha)"' \
    "$repo/agents/plugins/.claude-plugin/marketplace.json"
} | sort -u
