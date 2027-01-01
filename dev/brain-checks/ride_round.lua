-- The straight way to a dock refused: once round by another place before the
-- ride is given up; and once given up, no ride is chosen for half an hour
-- (world/ride.lua, world/life.lua).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, chosen = {}, 0
local function count(t) local n = 0 for _, l in ipairs(said) do if l:find(t, 1, true) then n = n + 1 end end return n end
memory = { life = {}, stats = {} }
wb = setmetatable({ name = "Duntok", log = function(t) said[#said + 1] = t end, xp = function() return 0, 1000 end,
  transports = function() return {} end, riding = function() return nil end }, { __index = function() return function() end end })
local life, ride = include("life"), include("ride")
ride.allow, ride.side = true, "horde"
local mill = { name = "Tarren Mill", map = 0, x = -6, y = -942, z = 57 }
local sep = { name = "The Sepulcher", map = 0, x = 500, y = 1610, z = 126 }
local brill = { name = "Brill", map = 0, x = 2267, y = 245, z = 34 }
ride.stones = { mill, sep, brill }
local function o(t, x, y)
  return { tick = t, time = t / 4, map = 0, x = x, y = y, z = 0, level = 30, units = {}, objects = {}, items = {}, quests = {}, party = {}, presses = {},
           errands = {}, auras = {}, health = 100, max_health = 100, power = 0, max_power = 0 }
end
local route = ride.route(o(1, 0, -409), 1)
local asked, refuse = {}, {}
local function walk(obs, place) local n = place.name or "dock" asked[#asked + 1] = n return refuse[n] and "stuck" or "going" end
-- By Tarren Mill, the straight way refused.
refuse.dock = true
expect(ride.step(o(1, 0, -409), route, walk) == "going" and count("round by The Sepulcher") == 1, "straight way refused: round by the Sepulcher", said[#said])
asked = {}
expect(ride.step(o(2, 0, -409), route, walk) == "going" and asked[1] == "The Sepulcher" and #asked == 1, "and only that is walked to", asked[1])
-- There: the dock again, its way open from here.
refuse = { ["The Sepulcher"] = true } asked = {}
expect(ride.step(o(900, 500, 1600), route, walk) == "going" and asked[2] == "dock", "at the Sepulcher: on to the dock", asked[2])
expect(ride.step(o(901, 700, 1500), route, walk) == "going" and count("round by") == 1, "not back to it")
-- Refused both ways: given up, once.
memory.ride, said = nil, {}
refuse = { dock = true, ["The Sepulcher"] = true }
ride.step(o(1000, 0, -409), route, walk)
expect(ride.step(o(1001, 0, -409), route, walk) == "failed" and count("not riding for half an hour") == 1, "no way round either: given up", said[#said])
expect(ride.resting(o(1002, 0, -409)) == true and ride.resting(o(1001 + 7200, 0, -409)) == false, "for half an hour")
memory.ride.failed_till = 50000
expect(ride.resting(o(5, 0, -409)) == false, "a time from before a restart: not held to")
-- The choice while it rests: not made at all.
memory.ride = { failed_till = 8000 }
local plain = ride.route
ride.route = function(...) chosen = chosen + 1 return plain(...) end
memory.life = { stalled = true, xp_at = 1100, xp_level = 30, xp_seen = 0 }
said = {}
local side = { hubs = { { name = "Freewind Post", map = 1, x = -5478, y = -2460, z = 89, from = 25, to = 35 } } }
for t = 1200, 1240 do life.ride_away(o(t, -555, 303), side) end
expect(chosen == 0 and count("zeppelin") == 0, "ten seconds with nothing to do: no ride chosen, nothing said", count("zeppelin"))
life.ride_away(o(8001, -555, 303), side)
expect(count("zeppelin") == 1, "after the half hour: chosen again", count("zeppelin"))
-- From Felwood the straight way to Auberdine ends at a cliff: round by Astranaar, though it lies farther from the pier.
do
  memory.ride, said, ride.side, ride.stones = nil, {}, "alliance", {}
  local function k(t, x, y) local r = o(t, x, y) r.map = 1 return r end
  local boat = ride.route(k(1, 6372, -672), { map = 0, x = -11909, y = -3209 })
  refuse, asked = { dock = true }, {}
  expect(boat and boat.name == "Auberdine-Stormwind boat" and ride.step(k(1, 6372, -672), boat, walk) == "going" and count("round by Astranaar") == 1, "from Felwood: round by Astranaar", said[#said])
  asked = {}
  ride.step(k(2, 6372, -672), boat, walk)
  expect(asked[1] == "Astranaar" and #asked == 1, "and walked to", asked[1])
  refuse = { Astranaar = true }                                       -- (there)
  expect(ride.step(k(900, 2830, -284), boat, walk) == "going" and asked[#asked] == "dock", "from there to the pier", asked[#asked])
  refuse, memory.ride, said = { dock = true }, nil, {}
  expect(ride.step(k(901, 2830, -284), boat, walk) == "failed", "no way from Astranaar either: given up", said[#said])
end
if bad > 0 then error(bad .. " wrong") end
