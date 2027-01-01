# dotfiles

Personal macOS and Omarchy config. chezmoi writes the dotfiles and runs every idempotent step as a chezmoi script; `setup.sh` only bootstraps a machine and does the steps that need a person.

## Setup

```sh
git clone https://github.com/lkshrk/dotfiles.git ~/Dev/dotfiles && ~/Dev/dotfiles/setup.sh
```

`setup.sh` works on macOS and Omarchy and is safe to rerun:

1. Gets the package manager and chezmoi: on macOS the Xcode Command Line Tools,
   Homebrew, then `brew install chezmoi mise`; on Omarchy `pacman -S chezmoi`
   through pkexec (Omarchy ships yay and mise).
2. Runs `chezmoi init --source <repo>` and `chezmoi apply`. Without
   `~/.config/chezmoi/chezmoi.toml` (a first run) it adds `--force`, so the
   repo's configs replace the fresh defaults without asking.
3. Logs the `bw` CLI in to the Bitwarden server once and unlocks the vault
   through the desktop app (`vault-unlock`); on macOS it configures rbw instead
   (email and server once, no lock timeout). On Omarchy it then clones the knowledge vault to `~/knowledge`
   and, on a machine without OBS scenes, applies `templates/obs/` with `obs-config`.
4. Runs `chezmoi apply` again for the steps that waited for the vault (LAN root
   CA, knowledge-sync agent) and, inside Hyprland, checks the config loads.

Everything else is a script in `home/.chezmoiscripts/`, gated by host group and
rerun by `chezmoi apply` when its inputs change:

| Script | Hosts | Does |
|---|---|---|
| `10-packages`, `20-mise`, `30-rust`, `40-agent-extras`, `50-agents` | per group | packages, mise tools, agents |
| `55-lan-ca` | personal | LAN root CA from the vault to `~/.local/share/certs/lan-ca.pem` once the vault is unlocked |
| `60-omarchy-system` | omarchy | `/etc` from `omarchy/` (keyd, fstab mounts, units, cloudflared, irqbalance, ufw, CA trust, keyd group, zsh login shell) in one pkexec call, only when something differs |
| `61-omarchy-apps` | omarchy | removes `omarchy/remove.*`, installs `omarchy/webapps`, Helium and File Roller as defaults |
| `62-omarchy-user` | omarchy | clones the Omarchy shell plugins if missing; Steam Proton prefixes off the NTFS library |
| `63-systemd-user` | omarchy | daemon-reload when a user unit changes; units are enabled by the `.wants` links chezmoi writes |
| `70-macos-defaults` | macOS | Finder and keyboard defaults |
| `71-sleep-on-lock`, `72-yabai-sudoers` | macos | builds and loads the sleep-on-lock agent; refreshes the yabai sudoers entry (prints the command when there is no terminal) |
| `73-knowledge-sync-agent` | personal Macs | loads the knowledge-sync LaunchAgent once `~/knowledge` exists |
| `80-lefthook` | dev | `lefthook install` in this repo |

Git hooks use Git's default repository-local directory. Do not set a global
`core.hooksPath`: Lefthook installs from different repositories would share and
overwrite that directory. Run `lefthook install` in each new clone that uses
Lefthook (or its normal package setup). Linked worktrees share their repository's hooks.

After setup, run:

```sh
claude doctor
```

## Omarchy

