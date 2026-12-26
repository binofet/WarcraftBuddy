-- A training trip ended by an enemy player (errands.lua): the next nearest trainer may be tried at once, the one we died
-- on the way to not at this level. By creatures, as ever: the next trip two levels on. Places as Desfay's, 26 December.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = (loadfile(BRAINS .. "/world/" .. n .. ".lua") or assert(loadfile(BRAINS .. "/" .. n .. ".lua")))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, kept = {}, nil
wb = setmetatable({ log = function(t) said[#said + 1] = t end, name = "Desfay", kept = function() return kept or {} end, keep = function(k) kept = k return true end, creature_name = function(e) return "trainer " .. e end },
                  { __index = function() return function() end end })
local NEAR, NEXT = 3156, 3325
local errands
local function obs(t, o)
  local r = { map = 1, x = -2370, y = -1880, z = 95, tick = t, time = t / 4, level = 25, race = 5, class = 4, money = 35000, units = {}, objects = {}, items = {}, party = {}, auras = {}, quests = {}, errands = {},
              free_slots = 9, health = 100, max_health = 100, power = 100, max_power = 100, power_type = 3 }
  for k, v in pairs(o or {}) do r[k] = v end
  return r
end
-- Set out for the nearest, dead 582 yd short; fight: what life.lua knows of it.
local function die(fight, before)
  inc, memory, said, kept = {}, {}, {}, nil
  errands = include("errands")
  errands.see(obs(900))
  local m = memory.errands
  m.npcs = { [NEAR] = { entry = NEAR, map = 1, x = -400, y = -3300, z = 20, teaches = true }, [NEXT] = { entry = NEXT, map = 1, x = 1850, y = -4350, z = -15, teaches = true } }
  m.trip_reset, m.trip_level = 1, before
  local npc = errands.trip_trainer(obs(960), m)
  expect(npc and npc.entry == NEAR, "sets out for the nearest", npc and npc.entry)
  m.job = { entry = NEAR, name = "3156", wanted = { train = "trip" }, since = 960, trip = { at = 960, level = m.trip_level } }
  m.trip_level = 25
  memory.life = { fight = fight }
  errands.see(obs(1000, { x = -900, y = -3000, dead = true }))
  expect(m.job == nil, "dead on the way: the trip is over")
  return m
end
local m = die({ players = true, n = 1 })
local function next_one(t, o) local n = errands.trip_trainer(obs(t, o), m) return n and n.entry end
expect(m.trip_level == nil and table.concat(said, "|"):find("killed by a player", 1, true), "by a player: the level goes back, and it is said", tostring(m.trip_level) .. " " .. table.concat(said, "|"))
expect(kept and kept.errands and kept.errands.training and kept.errands.training.trip_level == nil, "and so it is kept over a restart")
expect(next_one(1040) == NEXT, "the next nearest is tried", tostring(next_one(1040)))
expect(next_one(1000 + 3000) == NEXT, "a quarter of an hour on still not the first", tostring(next_one(4000)))
expect(next_one(4000, { x = -400, y = -3200 }) == NEAR, "but the first when we stand near it", tostring(next_one(4000, { x = -400, y = -3200 })))
expect(next_one(4000, { level = 26 }) == NEAR, "or at the next level", tostring(next_one(4000, { level = 26 })))
m = die({ players = true, n = 1 }, 23)
expect(m.trip_level == 23, "a trip before this one is not forgotten", tostring(m.trip_level))
m = die({ n = 2 })
expect(m.trip_level == 25 and next_one(4000) == nil, "by creatures: two levels, as ever", tostring(m.trip_level))
m = die(nil)
expect(m.trip_level == 25, "nothing known of the fight: as ever", tostring(m.trip_level))
expect(pcall(die, "x"), "a memory of another shape: no error")
if bad > 0 then error(bad .. " wrong") end
