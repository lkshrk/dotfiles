#!/usr/bin/env bash
# paste-image.sh saves a clipboard image for the sandbox and pastes its path; without an image Ctrl+V passes through.
set -euo pipefail

repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
fail() { printf 'FAIL: %s\n' "$1" >&2; exit 1; }

script="$repo/home/dot_config/tmux/executable_paste-image.sh"
mkdir -p "$tmp/bin"
cat >"$tmp/bin/tmux" <<'EOF'
#!/bin/sh
printf '%s\n' "$*" >>"$TMUX_LOG"
EOF
cat >"$tmp/bin/wl-paste" <<'EOF'
#!/bin/sh
[ -n "${CLIP_TYPES:-}" ] || exit 1
case $1 in
  -l) printf '%s\n' $CLIP_TYPES ;;
  -t) [ "${CLIP_BROKEN:-}" != 1 ] || exit 1; printf 'data:%s' "$2" ;;
esac
EOF
chmod +x "$tmp/bin/tmux" "$tmp/bin/wl-paste"
export PATH="$tmp/bin:$PATH" TMUX_LOG="$tmp/tmux.log" AGENT_CLIP_DIR="$tmp/clip" WAYLAND_DISPLAY=wayland-test
run() { : >"$TMUX_LOG"; sh "$script" %7 || fail "$1: exited non-zero"; }
saved() { find "$AGENT_CLIP_DIR" -type f 2>/dev/null | sort; }

run 'empty clipboard'
[ "$(cat "$TMUX_LOG")" = 'send-keys -t %7 C-v' ] || fail 'empty clipboard: Ctrl+V did not pass through'
[ -z "$(saved)" ] || fail 'empty clipboard: saved a file'

CLIP_TYPES='text/plain UTF8_STRING' run 'text clipboard'
[ "$(cat "$TMUX_LOG")" = 'send-keys -t %7 C-v' ] || fail 'text clipboard: Ctrl+V did not pass through'
[ -z "$(saved)" ] || fail 'text clipboard: saved a file'

CLIP_TYPES='image/png' CLIP_BROKEN=1 run 'unreadable image'
[ "$(cat "$TMUX_LOG")" = 'send-keys -t %7 C-v' ] || fail 'unreadable image: Ctrl+V did not pass through'
[ -z "$(saved)" ] || fail 'unreadable image: left a file behind'

CLIP_TYPES='text/html image/jpeg image/png' run 'image clipboard'
file=$(saved)
case $file in
  "$AGENT_CLIP_DIR"/*.jpeg) ;;
  *) fail "image clipboard: saved '$file', want one .jpeg file" ;;
esac
[ "$(cat "$file")" = 'data:image/jpeg' ] || fail 'image clipboard: wrong content'
[ "$(stat -c %a "$file")" = 600 ] || fail 'image clipboard: file readable by others'
[ "$(sed -n 1p "$TMUX_LOG")" = "set-buffer -b agent-image -- $file" ] || fail 'image clipboard: path not put in a buffer'
[ "$(sed -n 2p "$TMUX_LOG")" = 'paste-buffer -p -d -b agent-image -t %7' ] || fail 'image clipboard: no bracketed paste into the pane'

touch -d '2 hours ago' "$file"
CLIP_TYPES='image/png' run 'second image'
[ ! -e "$file" ] || fail 'second image: the stale file was kept'
[ "$(saved | wc -l)" = 1 ] || fail 'second image: want exactly one saved file'

printf 'PASS: tmux paste-image hands images to the sandbox as a path and passes Ctrl+V through otherwise\n'
