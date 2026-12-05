#!/usr/bin/env bash
set -euo pipefail
repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)
script="$repo/omarchy/bin/usb-hang-recover"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

setup() {
  rm -rf "${tmp:?}/sys" "${tmp:?}/bin"
  mkdir -p "$tmp/sys/devices/pci/0000:11:00.0/usb1" "$tmp/sys/bus/usb/devices" \
    "$tmp/sys/bus/pci/drivers/xhci_hcd" "$tmp/bin"
  ln -s ../../../devices/pci/0000:11:00.0/usb1 "$tmp/sys/bus/usb/devices/usb1"
  ln -s ../../../bus/pci/drivers/xhci_hcd "$tmp/sys/devices/pci/0000:11:00.0/driver"
  : >"$tmp/sys/bus/pci/drivers/xhci_hcd/unbind"
  : >"$tmp/sys/bus/pci/drivers/xhci_hcd/bind"
  printf '#!/bin/sh\necho "$*" >"%s/journalctl.args"\ncat "%s/log"\n' "$tmp" "$tmp" >"$tmp/bin/journalctl"
  printf '#!/bin/sh\n' >"$tmp/bin/sleep"
  chmod +x "$tmp/bin/journalctl" "$tmp/bin/sleep"
}

run() {
  printf '%s\n' "$@" >"$tmp/log"
  PATH="$tmp/bin:$PATH" SYSFS="$tmp/sys" RESET_AFTER=0 UPTIME="${UPTIME:-20}" bash "$script" >"$tmp/out" 2>&1
}

fail() { echo "FAIL: $*" >&2; cat "$tmp/out" >&2; exit 1; }

setup
run 'usb 1-5: device descriptor read/64, error -110' 'usb 1-5: device descriptor read/8, error -110'
[ "$(cat "$tmp/sys/bus/pci/drivers/xhci_hcd/unbind")" = 0000:11:00.0 ] || fail 'hung device did not unbind its controller'
[ "$(cat "$tmp/sys/bus/pci/drivers/xhci_hcd/bind")" = 0000:11:00.0 ] || fail 'controller was not bound again'
grep -q -- '-n all' "$tmp/journalctl.args" || fail 'right after boot the whole boot log must be read'

setup
mkdir "$tmp/sys/bus/usb/devices/1-1.3.3"
run 'usb 1-1.3.3: device descriptor read/64, error -110'
[ ! -s "$tmp/sys/bus/pci/drivers/xhci_hcd/unbind" ] || fail 'a device that came up on retry must not reset its controller'

setup
run 'usb 1-1.3.3: device descriptor read/64, error -32' 'usb usb1-port5: unable to enumerate USB device'
[ ! -s "$tmp/sys/bus/pci/drivers/xhci_hcd/unbind" ] || fail 'only setup timeouts (-110) may reset a controller'

setup
UPTIME=4000 run 'usb 1-5: device descriptor read/64, error -110'
grep -q -- '-n 0' "$tmp/journalctl.args" || fail 'a late start must not replay old boot messages'

setup
run 'usb 1-5: device descriptor read/64, error -110' 'usb 1-5: device descriptor read/64, error -110' \
  'usb 1-5: device descriptor read/64, error -110'
resets=$(grep -c 'resetting USB controller' "$tmp/out" || true)
[ "$resets" = 2 ] || fail "a controller must be reset at most twice per boot, got $resets"

echo 'PASS: usb-hang-recover resets only controllers with a hung, missing device'
