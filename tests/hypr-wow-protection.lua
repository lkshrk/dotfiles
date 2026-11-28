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
print("WoW protection tests passed")
