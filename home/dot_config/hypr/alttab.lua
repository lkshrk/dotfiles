-- Hold-modifier + Tab window switching; the picker itself is the lkshrk.alttab shell plugin.
local A = {}

local MODIFIERS = {
  SUPER = { keys = { "Super_L", "Super_R" }, codes = { [133] = true, [134] = true } },
  ALT = { keys = { "Alt_L", "Alt_R" }, codes = { [64] = true, [108] = true } },
}
local switching, count, id = false, 0, nil

local function send(action)
  hl.exec_cmd("omarchy-shell -q alttab " .. action .. " " .. id)
end

-- Each IPC call is its own process, so calls can overtake each other; the id ties them to one switch.
local function step(action)
  return function()
    if not switching then
      switching = true
      count = count + 1
      id = os.time() .. "-" .. count
      hl.dispatch(hl.dsp.submap("alttab"))
    end
    send(action)
  end
end

local function finish(action)
  return function()
    if not switching then return end
    switching = false
    send(action)
    hl.dispatch(hl.dsp.submap("reset"))
  end
end

function A.setup(opts)
  local name = opts and opts.modifier or "SUPER"
  local modifier = MODIFIERS[name]
  if not modifier then error("alttab: modifier must be SUPER or ALT, got " .. tostring(name)) end

  local next_keys, prev_keys = name .. " + TAB", name .. " + SHIFT + TAB"
  o.rebind(next_keys, "Switch windows", step("next"))
  o.rebind(prev_keys, "Switch windows backwards", step("prev"))

  hl.define_submap("alttab", function()
    o.bind(next_keys, "Next window", step("next"))
    o.bind(prev_keys, "Previous window", step("prev"))
    o.bind(name .. " + ESCAPE", "Cancel window switch", finish("cancel"))
    -- Modifier presses mid-switch (Shift to step back, keyd re-sending Cmd) must not reach the catchall.
    for _, key in ipairs({ "Shift_L", "Shift_R", modifier.keys[1], modifier.keys[2] }) do
      o.bind(name .. " + " .. key, "Hold modifier in window switch", function() end)
      o.bind(name .. " + SHIFT + " .. key, "Hold modifier in window switch", function() end)
    end
    -- Any other key leaves the switcher, so a missed release can never strand the keyboard in this submap.
    o.bind("catchall", "Leave window switch", finish("cancel"))
  end)

  -- Release binds skip keys that were part of a combo, so the modifier's release after Tab only arrives as a raw key event.
  local commit = finish("commit")
  hl.on("input.keyboard.key", function(code, _, state)
    if state == 0 and modifier.codes[code] then commit() end
  end)
end

return A
