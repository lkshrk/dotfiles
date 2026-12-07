local M = {}

-- Terminals round their size to whole cells, so a frame rarely lands exactly where it was put.
local TOLERANCE = 40
local HEIGHTS = { 1 / 2, 1 / 3, 2 / 3 }
local STEP = 0.1
local MIN = 0.2

local function near(a, b)
  return math.abs(a - b) <= TOLERANCE
end

function M.same(a, b)
  return near(a.x, b.x) and near(a.y, b.y) and near(a.w, b.w) and near(a.h, b.h)
end

function M.maximized(screen)
  return { x = screen.x, y = screen.y, w = screen.w, h = screen.h }
end

function M.half(screen, side)
  local w = screen.w / 2
  return { x = side == "right" and screen.x + w or screen.x, y = screen.y, w = w, h = screen.h }
end

-- Keeps the window's column and anchors it to the top or bottom edge; pressed again there, it steps through HEIGHTS.
function M.vertical(frame, screen, dir)
  local function at(fraction)
    local h = screen.h * fraction
    return { x = frame.x, y = dir == "up" and screen.y or screen.y + screen.h - h, w = frame.w, h = h }
  end
  for i, fraction in ipairs(HEIGHTS) do
    local candidate = at(fraction)
    if near(frame.y, candidate.y) and near(frame.h, candidate.h) then
      return at(HEIGHTS[i % #HEIGHTS + 1])
    end
  end
  return at(HEIGHTS[1])
end

function M.resize(frame, screen, axis, sign)
  local out = { x = frame.x, y = frame.y, w = frame.w, h = frame.h }
  local size, origin = axis == "w" and "w" or "h", axis == "w" and "x" or "y"
  local wanted = out[size] + sign * screen[size] * STEP
  out[size] = math.max(screen[size] * MIN, math.min(screen[size], wanted))
  local overflow = out[origin] + out[size] - (screen[origin] + screen[size])
  if overflow > 0 then out[origin] = math.max(screen[origin], out[origin] - overflow) end
  return out
end

-- The index after `current` in a list of length `count`; 1 when current is not in it.
function M.next_index(current, count)
  if count == 0 then return nil end
  if not current then return 1 end
  return current % count + 1
end

return M
