-- Which monitor owns which workspace, and where apps live; data only; the layout plugin acts on it.
local C = {}

C.main = "desc:Samsung Electric Company Odyssey G80SH HNBL500080"
C.top = "desc:Samsung Electric Company Odyssey G60SD HNAX800191"
C.side = "desc:Samsung Electric Company Odyssey G60SD HNAX800182"

C.gaming_workspace = "9"

C.workspaces = {
  ["6"] = { monitor = C.side, default = true, persistent = true, slots = true },
  ["7"] = { monitor = C.side, persistent = true, slots = true },
  ["10"] = { monitor = C.top, default = true, persistent = true, halves = true },
}
for _, workspace in ipairs({ "1", "2", "3", "4", "5", "8", "9" }) do
  C.workspaces[workspace] = { monitor = C.main, default = workspace == "1" }
end
-- Hidden windows slide toward their special workspace's monitor, so those live on main.
for _, special in ipairs({ "bitwarden", "minimized", "scratchpad", "webapp-links" }) do
  hl.workspace_rule({ workspace = "special:" .. special, monitor = C.main })
end

-- Each app's workspace, portrait-screen slot, and several = equal windows on purpose.
local apps = {
  { "foot", "footclient", "Alacritty", "com.mitchellh.ghostty", workspace = "2", several = true },
  -- Helium windows look identical; the one named "Main" (Name window…) lives on main, the rest on the portrait screen.
  { "helium", workspace = "6", slot = { row = 2 }, several = true, copy = true, named = { Main = "3" } },
  { "dev.zed.Zed", "dev.zed.Zed-Preview", "dev.zed.Zed-Nightly", workspace = "4", several = true },
  { "chrome-linear.app__-Default", workspace = "5" },
  { "brave-browser", workspace = "6", slot = { row = 1 } },
  { "chrome-chatgpt.com__-Default", workspace = "6", slot = { row = 2 } },
  { "signal", "org.telegram.desktop", workspace = "6", slot = { row = 3 } },
  { "com.chatterino.chatterino", workspace = "6", slot = { row = 3, column = 3, columns = 1, above = true } },
  { "chrome-localhost__-Default", workspace = "7", slot = { row = 1 } },
  { "com.obsproject.Studio", workspace = "7", slot = { row = 2 } },
  { "opendeck", workspace = "7", slot = { row = 3 } },
  { "1password", "1Password", "com.onepassword.OnePassword", workspace = "8" },
  { "steam", "gamescope", "com.moonlight_stream.Moonlight", workspace = "9" },
  { "steam_app_battlenet", "battle.net.exe", "wow.exe", workspace = "9", several = true },
  -- Battle.net's own windows share its games' class (C.alias tells them apart) and stay off the fullscreen game's workspace.
  { "battle.net-launcher", workspace = "1", several = true },
  { "wowupcf", workspace = "1" },
  { "discord", "equibop", "md.obsidian.Obsidian", workspace = "10" },
}

C.apps = apps
C.homes, C.several = {}, {}
for _, app in ipairs(apps) do
  for _, class in ipairs(app) do
    C.homes[class] = app.workspace
    C.several[class] = app.several
  end
end
C.homes.helium = "3"

function C.alias(w)
  local class = w.class or ""
  if class:match("^steam_app_%d+$") then return "steam" end
  -- Chatterino's X11 class is bare "chatterino"; its Wayland app id is the reverse-DNS one.
  if class == "chatterino" then return "com.chatterino.chatterino" end
  if (class == "steam_app_battlenet" or class == "battle.net.exe") and (w.title or ""):match("^Battle%.net") then return "battle.net-launcher" end
end

-- Battle.net's menus share its launcher's title, and the launcher restores its own position.
C.frameless = { ["steam_app_battlenet|Battle.net"] = true, ["battle.net.exe|Battle.net"] = true }

-- Passphrase prompts (SSH keys, keyrings) are app-independent, so they ask centered on the screen in use.
C.password_prompt_rule = "^(gcr-prompter|(org\\.gnupg\\.)?[Pp]inentry.*)$"

return C
