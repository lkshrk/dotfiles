-- Pure rules for an app's real window; no hl, so plain lua can test them.
local D = {}

function D.role(win, others, multi)
  if multi then return "main" end
  for _, other in ipairs(others) do
    if other.address ~= win.address and other.class == win.class and not other.transient
      and other.stable_id < win.stable_id then
      return "extra"
    end
  end
  return "main"
end

-- After a window of `class` closes, the address of the extra that is now the app's main window, if any.
-- A splash that outlives the settle time turns the real window into an extra; this undoes that once the splash is gone.
function D.promote(class, windows)
  local oldest
  for _, w in ipairs(windows) do
    if w.class == class then
      if not w.extra and not w.transient then return nil end
      if w.extra and (not oldest or w.stable_id < oldest.stable_id) then oldest = w end
    end
  end
  return oldest and oldest.address
end

function D.regex_escape(s)
  return (s:gsub("[%.%(%)%[%]%+%?%*%^%$%|%{%}\\]", "\\%0"))
end

return D
