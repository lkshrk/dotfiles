#!/usr/bin/env bash
set -euo pipefail

repo="$(cd "$(dirname "$0")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'if [ -f "$tmp/state.pids" ]; then xargs kill < "$tmp/state.pids" 2>/dev/null || true; fi; rm -rf "$tmp"' EXIT
unlock="$("$repo/scripts/render-home.sh" towerr "$tmp/render")/.config/env/bin/vault-unlock"
export XDG_RUNTIME_DIR="$tmp/run" FAKE_VAULT="$tmp/state" DISPLAY=:0
unset VAULT_ACCOUNT AGENT_VAULT_STATE BITWARDENCLI_APPDATA_DIR
mkdir -p "$tmp/bin" "$XDG_RUNTIME_DIR" "$FAKE_VAULT"
dir="$XDG_RUNTIME_DIR/vault"

cat > "$tmp/bin/bw" <<'EOF'
#!/bin/sh
[ "$1" = --nointeraction ] && shift
case $1 in
  unlock)
    if [ "${2:-}" = --passwordfile ]; then
      printf '%s\n' "${BITWARDENCLI_APPDATA_DIR:-}" > "$FAKE_VAULT/agent-appdata"
      [ -s "$3" ] || exit 1
      printf 'agent-session-key'
      exit 0
    fi
    echo x >> "$FAKE_VAULT/prompts"
    [ "${FAKE_VAULT_UNLOCK:-ok}" = ok ] || exit 1
    printf 'fake-session-key'
    echo $$ >> "$FAKE_VAULT.pids"
    exec sleep 30 ;;
  sync) [ "$BW_SESSION" = fake-session-key ] && [ "$BITWARDEN_DESKTOP_PROXY_PATH" != "" ] && : > "$FAKE_VAULT/synced" ;;
  lock) : > "$FAKE_VAULT/locked" ;;
  *) exit 1 ;;
esac
EOF
cat > "$tmp/bin/rbw" <<'EOF'
#!/bin/sh
case $1 in
  unlocked) [ -e "$FAKE_VAULT/unlocked" ] ;;
  unlock)
    echo x >> "$FAKE_VAULT/prompts"
    [ "${FAKE_VAULT_UNLOCK:-ok}" = ok ] && : > "$FAKE_VAULT/unlocked" ;;
  lock) rm -f "$FAKE_VAULT/unlocked" ;;
  *) exit 1 ;;
esac
EOF
chmod +x "$tmp/bin/bw" "$tmp/bin/rbw"
export PATH="$tmp/bin:$PATH"

