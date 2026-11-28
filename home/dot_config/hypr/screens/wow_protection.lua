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

return P
