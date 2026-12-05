dofile((os.getenv("OMARCHY_PATH") or "/usr/share/omarchy") .. "/default/hypr/bootstrap.lua")

-- Its defaults sit on plain Super, which keyd leaves no key for; bindings.lua loads the useful ones onto Hyper.
omarchy_default_bindings = false

package.loaded["default.hypr.monitor-workspaces"] = require("hypr.screens.workspaces")
require("default.hypr.omarchy")

require("hypr.monitors")
require("hypr.rules")
require("hypr.traymenu")
require("hypr.input")
require("hypr.bindings")
require("hypr.looknfeel")
require("hypr.autostart")

require("default.hypr.toggles")
-- Must follow toggles.lua, which turns on Omarchy's floating-window titlebars.
hl.config({ plugin = { hyprbars = { enabled = false } } })
