local P = {}

function P.is_wow(w)
  if not w then return false end
  local class, title = w.class or "", w.title or ""
  return class == "wow.exe" or ((class == "steam_app_battlenet" or class == "battle.net.exe") and title == "World of Warcraft")
end

function P.guard(action)
  return function(...)
    local w = hl.get_active_window()
    if not w or (P.is_wow(w) and w.fullscreen == 2) then return end
    return action(...)
  end
end

-- True when the pointer is on a floating window drawn above the workspace's fullscreen one.
function P.float_at_cursor(workspace)
  local pos = hl.get_cursor_pos()
  if not pos then return false end
  for _, w in ipairs(hl.get_workspace_windows(workspace.name)) do
    if w.mapped and not w.hidden and w.floating and (w.fullscreen or 0) == 0 and (w.pinned or w.allowed_over_fullscreen)
      and pos.x >= w.at.x and pos.x < w.at.x + w.size.x and pos.y >= w.at.y and pos.y < w.at.y + w.size.y then
      return true
    end
  end
  return false
end

local function is_game(w)
  for _, tag in ipairs(type(w.tags) == "table" and w.tags or {}) do
    if tag == "game" or tag == "game*" then return true end
  end
  return false
end

-- Hyprland gives a new window no focus while a game confines the mouse.
function P.focus_new(w)
  local active = hl.get_active_window()
  if not w or not w.floating or not active or not is_game(active) or is_game(w) then return end
  -- A game's own tooltips and helper windows share its class.
  if w.class == active.class or not w.workspace or not active.workspace or w.workspace.name ~= active.workspace.name then return end
  if switch_window then switch_window("address:" .. w.address) end
end

return P
