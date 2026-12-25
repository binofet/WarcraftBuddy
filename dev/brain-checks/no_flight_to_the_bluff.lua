-- No flight to the top of Thunder Bluff for a place below it where its lifts do
-- not carry us (world/travel.lua, plan and reaches). From up there flights are taken.
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local NODES = {
  { id = 22, map = 1, x = -1197, y = 26, z = 177, name = "Thunder Bluff, Mulgore", horde = true },
  { id = 77, map = 1, x = -2384, y = -1880, z = 96, name = "Camp Taurajo, The Barrens", horde = true },
  { id = 30, map = 1, x = -5407, y = -2419, z = 90, name = "Freewind Post, Thousand Needles", horde = true },
}
local inc, asked, moved
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function world(known, carried)
  inc, asked, moved, memory = {}, nil, nil, { travel = { air = { known = {}, asked = {} } } }
  for _, n in ipairs(NODES) do if known[n.id] then memory.travel.air.known[n.id] = n end end
  wb = setmetatable({ log = function() end, quest = function() return { level = 26, players = carried and 0 or nil } end, ground_levels = function() return 5, 5 end, taxi_nodes = function(map) return map == 1 and NODES or {} end,
    path = function(x, y, z) return { points = { { x, y, z } }, length = 3000 } end, taxi = function() end, taxi_board = function() end,
    taxi_ask = function(g) asked = g end, move_to = function(x, y) moved = { x = x, y = y } return true end }, { __index = function() return function() end end })
  return include("travel")
end
local function obs(x, y, z) return { map = 1, x = x, y = y, z = z, tick = 1000, level = 31, race = 6, money = 60000, objects = {}, items = {}, auras = {}, errands = {},
  units = { { guid = "M", x = x + 3, y = y, z = z, distance = 3, npc_flags = 0x2000, hostile = false, dead = false } } } end
local BLOODHOOF = { map = 1, x = -2276, y = -400, z = -9 }
local function bound(T, o, place) T.to(o, place, 5) local a = memory.travel.air return a.ask and a.ask.fly or nil end
local all = { [22] = true, [77] = true, [30] = true }
local T = world(all)
expect(bound(T, obs(-5407, -2419, 90), BLOODHOOF) == 77, "Freewind Post to Bloodhoof Village: by Camp Taurajo", memory.travel.air.ask and memory.travel.air.ask.fly)
T = world({ [22] = true, [30] = true })
expect(bound(T, obs(-5407, -2419, 90), BLOODHOOF) == nil, "Camp Taurajo not known: on foot, not to the bluff")
expect(not T.reaches(obs(-5407, -2419, 90), BLOODHOOF), "and the village is not said to be reached by air")
T = world(all)
expect(bound(T, obs(-5407, -2419, 90), { map = 1, x = -1250, y = 60, z = 128 }) == 22, "bound for the bluff itself: there", memory.travel.air.ask and memory.travel.air.ask.fly)
T = world(all)
expect(bound(T, obs(-1197, 26, 177), { map = 1, x = -2300, y = -2000, z = 95 }) == 77, "up there: a flight down is taken", memory.travel.air.ask and memory.travel.air.ask.fly)
T = world(all)
T.to(obs(-1500, -600, 0), { map = 1, x = -5400, y = -2400, z = 90 }, 5)
expect(not (moved and math.abs(moved.x + 1197) < 20), "below the bluff: not to its flight master", moved and moved.x)
T = world(all, true)
expect(bound(T, obs(-5407, -2419, 90), BLOODHOOF) == 22, "where lifts carry us: to the bluff, and down by one", memory.travel.air.ask and memory.travel.air.ask.fly)
if bad > 0 then error(bad .. " wrong") end
