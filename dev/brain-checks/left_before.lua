-- Leaving a town for players, one we left before for the same reason comes
-- after the others (world/life.lua, leave_zone).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
wb = setmetatable({ log = function() end, move_to = function() return true end }, { __index = function() return function() end end })
memory = { quest = {}, stats = { idle = 0 }, life = {} }
local life = include("life")
local function town(name, x) return { name = name, map = 0, x = x, y = 0, z = 0, from = 30, to = 45 } end
local side = { hubs = { town("Hammerfall", 0), town("Tarren Mill", 2300), town("Kargath", -3300) } }
local function obs(t, x) return { tick = t, map = 0, x = x or 100, y = 0, z = 0, level = 39, race = 2, in_combat = false, moving = true, units = {}, party = {}, objects = {}, quests = {}, items = {},
  errands = {}, presses = {}, auras = {}, health = 100, max_health = 100 } end
local function leave(from, t, x)
  memory.life.leave = { till = t + 14400, map = 0, from = from, level = 36 }
  life.leave_zone(obs(t, x), side)
  local L = memory.life.leave
  return L and type(L.to) == "table" and L.to.name or tostring(L and L.to)
end
expect(leave("Hammerfall", 1000) == "Tarren Mill", "never left it: the nearest, as before")
memory.life = {}
expect(leave("Tarren Mill", 1000, 2300) == "Hammerfall", "from Tarren Mill: to Hammerfall")
local to = leave("Hammerfall", 9000)
expect(to == "Kargath", "then from Hammerfall: not back to Tarren Mill", to)
to = leave("Hammerfall", 1000 + 57601)
expect(to == "Tarren Mill", "four hours on: the nearest again", to)
-- Only that one left on the map: there after all, not nowhere.
memory.life = { left_towns = { ["Tarren Mill"] = 900 } }
side.hubs[3] = nil
to = leave("Hammerfall", 1000)
expect(to == "Tarren Mill", "no other town: there after all", to)
-- And a town over the sea that a ride reaches: there first.
do
  local ride = include("ride")
  local route, allowed = ride.route, ride.allowed
  ride.allowed = function() return true end
  ride.route = function(_, hub) return hub.map == 1 and { name = "zeppelin", from = { map = 0, x = 0, y = 0 }, to = { map = 1, x = 0, y = 0 } } or nil end
  side.hubs[3] = { name = "Freewind Post", map = 1, x = 0, y = 0, z = 0, from = 25, to = 35 }
  memory.life = { left_towns = { ["Tarren Mill"] = 900 } }
  to = leave("Hammerfall", 1000)
  expect(to == "false" and memory.life.ride and memory.life.ride.name == "zeppelin", "a ride to another map: that, not back", to)
  memory.life = {}
  to = leave("Hammerfall", 1000)
  expect(to == "Tarren Mill" and not memory.life.ride, "never left it: no ride, there as before", to)
  ride.route, ride.allowed = route, allowed
  side.hubs[3], memory.life.ride = nil, nil
end
memory.life = { left_towns = 5 }
expect(leave("Hammerfall", 1000) == "Tarren Mill", "an odd value in memory: begun afresh")
if bad > 0 then error(bad .. " wrong") end
