local M = {}

-- A list is one key stepping through several apps.
M.appHotkeys = {
  a = "ChatGPT",
  b = "Microsoft Edge",
  c = "Microsoft Teams",
  d = "Microsoft Outlook",
  e = "Zed",
  n = "Obsidian",
  o = "Microsoft Outlook",
  r = "Finder",
  s = { "Signal", "Telegram" },
  t = "Ghostty",
  v = "Helium",
}

M.toggleApp = { key = "/", app = "Bitwarden" }

return M
