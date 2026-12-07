package.path = "home/dot_hammerspoon/dot_config/hammerspoon/?.lua;" .. package.path

local function check(ok, message)
  if not ok then
    io.stderr:write("FAIL: " .. message .. "\n")
    os.exit(1)
  end
end

local G = require("geometry")
local screen = { x = 0, y = 25, w = 1600, h = 1000 }

local left = G.half(screen, "left")
check(left.x == 0 and left.w == 800 and left.h == 1000, "left half")
check(G.half(screen, "right").x == 800, "right half")

local top = G.vertical({ x = 800, y = 300, w = 800, h = 400 }, screen, "up")
check(top.x == 800 and top.w == 800 and top.y == 25 and top.h == 500, "up keeps the column and takes the top half")
local third = G.vertical(top, screen, "up")
check(math.abs(third.h - 1000 / 3) < 1 and third.y == 25, "up again cycles to a third")
local two_thirds = G.vertical(third, screen, "up")
check(math.abs(two_thirds.h - 2000 / 3) < 1, "up a third time cycles to two thirds")
check(G.vertical(two_thirds, screen, "up").h == 500, "the height cycle wraps")
local bottom = G.vertical(top, screen, "down")
check(bottom.y == 525 and bottom.h == 500, "down moves to the bottom half")
check(G.vertical({ x = 0, y = 31, w = 800, h = 492 }, screen, "up").h < 400, "a frame rounded by the app still cycles")

local wider = G.resize({ x = 800, y = 25, w = 800, h = 1000 }, screen, "w", 1)
check(wider.w == 960 and wider.x == 640, "wider grows by a tenth and stays on screen")
check(G.resize({ x = 0, y = 25, w = 330, h = 1000 }, screen, "w", -1).w == 320, "narrower stops at a fifth")
check(G.resize({ x = 0, y = 25, w = 1600, h = 1000 }, screen, "h", 1).h == 1000, "taller stops at the screen")
check(G.next_index(nil, 3) == 1 and G.next_index(3, 3) == 1 and G.next_index(1, 3) == 2, "window cycle order")
check(G.next_index(nil, 0) == nil, "no windows, nothing to cycle to")

local bound, strokes, launched = {}, {}, {}
local focused_window
local function window(id, frame)
  local w = { _frame = frame, _full = false, closed = false, focused = 0 }
  function w:id() return id end
  function w:frame() return self._frame end
  function w:setFrame(f) self._frame = f end
  function w:screen() return { frame = function() return screen end, toWest = function() end, toEast = function() end } end
  function w:isStandard() return true end
  function w:isFullScreen() return self._full end
  function w:setFullScreen(v) self._full = v end
  function w:toggleFullScreen() self._full = not self._full end
  function w:close() self.closed = true end
  function w:focus() focused_window = self end
  return w
end
local one, two = window(1, { x = 100, y = 100, w = 500, h = 400 }), window(2, { x = 0, y = 25, w = 300, h = 300 })
focused_window = one
local apps = { Ghostty = { allWindows = function() return { two, one } end, isFrontmost = function() return false end } }

---@diagnostic disable-next-line: lowercase-global
hs = {
  hotkey = { bind = function(mods, key, fn)
    local id = table.concat(mods, "+") .. "+" .. key
    check(not bound[id], "bound twice: " .. id)
    bound[id] = fn
  end },
  window = { focusedWindow = function() return focused_window end },
  application = {
    get = function(name) return apps[name] end,
    launchOrFocus = function(name) launched[#launched + 1] = name end,
  },
  eventtap = { keyStroke = function(_, key) strokes[#strokes + 1] = key end },
  chooser = { new = function() return { choices = function() end, searchSubText = function() end, show = function() end } end },
}

local hotkeys = require("hotkeys")
hotkeys.setup()
local function press(key, shift) bound["cmd+alt+ctrl+" .. (shift and "shift+" or "") .. key]() end

for _, key in ipairs({ "a", "b", "c", "d", "e", "n", "r", "s", "t", "v", "/", "w", "m", "f", "return", "h", "tab", "-", "=", "1", "9" }) do
  check(bound["cmd+alt+ctrl+" .. key], "Hyper + " .. key .. " is not bound")
end
check(bound["cmd+alt+ctrl+shift+left"] and bound["cmd+alt+ctrl+shift+="], "Hyper + Shift keys are not bound")
check(bound["cmd+alt+ctrl+o"], "Hyper + O is not bound")
check(#hotkeys.registry > 30, "the key list is incomplete")

press("m")
check(one._frame.w == 1600 and one._frame.h == 1000, "maximize fills the screen")
press("left")
check(one._frame.w == 800, "snap after maximize")
press("f")
check(one._frame.x == 100 and one._frame.w == 500 and one._frame.h == 400, "F restores the frame from before the first placement")
press("return")
check(one._full, "Return enters full screen")
press("f")
check(not one._full, "F leaves full screen")

press("t")
check(focused_window == two, "the app key steps to the app's next window")
press("t")
check(focused_window == one, "and wraps around")
press("b")
check(launched[1] == "Microsoft Edge", "an app that is not running is launched")
press("s")
check(launched[2] == "Signal", "a multi-app key launches the first app")

press("tab")
check(#strokes == 0, "Tab does nothing before any desktop switch")
press("2"); press("5"); press("tab")
check(strokes[#strokes] == "2", "Tab returns to the previous desktop")
press("tab")
check(strokes[#strokes] == "5", "and back again")

press("w")
check(one.closed, "W closes the focused window")

print("PASS: hammerspoon geometry and hotkeys")
