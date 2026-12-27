# Throwaway files: two places, both cleaned automatically

- Small files: `/tmp/agent` (`/tmp` is RAM, 10 GB in all). On Linux anything untouched for 24 hours is deleted.
- Big files (over about 500 MB: downloads, extracted archives, build trees, experiment data): a folder named after the task in `~/.cache/agent/`. On Linux anything untouched for 7 days is deleted.
- Never create another folder directly under `~/.cache` or `$HOME` for throwaway data: nothing cleans it.
- Keep nothing there that is still needed later: results go into the repository, the issue or the knowledge vault.

Before a download, build or data job that may write more than 5 GB, estimate its size and check `df -h ~`. If it would leave less than 60 GB free, ask first.

When the task is done, delete your own throwaway files, containers, images and volumes. Look at anything you didn't create and ask before deleting it.

The `disk-guard` hook warns Claude below 60 GB free and refuses builds and big downloads below 25 GB. Free space or tell the user; don't work around it.

This applies to me and to every subagent I dispatch.
