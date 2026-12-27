local C = require("hypr.screens.config")
local U = require("hypr.screens.util")

return {
  file = (os.getenv("XDG_STATE_HOME") or (os.getenv("HOME") .. "/.local/state")) .. "/hypr-screens/frames",
  several = C.multi_window,
  ignore = C.frameless,
  skip = function(w) return U.layout_placed(w) or U.has_tag(w, "game") end,
  dialog = U.transient,
}
