-- Cmd + Tab window switching; the picker itself is the lkshrk.alttab shell plugin.
local A = {}

local SUPER = { [133] = true, [134] = true }
local switching, count, id = false, 0, nil

local function send(action)
  hl.exec_cmd("omarchy-shell -q alttab " .. action .. " " .. id)
end

-- Each IPC call is its own process, so calls can overtake each other; the id ties them to one switch.
function A.step(action)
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

function A.finish(action)
  return function()
    if not switching then return end
    switching = false
    send(action)
    hl.dispatch(hl.dsp.submap("reset"))
  end
end

local commit = A.finish("commit")

-- Release binds skip keys that were part of a combo, so Cmd's release after Super + Tab only arrives as a raw key event.
hl.on("input.keyboard.key", function(code, _, state)
  if state == 0 and SUPER[code] then commit() end
end)

return A
