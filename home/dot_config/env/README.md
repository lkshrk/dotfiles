# env

Shell-neutral environment layout for exported env, PATH, and secret injection.

## Agent launcher

Every AI agent CLI starts through `bin/agent-run <client>`:

| Command | Client | Secret profile | Notes |
|---|---|---|---|
| `claude`, `cc`, `cc-sb` | `claude` | `secrets/claude.envmap` | Claude Code through LiteLLM |
| `claude_hass`, `cc-hass` | `claude-hass` | `secrets/claude-hass.envmap` | Home Assistant gateway key |
| `claude_sub`, `ccs` | `claude-sub` | `secrets/claude-sub.envmap` | Anthropic subscription, no gateway |
| `codex`, `cx`, `cx-sb` | `codex` | `secrets/codex.envmap` | |
| `opencode`, `oc`, `oc-sb` | `opencode` | `secrets/opencode.envmap` | `opencode` via `~/.local/bin/opencode` |

On Linux, `claude`, `cc`, `codex`, `cx`, and `oc` skip the bubblewrap sandbox; `cc-sb`, `cx-sb`, and `oc-sb` explicitly enable it. They all retain the launcher's client profiles and credentials. The other names (`claude-hass`, `ccs`) stay sandboxed. On macOS all of them run without bubblewrap.

For each launch `agent-run`:

0. on Linux with a systemd user manager, re-runs itself in a scope under
   `agents.slice` with `MemoryMax=${AGENT_MEMORY_MAX:-16G}`; at the limit the
   kernel kills one process, preferring what the agent started: `~/.zshenv`
   raises `oom_score_adj` for its zsh shells at once, and unsandboxed a watcher
   raises it for every other process in the scope within 5 seconds.
   systemd-oomd still ends a whole session under sustained memory pressure, and
   `agent_run` then restores the terminal. When a session ends,
   `bin/agent-kill-report` names every process the limits killed, its size and
   the limit it hit. `AGENT_SCOPE=0` turns the scope off;
1. points the Claude clients at `LITELLM_BASE_URL` (default
   `https://api.ai.h-cloud.lan`); `claude-sub` clears every gateway variable;
2. sets `NODE_EXTRA_CA_CERTS` to the LAN CA when one is readable
   (`LAN_CA_PATH` first) and the caller has not set it;
3. exports `VAULT_ACCOUNT=agent` unless the caller set it, so the agent and
   everything it starts read the agents' vault account, never the owner's;
4. loads the client's envmap through `vault-env`; a secret the vault cannot
   provide is skipped, not fatal. Variables already set in the caller win;
5. without `LITELLM_API`, falls back to `bin/local-agents-token` (an injected
   `LITELLM_API_KEY`, the private token file, or the vault item), and exports
   the key as both `LITELLM_API` and `LITELLM_API_KEY`;
6. refuses to start Claude without `ANTHROPIC_AUTH_TOKEN`, or OpenCode without
   the gateway key;
7. finds the first `<client>` binary on `PATH` that is not `agent-run` itself
   (override with `CLAUDE_BIN`, `CODEX_BIN`, `OPENCODE_BIN`);
