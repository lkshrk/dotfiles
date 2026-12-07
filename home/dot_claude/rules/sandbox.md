# Agent sandbox: what is missing is missing on purpose

`agent-run` starts me inside a bubblewrap sandbox. I see the system directories read-only and only the home paths in this client's list under `~/.config/env/sandbox/` (`claude.paths`, `codex.paths`, `opencode.paths`). The rest of `$HOME` is an empty read-only tmpfs, `/run` and `/tmp` are private, and other processes are invisible. This is Linux only: on macOS there is no sandbox and I run with the owner's full access, so the rest of this file does not apply there.

- Not there by design: the user's vault session and SSH agent, `~/.ssh` keys, `~/.kube`, the cluster credential cache, `~/.config/gh`, browser and Bitwarden profiles, documents, the session bus and the X server.
- Claude's list passes the Wayland socket in (`wayland` line) so the user can paste images with Ctrl+V; Codex and OpenCode have none. It is there for that paste only: don't read the clipboard, capture the screen or send input with it unless the user asks, and then the screen rule applies.
- Git pushes and signs with the agents' own key (`~/.local/state/agent-vault/ssh`); `gh` uses `GH_TOKEN`. Plain `ssh` to a host has no key: give the user the command.
- "Read-only file system" or "No such file or directory" under `$HOME` or `/run` means the path isn't in the list. Say which path the tool needs and why, and let the user add it: to that list under `home/dot_config/env/sandbox/` in dotfiles when every machine needs it, or to `~/.config/env/sandbox/<client>.local.paths` (same lines, not managed by chezmoi) for one machine or one task. Either takes effect when the user restarts the agent. Don't route around it through `/tmp` copies or another tool.
- `/tmp` is mine alone: a file for the user (a cleartext secret file to encrypt, a report) goes in `/tmp/agent`, the one directory shared with the host, and a file from the user arrives there.
- A command that must run outside (`chezmoi apply`, another client's config, `pkexec`): write it to `/tmp/agent/do/request.sh` and ask the user to run `agent-do` in a terminal outside the agent. It shows the command, runs it after a yes and leaves the output and `exit=<status>` in `/tmp/agent/do/output.txt`. `! command` at the prompt runs inside the sandbox, so it is no way out.
- `~/.cache`, the mise and pnpm stores and Claude's install directory are agent-only copies: what I install or cache there the user's own shell doesn't see.
- `chezmoi apply` writes outside the list: hand it to the user.
- `pkexec` can't gain root in here, and the desktop is reachable only as far as the screen rule says; see the sudo and screen rules.

This applies to me and to every subagent I dispatch.
