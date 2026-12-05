local U = require("hypr.screens.util")

local S = {}

function S.step(w, dir)
  if not w.monitor then return end
  local a, bounds = U.area(w.monitor), U.bounds(w.monitor)
  local x, y = U.xy(w.at)
  local width, height = U.xy(w.size)
  local border = tonumber(hl.get_config("general.border_size")) or 0
  local box = { x = x - border, y = y - border, w = width + 2 * border, h = height + 2 * border }
  if dir == "left" or dir == "right" then
    local middle = math.floor(a.w / 2)
    box.x = math.floor(a.x) + (dir == "right" and middle or 0)
    box.w = dir == "right" and a.w - middle or middle
  else
    local sections = bounds.h > bounds.w and 3 or 2
    local unit = a.h / sections
    local edge = dir == "up" and a.y or a.y + a.h
    local at_edge = dir == "up" and box.y <= edge + 1 or dir == "down" and box.y + box.h >= edge - 1
    if at_edge then
      local count = math.max(1, math.min(sections, math.floor(box.h / unit + 0.5)))
      count = count % sections + 1
      box.h = math.floor(a.h * count / sections)
      box.y = dir == "up" and a.y or a.y + a.h - box.h
    else
      local target = box.y + (dir == "up" and -unit or unit)
      box.y = math.floor(math.max(a.y, math.min(a.y + a.h - box.h, target)) + 0.5)
    end
  end
  U.frame(w, box)
  hl.dispatch(hl.dsp.window.alter_zorder({ mode = "top", window = w }))
end

return S