8. starts it through `bin/agent-sandbox` when `sandbox/<binary>.paths` exists
   (`claude.paths` for the Claude clients, `codex.paths`, `opencode.paths`), so the secrets above are
   loaded outside it. bubblewrap gives the client a mount namespace with the
   system directories read-only and only the home and runtime paths the file
   lists; `~/` is `$HOME`, `%r/` is `$XDG_RUNTIME_DIR`:
   - `rw` and `ro` bind the path;
   - `private` puts an empty agent-only directory there and `copy` one seeded
     once from the owner's directory (both under
     `~/.local/state/agent-sandbox/private`), for paths the owner's shell
     loads code from; delete a copy to seed it again;
   - `setenv NAME VALUE` and `unsetenv NAME` change the client's environment;
   - `wayland` passes the compositor socket and `WAYLAND_DISPLAY` in. Only
     `claude.paths` has it, so Ctrl+V can paste an image. It is an accepted
     risk: on Hyprland the socket also lets the client read the clipboard,
     capture the screen and type into other windows.

   `sandbox/<binary>.local.paths`, when present, is read after the shipped
   list with the same lines. chezmoi does not manage it: it is the place for
   a path one machine or one task needs. It takes effect at the next launch
   (`claude -c` resumes the conversation), and the sandbox sees it read-only,
   so an agent cannot extend its own list.

   The rest of `$HOME` is an empty read-only tmpfs, `/run` and `/tmp` are
   empty except `/tmp/agent` (shared with the host, for handing files over),
   other processes are not visible, and the desktop (unless the file has a
   `wayland` line), SSH agent and vault session variables are removed. The work directory must lie under an `rw`
   or `private` path. A client without a file runs unsandboxed. With a file,
   a missing `bwrap`, another vault account or an unlisted work directory
   stops the launch; `AGENT_SANDBOX=0` skips the sandbox with a warning. macOS
   has no sandbox by decision: clients start unsandboxed there.
   `xdg-open` and `BROWSER` are `bin/agent-sandbox-open`, which prints the link
   and fails: a browser can't start without the profile and the session bus.

   A sandboxed agent that needs a command run outside writes it to
   `/tmp/agent/do/request.sh`; `agent-do` in a terminal outside shows it,
   runs it after a yes and saves the output for the agent.

   Unsandboxed sessions on Linux get their own `TMPDIR`, `~/.cache/agent/s.*`,
   deleted once the session's last process has ended; Node's compile cache in it
   is shared. `user-tmpfiles.d/agent-tmp.conf` cleans the rest: `/tmp/agent`
   after 24 hours, `~/.cache/agent` after 7 days. Claude's `disk-guard` hook warns
   below 60 GB free or with `/tmp` 60% full, and refuses builds and big downloads
   below 25 GB (`AGENT_DISK_WARN_GB`, `AGENT_TMP_WARN_PCT`, `AGENT_DISK_BLOCK_GB`).

`claude` and `codex` are shell functions (`functions/agents`, loaded by
`profile.sh`) because Claude's own installer owns `~/.local/bin/claude`. OpenCode
is reached through a symlink, so launches outside zsh get their secrets too:

```sh
ln -sf ~/.config/env/bin/agent-run ~/.local/bin/opencode
```

Add a client by giving it a row in the client table in `bin/agent-run` and
a `secrets/<client>.envmap`. After changing an envmap, restart the client's
background service, which keeps the environment it started with:
`agent-run codex app-server daemon restart` for Codex; OpenCode's service is
described below.

`~/.claude/settings.json` is shared with Claude Code, so chezmoi merges
into it (`home/dot_claude/modify_settings.json`) from
`home/.chezmoitemplates/claude-settings.json`: `replace` keys (auto mode rules,
attribution, status line, `env`) are overwritten, `permissions` rules and
`hooks` entries are added when missing, and `defaults` are set only when the key
is absent. `remove` lists retired keys and allow rules to take out. Plugins and
everything else stay as found. Remove a retired hook, ask or deny rule from the
live file by hand.

Inside the sandbox `agent-run` starts Codex with `--sandbox danger-full-access`:
its own sandbox would only nest inside ours. Approvals stay as configured.

Codex uses the LiteLLM Responses provider with its existing Astra default.
Its native token command calls `bin/local-agents-token`.

