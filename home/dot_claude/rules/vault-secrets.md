# Vault secrets: vault-get and vault-env

Secrets come from the user's Bitwarden vault through the wrappers in `~/.config/env/bin/`, never from `bw` or `rbw` directly. They pick the backend (bw through the Bitwarden desktop app on Linux, rbw on macOS), unlock once per session and cache the key in `$XDG_RUNTIME_DIR/vault`.

Agents read the agents' account, not the user's: `agent-run` sets `VAULT_ACCOUNT=agent`, which unlocks the local-agents account without a prompt. It sees only the `agents` organization's collections (`agents/common`, `agents/hass`, `agents/test-logins`); anything else is not there by design.

- Prefer `~/.config/env/bin/vault-env --pairs <item> <VAR> [<item> <VAR> …] -- <tool> [args]`: the secret exists only in that one process. For a profile from `~/.config/env/secrets/<profile>.envmap`: `vault-env <profile> -- <tool>`. Pass the bare tool name, not `command <tool>`.
- For a single value: `~/.config/env/bin/vault-get [--field password|username|notes] <item | folder/item>`. Use it inline (`FOO=$(~/.config/env/bin/vault-get item) tool`), never echo, log or store the value.
- Both may open one unlock prompt from the Bitwarden desktop app; that is expected. `vault-unlock --check` tests the state without prompting.
- If a call exits 2 ("no terminal or display"), says an unlock was cancelled, or says the vault is locked, stop and ask the user to run `~/.config/env/bin/vault-unlock`. Don't retry in a loop, and don't look for the secret elsewhere or ask the user to paste it.
- Never run raw `bw`: without `BITWARDEN_DESKTOP_PROXY_PATH=/nonexistent/…` and `--nointeraction` it hangs (desktop proxy, hidden password prompt). The wrappers handle both.
- Read only: don't create or edit vault items; the user does that in the web vault.
- No sops and no age key: don't encrypt or decrypt SOPS files, and don't unset `VAULT_ACCOUNT` or read `$XDG_RUNTIME_DIR/vault` or `~/.local/state/agent-vault` to reach the user's vault. Unsandboxed, those paths are readable: the rule still holds. Prepare the file in cleartext outside any repository (e.g. `/tmp`), tell the user its path and which file it replaces, and let them encrypt or decrypt it.
- A secret the agents' account lacks: name the item the user should add to the agents collection; don't ask for its value.
- Never print, copy, commit or write secret values to the knowledge vault, notes or logs.

This applies to me and to every subagent I dispatch.
