# Selects the vault account for vault-unlock, vault-env and vault-get: the owner's, or the agents' with VAULT_ACCOUNT=agent.
# shellcheck shell=sh disable=SC2034
vault_account_init() {
  case ${VAULT_ACCOUNT:-} in
    '' | personal) vault_account= ;;
    agent)
      vault_account=agent
      AGENT_VAULT_STATE=${AGENT_VAULT_STATE:-${XDG_STATE_HOME:-$HOME/.local/state}/agent-vault}
      BITWARDENCLI_APPDATA_DIR=$AGENT_VAULT_STATE/bw
      RBW_PROFILE=${RBW_PROFILE:-agents}
      export AGENT_VAULT_STATE BITWARDENCLI_APPDATA_DIR RBW_PROFILE
      ;;
    *)
      printf 'vault: unknown VAULT_ACCOUNT %s (use agent or leave it unset)\n' "$VAULT_ACCOUNT" >&2
      return 2
      ;;
  esac
}

# Concurrent bw commands corrupt data.json, and bw then empties it and logs out (bitwarden/clients#2735).
vault_bw_serial() {
  vault_bw_lock=${BITWARDENCLI_APPDATA_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/Bitwarden CLI}/vault.lock
  if command -v flock >/dev/null 2>&1 && mkdir -p "${vault_bw_lock%/*}"; then
    flock -w 170 "$vault_bw_lock" "$@"
  else
    "$@"
  fi
}
