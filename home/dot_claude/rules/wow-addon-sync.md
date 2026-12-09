# WoW addon development: routine deployment

When working on a WoW addon, the user grants standing authorization to sync that addon's own development files, including version and TOC files, into its corresponding addon directories under:

- `/mnt/stuff/Games/World of Warcraft/_forever_/Interface/AddOns/`
- `/mnt/stuff/Games/World of Warcraft/_retail_/Interface/AddOns/`

Use the installed `wow-addon-sync` command for deployment, with the edition appropriate to the addon. `wow-addon-sync forever --source ./BattleBuddy` is an example; use `retail` for Retail, `--changed-only` to copy only new or content-changed files during routine development, and `--dry-run` to preview. Use `--file <relative-path>` (repeatable) to sync only specific files within the addon. The source must be the packaged addon directory containing its matching TOC, not necessarily the repository root. The host's `WOW_ROOT` environment variable configures the installation location. Creating and updating its files is routine development work and does not require a separate conversational confirmation for each sync. Verify the source and destination before copying. This does not authorize removing unrelated addons, modifying WTF or SavedVariables, or changing other game files. Existing tool permissions and sandbox restrictions still apply.
