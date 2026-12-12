package.path = "home/dot_config/?.lua;" .. package.path
local execs, submaps, on_key = {}, {}, nil
hl = {
  exec_cmd = function(command) execs[#execs + 1] = command end,
  dispatch = function(command) submaps[#submaps + 1] = command.submap end,
  dsp = { submap = function(name) return { submap = name } end },
  on = function(event, fn) if event == "input.keyboard.key" then on_key = fn end end,
}
local A = require("hypr.alttab")
assert(on_key, "the module must listen to raw key events")

local SUPER_L, SUPER_R, TAB = 133, 134, 23
local function key(code, state) on_key(code, 0, state) end
local function take()
  local e, s = execs, submaps
  execs, submaps = {}, {}
  return e, s
end
local function parse(command)
  local action, id = command:match("^omarchy%-shell %-q alttab (%a+) (%S+)$")
  assert(action, "unexpected command: " .. tostring(command))
  return action, id
end

A.step("next")()
key(SUPER_L, 0)
local e, s = take()
assert(#e == 2, "a tap sends next and commit, got " .. #e)
local a1, id1 = parse(e[1])
local a2, id2 = parse(e[2])
assert(a1 == "next" and a2 == "commit", "a tap sends next, then commit")
assert(id1 == id2, "next and commit of one switch share an id")
assert(s[1] == "alttab" and s[#s] == "reset", "a tap enters the submap and leaves it")

key(SUPER_L, 0)
e, s = take()
assert(#e == 0 and #s == 0, "keyd's duplicate release must not commit again")

key(SUPER_L, 0)
key(SUPER_R, 0)
e = take()
assert(#e == 0, "a Super release outside a switch does nothing")

A.step("next")()
A.step("next")()
A.step("prev")()
key(TAB, 0)
key(SUPER_L, 1)
key(SUPER_L, 2)
e, s = take()
assert(#e == 3, "holding Cmd steps without committing")
local _, first = parse(e[1])
for _, command in ipairs(e) do
  local _, id = parse(command)
  assert(id == first, "every step of one switch shares its id")
end
assert(#s == 1 and s[1] == "alttab", "a switch enters the submap once")
assert(id1 ~= first, "each switch gets a new id")
key(SUPER_R, 0)
e, s = take()
local action, id = parse(e[1])
assert(action == "commit" and id == first and s[1] == "reset", "releasing Super_R commits too")

A.step("next")()
A.finish("cancel")()
e, s = take()
local cancel, cancel_id = parse(e[2])
local _, next_id = parse(e[1])
assert(cancel == "cancel" and cancel_id == next_id and s[#s] == "reset", "cancel ends the switch it belongs to")
key(SUPER_L, 0)
e = take()
assert(#e == 0, "the release after a cancel must not commit")

A.finish("cancel")()
e, s = take()
assert(#e == 0 and #s == 0, "a cancel outside a switch does nothing")

print("ok: alttab taps, holds, duplicate releases, cancels and switch ids")
