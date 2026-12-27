local C = require("hypr.screens.config")
local P = require("hypr.screens.wow_protection")

return {
  workspaces = C.workspaces,
  apps = C.apps,
  collect = "1",
  games = { C.gaming_workspace },
  state = (os.getenv("XDG_STATE_HOME") or (os.getenv("HOME") .. "/.local/state")) .. "/hypr-screens/",
  alias = C.alias,
  dialog = function(w)
    for _, tag in ipairs(type(w.tags) == "table" and w.tags or {}) do
      if tag:match("^bitwarden%-popup") or tag:match("^tray%-menu") then return true end
    end
    return false
  end,
  locked = function(w) return P.is_wow(w) and w.fullscreen == 2 end,
}
