#!/usr/bin/env bash
# check-system-health must name AUR apps whose libraries are gone, and nothing else.
set -euo pipefail
repo=$(cd "$(dirname "$0")/.." && pwd)
script="$repo/home/dot_config/omarchy/scripts/executable_check-system-health"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin" "$tmp/app"
export T="$tmp" PATH="$tmp/bin:$PATH"

stub() { printf '#!/usr/bin/env bash\n%s\n' "$2" > "$tmp/bin/$1"; chmod +x "$tmp/bin/$1"; }
stub keyd 'exit 0'
stub hyprctl 'exit 0'
stub systemctl 'exit 1'
stub mountpoint 'exit 0'
stub notify-send 'printf "%s\n" "$@" >> "$T/notified"'
stub pgrep '[ -e "$T/yay-running" ]'
stub pacman 'case $1 in -Qmq) echo demo ;; -Qlq) printf "%s\n" "$T/app/" "$T"/app/* ;; esac'
stub ldd 'cat "$T/ldd-out"'

elf() { printf '\177ELF' > "$tmp/app/$1"; chmod +x "$tmp/app/$1"; }
run() { rm -f "$tmp/notified"; bash "$script"; }
quiet() { run; [ ! -e "$tmp/notified" ] || { echo "FAIL: $1 notified: $(cat "$tmp/notified")" >&2; exit 1; }; }

elf demo
printf '#!/bin/sh\n' > "$tmp/app/wrapper"
chmod +x "$tmp/app/wrapper"

printf '\tlibc.so.6 => /usr/lib/libc.so.6 (0x0)\n' > "$tmp/ldd-out"
quiet "a healthy app"

printf '\tlibgone.so.1 => not found\n\tlibgone.so.1 => not found\n' > "$tmp/ldd-out"
run
grep -q 'demo.*libgone.so.1' "$tmp/notified" || { echo "FAIL: missing library not reported" >&2; exit 1; }
[ "$(grep -o 'libgone.so.1' "$tmp/notified" | wc -l)" = 1 ] || { echo "FAIL: library reported twice" >&2; exit 1; }

touch "$tmp/app/libgone.so.10"
run
grep -q 'libgone.so.1,' "$tmp/notified" || { echo "FAIL: libgone.so.10 was taken for libgone.so.1" >&2; exit 1; }
rm "$tmp/app/libgone.so.10"

touch "$tmp/yay-running"
quiet "an update in progress"
rm "$tmp/yay-running"

touch "$tmp/app/libgone.so.1"
quiet "a library the package ships itself"
rm "$tmp/app/libgone.so.1"

mv "$tmp/app/demo" "$tmp/app/plugin.so"
quiet "an optional plugin"
echo "check-system-health: ok"
