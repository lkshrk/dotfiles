#!/bin/sh
set -eu

repo=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
do_cmd="$("$repo/scripts/render-home.sh" towerr "$tmp/render")/.config/env/bin/agent-do"
export AGENT_DO_DIR="$tmp/do" SHELL=/bin/sh
mkdir -p "$AGENT_DO_DIR"
req=$AGENT_DO_DIR/request.sh
fail() { printf 'agent-do: %s\n' "$1" >&2; exit 1; }

rc=0; out=$("$do_cmd" </dev/null 2>&1) || rc=$?
[ "$rc" = 1 ] || fail "no request exited $rc, want 1"
case $out in *'nothing to run'*) ;; *) fail "no request said: $out" ;; esac

printf 'echo ran > "%s/marker"\nprintf "hid\033[2Kden"\n' "$tmp" > "$req"
rc=0; out=$(printf 'n\n' | "$do_cmd" 2>&1) || rc=$?
[ "$rc" = 1 ] || fail "a declined request exited $rc, want 1"
[ ! -e "$tmp/marker" ] || fail 'a declined request ran'
[ -e "$req" ] || fail 'a declined request was removed'
case $out in *'echo ran'*) ;; *) fail 'the request was not shown' ;; esac
case $out in *'^[[2K'*) ;; *) fail 'control characters were not made visible' ;; esac

printf 'echo hello; exit 3\n' > "$req"
rc=0; out=$(printf 'y\n' | "$do_cmd" 2>&1) || rc=$?
[ "$rc" = 3 ] || fail "exit status was $rc, want the command's 3"
case $out in *hello*) ;; *) fail 'the output was not shown' ;; esac
[ ! -e "$req" ] || fail 'a finished request was kept'
grep -qx hello "$AGENT_DO_DIR/output.txt" || fail 'the output was not saved for the agent'
grep -qx 'exit=3' "$AGENT_DO_DIR/output.txt" || fail 'the exit status was not saved for the agent'

printf 'true\n' > "$req"
printf 'y\n' | "$do_cmd" >/dev/null 2>&1 || fail 'a successful command did not exit 0'
grep -qx 'exit=0' "$AGENT_DO_DIR/output.txt" || fail 'success was not saved as exit=0'

printf 'true\n' > "$req"
printf 'y\r\n' | "$do_cmd" >/dev/null 2>&1 || fail 'a yes ending in a carriage return was not accepted'

printf 'agent-do: decline, control characters, run, output and status checks passed\n'
