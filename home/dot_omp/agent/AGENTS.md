# Gateway tools

- Use the `litellm-tools` MCP gateway for Linear, Context7, and SearXNG. Do not install duplicate connections to those services.
- For Linear workflows, read the matching installed Linear skill and use the gateway's Linear tools. Keep mutations within the user's requested scope; tool availability is not authorization.
- For library/API documentation, use Context7: resolve the library ID first unless an exact ID is supplied, then query documentation matching the project's installed version. Do not assume a version is supported when the result does not identify it.
- Prefer the gateway's SearXNG tools for general web research and readable URL fetching. Cite sources. If unavailable, use the built-in web tools and state the limitation when relevant.
- Keep Context Mode local for large-output processing and indexed retrieval; it complements the gateway rather than replacing it.
- Gateway authentication comes from the `LITELLM_API` environment variable set by the launcher. Never print it or store it in configuration, logs, or notes.

# h-cloud cluster: through the MCP servers, not kubectl

Agents have no cluster credentials: `cluster-auth.sh` needs the user's age key, which the agents' vault account doesn't hold. Read the cluster through the `litellm-tools` MCP servers instead; don't run `kubectl`, `flux`, `helm`, `talosctl` or `k9s` against h-cloud, and don't look for a kubeconfig, talosconfig or age key.

- `flux-*`: Kubernetes and Flux reads, all namespaces: `get_kubernetes_resources`, `get_kubernetes_logs`, `get_kubernetes_events`, `trace_kubernetes_resource`, `get_flux_instance`, `diff_kubernetes_manifest`, `get_kubernetes_metrics`.
- `prometheus-*` for metrics, alerts and rules; `victorialogs-*` for logs past the pod's lifetime; `talos-*` for node state (`talos_get`, `talos_logs`, `talos_dmesg`).
- `flux_write-*` (reconcile, suspend, resume): only when the user asks, or as a sweep's health gate after a merge.
- `kube_debug-*` (`pods_exec`, `pods_delete`, `resources_scale`, `resources_create_or_update` for a restart annotation or a Job, `resources_delete` for a Job): for debugging when reads aren't enough. Say why before the call, batch commands into one exec (`sh -c '…'`), and never run a command that prints a pod's environment or Secret values. Its ClusterRole `agent-debug` covers pods, Deployments, StatefulSets, DaemonSets and Jobs only. This client has no per-tool prompt for them, so this rule is the only guard.
- Never print or copy Secret values.
- Changes go through Git in `~/Dev/h-cloud`: Flux applies them on its interval and Stakater Reloader restarts pods whose ConfigMaps or Secrets changed, so wait for that. Anything the MCP servers can't do (`apply`, port-forward, deleting a PVC, database cluster, CRD or namespace, Talos changes) goes to the user as the exact command.
- If those tools are missing from the session, say so and stop; the user restarts the session or checks the gateway key.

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
