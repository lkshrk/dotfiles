package.path = "home/dot_config/?.lua;" .. package.path

local active, calls, joins, handlers = nil, {}, {}, {}
local monitors = {
  { name = "main", x = -1920, y = 100, width = 1920, height = 1200, scale = 1, transform = 0 },
  { name = "portrait", x = 0, y = 0, width = 2560, height = 1440, scale = 1.25, transform = 1 },
  { name = "top", x = 0, y = -1080, width = 3840, height = 2160, scale = 2, transform = 0 },
}
for _, monitor in ipairs(monitors) do
  monitor.reserved = { left = 0, top = 30, right = 0, bottom = 0 }
end

local function dispatcher(kind)
  return function(args) return { kind = kind, args = args } end
end

---@diagnostic disable-next-line: lowercase-global
hl = {
  on = function(event, fn) handlers[event] = fn end,
  timer = function() end,
  get_windows = function() return {} end,
  get_active_window = function() return active end,
  get_config = function() return 2 end,
  get_monitor = function(name)
    for _, monitor in ipairs(monitors) do if monitor.name == name then return monitor end end
  end,
  dsp = { window = {
    move = dispatcher("move"), float = dispatcher("float"),
    resize = dispatcher("resize"), alter_zorder = dispatcher("zorder"),
    fullscreen_state = dispatcher("fullscreen_state"), center = dispatcher("center"),
  } },
  dispatch = function(command)
    calls[#calls + 1] = command
    local args, w = command.args, (command.args.window or active) --[[@as table]]
    if command.kind == "fullscreen_state" then w.fullscreen = args.internal
    elseif command.kind == "float" then w.floating = args.action == "enable"
    elseif command.kind == "resize" then w.size = { x = args.x, y = args.y }
    elseif command.kind == "move" then
      if args.out_of_group then w.group = nil
      elseif args.workspace then w.workspace = { name = args.workspace }
      else w.at = { x = args.x, y = args.y } end
    end
  end,
}

monitors[1].active_workspace = { name = "3" }
package.loaded["hypr.screens.config"] = {
  side = "portrait", main = "main", top_workspace = "10",
  homes = { kitty = "10" }, password_prompt = function() return false end, side_workspaces = {},
}
package.loaded["hypr.screens.top"] = {
  join = function(w, side)
    assert(not w.floating, "column entry must tile the window before joining a group")
    joins[#joins + 1] = { window = w, side = side }
  end,
  pick_side = function() return "left" end,
}
package.loaded["hypr.screens.side"] = {}
local U = require("hypr.screens.util")
local M = require("hypr.screens.move")

local function window(monitor, workspace)
  local area = U.area(monitor)
  return {
    monitor = monitor, workspace = { name = workspace or "1" }, fullscreen = 0, floating = false,
    at = { x = area.x + 2, y = area.y + 2 }, size = { x = area.w - 4, y = area.h - 4 },
  }
end

active = window(monitors[1])
active.class, active.fullscreen = "wow.exe", 2
local before_move = #calls
M.send_to("10")()
assert(#calls == before_move, "sending fullscreen WoW must not move it")

local function close(actual, expected, message)
  assert(math.abs(actual - expected) <= 1, message .. ": " .. actual .. " ~= " .. expected)
end

for _, monitor in ipairs(monitors) do
  local area = U.area(monitor)
  active = window(monitor)
  active.at.y, active.size.y = area.y + 123, 321
  M.arrow("left")()
  close(active.at.y, area.y + 123, "horizontal snap preserves vertical position")
  close(active.size.y, 321, "horizontal snap preserves height")
  assert(active.floating, "snapping a tiled window must float it on " .. monitor.name)
  close(active.at.x, area.x + 2, "left edge follows selected monitor")
  close(active.size.x, area.w / 2 - 4, "left half width")
  M.arrow("right")()
  close(active.at.x, area.x + math.floor(area.w / 2) + 2, "right half position")
  close(active.at.y, area.y + 123, "right preserves vertical position")
  close(active.size.y, 321, "right preserves height")
  local bounds = U.bounds(monitor)
  local sections = bounds.h > bounds.w and 3 or 2
  active.at.y, active.size.y = area.y + 2, math.floor(area.h / sections) - 4
  local x, width = active.at.x, active.size.x
  M.arrow("down")()
  close(active.at.y, area.y + math.floor(area.h / sections) + 2, "down moves one section")
  close(active.size.y, math.floor(area.h / sections) - 4, "moving preserves height")
  close(active.at.x, x, "vertical movement preserves horizontal position")
  close(active.size.x, width, "vertical movement preserves width")
  M.arrow("up")()
  close(active.at.y, area.y + 2, "up moves one section")
  M.arrow("up")()
  assert(active.size.y > area.h / sections, "pressing against top cycles height")
  close(active.at.x, x, "height cycling preserves horizontal position")
  close(active.size.x, width, "height cycling preserves width")
end

active = window(monitors[1])
local peer = window(monitors[1])
active.group = { active, peer }
calls = {}
M.arrow("left")()
assert(calls[1].kind == "move" and calls[1].args.out_of_group, "detach selected tab before floating")
assert(active.group == nil and active.floating and not peer.floating, "other group members stay tiled")

for _, mode in ipairs({ 2, 3 }) do
  active = window(monitors[1]); active.fullscreen, active.group = mode, {}
  calls = {}; M.arrow("left")()
  assert(#calls == 0 and active.group ~= nil, "fullscreen windows are untouched")
end
active = window(monitors[1]); active.fullscreen = 1
calls = {}; M.arrow("left")()
assert(calls[1].kind == "fullscreen_state" and active.fullscreen == 0, "maximized windows leave maximize first")
assert(active.floating, "maximized windows snap after leaving maximize")

active = window(monitors[1]); active.monitor = nil
calls = {}; M.arrow("left")(); assert(#calls == 0, "missing monitor is harmless")
active = nil; M.arrow("left")(); assert(#calls == 0, "missing focused window is harmless")

for _, side in ipairs({ "left", "right" }) do
  active = window(monitors[3], "10"); active.floating = true
  local before = #joins
  M.column(side)()
  assert(#joins == before + 1 and joins[#joins].side == side, "snapped window rejoins requested column")
end
active = window(monitors[3], "10"); active.floating, active.group = true, {}
calls = {}; M.column("left")()
assert(calls[1].kind == "move" and calls[1].args.out_of_group, "detach a floating group member before tiling")
active = window(monitors[1]); calls = {}
local before = #joins
M.column("left")()
assert(#calls == 0 and #joins == before, "column shortcuts ignore other workspaces")
active = window(monitors[3], "10"); active.fullscreen = 2
M.column("right")()
assert(#calls == 0 and #joins == before, "column shortcuts protect fullscreen")
active = window(monitors[3], "10"); active.fullscreen = 1
calls = {}; M.column("right")()
assert(calls[1].kind == "fullscreen_state" and calls[1].args.window == active, "column leaves maximize first")
assert(active.fullscreen == 0 and #joins == before + 1 and joins[#joins].side == "right", "maximized window joins column")

require("hypr.screens.windows")
local popup = window(monitors[3], "10"); popup.class, popup.address = "popup", "0x1"
calls = {}; handlers["window.open"](popup)
assert(popup.floating and popup.workspace.name == "3", "top-screen popup floats onto main's active workspace")
assert(calls[#calls].kind == "center" and calls[#calls].args.window == popup, "popup is centered on main")
local app = window(monitors[3], "10"); app.class = "kitty"
before = #joins; handlers["window.open"](app)
assert(not app.floating and #joins == before + 1, "homed app on the top screen keeps its column")

local function frame(w)
  local area = U.area(w.monitor)
  return { x = w.at.x - 2 - math.floor(area.x), y = w.at.y - 2 - math.floor(area.y), w = w.size.x + 4, h = w.size.y + 4 }
end

local function expect(w, axis, pos, size, message)
  local f = frame(w)
  local p, s = axis == "x" and f.x or f.y, axis == "x" and f.w or f.h
  close(p, pos, message .. " position")
  close(s, size, message .. " size")
end

local function place(w, x, y, width, height)
  local area = U.area(w.monitor)
  w.floating = true
  w.at = { x = math.floor(area.x) + x + 2, y = math.floor(area.y) + y + 2 }
  w.size = { x = width - 4, y = height - 4 }
end

local portrait = U.area(monitors[2])
local row = portrait.h / 3
active = window(monitors[2], "6"); active.address = "0xcycle"
place(active, 0, 0, portrait.w, row)
for _, step in ipairs({
  { row, row, "down moves to the middle row" },
  { 2 * row, row, "down moves to the bottom row" },
  { row, 2 * row, "at the bottom edge down grows upward" },
  { 0, portrait.h, "down grows to full height" },
  { 0, row, "after full height the frame from before the cycle returns" },
  { row, row, "the cycle starts over" },
}) do
  M.arrow("down")()
  expect(active, "y", step[1], step[2], step[3])
  expect(active, "x", 0, portrait.w, step[3] .. " keeps the horizontal axis")
end

place(active, 0, 50, portrait.w, math.floor(portrait.h * 0.4))
M.arrow("down")()
expect(active, "y", 0, row, "an off-grid window snaps to the nearest cells first")
M.arrow("down")(); M.arrow("down")(); M.arrow("down")(); M.arrow("down")()
expect(active, "y", 0, portrait.h, "the snapped window cycles to full height")
M.arrow("down")()
expect(active, "y", 50, math.floor(portrait.h * 0.4), "the off-grid frame comes back exactly")

place(active, 0, 0, portrait.w, row)
M.arrow("down")()
place(active, 0, 2 * row, portrait.w, row)
M.arrow("up")(); M.arrow("up")(); M.arrow("up")(); M.arrow("up")()
M.arrow("up")()
expect(active, "y", 2 * row, row, "moving the window by other means starts a new cycle")

local main = U.area(monitors[1])
local half = main.w / 2
active = window(monitors[1]); active.address = "0xhalves"
place(active, half, 100, half, 400)
for _, step in ipairs({
  { 0, half, "left moves to the left half" },
  { 0, main.w, "at the left edge left grows to full width" },
  { half, half, "after full width the right half returns" },
}) do
  M.arrow("left")()
  expect(active, "x", step[1], step[2], step[3])
  expect(active, "y", 100, 400, step[3] .. " keeps the vertical axis")
end

place(active, 0, 0, main.w, 400)
M.arrow("right")()
expect(active, "x", half, half, "a full-width start shrinks to the half at that edge")
M.arrow("right")()
expect(active, "x", 0, main.w, "then grows back to full width")
M.arrow("right")()
expect(active, "x", half, half, "restoring an unchanged frame falls back to the half")

local real_dispatch = hl.dispatch
hl.dispatch = function(command)
  real_dispatch(command)
  local w = command.args.window
  if command.kind == "resize" and w and w.min_width then w.size.x = math.max(w.size.x, w.min_width) end
end
active = window(monitors[2], "6"); active.address, active.min_width = "0xwide", math.floor(portrait.w * 0.6)
place(active, 0, 0, portrait.w, row)
M.arrow("right")()
expect(active, "x", portrait.w - active.min_width - 4, active.min_width + 4, "a window larger than its cell stays on screen")
M.arrow("right")()
expect(active, "x", 0, portrait.w, "a window held at its minimum size grows at the edge")
place(active, 0, 0, portrait.w, row)
M.arrow("right")()
M.arrow("left")()
expect(active, "x", 0, active.min_width + 4, "a window held at its minimum size keeps moving")
M.arrow("left")()
expect(active, "x", 0, portrait.w, "and keeps cycling")
hl.dispatch = real_dispatch

print("ok: snapping on three monitor geometries, per-axis cycles, groups, fullscreen, maximize, columns, and top-screen popups")
