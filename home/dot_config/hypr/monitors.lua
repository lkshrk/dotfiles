-- Scale, resolution and arrangement are set from the monitor panel in the top
-- bar, as are refresh rate and rotation, and saved for each monitor in
-- ~/.local/state/omarchy/monitors/settings. This file is for what the panel
-- doesn't cover, and it loads after Omarchy's defaults. A choice made in the
-- panel still wins for that monitor, unless the panel's choices are switched
-- off below.
--
-- See https://wiki.hypr.land/Configuring/Basics/Monitors/
-- List current monitors and supported resolutions with: hyprctl monitors all

-- Ignore the monitor panel's saved choices, so this file alone sets every
-- monitor, such as to keep the same setup in your dotfiles across machines.
-- The panel's changes then last only until Hyprland reloads. With the panel
-- off, match a monitor by its description rather than the port it's in:
-- hl.monitor({ output = "desc:Dell Inc. DELL U2723QE", mode = "preferred", position = "auto", scale = 1.5 })
-- omarchy_monitor_panel_settings = false

-- Scale every monitor without a choice of its own (Omarchy picks "auto").
-- hl.monitor({ output = "", mode = "preferred", position = "auto", scale = 1.6 })

-- GTK and XWayland scale, a whole number (Omarchy sets 2 until a scale is
-- chosen in the panel, then follows the lowest monitor scale).
-- hl.env("GDK_SCALE", "1")

-- Keep a monitor off, such as the phantom output an Apple 6K XDR can show.
-- hl.monitor({ output = "DP-3", disabled = true })

-- Run a mode the panel doesn't offer: a resolution below 1080p or of another
-- shape, a fast rate at a resolution other than the current one, or a scale
-- outside its presets.
-- hl.monitor({ output = "DP-2", mode = "2560x1440@144", position = "auto", scale = 1.5 })

-- 10-bit color.
-- hl.monitor({ output = "DP-2", mode = "preferred", position = "auto", scale = 1, bitdepth = 10 })

-- Variable refresh rate (0 = off, 1 = always, 2 = fullscreen only, 3 = fullscreen games/video).
-- hl.config({ misc = { vrr = 2 } })

-- Kept from your earlier monitors.lua, which is saved as monitors.lua.bak.1796443659.
local C = require("hypr.screens.config")

-- Matched by serial so the layout survives port swaps; VRR in fullscreen only.
hl.monitor({ output = C.side, mode = "2560x1440@120", position = "0x815", scale = 1, transform = 1, vrr = 2 })
hl.monitor({ output = C.top, mode = "2560x1440@120", position = "1696x0", scale = 1, vrr = 2 })
-- VRR always on (Adaptive-Sync on in the monitor's menu): at fixed 240 Hz every fourth desktop frame missed its refresh.
hl.monitor({ output = C.main, mode = "3840x2160@240", position = "1440x1440", scale = 1.25, vrr = 1 })

-- Xwayland has no primary output, so Wine would call the screen at its 0,0 (the portrait one) primary; Xwayland forgets it on every reconnect.
local function xwayland_primary()
  local m = hl.get_monitor(C.main)
  if not m then return end
  hl.exec_cmd("sh -c 'for i in 1 2 3 4 5 6 7 8 9 10; do sleep 2; DISPLAY=${DISPLAY:-:0} xrandr --output "
    .. m.name .. " --primary 2>/dev/null && exit; done'")
end
hl.timer(xwayland_primary, { timeout = 3000, type = "oneshot" })
for _, event in ipairs({ "monitor.added", "monitor.layout_changed" }) do
  hl.on(event, xwayland_primary)
end

-- GTK only honours whole numbers here, and XWayland windows stay unscaled so they stay crisp.
hl.env("GDK_SCALE", "1")
