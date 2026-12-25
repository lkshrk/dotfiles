[[ -x ${ENV_DIR:-$HOME/.config/env}/bin/vault-unlock ]] || return 0

zmodload -F zsh/datetime p:EPOCHSECONDS

h_cloud_auth() {
  local exports others=${KUBECONFIG:-} kube=${_H_CLOUD_KUBECONFIG:-}
  # Re-run the script (which renews expiring certs) at most hourly per shell.
  [[ -n $kube && -s ${TALOSCONFIG:-} && -s $kube && :$others: == *:$kube:* ]] \
    && (( ${_H_CLOUD_AUTH_AT:-0} > EPOCHSECONDS - 3600 )) && return 0
  if (( ${+compstate} )); then
    # Tab completion must never block on a vault prompt, so it only reuses already-minted configs.
    local dir=${${XDG_RUNTIME_DIR:-$(getconf DARWIN_USER_TEMP_DIR 2>/dev/null)}%/}/h-cloud
    [[ -s $dir/talosconfig && -s $dir/kubeconfig ]] || return 0
    export TALOSCONFIG=$dir/talosconfig KUBECONFIG=$dir/kubeconfig
  else
    # cluster-auth.sh reaches the vault (via vault-get) only when a cert needs renewing.
    exports=$("$HOME/Dev/h-cloud/scripts/cluster-auth.sh" env) || return 1
    eval "$exports"
    typeset -g _H_CLOUD_AUTH_AT=$EPOCHSECONDS
  fi
  typeset -g _H_CLOUD_KUBECONFIG=$KUBECONFIG
  others=${${others//$KUBECONFIG/}##:}
  others=${others%%:}
  [[ -z $others ]] || export KUBECONFIG="$KUBECONFIG:$others"
}

# Offers once a day to renew a talosconfig that is about to expire; never outside an owner's terminal.
h_cloud_offer_renewal() {
  (( ${+compstate} )) && return 0
  [[ -t 0 && -t 1 && -t 2 && ${VAULT_ACCOUNT:-} != agent && -n ${TALOSCONFIG:-} ]] || return 0
  local script=$HOME/Dev/h-cloud/scripts/cluster-auth.sh asked=${TALOSCONFIG:h}/renew-asked days
  local -a recent=($asked(Nmh-24))
  (( $#recent )) && return 0
  : >| $asked
  days=$("$script" expiring) || return 0
  if [[ $("${ENV_DIR:-$HOME/.config/env}/bin/vault-unlock" --backend) != bw ]]; then
    print -u2 "h-cloud: the talosconfig expires in $days days; run 'just talos renew-config' on Linux."
    return 0
  fi
  if ! read -q "?h-cloud: the talosconfig expires in $days days. Renew it in the vault now? [y/N] "; then
    print -u2
    return 0
  fi
  print -u2
  "$script" talosconfig >&2 || print -u2 'h-cloud: renewal failed; continuing with the current credentials'
  # Renewing drops the kubeconfig, so fetch it again before the command runs.
  _H_CLOUD_AUTH_AT=0
  h_cloud_auth
}

if [[ -x $HOME/Dev/h-cloud/scripts/cluster-auth.sh ]]; then
  # A failed auth only warns, so contexts outside h-cloud keep working.
  for _cmd in talosctl kubectl flux helm helmfile k9s; do
    (( $+commands[$_cmd] )) || continue
    eval "$_cmd() { { h_cloud_auth && h_cloud_offer_renewal } || print -u2 'h-cloud: no cluster credentials; other contexts only'; command $_cmd \"\$@\"; }"
  done
  unset _cmd
fi

just() {
  if [[ $PWD == $HOME/Dev/h-cloud(|/*) && ${1:-} == (talos|bootstrap|kube) ]]; then
    h_cloud_auth || return
  fi
  command just "$@"
}