`towerr` runs [Omarchy](https://omarchy.org/) (Arch Linux + Hyprland). It has
the same role groups as `topaz` except `macos`, plus `omarchy`
(keyd, Hyprland and Omarchy shell config) and `audio`; see `home/.chezmoidata/hosts.yaml`.
The shell plugins `~/Dev/omarchy-stats` and `~/Dev/omarchy-quotatank`, and `~/Dev/omarchy-plugins` for
editing, are cloned if missing by `run_after_62-omarchy-user` (working copies, never pulled);
all other `lkshrk.*` plugins except Workspaces are linked from
[omarchy-plugins](https://github.com/lkshrk/omarchy-plugins), a chezmoi external;
the Stream Deck images are `create_` files, written once and then left to OpenDeck.

Omarchy owns most of `~/.config/hypr` and `~/.config/omarchy` and rewrites them
on refresh. chezmoi writes only the files the repo tracks (`bindings.lua`,
`rules.lua`, `shell.json`, `plugins/`, ...) and leaves the rest alone. After an
Omarchy update, the `check-dots-links` hook reports managed files that changed;
`chezmoi diff` shows them and `chezmoi re-add` takes a change into the repo.

`hass` and `ha-doorbell.service` read `HASS_SERVER=https://<host>` from
`~/.config/hass/server.env`. Write it by hand: this repository is public. Without
it the doorbell service doesn't start.
The service runs the doorbell plugin from omarchy-plugins with the settings in
`~/.config/omarchy/doorbell.json`, so don't enable `lkshrk.doorbell` as well: it
would ring twice.

### Audio

The `audio` group (one block in `home/.chezmoiignore`) holds the PipeWire and
mixer setup. Mic processing is the omavoice bar plugin (`~/Dev/omavoice`,
linked into `~/.config/omarchy/plugins`). The files sit where each program
reads them:

| File | Purpose |
|---|---|
| `pipewire/pipewire.conf.d/min-quantum.conf` | Graph quantum floor of 512 at 48 kHz (lower makes PipeWeaver xrun) |
| `wireplumber/wireplumber.conf.d/hide-devices.conf` | Turns off GPU and iGPU HDMI audio and the unused onboard ALC897; hides the RODE headphone jack |
| `wireplumber/wireplumber.conf.d/pipeweaver-no-restore.conf` | No mute restore for PipeWeaver nodes (avoids a mute/unmute loop) |
| `systemd/user/pipeweaver.service` (+ `graphical-session.target.wants` link) | Pipeweaver mixer daemon |
| `~/.local/bin/pipeweaver-app`, `pipeweaver.desktop` | Pipeweaver UI launcher |
| `~/.local/bin/mic-swap` | Stream Deck key: switches omavoice between the RODE and the Razer headset mic |

## Dotfiles (chezmoi)

chezmoi copies files from `home/` into `$HOME` (`.chezmoiroot`). No symlinks:
edits in `$HOME` don't change the repo until you take them back (`dotpush`).
Every tracked file is managed, including configs apps rewrite (OpenDeck,
Omarchy `shell.json`). Zed's `settings.json` is a `modify_` template: it keeps
the live file and replaces only the gateway URLs and model lists from
`home/.chezmoidata/models.yaml` (comments in the live file are dropped). For
an exception, rename the source file with a `create_` prefix (written once if
missing, then left to the app), or list the target in `home/.chezmoiignore`
(never touched).

```sh
chezmoi diff                # what apply would change
chezmoi apply               # write the repo's files into $HOME
chezmoi re-add [PATH]       # take edits made in $HOME back into the repo
chezmoi edit PATH           # edit the source of a managed file
chezmoi add PATH            # start managing a file
chezmoi status              # managed files that differ, either direction
```

- Hosts and their groups are listed in `home/.chezmoidata/hosts.yaml`. A
  group's files are skipped on hosts without it (`home/.chezmoiignore`).
- `work-ai` is the work Mac's agent tooling: Copilot CLI, opencode and rtk,
  with no managed agent config. `ai` is the personal setup.
- Host differences are `{{ if }}` blocks in the file's own template
  (`dot_config/git/config.tmpl`, `dot_zshrc.tmpl`); `home/.chezmoitemplates/`
  holds snippets the scripts share and the bases of modify templates (files
  an app rewrites): the Zed settings and the OpenDeck profiles, whose live
  toggle and mute state (`current_state`, `mute_profile_index`) survives an
  apply. `dotpush` saves profile edits and key icons made in OpenDeck through
  `scripts/opendeck-save.py`; run it before an apply, which resets unsaved
  edits. To apply a profile edited in the repo, quit OpenDeck first: it writes
  its own copy when it exits. `dotpush` skips the other modify templates.
- Source names follow chezmoi: `dot_config/` for `.config/`, `executable_`
  for scripts, `symlink_` for the few links that stay links.
- `scripts/render-home.sh <host>` writes a host's files into a temp directory;
  tests that need deployed names use it.
- zsh helpers: `dotsync` (`chezmoi update`), `dotcheck` (`chezmoi status`),
  `dottrack PATH` (`chezmoi add`), `dotpush [PATH]` (`chezmoi re-add` plus the OpenDeck profiles).

**Stow to chezmoi** (the two Macs still on the old links): pull, then
`scripts/migrate-to-chezmoi.sh --dry-run` shows the plan and
`scripts/migrate-to-chezmoi.sh` does it and verifies. It is safe to rerun.

`~/.bashrc` loads Omarchy's bash defaults when they exist, so interactive bash
behaves like a stock Omarchy shell. The git config's GitHub credential helper
(every host but the work Mac) finds `gh` on `PATH`; commit signing goes through
the vault's SSH agent: the Bitwarden desktop app's on Linux, rbw's on macOS.

## Packages and tools

Each role group in `home/.chezmoidata/hosts.yaml` can bring:

| Layer | File | Installed by |
|---|---|---|
| macOS packages | `packages/brew/<group>.Brewfile` | `brew bundle --no-upgrade` |
| Arch packages | `packages/arch/<group>.pacman`, `<group>.aur` | `pacman -S --needed` (pkexec), `yay -S --needed` |
| CLIs and runtimes | `home/dot_config/mise/conf.d/<group>.toml` | `mise install` |
| macOS-only mise tools | darwin block in `…/conf.d/<group>.toml.tmpl` | rendered only on macOS |

chezmoi runs `home/.chezmoiscripts/` on apply: the package and mise scripts rerun
whenever one of the host's lists changes; they only install what is missing.
Anything Omarchy ships (its package lists, or its own mise layer in
`/etc/mise/conf.d`) stays out of our lists, and so does whatever the OS or
Omarchy installer put on a host (`packages/installer/<host>.txt`, used only by
the drift check); `tests/package-lists.sh` checks both. oh-my-zsh, its plugins
and the tmux plugins are chezmoi git externals (`home/.chezmoiexternal.toml`),
cloned on first apply and pulled by `scripts/update.sh`.

```sh
scripts/update.sh           # upgrade packages, mise tools and dotfiles, then report drift
scripts/update.sh --check   # drift only: unlisted or missing packages, missing mise tools, dotfile changes
```

## Tests

Each file in `tests/` is standalone and runs against a rendered tree
(`scripts/render-home.sh`), with fake binaries where needed:

```sh
bash tests/render-hosts.sh     # every host's scripts render and pass bash -n and shellcheck
sh tests/env-smoke.sh          # .sh tests: sh or bash per shebang
python3 tests/local-agents-token.py
lua tests/hypr-wow-protection.lua # from the repo root
lefthook run pre-push          # everything below except the migration test
```

The `pre-push` hook runs all of them in parallel, a few seconds in total.
`tests/migrate-to-chezmoi.sh` clones the repo and runs the migration in a
throwaway `HOME`; it is slow, so run it by hand.

A test never skips itself: a missing tool is a failure, and a Linux-only feature is
limited with `only` in `lefthook.yml`. `tests/no-skips.py` enforces this and that
every test is registered. `scripts/run-test.py` runs each one, stops it after 90
seconds and fails it if it leaves processes behind, which would stall a push. `nvim-omarchy-theme` downloads pinned themes and plugins
(`scripts/nvim-test-fixtures.sh`) where they aren't installed.

GitHub Actions (`.github/workflows/ci.yml`) installs the tools, runs the `pre-push`
list on Ubuntu and fails if anything in its output was skipped. On macOS it runs
the agent setup tests, including the migration from APM, renders the Mac hosts with the real OS, runs `tests/macos-scripts.sh`
(bash 3.2, no bash-4 syntax, `zsh -n`) and `tests/brewfile-entries.sh` (every
Brewfile entry resolves with `brew info`; needs brew and network).

## Checks

The `agent-paths` pre-commit hook checks staged shared Claude/Codex JSON and TOML
configs for host-local paths (home directories, temporary directories, mounted
volumes, Homebrew installations and Windows drive paths) under `home/dot_claude/`
and `home/dot_codex/`. `$HOME`, `~` and shared system paths remain allowed.
Files in `home/.chezmoitemplates/` are outside this check.
Run `python3 scripts/check-agent-paths.py` to check the current index manually.

### Agent skills

Two files hold what dotfiles manage, and `50-agents` installs it when they change:

- `home/.chezmoidata/agents.yaml`: shared skills (repository, commit, names,
  clients) and the MCP servers of Claude and Codex.
- `agents/plugins/.claude-plugin/marketplace.json`: the local Claude
  marketplace `dotfiles`, with our own plugins and the pinned `useful-skills`.

chezmoi downloads the skill repositories to `~/.local/share/agent-skills`, and
`agents/sync.py` links each skill into `~/.claude/skills` (Claude) and
`~/.agents/skills` (Codex and OpenCode), installs and removes the plugins
through the `claude` CLI and writes the MCP servers. Removing an entry from a
file uninstalls it; an MCP server must also be named in `retired_mcp`, because
servers it doesn't know are left alone. In Codex's config only the connection
keys are written, so approvals and timeouts set there stay.

`scripts/update.sh --bump-agents` moves every pin to its upstream's `HEAD` and
prints a comparison link for each. Review them, run `chezmoi apply` and commit.

- `lkshrk/useful-skills` supplies the `linear-*`, `wow-*`, `upgrade-deps`,
  `project-tool-allowlist`, `ai-context-generator` and other personal skills:
  as a plugin for Claude, as plain skills for Codex and OpenCode.
- `Ar9av/obsidian-wiki` supplies the eight skills the knowledge vault's
  `AGENTS.md` allows (`llm-wiki`, `wiki-*`, `cross-linker`).
- `agents/plugins/wiki-hooks` is a Claude plugin with obsidian-wiki's PreCompact
  hook, changed to point at `~/knowledge` instead of `/wiki-capture`. The other
  obsidian-wiki hooks (session recap, Stop capture, prompt recall) are left out.
  Claude reads it and `peon-hooks` straight from this checkout.
- Codex gets the superpowers skills from its own `superpowers@openai-curated`
  plugin.
- `40-agent-extras` installs every other Claude plugin from its own marketplace,
  and Claude keeps them up to date. Anthropic's and OpenAI's update themselves;
  for `superpowers`, `harness` and `context-mode` run
  `claude plugin marketplace update` and `claude plugin update <plugin>`.

OpenCode's MCP servers (`github`, `litellm-tools`) are in
`home/dot_config/opencode/opencode.jsonc.tmpl`. Secrets are references in every
client (`${LITELLM_API}`, `{env:LITELLM_API}` for OpenCode), never values;
`agent-run` supplies them at launch. See [env](home/dot_config/env/README.md)
for the wrapper and provider layout.

Polly's `investigate`, `cross-review`, and `fanout` bundle is not deployed here:
it requires the Omnigent server's orchestration tools.

## Layout

```text
setup.sh                  # bootstrap for macOS and Omarchy
omarchy/                  # inputs of the Omarchy chezmoi scripts, installed outside $HOME
  keyd/                   # Mac keymap per keyboard, installed to /etc/keyd
  systemd/, fstab.mounts  # STUFF and NAS mounts, cloudflared drop-in
  default/irqbalance      # /etc/default/irqbalance
  webapps                 # web apps, each its own Helium instance
  remove.packages         # Omarchy preinstalls to remove
  remove.webapps          # Omarchy web apps to remove
macos/                    # inputs of the macOS chezmoi scripts: sleep-on-lock.swift
templates/obs/            # OBS scenes, applied by obs-config
scripts/                  # update.sh, render-home.sh, migrate-to-chezmoi.sh, check-agent-paths.py
tests/                    # standalone tests; pre-push runs them (see Tests)
types/                    # Lua type stubs for the Hammerspoon and Omarchy configs
agents/                   # sync.py and the local Claude marketplace (plugins/) with our own plugins
.chezmoiroot              # "home": chezmoi's source state
home/                     # files chezmoi writes into $HOME
  .chezmoidata/hosts.yaml # hosts and their groups
  .chezmoiignore          # skips a group's files on hosts without it
  .chezmoitemplates/      # shared snippets, Zed and OpenDeck bases for modify_ templates
  dot_config/hypr/        # Hyprland bindings, rules, input, look and feel
  dot_config/omarchy/     # Omarchy shell.json and custom shell plugins
  dot_config/yabai/       # yabai config and scripts
  ...
packages/                 # Brewfiles and pacman/AUR lists per role group
```

## Licence

[MIT](LICENSE). Product icons and logos are not covered; they belong to their owners.
