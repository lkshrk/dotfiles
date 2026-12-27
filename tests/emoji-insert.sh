#!/usr/bin/env bash
set -euo pipefail

repo="$(cd "$(dirname "$0")/.." && pwd)"
script="$repo/home/dot_config/omarchy/plugins/lkshrk.emojis/executable_insert-emoji"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
export EMOJI_TEST="$tmp"
mkdir "$tmp/bin"

cat > "$tmp/bin/hyprctl" <<'STUB'
#!/usr/bin/env bash
countdown() {
  local n
  n=$(cat "$EMOJI_TEST/$1")
  [ "$n" -gt 0 ] && echo $((n - 1)) > "$EMOJI_TEST/$1"
}
case "$1" in
  layers) if countdown closing; then echo "namespace: omarchy-emojis,"; fi ;;
  activewindow) if countdown refocus; then echo '{}'; else echo '{"address":"0xa1"}'; fi ;;
  dispatch) echo "$2" >> "$EMOJI_TEST/log" ;;
esac
STUB
cat > "$tmp/bin/wl-copy" <<'STUB'
#!/usr/bin/env bash
echo "copy $(cat)" >> "$EMOJI_TEST/log"
exec tail -f /dev/null
STUB
printf '#!/bin/sh\n[ "$1" = 2 ] && echo hold >> "$EMOJI_TEST/log"\nexec /usr/bin/sleep 0.01\n' > "$tmp/bin/sleep"
chmod +x "$tmp/bin/"*
export PATH="$tmp/bin:$PATH"

check() {
  local want=$1 closing=$2 refocus=$3 actual
  shift 3
  echo "$closing" > "$tmp/closing"
  echo "$refocus" > "$tmp/refocus"
  : > "$tmp/log"
  "$script" "$@" || true
  actual="$(sort "$tmp/log")"
  [ "$actual" = "$(sort <<< "$want")" ] || { printf 'expected %q\n     got %q\n' "$want" "$actual" >&2; exit 1; }
}

focus="hl.dsp.focus({ window = 'address:0xa1' })"
check "copy X
$focus
o.universal_paste
hold" 0 0 X 0xa1
check "copy X
$focus
o.universal_paste
hold" 5 8 X 0xa1
# A window that never gets focus back gets no paste.
check "copy X
$focus" 0 99 X 0xa1
check "copy X
o.universal_paste
hold" 0 0 X ""

echo "emoji-insert: ok"
