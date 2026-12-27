#!/usr/bin/env bash
set -euo pipefail

script=$(cd "$(dirname "$0")/.." && pwd)/home/dot_config/omarchy/scripts/executable_sync-shell-clones
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
fail() { printf 'sync-shell-clones: %s\n' "$1" >&2; exit 1; }

mkdir -p "$tmp/bin"
for name in hyprctl omarchy-restart-shell; do
  printf '#!/bin/sh\necho "%s $*" >> "%s/calls"\n' "$name" "$tmp" > "$tmp/bin/$name"
  chmod +x "$tmp/bin/$name"
done

make_clone() {
  mkdir -p "$1"
  printf 'one\ntwo\nthree\nfour\nfive\nmine\n' > "$1/Service.qml"
  printf -- '--- a/Service.qml\n+++ b/Service.qml\n@@ -3,3 +3,4 @@\n three\n four\n five\n+mine\n' > "$1/local.patch"
  (cd "$tmp/upstream/$2" && sha256sum Service.qml) > "$1/upstream.sha256"
}
run() { : > "$tmp/calls"; HOME="$tmp/home" UPSTREAM_ROOT="$tmp/upstream" PATH="$tmp/bin:$PATH" bash "$script"; }

mkdir -p "$tmp/upstream/lock" "$tmp/upstream/notifications" "$tmp/home/.config/omarchy/plugins"
for name in lock notifications; do printf 'one\ntwo\nthree\nfour\nfive\n' > "$tmp/upstream/$name/Service.qml"; done
plugins=$tmp/home/.config/omarchy/plugins
live=$tmp/home/.local/share/omarchy-plugins/plugins/lock
source=$tmp/home/Dev/omarchy-plugins/plugins/lock
make_clone "$live" lock
make_clone "$source" lock
make_clone "$plugins/lkshrk.notifications" notifications
ln -s "$live" "$plugins/lkshrk.lock"

run
[[ ! -s $tmp/calls ]] || fail 'acts without an Omarchy change'

sed -i 's/^one$/ONE/' "$tmp/upstream/lock/Service.qml"
run
grep -q ONE "$source/Service.qml" && grep -q mine "$source/Service.qml" || fail 'the plugin checkout is not updated'
! grep -q ONE "$live/Service.qml" || fail 'the downloaded copy is edited'
grep -q 'Published plugins updated' "$tmp/calls" || fail 'no notice about the unpublished update'
! grep -q omarchy-restart-shell "$tmp/calls" || fail 'restarts the shell although nothing live changed'

sed -i 's/^one$/ONE/' "$tmp/upstream/notifications/Service.qml"
run
grep -q ONE "$plugins/lkshrk.notifications/Service.qml" || fail 'a local clone is not updated'
grep -q omarchy-restart-shell "$tmp/calls" || fail 'a local clone changed without a shell restart'

rm -rf "$source"
run
grep -q 'no checkout' "$tmp/calls" || fail 'a missing plugin checkout goes unnoticed'
echo 'sync-shell-clones works'
