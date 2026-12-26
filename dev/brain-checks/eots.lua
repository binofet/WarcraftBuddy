-- eots.lua and eots_play.lua against a stand-in for the harness: the queue,
-- the two jumps down from the starting rock, standing at a tower to take it
-- (no click), the flag picked up and walked into a tower we hold, the step
-- out and in when nothing happened, and the captain's first orders.
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

local calls, states, told = {}, {}, {}
local none = function() return false end
wb = setmetatable({ name = "me", world_state = function(id) return states[id] or 0 end, match_ended = none, mounted = none,
  auras = function() return {} end,
  tell = function(peer, text) told[peer] = text return true end },
  { __index = function(_, k) return function(...) calls[#calls + 1] = { k, ... } return true end end })
local fought
local combat = setmetatable({
  spot = function(obs, place) return { x = place.x + 3, y = place.y, z = place.z } end,
  pick = function(obs, is_enemy, range)
    for _, u in ipairs(obs.units) do if u.distance < range and is_enemy(u) then return u end end
  end,
  fight = function(obs, enemy) fought = enemy.guid end }, { __index = function() return none end })
local inc = {}
function include(n)
  if n == "combat" then return combat end
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end

local FIELD = { { status = "in_progress", type = 7, map = 566, time = 1 } }
local function obs(t)
  local o = { tick = 2, time = 0, guid = "0000000000000101", race = 2, class = 1, map = 566, x = 2100, y = 1600, z = 1180,
              health = 100, max_health = 100, units = {}, objects = {}, auras = {}, party = {}, battlefields = FIELD }
  for k, v in pairs(t) do o[k] = v end
  return o
end
local function run(o)
  calls, fought = {}, nil
  decide(o)
  local names = {}
  for _, c in ipairs(calls) do names[#names + 1] = c[1] end
  return table.concat(names, ","), calls[1]
end
local function near(c, x, y) return c and math.abs(c[2] - x) < 0.6 and math.abs(c[3] - y) < 0.6 end

memory = {}
assert(loadfile(BRAINS .. "/eots.lua"))()

-- The queue.
local got = run(obs{ map = 530, battlefields = {}, time = 100 })
expect(got == "bg_join" and calls[1][2] == 7, "joins Eye of the Storm (type 7)", got)
expect(run(obs{ map = 530, battlefields = { { status = "invited", type = 7, map = 566, time = 1 } }, tick = 8 }) == "bg_enter", "enters")

-- The way down, as a Horde character.
local gate = { { type = 0, ready = true, distance = 5, entry = 184720, x = 1803, y = 1539 } }
expect(run(obs{ x = 1807, y = 1539, z = 1267.6, objects = gate, time = 200 }) == "", "waits behind the shut gate")
local got, first = run(obs{ x = 1807, y = 1539, z = 1267.6, time = 210 })
expect(got == "move_to" and near(first, 1838.7, 1536.0), "gate open: to the rock's edge", got)
got, first = run(obs{ x = 1838.7, y = 1536.0, z = 1252.1, time = 215, auras = { { spell = 1784 } } })
expect(got == "cancel_aura" and first[2] == 1784, "drops Stealth before the jump: it is too slow to make it", got)
got, first = run(obs{ x = 1838.7, y = 1536.0, z = 1252.1, time = 220 })
expect(got == "jump" and near(first, 1847.0, 1536.0), "jumps to the ledge", got)
expect(run(obs{ x = 1842, y = 1536.0, z = 1248, time = 221 }) == "", "nothing pressed in the air")
got, first = run(obs{ x = 1847, y = 1536.0, z = 1242.3, time = 226 })
expect(got == "move_to" and near(first, 1856.8, 1532.5), "along the ledge to its end", got)
got, first = run(obs{ x = 1856.8, y = 1532.5, z = 1238.8, time = 230 })
expect(got == "jump" and near(first, 1868.0, 1532.0), "jumps to the ground", got)
got = run(obs{ x = 1868, y = 1532, z = 1210.9, time = 240 })
expect(not got:find("jump"), "on the ground: no more jumping", got)

-- At a tower nobody holds, told to hold it: go and stand there, click nothing.
on_input("1")
got, first = run(obs{ x = 2000, y = 1700, z = 1190, time = 300 })
expect(got == "move_to", "walks to its tower", got)
got = run(obs{ x = 2046, y = 1731, z = 1190, time = 310 })
expect(got == "move_to" and not got:find("use_object"), "stands a beat at the tower, clicks nothing", got)
local foe = { guid = "e1", is_player = true, race = 1, health = 100, max_health = 100, distance = 20, x = 2050, y = 1740 }
run(obs{ x = 2046, y = 1731, z = 1190, time = 320, units = { foe } })
expect(fought == "e1", "fights an enemy at the tower", fought)

-- The flag: close by, so anybody takes it.
local flag = { guid = "f", entry = 184141, distance = 10, x = 2174.8, y = 1569.1 }
expect(run(obs{ x = 2166, y = 1565, z = 1160, time = 400, objects = { flag } }) == "approach", "walks to the flag")
flag.distance = 3
got = run(obs{ x = 2172, y = 1568, z = 1160, time = 410, objects = { flag } })
expect(got == "use_object", "clicks it", got)
foe.targeting_me, foe.distance = true, 10
got = run(obs{ x = 2172, y = 1568, z = 1160, time = 420, objects = { flag }, units = { foe } })
expect(not got:find("use_object"), "not with an enemy on us", got)
foe.targeting_me = nil

-- Carrying: to a tower of ours (blood elf is Horde's here), never mounted, into the centre.
states[2724] = 1
local carry = { { spell = 34976 } }
local o = obs{ x = 2150, y = 1560, z = 1160, time = 500, auras = carry, move_remaining = 300, tick = 3 }
got, first = run(o)
expect(got:find("tell_party") and near(calls[#calls], 2048.8, 1393.7), "carrier tells the raid and heads for our tower", got)
expect(o.move_remaining == 0, "and leaves no long way for the class library to ride")
run(obs{ x = 2048.8, y = 1393.7, z = 1194.5, time = 510, auras = carry })
got, first = run(obs{ x = 2048.8, y = 1393.7, z = 1194.5, time = 514, auras = carry })
expect(got == "move_to" and not near(first, 2048.8, 1393.7), "still carrying after three seconds: steps out", got)
got = run(obs{ x = 2050, y = 1395, z = 1194.5, time = 515, auras = carry, moving = true })
expect(got == "", "keeps going out", got)
got, first = run(obs{ x = 2054, y = 1397, z = 1194.5, time = 516, auras = carry })
expect(got == "move_to" and near(first, 2048.8, 1393.7), "and walks in again", got)
states[2724] = nil

-- The captain: with one character, its own tower first.
memory.eots.fixed = nil
states[2725], states[2722], states[2731], states[2728] = 1, 1, 1, 1
run(obs{ x = 1900, y = 1540, z = 1200, time = 600, is_leader = true, tick = 3 })
expect(memory.eots.order and (memory.eots.order.node == 1 or memory.eots.order.node == 2), "captain sends itself to a home tower",
       memory.eots.order and memory.eots.order.node)
eots_heard = include("eots_play").heard
eots_heard("peer", "go 5 2")
expect(memory.eots.order.node == 5, "an order for the flag is taken")
eots_heard("peer", "flag 2100 1500")
expect(memory.eots.carrier and memory.eots.carrier.x == 2100, "the carrier's word is kept")

-- Too few for a place: wait at its edge, then another tower; never in alone.
memory.eots.gather, memory.eots.detour, memory.eots.own_choice = nil, nil, nil
local function crowd(n, race, x, y, d)
  local t = {}
  for i = 1, n do t[i] = { guid = race .. "-" .. i, is_player = true, race = race, health = 100, max_health = 100, distance = d, x = x, y = y } end
  return t
end
local function edge(t, units, more)
  eots_heard("peer", "go 1 0")
  memory.eots.order.at = t
  local o = { x = NODE1.x, y = NODE1.y - 70, z = 1190, time = t, units = units, moving = true, in_combat = true }
  for k, v in pairs(more or {}) do o[k] = v end
  return run(obs(o))
end
NODE1 = { x = 2044, y = 1730 }
local three = crowd(3, 1, 2044, 1730, 70)
expect(edge(700, three) == "stop", "one for three: stops short of the tower, even with combat not over")
expect(not edge(715, three, { moving = false }):find("move_to"), "still waiting after fifteen seconds")
got = edge(721, three, { moving = false })
expect(memory.eots.detour and memory.eots.detour.from == 1 and memory.eots.detour.node ~= 1, "nobody came: another tower", got)
got, first = edge(722, three, { moving = false })
expect(got:find("move_to") and not near(first, 2044, 1730), "and walks there", got)
edge(760, three)
expect(not memory.eots.detour, "the detour ends")
memory.eots.gather = nil
local both = crowd(3, 1, 2044, 1730, 70)
for _, u in ipairs(crowd(2, 2, 2044, 1662, 10)) do both[#both + 1] = u end
got, first = edge(800, both, { moving = false })
expect(got:find("move_to"), "three for three: goes in", got)
three[1].targeting_me, three[1].distance = true, 20
edge(810, three)
expect(fought == "1-1", "an enemy on us is fought, not waited for", fought)
NODE1 = nil

local stray
for k in pairs(memory) do if k ~= "eots" and k ~= "goal" and k ~= "focus" and k ~= "resting" and k ~= "benched" and k ~= "left_at" then stray = k end end
expect(not stray, "state only in memory.eots", stray)

if bad > 0 then error(bad .. " wrong") end
