#!/bin/sh
# Usage: pre-push hook, refs on stdin.   Scan every commit a push would send for secrets.
set -eu

status=0
while read -r local_ref local_oid remote_ref remote_oid; do
  case $local_oid in *[!0]*) ;; *) continue ;; esac
  [ "$local_oid" != "$remote_oid" ] || continue
  # A remote tip this clone lacks (a force push over someone else's work) cannot bound a range.
  if case $remote_oid in *[!0]*) git cat-file -e "$remote_oid^{commit}" 2>/dev/null ;; *) false ;; esac; then
    range="$remote_oid..$local_oid"
  else
    range="$local_oid --not --remotes"
  fi
  gitleaks git --log-opts="$range" --redact --no-banner . || {
    printf 'gitleaks-pre-push: secret found in commits for %s\n' "$remote_ref" >&2
    status=1
  }
done
exit "$status"
