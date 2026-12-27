-- Which monitor owns which workspace, and where apps live; data only.
local C = {}

C.main = "desc:Samsung Electric Company Odyssey G80SH HNBL500080"
C.top = "desc:Samsung Electric Company Odyssey G60SD HNAX800191"
C.side = "desc:Samsung Electric Company Odyssey G60SD HNAX800182"

C.top_workspace = "10"
C.gaming_workspace = "9"
C.side_workspaces = { ["6"] = true, ["7"] = true }

for _, workspace in ipairs({ "1", "2", "3", "4", "5", "8", "9" }) do
  hl.workspace_rule({ workspace = workspace, monitor = C.main, default = workspace == "1" })
end
hl.workspace_rule({ workspace = "10", monitor = C.top, default = true, persistent = true, layout = "lua:columns" })
hl.workspace_rule({ workspace = "6", monitor = C.side, default = true, persistent = true })
hl.workspace_rule({ workspace = "7", monitor = C.side, persistent = true })
-- Hidden windows slide toward their special workspace's monitor, so those live on main.
for _, special in ipairs({ "bitwarden", "minimized", "scratchpad", "webapp-links" }) do
  hl.workspace_rule({ workspace = "special:" .. special, monitor = C.main })
end

local TOP, MID, BOT = 0, 1, 2
C.MID = MID

-- Each app's workspace, portrait-screen slot (col/cols default to full width), and multi = several equal windows on purpose.
local apps = {
  { "foot", "footclient", "Alacritty", "com.mitchellh.ghostty", workspace = "2", multi = true },
  { "helium", workspace = "3", slot = { row = MID }, multi = true },
  { "dev.zed.Zed", "dev.zed.Zed-Preview", "dev.zed.Zed-Nightly", workspace = "4", multi = true },
  { "chrome-linear.app__-Default", workspace = "5" },
  { "brave-browser", workspace = "6", slot = { row = TOP } },
  { "chrome-chatgpt.com__-Default", workspace = "6", slot = { row = MID } },
  { "signal", "org.telegram.desktop", workspace = "6", slot = { row = BOT } },
  { "com.chatterino.chatterino", workspace = "6", slot = { row = BOT, col = 2, cols = 1, above = true } },
  { "chrome-localhost__-Default", workspace = "7", slot = { row = TOP } },
  { "com.obsproject.Studio", workspace = "7", slot = { row = MID } },
  { "opendeck", workspace = "7", slot = { row = BOT } },
  { "1password", "1Password", "com.onepassword.OnePassword", workspace = "8" },
  { "steam", "gamescope", "com.moonlight_stream.Moonlight", workspace = "9" },
  { "steam_app_battlenet", "battle.net.exe", "wow.exe", workspace = "9", multi = true },
  -- Battle.net's own windows share its games' class (U.app tells them apart) and stay off the fullscreen game's workspace.
  { "battle.net-launcher", workspace = "1", multi = true },
  { "wowupcf", workspace = "1" },
  { "discord", "equibop", "md.obsidian.Obsidian", workspace = "10" },
}

C.apps = apps
C.homes, C.slots, C.multi_window = {}, {}, {}
for _, app in ipairs(apps) do
  for _, class in ipairs(app) do
    C.homes[class] = app.workspace
    C.slots[class] = app.slot
    C.multi_window[class] = app.multi
  end
end

-- Workspaces whose windows stay floating when put back in place.
C.floating_workspaces = { ["6"] = true, ["7"] = true, ["9"] = true }

-- A window open this long is no splash; a newer window of a single-window app then counts as an extra.
C.settle_ms = 1500
-- Only a window open this long may set its app's frame, so a login box cannot become it.
C.remember_after_ms = 10000
C.frame_snapshot_ms = 5000
C.frame_max_age_days = 60
-- Battle.net's menus share its launcher's title, and the launcher restores its own position.
C.frameless = { ["steam_app_battlenet|Battle.net"] = true, ["battle.net.exe|Battle.net"] = true }

-- Helium windows look identical; the one named this (Name window…) lives on main, the rest on the portrait screen.
C.helium_main_title = "Main"
C.helium_main_workspace = "3"

-- Passphrase prompts (SSH keys, keyrings) are app-independent, so they ask centered on the screen in use.
C.password_prompt_rule = "^(gcr-prompter|(org\\.gnupg\\.)?[Pp]inentry.*)$"
function C.password_prompt(class)
  class = class or ""
  return class == "gcr-prompter" or class:match("^[Pp]inentry") ~= nil or class:match("^org%.gnupg%.[Pp]inentry") ~= nil
end

return C
