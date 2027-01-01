#!/usr/bin/env bash
# scripts/run-test.py passes results through, stops a stuck test and fails one that leaves processes behind.
set -euo pipefail
repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)
fail() { printf 'run-test: %s\n' "$1" >&2; exit 1; }
run() { rc=0; out=$(TEST_LIMIT=2 python3 "$repo/scripts/run-test.py" sh -c "$1" 2>&1) || rc=$?; }

run 'echo fine'
[ "$rc:$out" = 0:fine ] || fail "a passing test gave $rc: $out"
run 'echo broken; exit 3'
[ "$rc:$out" = 3:broken ] || fail "a failing test gave $rc: $out"
start=$SECONDS
run 'sleep 41 & echo done'
[ "$rc" = 1 ] && grep -q 'left processes behind' <<<"$out" && grep -q 'sleep 41' <<<"$out" || fail "a leaked process was not reported: $out"
run 'echo before; sleep 42'
[ "$rc" = 1 ] && grep -q 'still running after 2s' <<<"$out" && grep -q before <<<"$out" || fail "a stuck test was not stopped: $out"
(( SECONDS - start < 15 )) || fail 'the runner waited for the leaked process'
GIT_DIR=/nonexistent/repo GIT_INDEX_FILE=/nonexistent/index run 'echo "${GIT_DIR:-none} ${GIT_INDEX_FILE:-none}"'
[ "$rc:$out" = '0:none none' ] || fail "a test inherited the hook's git repository: $out"
echo 'PASS: results, time limit, leaked processes and git environment'
