#!/usr/bin/env bash
# Usage: scripts/nvim-test-fixtures.sh   Download the Omarchy themes and nvim plugins tests/nvim-omarchy-theme.sh needs and print their directory.
set -euo pipefail
dir=${XDG_CACHE_HOME:-$HOME/.cache}/agent/nvim-test-fixtures
fetch() {
  local dest=$dir/$1 tmp
  [ "$(cat "$dest/.ref" 2>/dev/null)" != "$3" ] || return 0
  tmp=$(mktemp -d "$dir/.fetch.XXXXXX")
  curl -fsSL --retry 3 "https://github.com/$2/archive/$3.tar.gz" -o "$tmp.tgz"
  tar xzf "$tmp.tgz" -C "$tmp" --strip-components=1 ${4:+"${2#*/}-$3/$4"}
  echo "$3" > "$tmp/.ref"
  rm -rf "$dest" "$tmp.tgz"
  mkdir -p "$(dirname "$dest")"
  mv "$tmp" "$dest"
}
mkdir -p "$dir"
fetch omarchy omacom/omarchy 470ba00c2fc246eaa5903863d9a81c48225687e1 themes
fetch lazy/lazy.nvim folke/lazy.nvim 306a05526ada86a7b30af95c5cc81ffba93fef97
fetch lazy/tokyonight.nvim folke/tokyonight.nvim cdc07ac78467a233fd62c493de29a17e0cf2b2b6
fetch lazy/catppuccin catppuccin/nvim edefef779ab08ce1a4a404713e3012b0d202bd35
fetch lazy/gruvbox.nvim ellisonleao/gruvbox.nvim 48262cda6a8a921b159c8ec3e21b48ccd870b7b2
printf '%s\n' "$dir"
