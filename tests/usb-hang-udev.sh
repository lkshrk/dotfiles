#!/usr/bin/env bash
set -euo pipefail
repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)
rules="$repo/omarchy/udev/61-usb-hang.rules"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

udevadm verify --resolve-names=never "$rules" >/dev/null

hub="$tmp/devices/usb1/1-0:1.0"
mkdir -p "$hub/usb1-port4" "$hub/usb1-port5" "$hub/power"
echo 0 >"$hub/usb1-port4/early_stop"
echo 0 >"$hub/usb1-port5/early_stop"
echo 5000 >"$tmp/timeout"

cmd=$(sed -n "s/.*RUN+=\"\/bin\/sh -c '\(.*\)'\"$/\1/p" "$rules")
[ -n "$cmd" ] || { echo 'FAIL: no RUN command found' >&2; exit 1; }
cmd=${cmd//'%S%p'/$hub}
cmd=${cmd//'$$'/$'\x01'}
# shellcheck disable=SC2016
cmd=${cmd//'$p'/\/devices\/usb1\/1-0:1.0}
cmd=${cmd//$'\x01'/'$'}
cmd=${cmd//\/sys\/module\/usbcore\/parameters\/initial_descriptor_timeout/$tmp/timeout}
sh -c "$cmd"

for port in usb1-port4 usb1-port5; do
  [ "$(cat "$hub/$port/early_stop")" = 0 ] || { echo "FAIL: $port early_stop set; a device needing a third attempt is then ignored" >&2; exit 1; }
done
[ "$(cat "$tmp/timeout")" = 1000 ] || { echo 'FAIL: descriptor timeout not lowered' >&2; exit 1; }
[ ! -e "$hub/power/early_stop" ] || { echo 'FAIL: wrote early_stop outside a port' >&2; exit 1; }
echo 'PASS: usb-hang rule lowers the descriptor timeout and leaves early_stop off'
