package.path = "home/dot_config/?.lua;" .. package.path
local execs, submaps, on_key = {}, {}, nil
local binds, inside = {}, nil
hl = {
  exec_cmd = function(command) execs[#execs + 1] = command end,
  dispatch = function(command) submaps[#submaps + 1] = command.submap end,
  dsp = { submap = function(name) return { submap = name } end },
  on = function(event, fn) if event == "input.keyboard.key" then on_key = fn end end,
  define_submap = function(name, fn)
    inside, binds[name] = name, {}
    fn()
    inside = nil
  end,
}
o = {
  bind = function(keys, _, fn) binds[inside or "global"][keys] = fn end,
  rebind = function(keys, _, fn)
    assert(not inside, "a rebind inside the submap would unbind the global key")
    binds.global[keys] = fn
  end,
}

local function load(opts)
  package.loaded["hypr.alttab"] = nil
  binds, on_key = { global = {} }, nil
  local module = require("hypr.alttab")
  assert(not on_key and not next(binds.global), "loading the module alone must not bind anything")
  module.setup(opts)
  assert(on_key, "setup must listen to raw key events")
end

load()
local next_window = binds.global["SUPER + TAB"]
local prev_window = binds.global["SUPER + SHIFT + TAB"]
local cancel_switch = binds.alttab["SUPER + ESCAPE"]
assert(next_window and prev_window and cancel_switch, "setup defaults to Super")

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

next_window()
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

next_window()
next_window()
prev_window()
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

next_window()
cancel_switch()
e, s = take()
local cancel, cancel_id = parse(e[2])
local _, next_id = parse(e[1])
assert(cancel == "cancel" and cancel_id == next_id and s[#s] == "reset", "cancel ends the switch it belongs to")
key(SUPER_L, 0)
e = take()
assert(#e == 0, "the release after a cancel must not commit")

cancel_switch()
e, s = take()
assert(#e == 0 and #s == 0, "a cancel outside a switch does nothing")

for modifier, codes in pairs({ SUPER = { 133, 134 }, ALT = { 64, 108 } }) do
  load({ modifier = modifier })
  local prefix = modifier .. " + "
  local name = modifier == "ALT" and "Alt" or "Super"
  local submap = binds.alttab
  for _, keys in ipairs({ "TAB", "SHIFT + TAB" }) do
    assert(binds.global[prefix .. keys] and submap[prefix .. keys], modifier .. " binds " .. keys)
  end
  for _, held in ipairs({ "Shift_L", "Shift_R", name .. "_L", name .. "_R" }) do
    assert(submap[prefix .. held] and submap[prefix .. "SHIFT + " .. held], held .. " must not reach the catchall")
    submap[prefix .. held]()
  end
  for _, code in ipairs(codes) do
    binds.global[prefix .. "TAB"]()
    submap[prefix .. "TAB"]()
    submap[prefix .. "SHIFT + TAB"]()
    key(modifier == "ALT" and 133 or 64, 0)
    e = take()
    assert(#e == 3, "releasing another modifier does not commit")
    key(code, 0)
    e, s = take()
    assert(#e == 1 and parse(e[1]) == "commit" and s[1] == "reset", modifier .. " release commits")
  end
  for _, leave in ipairs({ prefix .. "ESCAPE", "catchall" }) do
    binds.global[prefix .. "TAB"]()
    submap[leave]()
    e, s = take()
    assert(parse(e[2]) == "cancel" and s[#s] == "reset", leave .. " cancels")
  end
end

assert(not pcall(load, { modifier = "HYPER" }), "an unknown modifier is an error")

print("ok: alttab setup, taps, holds, duplicate releases, cancels and switch ids")
