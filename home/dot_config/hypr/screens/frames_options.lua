local C = require("hypr.screens.config")
local L = require("hypr.plugin")("layout")

return {
  file = (os.getenv("XDG_STATE_HOME") or (os.getenv("HOME") .. "/.local/state")) .. "/hypr-screens/frames",
  several = C.several,
  ignore = C.frameless,
  skip = L.is_placed and function(w) return L.is_placed(w) or L.has_tag(w, "game") end,
  dialog = L.is_dialog,
}
