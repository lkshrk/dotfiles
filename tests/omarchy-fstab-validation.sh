#!/usr/bin/env bash
set -euo pipefail
repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
chezmoi --source "$repo" --override-data '{"host":"towerr"}' execute-template < "$repo/home/.chezmoiscripts/run_after_60-omarchy-system.sh.tmpl" > "$tmp/rendered"
sed -n '/^if .*findmnt --fstab --tab-file.*fstab/,/^fi$/p' "$tmp/rendered" > "$tmp/check"
[ -s "$tmp/check" ]
work="$tmp/work"
mkdir "$work"
printf '/dev/null /nonexistent-test none bind,nofail 0 0\n' > "$work/fstab"
( source "$tmp/check" ) >/dev/null 2>&1 || { echo 'unavailable mount rejected' >&2; exit 1; }
printf 'invalid-entry\n' > "$work/fstab"
rc=0
( source "$tmp/check" ) >/dev/null 2>&1 || rc=$?
[ "$rc" -ne 0 ] || { echo 'malformed fstab accepted' >&2; exit 1; }
echo 'PASS: generated fstab is validated regardless of current fstab'
