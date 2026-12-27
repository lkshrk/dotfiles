package.path = "home/dot_config/?.lua;" .. package.path
local P = require("hypr.screens.wow_protection")
local called = 0
local action = P.guard(function() called = called + 1 end)
local active
hl = { get_active_window = function() return active end }
for _, w in ipairs({
  { class = "wow.exe", fullscreen = 2 },
  { class = "steam_app_battlenet", title = "World of Warcraft", fullscreen = 2 },
  { class = "battle.net.exe", title = "World of Warcraft", fullscreen = 2 },
}) do
  active = w
  action()
  assert(called == 0, "WoW action must be blocked")
end
for _, w in ipairs({
  { class = "steam_app_battlenet", title = "Battle.net" },
  { class = "steam_app_battlenet", title = "Diablo IV" },
  { class = "steam_app_123", title = "Other game" },
  { class = "wow.exe", fullscreen = 0 },
  {},
}) do
  active = w
  local before = called
  action()
  assert(called == before + 1, "non-WoW action must run")
end
active = nil
action()
assert(called == 5, "missing active window must not dispatch")
local cursor, windows
hl.get_cursor_pos = function() return cursor end
hl.get_workspace_windows = function(name)
  assert(name == "9")
  return windows
end
local function win(fields)
  local w = { mapped = true, hidden = false, floating = true, fullscreen = 0, pinned = false, allowed_over_fullscreen = true, at = { x = 100, y = 100 }, size = { x = 200, y = 100 } }
  for k, v in pairs(fields or {}) do w[k] = v end
  return w
end
local game = win({ floating = false, fullscreen = 2, at = { x = 0, y = 0 }, size = { x = 1000, y = 1000 } })
local function at(x, y, w)
  cursor, windows = { x = x, y = y }, { game, w }
  return P.float_at_cursor({ name = "9" })
end
assert(at(150, 150, win()), "float over the game can be dragged")
assert(not at(50, 50, win()), "the game itself stays protected")
assert(not at(300, 150, win()), "just past the float's edge is the game")
assert(not at(150, 150, win({ allowed_over_fullscreen = false })), "a float under the game stays protected")
assert(at(150, 150, win({ allowed_over_fullscreen = false, pinned = true })), "a pinned float can be dragged")
assert(not at(150, 150), "no float")
local focused
switch_window = function(selector) focused = selector end
local function opened(fields, over)
  focused = nil
  active = over or { class = "steam_app_battlenet", tags = { "game*" }, workspace = { name = "9" } }
  local w = { address = "0x1", class = "folio", floating = true, tags = {}, workspace = { name = "9" } }
  for k, v in pairs(fields or {}) do w[k] = v end
  P.focus_new(w)
  return focused
end
assert(opened() == "address:0x1", "a float opened over the game takes focus")
assert(not opened({ floating = false }), "tiled windows do not")
assert(not opened({ workspace = { name = "1" } }), "nor windows on another workspace")
assert(not opened({ class = "steam_app_battlenet" }), "nor the game's own helper windows")
assert(not opened({ tags = { "game*" } }), "nor another game")
assert(not opened(nil, { class = "foot", tags = {}, workspace = { name = "9" } }), "nothing changes outside games")
print("WoW protection tests passed")
