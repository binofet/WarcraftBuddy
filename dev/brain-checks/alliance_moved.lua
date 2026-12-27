-- The Moonspray's crossing is a move of house (alliance.lua, life.moved): told
-- once, when it sets us down on the mainland; not when it is given up.
local inc, moved, sailing, island = {}, {}, true, true
local quiet = { __index = function() return function() end end }
inc.travel = setmetatable({
  island = function(p) if p.deaths or p.quest then return p.x > 8000 end return island end,        -- a trip, or us
  flying = function() return false end,
  sail = function()
    if sailing then memory.travel.sail = memory.travel.sail or { since = 1 } return true end
    memory.travel.sail = nil
    return false
  end }, quiet)
inc.life = setmetatable({ moved = function(_, from) moved[#moved + 1] = { from = from, side = rawget(inc.life, "side") } end }, quiet)
function include(n) inc[n] = inc[n] or setmetatable({}, quiet) return inc[n] end
memory = { travel = {} }
wb = setmetatable({ log = function() end }, quiet)
assert(loadfile(BRAINS .. "/world/alliance.lua"))()
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local function tick(t) decide({ tick = t, map = 1, x = island and 9800 or 6500, y = 900, z = 5, level = 12, units = {}, errands = {}, auras = {} }) end
for t = 1, 5 do tick(t) end
expect(#moved == 0, "under way: not yet", #moved)
sailing, island = false, false
for t = 6, 10 do tick(t) end
expect(#moved == 1 and moved[1].from == "Teldrassil", "set down at Auberdine: told once", #moved)
expect(moved[1] and moved[1].side and moved[1].side.moves_house == true, "the side asks for the move, and is known though life.decide has not run")
moved, sailing, island = {}, true, true
for t = 11, 13 do tick(t) end
sailing = false
for t = 14, 18 do tick(t) end
expect(#moved == 0, "given up on the island: no move", #moved)
-- One of 30 who came back for its mount: stays while the trip is on, then is shipped off, and keeps its home.
local sails, bound = 0, { map = 1, x = 10126, y = 2529 }
local sail = inc.travel.sail
inc.travel.sail = function(o) sails = sails + 1 return sail(o) end
inc.mount = { bound = function() return bound end }
local function elder(t) decide({ tick = t, map = 1, x = island and 9800 or 6500, y = 900, z = 5, level = 30, units = {}, errands = {}, auras = {} }) end
moved, sailing, island, memory.travel.sail = {}, true, true, nil
for t = 21, 25 do elder(t) end
expect(sails == 0, "on Teldrassil for a mount: not shipped off", sails)
bound = nil
for t = 26, 30 do elder(t) end
expect(sails == 5, "the mount bought: off by the boat", sails)
sailing, island = false, false
for t = 31, 33 do elder(t) end
expect(#moved == 0, "and home stays where it was", #moved)
-- One with a finished quest to hand in on the island (quest.lua's trip): stays till it is paid.
local function visits(trip) sails, sailing, island, memory.travel.sail = 0, true, true, nil memory.quest = { trip = trip } for t = 41, 45 do elder(t) end return sails end
local function to(x, y, at) return { map = 1, x = x, y = y, at = at or 40, deaths = {}, quests = { 1 } } end
expect(visits(to(10179, 2564)) == 0, "a quest to hand in at Darnassus: not shipped off", sails)
expect(visits(to(6400, 400)) == 5, "one to hand in at Auberdine: off by the boat", sails)
expect(visits(nil) == 5, "paid, no trip: off by the boat", sails)
expect(visits(to(10179, 2564, 45 - 14401)) > 0, "a trip older than quest.lua lets one be: off by the boat", sails)
expect(pcall(visits, "x") and sails == 5, "a memory of another shape: no fault", sails)
-- A taker too near for a trip is quest.lua's goal alone.
local function nears(goal, quests)
  sails, sailing, island, memory.travel.sail, memory.quest = 0, true, true, nil, { goal = goal }
  for t = 51, 55 do decide({ tick = t, map = 1, x = 9800, y = 900, z = 5, level = 25, units = {}, errands = {}, auras = {}, quests = quests }) end
  return sails
end
local paid = { { id = 6344, complete = true } }
local function goal(x, complete, quest) return { map = 1, x = x, y = 950, z = 13, quest = quest or 6344, complete = complete } end
expect(nears(goal(8694, true), paid) == 0, "a finished quest's taker in Rut'theran, no trip: not shipped off", sails)
expect(nears(goal(8694, true), {}) == 5, "handed in: off by the boat", sails)
expect(nears(goal(6400, true), paid) == 5, "its taker on the mainland: off by the boat", sails)
expect(nears(goal(8694, false), { { id = 6344 } }) == 5, "one still to be done on the island: off by the boat, as before", sails)
expect(pcall(nears, "x", paid) and sails == 5, "a goal of another shape: no fault", sails)
-- A class trip that ends on the island, as a hand-in trip.
local function class(trip)
  nears(nil, {})                                       -- (all else as there)
  sails, memory.quest, memory.travel.sail, memory.class_trip = 0, nil, nil, { trip = trip }
  for t = 56, 60 do decide({ tick = t, map = 1, x = 9800, y = 900, z = 5, level = 25, units = {}, errands = {}, auras = {}, quests = {} }) end
  memory.class_trip = nil
  return sails
end
expect(class({ map = 1, x = 10179, y = 2564, z = 1, deaths = 0, at = 40 }) == 0, "a druid on its class trip to Darnassus: not shipped off", sails)
expect(class({ map = 1, x = 6400, y = 500, z = 1, deaths = 0, at = 40 }) == 5, "a class trip to the mainland: off by the boat", sails)
expect(class({ map = 1, x = 10179, y = 2564, z = 1, deaths = 0, at = -9600 }) == 5, "one older than a class trip lasts: off by the boat", sails)
expect(class(nil) == 5 and class("x") == 5, "none, or of another shape: off by the boat", sails)
if bad > 0 then error(bad .. " wrong") end
