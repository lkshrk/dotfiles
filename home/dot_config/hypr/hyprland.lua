dofile((os.getenv("OMARCHY_PATH") or "/usr/share/omarchy") .. "/default/hypr/bootstrap.lua")

-- Its defaults sit on plain Super, which keyd leaves no key for; bindings.lua loads the useful ones onto Hyper.
omarchy_default_bindings = false

package.loaded["default.hypr.monitor-workspaces"] = require("hypr.screens.workspaces")
require("default.hypr.omarchy")

-- Omarchy puts its own bin first, which would bypass the omarchy-agent wrappers in ~/.local/bin.
local path = { os.getenv("HOME") .. "/.local/bin" }
for entry in (os.getenv("PATH") or "/usr/local/bin:/usr/bin"):gmatch("[^:]+") do
  if entry ~= path[1] then path[#path + 1] = entry end
end
hl.env("PATH", table.concat(path, ":"))

require("hypr.monitors")
require("hypr.rules")
require("hypr.input")
require("hypr.bindings")
local plugin = require("hypr.plugin")
local tray = plugin("tray")
if tray.setup then tray.setup({ before_menu = plugin("frames").suspend }) end
require("hypr.looknfeel")
require("hypr.autostart")

require("default.hypr.toggles")
-- Must follow toggles.lua, which turns on Omarchy's floating-window titlebars.
hl.config({ plugin = { hyprbars = { enabled = false } } })