`agents/sync.py` writes Claude's and Codex's MCP servers from
`home/.chezmoidata/agents.yaml`; OpenCode's are in its config template. The `litellm-tools` gateway exposes
Linear, Context7, and SearXNG. Every client gets the `x-litellm-api-key` header
as the reference `${LITELLM_API}`, never the value: `agent-run` supplies it
from the client's envmap in `secrets/`. Skill sources are documented under
[Agent skills](../../../../README.md#agent-skills).

OpenCode has no subscription escape hatch: OpenCode holds no subscription credentials here, and the tracked
config allows only the `local-agents` provider.

OpenCode merges every global config document instead of replacing one with
another. Dotfiles own `opencode.jsonc` and `instructions/gateway-tools.md`.
`opencode.jsonc` declares `local-agents` against `https://api.ai.h-cloud.lan/v1`:
Claude models use `@opencode/ai/providers/anthropic`, GPT models
`openai/responses`, and the rest `openai-compatible` chat. The default is
`local-agents/anthropic/claude-sonnet#high` and session titles use
`local-agents/anthropic/claude-sonnet`. A
`policies` block denies every other provider. OpenCode does not discover
gateway models: add one to `home/.chezmoidata/models.yaml` (gateway id, family
and the limits from LiteLLM's `/model/info`) and chezmoi renders it into
OpenCode and Zed; `tests/gateway-models.sh` checks they agree.

It also declares the `github` and `litellm-tools` MCP servers, the latter with the header
`x-litellm-api-key: {env:LITELLM_API}`: a reference `agent-run` fills at launch. Global instructions come from
`instructions/gateway-tools.md` plus the shared
`~/.claude/rules/h-cloud-kubectl.md`; no `AGENTS.md` is tracked.

OpenCode v2 runs one background service that every client attaches to, and it
inherits the environment of whichever client starts it. Credentials resolve in
that service, so a service started outside the wrapper (or before the wrapper
existed) fails gateway authentication. Restart it with
`opencode service stop && opencode service start` (the `opencode` symlink runs
both through `agent-run`), or pass `--standalone` for a private server.

chezmoi writes this directory from `home/dot_config/env` in the dotfiles repo
to `~/.config/env`. Its tests live in the repo's `tests/` and run against
`scripts/render-home.sh <host>` output, because the source uses chezmoi names
such as `executable_agent-run`.

## Layers

- `profile.sh`: POSIX-safe entrypoint for exported base env and PATH.
- `lib/path.sh`: POSIX-safe path helpers.
- `lib/dev-cache.sh`: points package-manager and build-tool caches (Go, npm,
  pnpm, Deno, uv, pip, Poetry and its virtualenvs, golangci-lint,
  Playwright, Helm, CPM.cmake, ccache, sccache) at `DEV_CACHE_HOME`
  (`~/.cache/dev`). On Linux that directory is its own Btrfs subvolume
  (`btrfs subvolume create ~/.cache/dev`), so no snapshot includes it.
  `~/.cargo` is a symlink to `~/.cache/dev/cargo`, because rustup expects
  that path. Cargo's `build-dir` puts intermediates in
  `~/.cargo/build/<workspace hash>`; `target/` keeps only final artifacts.
  On Linux, `/var/lib/docker` and `/var/lib/containerd` are mounted from the
  top-level subvolumes `@docker` and `@containerd` (`/etc/fstab`, like `@pkg`),
  so snapper snapshots and rollbacks of `@` leave them alone.
- `bin/dev-clean`: manual cleanup, dry run unless `--apply`. Clears tool caches
  with each tool's own command plus Docker build cache and unused images;
  removes git-ignored caches in repositories under `~/Dev`; in each Cargo
  build dir and `target/` keeps only the most recently built profile (newest
  `.fingerprint`, or for artifact-only `target/` dirs the newest profile
  directory), drops that profile's `incremental/`, and skips any profile whose
  lock a running build holds; `git worktree prune` runs only with `--apply`
  (a dry run lists what it would prune); removes clean,
  unlocked worktrees merged (or squash-merged) into the default branch, unless
  a process runs inside one or it has no commits and is under two days old.
  Branches are kept.
- `os/<name>.sh`: OS-specific env and PATH facts.
- `machine/<name>.sh`: machine-specific env and PATH facts.
- `bin/vault-env`: shell-neutral secret injection wrapper for agents, zsh
  wrappers, and one-off commands. On Linux it reads the vault with `bw` (one
  `bw list` per run), elsewhere with rbw.
- `bin/vault-unlock`: one unlock for every caller. On Linux `bw unlock` goes
  through the Bitwarden desktop app (polkit prompt) and the session key is kept
  in `$XDG_RUNTIME_DIR/vault/bw-session` (0600); `--check`, `--session`,
  `--lock`. rbw where `bw` is missing.
- `lib/vault-account.sh`: `VAULT_ACCOUNT=agent` switches `vault-unlock`,
  `vault-env` and `vault-get` to the agents' account (local-agents, which sees
  only the `agents` organization's collections). Its bw data lives in
  `~/.local/state/agent-vault/bw`, its session in
  `$XDG_RUNTIME_DIR/agent-vault/`, and it unlocks without a prompt from
  `~/.local/state/agent-vault/password` (0600, placed by hand). Log it in once:
  `BITWARDENCLI_APPDATA_DIR=~/.local/state/agent-vault/bw bw login local-agents@h-cloud.io`.
- `bin/vault-get`: prints one item's password, username or notes.
- `bin/vault-set`: stores stdin as the password of one login item, creating it if
  needed. Owner's account and `bw` only; refuses items shared with an organization.
- `lib/vault.sh`: the `bw` item lookup `vault-env` and `vault-get` share.
- `bin/vault-ssh-pubkeys`: writes fingerprint-named public-key selectors for
  the vault's SSH agent to `~/.ssh/vault` (the `IdentityFile`s in `~/.ssh/config`).
- `lib/ssh-agent-sock.sh`: where the vault's SSH agent listens: the Bitwarden
  desktop app's `~/.bitwarden-ssh-agent.sock` on Linux, rbw's socket on macOS.
- `secrets/*.envmap`: vault item to environment variable mappings by consumer.
  An item written as `<folder>/<name>` only matches in that folder, for names
  that exist in more than one folder.
- `tests/env-smoke.sh`: shell-mode checks on macOS (runs `env-linux-smoke.sh`
  on Linux).
- `tests/env-linux-smoke.sh`: clean Linux env checks with a fake HOME and mise
  shims, and desktop-app and rbw agent socket coverage.
- `tests/agent-run-smoke.sh`: every agent client's profile, gateway fallback,
  isolation, CA, binary lookup and the sandbox wrap, with a fake rbw and bwrap.
- `tests/agent-sandbox-probe.sh`: run inside the sandbox (`bin/agent-sandbox
  sandbox/claude.paths sh tests/agent-sandbox-probe.sh`) to check what the
  agent can and cannot reach; `--expect-open` describes the unsandboxed state.
- `tests/vault-unlock.sh`, `tests/vault-env.sh`: both backends with a fake
  `bw` and rbw.
- `tests/opencode-config-smoke.sh`: the tracked OpenCode provider/MCP config.
- `tests/claude-settings.sh`: the merge into `~/.claude/settings.json`.

## Shell layout

- `~/.config/zsh` (`home/dot_config/zsh`): generic interactive zsh modules.
- `~/.config/zsh/macos/`: macOS-only interactive modules (Homebrew-backed
  lazy tool loaders and functions), sourced by `.zshrc` only on darwin.
- `zshenv` sources `profile.sh` directly (covers every zsh shell, login
  included); there is no `zprofile`.

## Current Decisions

- No explicit npm path.
- zsh loads the same POSIX profile from `.zshenv`; login shells skip duplicate
  profile work through the profile load guard.
- Base env puts mise's shims right after `~/.local/bin`, so node, npm, npx,
  pnpm and the other mise tools resolve without `mise activate`. On Omarchy,
  node comes from its own mise layer; on macOS from the darwin block of
  `mise/conf.d/node.toml`.
- A project's `.nvmrc` (or `.node-version`) picks its node version through mise
  (`idiomatic_version_file_enable_tools = ["node"]`); no nvm, no shell hook.
- No Corepack wrapper. pnpm comes from mise; `PNPM_HOME/bin` holds
  pnpm-installed global commands.
- Homebrew environment policy is macOS-specific. `os/darwin.sh` resolves and
  exports `HOMEBREW_PREFIX`; zsh lazy tool modules consume that variable
  instead of hardcoding Homebrew install paths.
- Homebrew OpenJDK is interactive-lazy through zsh wrappers; base env does not
  export `JAVA_HOME` or prepend Java bins.
- `KUBECONFIG` is machine-specific, not macOS-specific.
- `SSH_AUTH_SOCK` preserves existing agents by default. macOS points launchd
  shells at the rbw socket path; Linux adopts a running vault agent (the
  Bitwarden desktop app's first, then rbw's), otherwise points sessions without
  an agent at `~/.bitwarden-ssh-agent.sock` when the desktop app is installed.
- Maestro is project-local via direnv `.envrc`, not global env.
- `~/.cargo/bin` is on PATH.
- `~/.local/bin` wins over package-manager binaries.
- direnv hooks load in every interactive zsh (`zsh/35-direnv.zsh`), not base env.
- Vault secret injection is profile-based: `vault-env <profile> -- <command>`.
