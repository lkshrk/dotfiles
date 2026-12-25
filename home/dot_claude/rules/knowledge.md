---
description: Shared knowledge vault (~/knowledge) and code graph — read before working in a repository, record durable lessons after
globs: **/*
---

# Knowledge vault and code graph

`~/knowledge` is the shared knowledge vault (git repository `lkshrk/knowledge`, Obsidian vault) for every repository under `~/Dev`. Its `AGENTS.md` is the schema; follow it when writing.

Clone a repository you'll commit to, fork, open a PR on or write vault pages about into `~/Dev/<name>`: the vault keys pages by that directory name and lints `paths` against that checkout. Throwaway or untrusted downloads (AUR build checkouts, one-off source fetches, extracted archives) go in a fresh `mktemp -d` directory, never in `~/Dev`.

## Before working in a repository

- `~/knowledge/scripts/sync.sh` once per session (a SessionStart hook usually does it already). Exit 1 means uncommitted changes, 2 a rebase conflict: resolve before relying on the vault. Offline (exit 3) is fine.
- Read `~/knowledge/projects/<repo>/<repo>.md` (`<repo>` = directory name under `~/Dev`; no such page: the one `grep -rl '^checkout: <directory>$' ~/knowledge/projects` finds), then the pages it links whose `paths` overlap the files you will touch. Check `pitfalls/` before changing code in an area that has one.
- Cross-repository knowledge lives in `~/knowledge/{decisions,patterns,pitfalls,runbooks,components,references}/`; search `~/knowledge/index.md` for it.
- For structure (definitions, callers, impact, outlines) use the code graph (codebase-memory MCP) before grepping whole files; grep for strings, config and non-code files.

## After learning something durable

Durable = a root cause, a trap, a decision with its reason, a working procedure, or a correction from the user about the repository — something a future session would otherwise rediscover. Not: one-off typos, session status, anything already in the repository's own docs.

1. Save the evidence as `~/knowledge/raw/sessions/<YYYY-MM-DD>-<repo>-<slug>.md` (what happened, error text, fix, commit or file references).
2. Edit the matching page (or add one) under `projects/<repo>/<category>/` per the vault's `AGENTS.md`: frontmatter with `repo`, `paths`, `sources`, `lifecycle: draft`; link it from the project overview.
3. `cd ~/knowledge && obsidian-wiki memory sync INGEST source=<raw path> project=<repo> --vault "$PWD" && git add <raw path> <pages you wrote or edited> index.md log.md hot.md && git commit -m "ingest: <repo> <slug>" && scripts/sync.sh` — straight to `main`; the vault's hooks run the lints and secret scan, and `sync.sh` rebases and pushes. Stage only your own files (including the project overview if you linked from it): other sessions write to the vault at the same time, and `git add -A` would commit their unfinished work under your message.

Never put secrets, tokens, private hostnames or personal data in the vault. How the user likes to work stays in Claude's own memory, not in the vault.