fail() { printf 'vault-unlock: %s\n' "$1" >&2; exit 1; }
reset() { rm -rf "${FAKE_VAULT:?}"/* "$dir"; }
prompts() { [ -e "$FAKE_VAULT/prompts" ] && wc -l < "$FAKE_VAULT/prompts" | tr -d ' ' || echo 0; }
in_tty() { python3 -c 'import os, pty, sys; sys.exit(os.waitstatus_to_exitcode(pty.spawn(sys.argv[1:])))' "$@"; }

for backend in bw rbw; do
  export VAULT_BACKEND=$backend

  reset
  "$unlock" --check && fail "$backend: --check passed while locked"
  [ "$(prompts)" = 0 ] || fail "$backend: --check prompted"

  reset
  start=$SECONDS
  "$unlock" </dev/null || fail "$backend: non-terminal unlock in a graphical session failed"
  (( SECONDS - start < 10 )) || fail "$backend: unlock waited for bw to exit"
  "$unlock" --check || fail "$backend: --check failed after unlocking"
  "$unlock" </dev/null || fail "$backend: second unlock failed"
  [ "$(prompts)" = 1 ] || fail "$backend: an unlocked vault prompted again"

  reset; mkdir -p "$dir"; : > "$dir/unlock.cancelled"
  out=$("$unlock" </dev/null 2>&1) && fail "$backend: non-terminal caller ignored the cancel hold-off"
  case $out in *'vault: locked; an unlock was cancelled'*) ;; *) fail "$backend: non-terminal hold-off gave no reason: $out" ;; esac
  [ "$(prompts)" = 0 ] || fail "$backend: non-terminal caller prompted during the hold-off"
  in_tty "$unlock" >/dev/null || fail "$backend: terminal caller did not unlock past the cancel marker"
  [ ! -e "$dir/unlock.cancelled" ] || fail "$backend: successful unlock kept the cancel marker"

  reset
  out=$(FAKE_VAULT_UNLOCK=cancel in_tty "$unlock") && fail "$backend: cancelled unlock succeeded"
  case $out in *'vault: unlock failed'*) ;; *) fail "$backend: cancelled terminal unlock gave no reason: $out" ;; esac
  [ -e "$dir/unlock.cancelled" ] || fail "$backend: cancelled unlock left no marker"

  reset
  out=$(FAKE_VAULT_UNLOCK=cancel "$unlock" </dev/null 2>&1) && fail "$backend: cancelled non-terminal unlock succeeded"
  case $out in *'vault: unlock failed'*) ;; *) fail "$backend: cancelled non-terminal unlock gave no reason: $out" ;; esac

  reset
  rc=0
  out=$(DISPLAY='' WAYLAND_DISPLAY='' "$unlock" </dev/null 2>&1) || rc=$?
  [ "$rc" = 2 ] || fail "$backend: no terminal and no display did not exit 2 (got $rc)"
  case $out in *'vault: locked, and no terminal or display'*) ;; *) fail "$backend: no terminal and no display gave no reason: $out" ;; esac

  if [ "$(uname -s)" = Linux ]; then
    reset; mkdir -p "$dir"
    exec 8>"$dir/unlock.lock"
    flock 8
    (
      sleep 1
      if [ "$backend" = bw ]; then printf 'fake-session-key' > "$dir/bw-session"; else : > "$FAKE_VAULT/unlocked"; fi
      flock -u 8
    ) &
    out=$(in_tty "$unlock" 8>&-) || fail "$backend: terminal waiter failed: $out"
    wait
    exec 8>&-
    case $out in *'vault: waiting for another unlock prompt'*) ;; *) fail "$backend: terminal waiter was silent: $out" ;; esac
    [ "$(prompts)" = 0 ] || fail "$backend: waiter prompted although the other caller unlocked"
  fi
done

export VAULT_BACKEND=bw
reset
key=$("$unlock" --session </dev/null) || fail 'bw: --session failed'
[ "$key" = fake-session-key ] || fail "bw: --session printed '$key'"
[ "$(stat -c %a "$dir/bw-session")" = 600 ] || fail 'bw: session file is not 0600'
[ "$(stat -c %a "$dir")" = 700 ] || fail 'bw: session directory is not 0700'
for _ in $(seq 50); do [ -e "$FAKE_VAULT/synced" ] && break; sleep 0.1; done
[ -e "$FAKE_VAULT/synced" ] || fail 'bw: unlock did not sync with the new session'
"$unlock" --lock
[ ! -e "$dir/bw-session" ] || fail 'bw: --lock kept the session file'
[ -e "$FAKE_VAULT/locked" ] || fail 'bw: --lock did not lock bw'

export VAULT_ACCOUNT=agent XDG_STATE_HOME="$tmp/xdg-state"
agent_dir="$XDG_RUNTIME_DIR/agent-vault"
reset; rm -rf "$agent_dir" "$XDG_STATE_HOME"
rc=0
out=$(DISPLAY='' WAYLAND_DISPLAY='' "$unlock" </dev/null 2>&1) || rc=$?
[ "$rc" = 1 ] || fail "agent: unlock without a password file did not exit 1 (got $rc)"
case $out in *'the agent account did not unlock'*) ;; *) fail "agent: missing password file gave no reason: $out" ;; esac
[ ! -e "$agent_dir/unlock.cancelled" ] || fail 'agent: failed unlock left a cancel marker'
mkdir -p "$XDG_STATE_HOME/agent-vault"; printf 'pw' > "$XDG_STATE_HOME/agent-vault/password"
key=$(DISPLAY='' WAYLAND_DISPLAY='' "$unlock" --session </dev/null) || fail 'agent: unlock without terminal or display failed'
[ "$key" = agent-session-key ] || fail "agent: --session printed '$key'"
[ "$(cat "$FAKE_VAULT/agent-appdata")" = "$XDG_STATE_HOME/agent-vault/bw" ] || fail 'agent: bw ran outside the agent data directory'
[ "$(stat -c %a "$agent_dir/bw-session")" = 600 ] || fail 'agent: session file is not 0600'
[ ! -e "$dir/bw-session" ] || fail 'agent: unlock wrote the personal session file'
rc=0; VAULT_ACCOUNT=bogus "$unlock" --check 2>/dev/null || rc=$?
[ "$rc" = 2 ] || fail "unknown VAULT_ACCOUNT did not exit 2 (got $rc)"
unset VAULT_ACCOUNT AGENT_VAULT_STATE BITWARDENCLI_APPDATA_DIR

printf '%s\n' 'vault-unlock: bw and rbw backends, agent account, cancel hold-off, waiting, session file and lock passed'
