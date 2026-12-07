local G = require("geometry")

local M = {}

local HYPER = { "cmd", "alt", "ctrl" }
local HYPER_SHIFT = { "cmd", "alt", "ctrl", "shift" }

local registry = {}
local managed = {}
local desktop = { current = nil, previous = nil }

local function bind(mods, key, description, fn)
  hs.hotkey.bind(mods, key, fn)
  local prefix = mods == HYPER_SHIFT and "Hyper + Shift + " or "Hyper + "
  registry[#registry + 1] = { keys = prefix .. key:upper(), description = description, fn = fn }
end

local function plain(frame)
  return { x = frame.x, y = frame.y, w = frame.w, h = frame.h }
end

-- Remembers the frame a window had before its first placement, so it can be put back.
local function place(compute)
  local w = hs.window.focusedWindow()
  if not w then return end
  local frame, screen = plain(w:frame()), plain(w:screen():frame())
  local id = w:id()
  local entry = managed[id]
  if not entry or not G.same(frame, entry.last) then
    entry = { restore = frame }
    managed[id] = entry
  end
  entry.last = compute(frame, screen)
  w:setFrame(entry.last)
end

local function restore()
  local w = hs.window.focusedWindow()
  if not w then return end
  if w:isFullScreen() then
    w:setFullScreen(false)
    return
  end
  local entry = managed[w:id()]
  if not entry then return end
  managed[w:id()] = nil
  w:setFrame(entry.restore)
end

local function windows_of(names)
  local out = {}
  for _, name in ipairs(names) do
    local app = hs.application.get(name)
    if app then
      for _, w in ipairs(app:allWindows()) do
        if w:isStandard() then out[#out + 1] = w end
      end
    end
  end
  table.sort(out, function(a, b) return a:id() < b:id() end)
  return out
end

-- Enters the app, and pressed again steps through its windows, as the app keys do under Hyprland.
local function focus_app(names)
  if type(names) == "string" then names = { names } end
  local windows = windows_of(names)
  if #windows == 0 then
    hs.application.launchOrFocus(names[1])
    return
  end
  local focused, current = hs.window.focusedWindow(), nil
  for i, w in ipairs(windows) do
    if focused and w:id() == focused:id() then current = i end
  end
  windows[G.next_index(current, #windows)]:focus()
end

local function toggle_app(name)
  local app = hs.application.get(name)
  if app and app:isFrontmost() then
    app:hide()
  else
    hs.application.launchOrFocus(name)
  end
end

local function send_to_screen(dir)
  local w = hs.window.focusedWindow()
  if not w then return end
  local screen = w:screen()
  local target = ({ left = screen.toWest, right = screen.toEast, up = screen.toNorth, down = screen.toSouth })[dir](screen)
  if target then w:moveToScreen(target) end
end

-- Mission Control's "Switch to Desktop N" shortcuts (Ctrl + N) must be enabled in System Settings.
local function focus_desktop(n)
  if desktop.current ~= n then
    desktop.previous, desktop.current = desktop.current, n
  end
  hs.eventtap.keyStroke({ "ctrl" }, tostring(n), 0)
end

local function show_keys()
  local choices = {}
  for i, row in ipairs(registry) do
    choices[i] = { text = row.keys, subText = row.description, index = i }
  end
  local chooser = hs.chooser.new(function(choice)
    if choice then registry[choice.index].fn() end
  end)
  chooser:choices(choices)
  chooser:searchSubText(true)
  chooser:show()
end

local function placing(compute)
  return function() place(compute) end
end

function M.setup()
  local config = require("config")
  hs.window.animationDuration = 0

  local keys = {}
  for key in pairs(config.appHotkeys or {}) do keys[#keys + 1] = key end
  table.sort(keys)
  for _, key in ipairs(keys) do
    local names = config.appHotkeys[key]
    local label = type(names) == "table" and table.concat(names, " and ") or names
    bind(HYPER, key, label .. " (again: next window)", function() focus_app(names) end)
  end
  if config.toggleApp then
    local toggle = config.toggleApp
    bind(HYPER, toggle.key, toggle.app .. " (again to hide)", function() toggle_app(toggle.app) end)
  end

  bind(HYPER, "w", "Close window", function()
    local w = hs.window.focusedWindow()
    if w then w:close() end
  end)
  bind(HYPER, "f", "Maximize", placing(function(_, screen) return G.maximized(screen) end))
  bind(HYPER, "return", "Full screen", function()
    local w = hs.window.focusedWindow()
    if w then w:toggleFullScreen() end
  end)
  bind(HYPER, "m", "Back to normal size", restore)

  bind(HYPER, "left", "Snap to left half", placing(function(_, screen) return G.half(screen, "left") end))
  bind(HYPER, "right", "Snap to right half", placing(function(_, screen) return G.half(screen, "right") end))
  bind(HYPER, "up", "Move up / cycle height at top", placing(function(f, s) return G.vertical(f, s, "up") end))
  bind(HYPER, "down", "Move down / cycle height at bottom", placing(function(f, s) return G.vertical(f, s, "down") end))
  for _, dir in ipairs({ "left", "right", "up", "down" }) do
    bind(HYPER_SHIFT, dir, "Send window to the screen " .. dir, function() send_to_screen(dir) end)
  end

  bind(HYPER, "-", "Make window narrower", placing(function(f, s) return G.resize(f, s, "w", -1) end))
  bind(HYPER, "=", "Make window wider", placing(function(f, s) return G.resize(f, s, "w", 1) end))
  bind(HYPER_SHIFT, "-", "Make window shorter", placing(function(f, s) return G.resize(f, s, "h", -1) end))
  bind(HYPER_SHIFT, "=", "Make window taller", placing(function(f, s) return G.resize(f, s, "h", 1) end))

  for i = 1, 9 do
    bind(HYPER, tostring(i), "Switch to desktop " .. i, function() focus_desktop(i) end)
  end
  bind(HYPER, "tab", "Back to the previous desktop", function()
    if desktop.previous then focus_desktop(desktop.previous) end
  end)

  bind(HYPER, "h", "Keybindings (this list)", show_keys)
end

M.registry = registry

return M
