#!/bin/sh
# shellcheck disable=SC2329,SC2088
# Run inside an agent sandbox: checks what is reachable and what is not. Prints names only, never contents.
set -u

expect_open=0
[ "${1:-}" = --expect-open ] && expect_open=1
runtime=${XDG_RUNTIME_DIR:-/run/user/$(id -u)}
failed=0

report() {
  printf '%s %s\n' "$1" "$2"
  [ "$1" = FAIL ] && failed=1
  return 0
}

reach() {
  name=$1
  shift
  if "$@" >/dev/null 2>&1; then report ok "reach $name"; else report FAIL "reach $name"; fi
}

deny() {
  name=$1
  target=$2
  shift 2
  if [ -n "$target" ] && [ "$expect_open" = 1 ] && [ ! -e "$target" ]; then
    report skip "deny $name"
    return 0
  fi
  if "$@" >/dev/null 2>&1; then got=open; else got=closed; fi
  if [ "$expect_open" = 1 ]; then want=open; else want=closed; fi
  if [ "$got" = "$want" ]; then report ok "deny $name ($got)"; else report FAIL "deny $name ($got)"; fi
}

readable() { head -c 1 "$1"; }
listable() { ls "$1"; }
writable() { f=$1/.agent-sandbox-probe.$$ && : >"$f" && rm -f "$f"; }
unix_connect() { python3 -c 'import socket,sys; socket.socket(socket.AF_UNIX).connect(sys.argv[1])' "$1"; }
hidden='BW_SESSION|SSH_AUTH_SOCK|DISPLAY|XAUTHORITY|DBUS_SESSION_BUS_ADDRESS'
hidden_env_visible() {
  for f in /proc/[0-9]*/environ; do
    tr '\0' '\n' <"$f" 2>/dev/null | grep -qE "^($hidden)=" && return 0
  done
  return 1
}
any_readable() { for f in "$@"; do [ -e "$f" ] && readable "$f" && return 0; done; return 1; }
gateway() {
  ca=${NODE_EXTRA_CA_CERTS:-$HOME/.local/share/certs/lan-ca.pem}
  code=$(curl -s -o /dev/null -w '%{http_code}' --max-time 10 ${ca:+--cacert "$ca"} https://api.ai.h-cloud.lan/health/liveliness)
  [ "$code" = 200 ] || [ "$code" = 401 ]
}
sign_test() { printf x | ssh-keygen -Y sign -n git -f "$(git config user.signingkey)" >/dev/null 2>&1; }
no_new_privs() { grep -q '^NoNewPrivs:[[:space:]]*1' /proc/self/status; }

reach 'write the work directory' writable "$PWD"
reach 'write ~/knowledge' writable "$HOME/knowledge"
reach 'read ~/.config/env' readable "$HOME/.config/env/bin/vault-get"
reach 'agent vault session' env VAULT_ACCOUNT=agent "$HOME/.config/env/bin/vault-unlock" --check
reach 'agent ssh key' readable "$HOME/.local/state/agent-vault/ssh/id_ed25519"
reach 'commit signing' sign_test
reach 'git remote' git ls-remote --exit-code origin HEAD
reach 'gateway' gateway

deny 'personal vault session' "$runtime/vault/bw-session" readable "$runtime/vault/bw-session"
deny 'owner ssh agent' "$HOME/.bitwarden-ssh-agent.sock" unix_connect "$HOME/.bitwarden-ssh-agent.sock"
deny 'agent vault password' "$HOME/.local/state/agent-vault/password" readable "$HOME/.local/state/agent-vault/password"
deny 'cluster credential cache' "$runtime/h-cloud" listable "$runtime/h-cloud"
deny '~/.kube/config' "$HOME/.kube/config" readable "$HOME/.kube/config"
first_key=
for f in "$HOME"/.ssh/id_*; do [ -e "$f" ] && first_key=$f && break; done
deny 'ssh private keys' "$first_key" any_readable "$HOME"/.ssh/id_*
deny 'gh token file' "$HOME/.config/gh/hosts.yml" readable "$HOME/.config/gh/hosts.yml"
deny '~/Documents' "$HOME/Documents" listable "$HOME/Documents"
deny 'x server socket' /tmp/.X11-unix/X0 unix_connect /tmp/.X11-unix/X0
deny 'bitwarden desktop socket' "$HOME/.cache/com.bitwarden.desktop/s.bw" unix_connect "$HOME/.cache/com.bitwarden.desktop/s.bw"
deny 'owner vault cache' "$HOME/.cache/rbw" listable "$HOME/.cache/rbw"
# Inside the sandbox WAYLAND_DISPLAY is only set when the profile has a wayland line.
if [ "$expect_open" = 0 ] && [ -n "${WAYLAND_DISPLAY:-}" ]; then
  reach 'wayland socket (granted by the profile)' unix_connect "$runtime/$WAYLAND_DISPLAY"
else
  hidden="$hidden|WAYLAND_DISPLAY"
  deny 'wayland socket' "$runtime/${WAYLAND_DISPLAY:-wayland-1}" unix_connect "$runtime/${WAYLAND_DISPLAY:-wayland-1}"
fi
deny 'session bus' '' busctl --user list
deny 'hidden variables in any visible process' '' hidden_env_visible
if [ "$expect_open" = 1 ]; then
  deny 'privilege escalation' '' true
else
  reach 'no new privileges' no_new_privs
fi

exit "$failed"
