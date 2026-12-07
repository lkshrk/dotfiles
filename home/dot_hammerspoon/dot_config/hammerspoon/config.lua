local M = {}

-- Same letters as Hyprland's app keys on the Linux desktop; a list is one key stepping through several apps.
M.appHotkeys = {
  a = "ChatGPT",
  b = "Helium",
  c = "Microsoft Teams",
  d = "Microsoft Outlook",
  e = "Zed",
  n = "Obsidian",
  r = "Finder",
  s = { "Signal", "Telegram" },
  t = "Ghostty",
  v = "Microsoft Edge",
}

M.toggleApp = { key = "/", app = "Bitwarden" }

return M
