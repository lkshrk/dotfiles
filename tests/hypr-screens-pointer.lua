package.path = "home/dot_config/?.lua;" .. package.path
package.preload["hypr.screens.pointer"] = loadfile("home/dot_config/hypr/screens/pointer.lua")

local main = { name = "main", x = 1440, y = 1440, width = 3840, height = 2160, scale = 1.25, transform = 0 }
local side = { name = "side", x = 0, y = 815, width = 2560, height = 1440, scale = 1, transform = 1 }
local function window(address, workspace, monitor, x, y, w, h, history, tags)
  return { address = address, mapped = true, workspace = { name = workspace }, monitor = monitor, at = { x = x, y = y },
    size = { x = w, y = h }, focus_history_id = history, tags = tags or {} }
end
local game = window("0x1", "9", main, 1440, 1440, 3072, 1728, 1, { "game*" })
local chat = window("0x2", "6", side, 0, 900, 1440, 800, 0)
local launcher = window("0x3", "9", main, 2000, 2000, 400, 300, 0)
local windows, active, cursor, timers = { chat, game, launcher }, chat, { x = 500, y = 1000 }, {}
local sticky = false
local spaces = { ["9"] = { monitor = main }, ["6"] = { monitor = side } }

---@diagnostic disable-next-line: lowercase-global
hl = {
  timer = function(fn, opts) timers[#timers + 1] = { fn = fn, at = opts.timeout } end,
  get_windows = function() return windows end,
  get_window = function(selector) for _, w in ipairs(windows) do if "address:" .. w.address == selector then return w end end end,
  get_active_window = function() return active end,
  get_workspace = function(name) return spaces[name] end,
  get_active_monitor = function() return main end,
  get_cursor_pos = function() return cursor end,
  get_monitor_at_cursor = function() return cursor.x < 1440 and side or main end,
  dsp = {
    focus = function(args) return function() if args.window then active = type(args.window) == "table" and args.window or hl.get_window(args.window) end end end,
    no_op = function() return function() end end,
    -- Like Hyprland, a focused game confines the mouse to its screen; `sticky` keeps that up for a moment after focus is gone.
    cursor = { move = function(args) return function()
      if (active == game or sticky) and args.x < 1440 then args = { x = 1440, y = args.y } end
      cursor = args
    end end },
  },
  dispatch = function(command) command() end,
}
package.loaded["hypr.screens.util"] = {
  xy = function(v) return v.x, v.y end,
  has_tag = function(w, tag) for _, t in ipairs(w.tags) do if t == tag .. "*" then return true end end return false end,
  bounds = function(m)
    local w, h = m.width / m.scale, m.height / m.scale
    if m.transform == 1 then w, h = h, w end
    return { x = m.x, y = m.y, w = w, h = h }
  end,
}
local P = require("hypr.screens.pointer")

local function settle()
  local due = timers
  timers = {}
  table.sort(due, function(a, b) return a.at < b.at end)
  for _, t in ipairs(due) do t.fn() end
end
local function at(x, y, message) assert(cursor.x == x and cursor.y == y, message .. (" (%s, %s)"):format(cursor.x, cursor.y)) end

P.workspace("9")()
assert(active == game, "one press focuses the game, not another window there")
at(2976, 2304, "a first visit centers the mouse on that screen at once")
settle()

cursor = { x = 1700, y = 1600 }
hl.dispatch(switch_window("address:0x2"))
assert(active == chat, "switching focuses the window")
at(500, 1000, "the mouse returns to where it was on that screen")
settle()

P.workspace("9")()
at(1700, 1600, "the mouse returns to its last position on the game's screen")
active = chat
settle()
assert(active == game, "focus lost after the switch is taken back")
at(1700, 1600, "taking focus back leaves the mouse alone")

hl.dispatch(switch_window("address:0x3"))
at(1700, 1600, "switching on the same screen leaves the mouse alone")
hl.dispatch(switch_window("address:0x2")); settle()
assert(active == chat, "a newer switch cancels the older one")

active, cursor = game, { x = 1800, y = 1700 }
hl.dispatch(switch_window("address:0x2"))
at(500, 1000, "leaving a game that confines the mouse still crosses to the other screen")
P.workspace("9")(); settle()
sticky = true
hl.dispatch(switch_window("address:0x2"))
sticky = false
settle()
at(500, 1000, "a mouse caught at the game's edge is moved again")
active, cursor = game, { x = 1800, y = 1700 }
hl.dispatch(switch_window("address:0x3"))
at(1800, 1700, "leaving the game on its own screen leaves the mouse alone")
cursor = { x = 2100, y = 2100 }
P.workspace("9")()
at(1800, 1700, "returning on the same screen restores the spot in the game")
cursor = { x = 1900, y = 1900 }
P.workspace("9")()
at(1900, 1900, "the game shortcut inside the game leaves the mouse alone")
hl.dispatch(switch_window("address:0x3")); cursor = { x = 2200, y = 2200 }
hl.dispatch(switch_window("address:0x2")); cursor = { x = 600, y = 1100 }
P.workspace("9")(); settle()
at(1900, 1900, "a detour over another window and screen still returns to the spot in the game")

windows, active, cursor = { chat }, chat, { x = 500, y = 1000 }
P.workspace("3")()
at(2200, 2200, "a new empty workspace takes the mouse to its screen")
print("ok: the mouse changes screens with the focus, stays put on the same one, and lost focus is recovered")
