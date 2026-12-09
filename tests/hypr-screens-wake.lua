package.path = "home/dot_config/?.lua;" .. package.path
local callbacks, timers, calls = {}, {}, {}
local monitor = { name = "side" }
local custom = { mapped = true, floating = true, fullscreen = 0, monitor = monitor, workspace = { name = "6" }, address = "1", class = "helium", at = { x = 0, y = 0 }, size = { x = 500, y = 600 } }
local stray = { mapped = true, floating = true, fullscreen = 0, monitor = monitor, workspace = { name = "1" }, address = "2", class = "other", at = { x = 950, y = 0 }, size = { x = 100, y = 100 } }
stray.at.x = 800
local windows = { custom, stray }
local U = {
  state = {}, load_tsv = function() return {} end, save_tsv = function() end,
  bounds = function() return { x = 0, y = 0, w = 1000, h = 1000 } end,
  xy = function(v) return v.x, v.y end,
  transient = function() return false end, app = function(w) return w.class end,
}
package.loaded["hypr.screens.util"] = U
package.loaded["hypr.screens.config"] = { main = "main", top = "top", side = "side", side_workspaces = { ["6"] = true }, slots = {} }
package.loaded["hypr.screens.side"] = { place = function(w) calls[#calls + 1] = { kind = "slot", window = w } end }
hl = {
  get_monitor = function() return monitor end, get_windows = function() return windows end,
  get_config = function() return "2" end,
  on = function(event, fn) callbacks[event] = fn end,
  timer = function(fn, opts)
    local t = { fn = fn, kind = opts.type, enabled = true, expired = false }
    function t:set_enabled(value) if not self.expired then self.enabled = value end end
    function t:set_timeout() end
    function t:fire()
      if not self.enabled or self.expired then return end
      if self.kind == "oneshot" then self.expired, self.enabled = true, false end
      self.fn()
    end
    timers[#timers + 1] = t
    return t
  end,
  dsp = { window = {
    resize = function(args) return { kind = "resize", args = args } end,
    move = function(args) return { kind = "move", args = args } end,
  } },
  dispatch = function(command) calls[#calls + 1] = command end,
}
require("hypr.screens.wake")
stray.at.x = 950
timers[1].fn()
for _, call in ipairs(calls) do
  assert(call.window ~= custom and not (call.args and call.args.window == custom), "repairing a different stray must not reset a custom side frame")
end
calls = {}
callbacks["monitor.layout_changed"]()
timers[#timers - 1].fn()
for _, call in ipairs(calls) do
  assert(call.kind ~= "slot", "monitor recovery must restore a saved custom frame instead of the default slot")
end
local restored = false
for _, call in ipairs(calls) do
  if call.kind == "resize" and call.args.window == custom then
    assert(call.args.y == 600, "monitor recovery preserves custom height")
    restored = true
  end
end
assert(restored, "monitor recovery restores the saved custom frame")
local function fire_scheduled()
  local pending = {}
  for _, timer in ipairs(timers) do
    if timer.kind == "oneshot" and timer.enabled and not timer.expired then pending[#pending + 1] = timer end
  end
  for _, timer in ipairs(pending) do timer:fire() end
end
for cycle = 1, 2 do
  calls = {}
  callbacks["monitor.layout_changed"]()
  fire_scheduled()
  local recovered = false
  for _, call in ipairs(calls) do
    if call.kind == "resize" and call.args.window == custom then recovered = true end
  end
  assert(recovered, "reconnect cycle " .. cycle .. " must restore windows")
  local snapshot_enabled = false
  for _, timer in ipairs(timers) do
    if timer.kind == "repeat" and timer.enabled then snapshot_enabled = true end
  end
  assert(snapshot_enabled, "reconnect cycle " .. cycle .. " must resume snapshots")
end
calls = {}
stray.at.x = 800
custom.size.y = 1100
timers[1].fn()
local trimmed = false
for _, call in ipairs(calls) do
  assert(call.kind ~= "slot", "a window resized past the screen edge must not snap back to its slot")
  if call.kind == "resize" and call.args.window == custom then
    assert(call.args.y == 996, "a window resized past the screen edge keeps its new height, trimmed to the screen")
    trimmed = true
  end
end
assert(trimmed, "a window resized past the screen edge is trimmed to the screen")
calls = {}
timers[1].fn()
for _, call in ipairs(calls) do
  assert(not (call.args and call.args.window == custom and call.args.y == 600), "the trimmed frame replaces the old saved frame")
end
print("ok: custom frames, repeated monitor recovery and resizes past the edge")
