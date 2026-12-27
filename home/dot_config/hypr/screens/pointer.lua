-- Focus shortcuts take the mouse to another screen, and back to its spot in a game on any screen. Hyprland's own warps stay off (looknfeel.lua) because they misplace it for new windows.
local U = require("hypr.screens.util")

local P = {}

-- Where a shortcut last left the mouse on each screen, and in the game.
local left, in_game = {}, nil
local generation = 0

local function on(monitor, pos)
  local b = U.bounds(monitor)
  return pos.x >= b.x and pos.x < b.x + b.w and pos.y >= b.y and pos.y < b.y + b.h
end

-- Read before the focus changes; returns where the mouse belongs afterwards, or nil to leave it alone.
local function plan(monitor, w)
  local from, pos = hl.get_monitor_at_cursor(), hl.get_cursor_pos()
  if not monitor or not from or not pos then return end
  local active = hl.get_active_window()
  local leaving = active and U.has_tag(active, "game") and active.monitor and active.monitor.name == from.name
  local entering = w and U.has_tag(w, "game")
  if leaving and entering then return end
  if leaving then in_game = { x = pos.x, y = pos.y } end
  if from.name == monitor.name and not (entering and in_game) then return end
  left[from.name] = { x = pos.x, y = pos.y }
  local b, spot = U.bounds(monitor), entering and in_game or left[monitor.name]
  if not spot or not on(monitor, spot) then spot = { x = b.x + b.w / 2, y = b.y + b.h / 2 } end
  return { x = math.floor(spot.x), y = math.floor(spot.y), monitor = monitor }
end

local function move(spot)
  if spot then hl.dispatch(hl.dsp.cursor.move({ x = spot.x, y = spot.y })) end
end

-- A game confines the mouse until it has really lost focus, and crossing screens can hand focus on, so both are checked once more.
local function hold(target, spot)
  generation = generation + 1
  local current = generation
  hl.timer(function()
    if current ~= generation then return end
    local w, active, pos = target(), hl.get_active_window(), hl.get_cursor_pos()
    if w and w.mapped and (not active or active.address ~= w.address) then hl.dispatch(hl.dsp.focus({ window = w })) end
    if spot and pos and not on(spot.monitor, pos) then move(spot) end
  end, { timeout = 50, type = "oneshot" })
end

local function top_window(workspace)
  local best
  for _, w in ipairs(hl.get_windows()) do
    if w.mapped and not w.hidden and not w.pinned and w.workspace and w.workspace.name == workspace then
      local game, best_game = U.has_tag(w, "game"), best and U.has_tag(best, "game")
      if not best or (game and not best_game) or (game == best_game and w.focus_history_id < best.focus_history_id) then best = w end
    end
  end
  return best
end

function P.workspace(name)
  return function()
    local w, workspace = top_window(name), hl.get_workspace(name)
    local spot = plan(w and w.monitor or workspace and workspace.monitor, w)
    hl.dispatch(hl.dsp.focus({ workspace = name }))
    if w then hl.dispatch(hl.dsp.focus({ window = w })) end
    -- A workspace without windows only gets its screen once it opens.
    if not w and not workspace then spot = plan(hl.get_active_monitor()) end
    move(spot)
    hold(function() return top_window(name) end, spot)
  end
end

-- Called by scripts/focus-app and the alt-tab plugin through hyprctl dispatch, which needs a dispatcher back.
function switch_window(selector)
  local w = hl.get_window(selector)
  local spot = plan(w and w.monitor, w)
  hl.dispatch(hl.dsp.focus({ window = selector }))
  move(spot)
  hold(function() return hl.get_window(selector) end, spot)
  return hl.dsp.no_op()
end

return P
