#!/usr/bin/env bash
# shellcheck disable=SC2016
set -euo pipefail

grep -q util-linux <<< "$(script --version 2>/dev/null)" || { echo 'h-cloud-renewal: skipped, needs util-linux script'; exit 0; }
repo="$(cd "$(dirname "$0")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
fail() { printf 'h-cloud-renewal: %s\n' "$1" >&2; sed 's/^/  /' "$tmp/out" "$tmp/calls" >&2; exit 1; }

export HOME="$tmp/home" ENV_DIR="$tmp/home/.config/env" STATE="$tmp" XDG_RUNTIME_DIR="$tmp/run"
unset VAULT_ACCOUNT KUBECONFIG TALOSCONFIG
mkdir -p "$ENV_DIR/bin" "$HOME/Dev/h-cloud/scripts" "$tmp/bin" "$tmp/run/h-cloud"
cat > "$HOME/Dev/h-cloud/scripts/cluster-auth.sh" <<'SH'
#!/bin/sh
echo "auth $1" >> "$STATE/calls"
dir=$XDG_RUNTIME_DIR/h-cloud
case $1 in
  env) echo c > "$dir/talosconfig"; echo c > "$dir/kubeconfig"; echo "export TALOSCONFIG=$dir/talosconfig KUBECONFIG=$dir/kubeconfig" ;;
  expiring) [ -n "$DAYS" ] && echo "$DAYS" ;;
  talosconfig) rm -f "$dir/kubeconfig"; [ -z "${BROKEN:-}" ] ;;
esac
SH
printf '#!/bin/sh\necho "${BACKEND:-bw}"\n' > "$ENV_DIR/bin/vault-unlock"
printf '#!/bin/sh\n[ -s "$KUBECONFIG" ] && echo "kubectl $*" >> "$STATE/calls"\n' > "$tmp/bin/kubectl"
chmod +x "$HOME/Dev/h-cloud/scripts/cluster-auth.sh" "$ENV_DIR/bin/vault-unlock" "$tmp/bin/kubectl"
export PATH="$tmp/bin:$PATH" DAYS=23
rc="$repo/home/dot_config/zsh/69-h-cloud.zsh"

# run ANSWER COMMAND: runs COMMAND in a zsh on its own terminal, after a fresh day.
run() {
  rm -f "$tmp/run/h-cloud/renew-asked"
  : > "$tmp/calls"
  { sleep 0.5; printf '%s' "$1"; sleep 0.5; } | timeout 20 script -qec "zsh -fc 'source $rc; $2'" /dev/null > "$tmp/out" 2>&1 || true
}
asked() { grep -q 'expires in 23 days. Renew it' "$tmp/out"; }
renewed() { grep -q '^auth talosconfig' "$tmp/calls"; }
ran() { grep -q '^kubectl get' "$tmp/calls"; }

run y 'kubectl get'
{ asked && renewed && ran; } || fail 'yes did not renew and then run the command'
BROKEN=1 run y 'kubectl get'
{ renewed && ran && grep -q 'renewal failed' "$tmp/out"; } || fail 'a failed renewal did not warn and continue'
run n 'kubectl get; kubectl get'
{ asked && ! renewed && ran; } || fail 'no renewed or did not run the command'
[ "$(grep -c 'Renew it' "$tmp/out")" = 1 ] || fail 'asked twice in one day'
run y 'kubectl get | cat'
{ ! asked && ran; } || fail 'asked inside a pipe'
run y 'sub() { local -A compstate; compstate[x]=1; h_cloud_auth; h_cloud_offer_renewal; }; sub'
asked && fail 'asked during completion'
VAULT_ACCOUNT=agent run y 'kubectl get'
{ ! asked && ran; } || fail 'asked an agent'
BACKEND=rbw run y 'kubectl get'
{ ! asked && ! renewed && ran && grep -q 'on Linux' "$tmp/out"; } || fail 'rbw did not only remind'
DAYS='' run y 'kubectl get'
{ ! asked && ran; } || fail 'asked although nothing expires'

printf '%s\n' 'h-cloud-renewal: yes, no, failure, once a day, pipe, completion, agent and rbw passed'
