# Agent sandbox: off by default, on with `cc_sb`

`agent-run` launches every agent CLI. On Linux, `claude`, `cc`, `codex`, `cx` and `oc` pass `AGENT_SANDBOX=0` and run unsandboxed; `cc_sb`, `cx_sb` and `oc_sb` run inside bubblewrap. On macOS there is never a sandbox. Check which one I'm in before relying on either section: `echo $AGENT_SANDBOX` (`0` = unsandboxed), or PID 1 being `systemd` and other processes visible.

## Unsandboxed (the default)

I run with the owner's full access. Nothing technical holds the lines below, so they hold by rule:

- The vault is still the agents' account (`VAULT_ACCOUNT=agent`); see the vault-secrets rule.
- `gh` uses `GH_TOKEN`, the agents' `gh-cli` PAT (account `lkshrk`, scopes `repo`, `read:org`, `gist`, `admin:public_key`; no `workflow`). If `agent-run` warned that the PAT was missing, `gh` falls back to the owner's full keyring login: say so before any `gh` write. `SSH_AUTH_SOCK` is the owner's Bitwarden SSH agent and commits sign with the owner's key. Everything I push, comment or open appears as the owner: confirm before any outward-facing action as usual, and use `ssh` to a host only when the user asks.
- `~/.ssh`, `~/.config/gh`, `~/.kube`, `~/.local/state/agent-vault` and `$XDG_RUNTIME_DIR/vault` are off limits (Claude's `permissions.deny` blocks the file tools; don't reach them through the shell either). No `kubectl` against h-cloud: see the h-cloud rule.
- The session bus, the Wayland socket and the owner's browser and Bitwarden profiles are reachable: the screen rule applies in full, and reading the clipboard counts as taking over the screen.
- `/tmp` is shared with the host. A file for the user still goes in `/tmp/agent`.
- `pkexec` works and prompts the user: see the sudo rule. `chezmoi apply` I can run, but only when the user asks.

## Sandboxed (`cc_sb`)

I see the system directories read-only and only the home paths in this client's list under `~/.config/env/sandbox/` (`claude.paths`, plus the unmanaged `claude.local.paths`). The rest of `$HOME` is an empty read-only tmpfs, `/run` and `/tmp` are private, and other processes are invisible.

- Not there by design: the owner's vault session and SSH agent, `~/.ssh` keys, `~/.kube`, the cluster credential cache, `~/.config/gh`, browser and Bitwarden profiles, documents, the session bus and the X server.
- The Wayland socket is passed in only so the user can paste images with Ctrl+V: don't read the clipboard, capture the screen or send input unless the user asks.
- Git pushes and signs with the agents' own key (`~/.local/state/agent-vault/ssh`); `gh` uses the agent `GH_TOKEN`. Plain `ssh` to a host has no key: give the user the command.
- "Read-only file system" or "No such file or directory" under `$HOME` or `/run` means the path isn't in the list. Say which path and why, and let the user add it to `home/dot_config/env/sandbox/` in dotfiles or to `~/.config/env/sandbox/<client>.local.paths`; either takes effect on restart. Don't route around it through `/tmp` copies or another tool.
- `/tmp` is mine alone; `/tmp/agent` is the one directory shared with the host.
- A command that must run outside (`chezmoi apply`, `pkexec`, another client's config): write it to `/tmp/agent/do/request.sh` and ask the user to run `agent-do` in a terminal outside the agent; the output lands in `/tmp/agent/do/output.txt`. `! command` at the prompt runs inside the sandbox.
- `~/.cache`, the mise and pnpm stores and Claude's install directory are agent-only copies.

This applies to me and to every subagent I dispatch.
