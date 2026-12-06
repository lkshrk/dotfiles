# Gateway tools

- Use the `litellm-tools` MCP gateway for Linear, Context7, and SearXNG. Do not install duplicate connections to those services.
- For Linear workflows, read the matching installed Linear skill and use the gateway's Linear tools. Keep mutations within the user's requested scope; tool availability is not authorization.
- For library/API documentation, use Context7: resolve the library ID first unless an exact ID is supplied, then query documentation matching the project's installed version. Do not assume a version is supported when the result does not identify it.
- Prefer the gateway's SearXNG tools for general web research and readable URL fetching. Cite sources. If unavailable, use the built-in web tools and state the limitation when relevant.
- Keep Context Mode local for large-output processing and indexed retrieval; it complements the gateway rather than replacing it.
- Gateway authentication comes from the `LITELLM_API` environment variable set by the launcher. Never print it or store it in configuration, logs, or notes.

# h-cloud cluster: kubectl, flux, talosctl

Cluster access needs no credentials from the user. `~/Dev/h-cloud/scripts/cluster-auth.sh` decrypts the Talos CA (sops, age key from the vault) and writes a short-lived kubeconfig and talosconfig into `$XDG_RUNTIME_DIR/h-cloud` (tmpfs). `~/.kube/config` has no h-cloud context.

- In zsh, `kubectl`, `flux`, `helm`, `helmfile`, `talosctl` and `k9s` are wrapped and authenticate on their own. Just run them.
- If a call prints "h-cloud: no cluster credentials" or falls back to `localhost:8080`, authenticate in the same command: `eval "$(~/Dev/h-cloud/scripts/cluster-auth.sh env)" && kubectl …`. Every tool call is a fresh shell, so the exports don't carry over.
- If the script fails because the vault is locked, ask the user to run `~/.config/env/bin/vault-unlock`. Don't look for the age key or a kubeconfig elsewhere, and don't ask for one.
- Never print, copy or commit the kubeconfig, talosconfig, age key or Secret values (`get secret -o yaml`, `.data`).
- Read freely: `get`, `describe`, `logs`, `events`, `flux get`. Changes go through Git in `~/Dev/h-cloud`: Flux applies them on its interval and Stakater Reloader restarts pods whose ConfigMaps or Secrets changed, so wait for that instead of running `flux reconcile` or restarting pods. Mutate the cluster directly (`apply`, `edit`, `delete`, `scale`, `rollout restart`, `exec`) only when the user asks.

# Vault secrets: vault-get and vault-env

Secrets come from the user's Bitwarden vault through the wrappers in `~/.config/env/bin/`, never from `bw` or `rbw` directly. They pick the backend (bw through the Bitwarden desktop app on Linux, rbw on macOS), unlock once per session and cache the key in `$XDG_RUNTIME_DIR/vault`.

Agents read the agents' account, not the user's: `agent-run` sets `VAULT_ACCOUNT=agent`, which unlocks the local-agents account without a prompt. It sees only the `agents` organization's collections (`agents/common`, `agents/hass`, `agents/test-logins`); anything else is not there by design.

- Prefer `~/.config/env/bin/vault-env --pairs <item> <VAR> [<item> <VAR> …] -- <tool> [args]`: the secret exists only in that one process. For a profile from `~/.config/env/secrets/<profile>.envmap`: `vault-env <profile> -- <tool>`. Pass the bare tool name, not `command <tool>`.
- For a single value: `~/.config/env/bin/vault-get [--field password|username|notes] <item | folder/item>`. Use it inline (`FOO=$(~/.config/env/bin/vault-get item) tool`), never echo, log or store the value.
- Both may open one unlock prompt from the Bitwarden desktop app; that is expected. `vault-unlock --check` tests the state without prompting.
- If a call exits 2 ("no terminal or display"), says an unlock was cancelled, or says the vault is locked, stop and ask the user to run `~/.config/env/bin/vault-unlock`. Don't retry in a loop, and don't look for the secret elsewhere or ask the user to paste it.
- Never run raw `bw`: without `BITWARDEN_DESKTOP_PROXY_PATH=/nonexistent/…` and `--nointeraction` it hangs (desktop proxy, hidden password prompt). The wrappers handle both.
- Read only: don't create or edit vault items; the user does that in the web vault.
- No sops and no age key: don't encrypt or decrypt SOPS files, and don't unset `VAULT_ACCOUNT` or read `$XDG_RUNTIME_DIR/vault` or `~/.local/state/agent-vault` to reach the user's vault. Prepare the file in cleartext outside any repository (e.g. `/tmp`), tell the user its path and which file it replaces, and let them encrypt or decrypt it.
- A secret the agents' account lacks: name the item the user should add to the agents collection; don't ask for its value.
- Never print, copy, commit or write secret values to the knowledge vault, notes or logs.
