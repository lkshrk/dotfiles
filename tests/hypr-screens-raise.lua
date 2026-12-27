package.path = "home/dot_config/?.lua;" .. package.path
local handlers, stack = {}, {}
local function restack(o)
  for i, w in ipairs(stack) do if w == o.window then table.remove(stack, i) break end end
  table.insert(stack, o.mode == "top" and #stack + 1 or 1, o.window)
end
hl = {
  on = function(event, fn) assert(event == "window.active") handlers[#handlers + 1] = fn end,
  dispatch = function(fn) fn() end,
  get_workspace_windows = function() return { table.unpack(stack) } end,
  dsp = { window = { alter_zorder = function(o) return function() restack(o) end end } },
}
require("hypr.screens.fullscreen")
require("hypr.screens.raise")

local function window(address, extra)
  local w = { address = address, mapped = true, floating = true, fullscreen = 0, workspace = { name = "6" } }
  for k, v in pairs(extra or {}) do w[k] = v end
  return w
end
local function focus(w) for _, fn in ipairs(handlers) do fn(w) end end
local function expect(want, what)
  local got = {}
  for _, w in ipairs(stack) do got[#got + 1] = w.address end
  assert(table.concat(got, " ") == want, what .. ": got " .. table.concat(got, " "))
end

local a, b, c = window("a"), window("b"), window("c")
stack = { a, b, c }
focus(a)
expect("b c a", "a focused floating window comes to the front")
focus(a)
expect("b c a", "focusing it again changes nothing")
focus(nil)
expect("b c a", "losing focus changes nothing")

local tiled = window("tiled", { floating = false })
stack = { tiled, a }
focus(tiled)
expect("tiled a", "a tiled window is left alone")

local game, chat = window("game", { fullscreen = 2 }), window("chat", { allowed_over_fullscreen = true })
stack = { chat, game }
focus(chat)
expect("game chat", "a window focused over a game shows")
focus(game)
expect("chat game", "the game covers it again")
print("raise tests passed")
