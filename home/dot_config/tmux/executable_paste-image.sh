#!/bin/sh
# Sandboxed agents can't reach the clipboard: save its image under /tmp/agent and paste the path; pass Ctrl+V through otherwise.
set -eu

pane=$1
dir=${AGENT_CLIP_DIR:-/tmp/agent/clip}
pass() {
  tmux send-keys -t "$pane" C-v
  exit 0
}

# tmux can hold an SSH client's environment, which lacks the local Wayland session.
if [ -z "${WAYLAND_DISPLAY:-}" ] && [ -n "${XDG_RUNTIME_DIR:-}" ]; then
  for sock in "$XDG_RUNTIME_DIR"/wayland-[0-9]*; do
    [ -S "$sock" ] || continue
    export WAYLAND_DISPLAY="${sock##*/}"
    break
  done
fi

type=$(wl-paste -l 2>/dev/null | grep -m1 -E '^image/(png|jpeg|gif|webp)$') || pass
umask 077
mkdir -p "$dir"
find "$dir" -type f -mmin +60 -delete
file=$dir/$(date +%Y%m%d-%H%M%S)-$$.${type#image/}
if ! wl-paste -t "$type" >"$file" 2>/dev/null; then
  rm -f "$file"
  pass
fi
tmux set-buffer -b agent-image -- "$file"
tmux paste-buffer -p -d -b agent-image -t "$pane"
