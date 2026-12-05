local U = require("hypr.screens.util")

local S = {}

local TOLERANCE = 2

local function differs(pos, size, other)
  return math.abs(pos - other.pos) > TOLERANCE or math.abs(size - other.size) > TOLERANCE
end

-- One axis of a frame, as an offset and size within the screen area along that axis.
function S.axis(length, cells, pos, size, toward_end, from)
  local unit = length / cells
  local function span(first, count)
    local start = math.floor(first * unit + 0.5)
    return start, math.floor((first + count) * unit + 0.5) - start
  end
  local count = math.max(1, math.min(cells, math.floor(size / unit + 0.5)))
  local first = math.max(0, math.min(cells - count, math.floor(pos / unit + 0.5)))
  local p, s = span(first, count)
  if differs(pos, size, { pos = p, size = s }) then return p, s end
  if toward_end and first + count < cells then return span(first + 1, count) end
  if not toward_end and first > 0 then return span(first - 1, count) end
  if count < cells then return span(toward_end and cells - count - 1 or 0, count + 1) end
  if from and differs(pos, size, from) then return from.pos, from.size end
  return span(toward_end and cells - 1 or 0, 1)
end

-- Per window and axis: the frame before the cycle began, and the frame the last press set.
local cycles = {}

hl.on("window.close", function(w)
  if w and w.address then cycles[w.address .. ":x"], cycles[w.address .. ":y"] = nil, nil end
end)

function S.step(w, dir)
  if not w.monitor then return end
  local a, bounds = U.area(w.monitor), U.bounds(w.monitor)
  local x, y = U.xy(w.at)
  local width, height = U.xy(w.size)
  local border = tonumber(hl.get_config("general.border_size")) or 0
  local box = { x = x - border, y = y - border, w = width + 2 * border, h = height + 2 * border }
  local horizontal = dir == "left" or dir == "right"
  local origin, length, cells, pos, size
  if horizontal then
    origin, length, cells, pos, size = math.floor(a.x), a.w, 2, box.x - math.floor(a.x), box.w
  else
    origin, length, cells = math.floor(a.y), a.h, bounds.h > bounds.w and 3 or 2
    pos, size = box.y - origin, box.h
  end
  local key = tostring(w.address or w) .. (horizontal and ":x" or ":y")
  local cycle = cycles[key]
  -- An app's minimum size can keep it larger than its cell; steps continue from the frame that was asked for.
  if cycle and math.abs(pos - cycle.placed) <= TOLERANCE and size >= cycle.last.size - TOLERANCE then
    pos, size = cycle.last.pos, cycle.last.size
  else
    cycle = { from = { pos = pos, size = size } }
  end
  local p, s = S.axis(length, cells, pos, size, dir == "right" or dir == "down", cycle.from)
  cycle.last, cycle.placed = { pos = p, size = s }, p
  cycles[key] = cycle
  if horizontal then box.x, box.w = origin + p, s else box.y, box.h = origin + p, s end
  U.frame(w, box)
  hl.dispatch(hl.dsp.window.alter_zorder({ mode = "top", window = w }))

  -- The real size is known only after the resize; a window that stayed larger is kept on screen.
  local function fit()
    local now = w.address and hl.get_window and hl.get_window("address:" .. w.address) or w
    if not now or (now ~= w and not now.mapped) then return end
    local nx, ny = U.xy(now.at)
    local nw, nh = U.xy(now.size)
    local at = (horizontal and nx or ny) - border - origin
    local extent = (horizontal and nw or nh) + 2 * border
    local inside = math.max(0, math.min(at, length - extent))
    if math.abs(inside - at) <= TOLERANCE then return end
    local target = { x = nx, y = ny }
    if horizontal then target.x = origin + inside + border else target.y = origin + inside + border end
    hl.dispatch(hl.dsp.window.move({ x = target.x, y = target.y, window = now }))
    if cycles[key] == cycle then cycle.placed = inside end
  end
  fit()
  hl.timer(fit, { timeout = 100, type = "oneshot" })
end

return S
