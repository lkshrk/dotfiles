#!/usr/bin/env bash
set -euo pipefail

repo="$(cd "$(dirname "$0")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
scripts="$("$repo/scripts/render-home.sh" towerr "$tmp/render")/.config/hypr/scripts"
export HYPR_TEST_ACTIONS="$tmp/actions" XDG_RUNTIME_DIR="$tmp"

cat > "$tmp/hyprctl" <<'EOF'
#!/usr/bin/env bash
case "$*" in
  "clients -j")
    # After a focus, the history is what Hyprland would report then.
    now="$(sed -n "s/.*mode = 'top', window = 'address:\([^']*\)'.*/\1/p" "$HYPR_TEST_ACTIONS" 2>/dev/null)"
    jq --arg now "$now" '(map(select(.address == $now)) | .[0].focusHistoryID) as $old
      | if $old == null then . else map(if .address == $now then .focusHistoryID = 0
        elif .focusHistoryID < $old then .focusHistoryID += 1 else . end) end' <<<"${HYPR_TEST_CLIENTS:-[]}" ;;
  "activewindow -j") printf '{"address":"%s"}\n' "${HYPR_TEST_ACTIVE:-}" ;;
  *) echo "$*" >> "$HYPR_TEST_ACTIONS" ;;
esac
EOF
cat > "$tmp/setsid" <<'EOF'
#!/usr/bin/env bash
echo "launch $*" >> "$HYPR_TEST_ACTIONS"
EOF
chmod +x "$tmp/hyprctl" "$tmp/setsid"
export PATH="$tmp:$PATH"

expect() {
  local actual
  actual="$(cat "$HYPR_TEST_ACTIONS" 2>/dev/null || true)"
  [ "$actual" = "$1" ] || { printf 'expected %q\n     got %q\n' "$1" "$actual" >&2; exit 1; }
  : > "$HYPR_TEST_ACTIONS"
}
focused() {
  printf "eval hl.dispatch(switch_window and switch_window('address:%s') or hl.dsp.focus({ window = 'address:%s' })) hl.dispatch(hl.dsp.window.alter_zorder({ mode = 'top', window = 'address:%s' }))" "$1" "$1" "$1"
}

# focus-app: nothing open launches, unless --no-launch.
"$scripts/focus-app" '^helium$' omarchy-launch-browser
expect "launch uwsm-app -- omarchy-launch-browser"
"$scripts/focus-app" --no-launch '^signal$'
expect ""

# From another app the most recent match wins; other classes and excluded titles are skipped.
HYPR_TEST_CLIENTS='[
  {"address":"0xa","class":"foot","title":"zsh","mapped":true,"focusHistoryID":3},
  {"address":"0xb","class":"foot","title":"zsh","mapped":true,"focusHistoryID":1},
  {"address":"0xc","class":"foot","title":".nvim. dotfiles","mapped":true,"focusHistoryID":2},
  {"address":"0xd","class":"helium","title":"Mail","mapped":true,"focusHistoryID":0}
]' "$scripts/focus-app" --exclude-title '\.nvim\.' '^foot$' xdg-terminal-exec
expect "$(focused 0xb)"

clients() {
  printf '[{"address":"0xa","class":"foot","title":"a","mapped":true,"stableId":"1","focusHistoryID":%s},
    {"address":"0xb","class":"foot","title":"b","mapped":true,"stableId":"2","focusHistoryID":%s},
    {"address":"0xe","class":"foot","title":"e","mapped":true,"stableId":"3","focusHistoryID":%s}]' "$@"
}
press() {
  local active=$1 history=$2 want=$3
  shift 3
  # shellcheck disable=SC2086
  HYPR_TEST_ACTIVE=$active HYPR_TEST_CLIENTS="$(clients $history)" "$scripts/focus-app" "$@" '^foot$'
  expect "$(focused "$want")"
}

# Repeat presses visit every window from most to least recently used and wrap, although each one reorders the history.
press 0xd "3 1 2" 0xb
press 0xb "3 0 2" 0xe
press 0xe "3 1 0" 0xa
press 0xa "0 2 1" 0xb
press 0xb "1 0 2" 0xa --reverse

# Once another window took focus, the current history counts again.
press 0xe "1 2 0" 0xa
press 0xd "2 3 1" 0xe
press 0xe "2 3 0" 0xa
press 0xa "0 3 1" 0xb

# So does leaving the app and coming back to the very window the presses stopped at.
press 0xb "2 0 3" 0xa

# A window closed on the way is skipped, and one opened on the way comes last.
press 0xd "1 2 3" 0xa
press 0xa "0 2 3" 0xb
HYPR_TEST_ACTIVE=0xb HYPR_TEST_CLIENTS='[
  {"address":"0xa","class":"foot","title":"a","mapped":true,"focusHistoryID":1},
  {"address":"0xb","class":"foot","title":"b","mapped":true,"focusHistoryID":0},
  {"address":"0xf","class":"foot","title":"f","mapped":true,"focusHistoryID":2}]' "$scripts/focus-app" '^foot$'
expect "$(focused 0xf)"

# Editors: no match launches Zed; otherwise nvim titles and Zed in stable order, both directions.
editor() { "$scripts/focus-app" --order stable --title '\.nvim\.' "$@" zed zeditor; }
HYPR_TEST_CLIENTS='[]' editor
expect "launch uwsm-app -- zeditor"
export HYPR_TEST_CLIENTS='[
  {"address":"0x1","class":"foot","title":".nvim. api","mapped":true,"stableId":"2","focusHistoryID":1},
  {"address":"0x2","class":"dev.zed.Zed","title":"web","mapped":true,"stableId":"1","focusHistoryID":2},
  {"address":"0x3","class":"foot","title":"zsh","mapped":true,"stableId":"3","focusHistoryID":0}
]'
editor
expect "$(focused 0x2)"
HYPR_TEST_ACTIVE=0x2 editor
expect "$(focused 0x1)"
HYPR_TEST_ACTIVE=0x2 editor --reverse
expect "$(focused 0x1)"
HYPR_TEST_ACTIVE=0x1 editor
expect "$(focused 0x2)"

# A window hidden on a special workspace is put back before it gets focus, in the same call.
HYPR_TEST_CLIENTS='[{"address":"0x9","class":"signal","title":"Signal","mapped":true,"stableId":"1","focusHistoryID":1,"workspace":{"name":"special:minimized"}}]' "$scripts/focus-app" '^signal$'
expect "eval unhide_window('0x9') $(focused 0x9 | sed 's/^eval //')"

echo "focus tests passed"
