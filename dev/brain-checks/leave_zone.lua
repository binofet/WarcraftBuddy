-- Leaving the zone (world/life.lua leave_zone; Thrall, 24 Dec): a town
-- closed for players five or more levels over us means another town on the
-- map for the hour, chosen from the data: outside the closed ground, where
-- none of ours saw an enemy player this hour, one whose levels fit first,
-- else any town of ours rather than standing.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local client = assert(loadfile(BRAINS .. "/../../dev/brain-checks/client/strict.lua"))()
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, board
local function has(t) for _, l in ipairs(said) do if l:find(t, 1, true) then return true end end return false end
local function setup()
  inc, memory, said, board = {}, { life = {}, stats = { stuck = 0, idle = 0 } }, {}, {}
  wb = setmetatable({ name = "Dunnus", log = function(t) said[#said + 1] = t end,
    move_to = function() return true end,
    post = function(b, t) board[b] = board[b] or {} board[b].dunnus = client.board(b, t) end,
    posters = function(b) local o = {} for n in pairs(board[b] or {}) do o[#o + 1] = n end return o end,
    posted = function(b, n) return board[b] and board[b][n] or {} end },
    { __index = function() return function() end end })
  return include("life"), include("quest")
end
local side = { hubs = {
  { name = "Tarren Mill", map = 0, x = 0, y = -900, z = 0, from = 19, to = 30 },
  { name = "The Sepulcher", map = 0, x = 500, y = 1600, z = 0, from = 10, to = 20 },
  { name = "Hammerfall", map = 0, x = -900, y = -3500, z = 0, from = 30, to = 40 },
  { name = "Splintertree Post", map = 1, x = 2300, y = -2500, z = 0, from = 19, to = 28 } } }
local function o(t, level, units)
  return { tick = t, time = 1000000 + t / 4, map = 0, x = -100, y = -800, z = 0, level = level or 31, in_combat = false, moving = false,
           units = units or {}, objects = {}, party = {}, quests = {}, items = {}, errands = {}, presses = {}, auras = {},
           health = 100, max_health = 100, power = 100, max_power = 100, power_type = 0 }
end

-- No leave asked: nothing.
local life, quest = setup()
expect(life.leave_zone(o(10), side) == false, "no town closed for stronger players: nothing")
-- Tarren Mill closed for players of 38, a character of 31: to Hammerfall, whose levels fit.
life, quest = setup()
quest.contest(o(10), 0, -900, 1500, 14400)
memory.life.leave = { till = 10 + 14400, map = 0, from = "Tarren Mill", level = 38 }
expect(life.leave_zone(o(20), side) == true and has("players of level 38 hold Tarren Mill: leaving for Hammerfall"), "31, Tarren Mill held by a 38: leaving for Hammerfall", said[#said])
expect(memory.life.leave.to and memory.life.leave.to.name == "Hammerfall", "chosen once")
-- At 28 Hammerfall (30-40) will do, two under its range, before a town that does not fit.
life, quest = setup()
quest.contest(o(10), 0, -900, 1500, 14400)
memory.life.leave = { till = 10 + 14400, map = 0, from = "Tarren Mill", level = 38 }
life.leave_zone(o(20, 28), side)
expect(memory.life.leave.to and memory.life.leave.to.name == "Hammerfall", "28: Hammerfall, two under its range", memory.life.leave.to and memory.life.leave.to.name)
-- One of ours saw an enemy player by Hammerfall this hour: out the far side, to any town of ours.
life, quest = setup()
quest.contest(o(10), 0, -900, 1500, 14400)
board.foesseen = { dunhil = { seen = { Hammerfall = 1000000 - 600 } } }
memory.life.leave = { till = 10 + 14400, map = 0, from = "Tarren Mill", level = 38 }
life.leave_zone(o(20), side)
expect(memory.life.leave.to and memory.life.leave.to.name == "The Sepulcher" and has("leaving for The Sepulcher"),
       "an enemy seen by Hammerfall ten minutes ago: the Sepulcher, rather than standing", memory.life.leave.to and memory.life.leave.to.name)
-- The sighting two hours old: Hammerfall again.
life, quest = setup()
quest.contest(o(10), 0, -900, 1500, 14400)
board.foesseen = { dunhil = { seen = { Hammerfall = 1000000 - 7200 } } }
memory.life.leave = { till = 10 + 14400, map = 0, from = "Tarren Mill", level = 38 }
life.leave_zone(o(20), side)
expect(memory.life.leave.to and memory.life.leave.to.name == "Hammerfall", "a sighting two hours old: no bar")
-- The hour over, or on another map: forgotten.
life, quest = setup()
memory.life.leave = { till = 10 + 14400, map = 0, from = "Tarren Mill", level = 38 }
expect(life.leave_zone(o(10 + 14401), side) == false and memory.life.leave == nil, "the hour over: forgotten")
-- A sighting is posted for the towns within 1,500 yd, once in five minutes.
life, quest = setup()
local foe = { guid = "p", is_player = true, hostile = true, level = 38, x = -90, y = -800, z = 0, distance = 10 }
life.sight(o(103, 31, { foe }), side)   -- not looked on this tick
life.sight(o(104, 31, { foe }), side)
expect(board.foesseen and board.foesseen.dunnus and board.foesseen.dunnus.seen["Tarren Mill"] and not board.foesseen.dunnus.seen["Hammerfall"],
       "an enemy player in sight 800 yd from Tarren Mill: posted for it, not for Hammerfall")
expect(life.sighted(o(105), side.hubs[1]) == true and life.sighted(o(105), side.hubs[3]) == false, "and read back: Tarren Mill sighted, Hammerfall not")
-- A town where an enemy player was seen comes after one where none was, and is not ruled out.
life, quest = setup()
memory.life.leave = { till = 14400 + 400, map = 0, from = "Tarren Mill", level = 38 }
board.foesseen = { other = { seen = { ["Hammerfall"] = 1000000 + 100, ["The Sepulcher"] = 1000000 + 100 } } }
said = {}
expect(life.leave_zone(o(400), side) == true and has("leaving for Hammerfall"), "every other town sighted: the one that fits, not staying", said[1])
-- The hour up and the town held still: away for another, its ground closed again.
life, quest = setup()
memory.life.leave = { till = 500, map = 0, from = "Tarren Mill", level = 38, to = side.hubs[3], there = true, tries = 3 }
board.foesseen = { other = { seen = { ["Tarren Mill"] = 1000000 + 100 } } }
said = {}
life.leave_zone(o(500), side)   -- (and the town to go to is chosen anew)
expect(memory.life.leave and memory.life.leave.till == 500 + 14400 and has("held still") and
       quest.contested(o(501), side.hubs[1]), "the hour up, an enemy seen by the town this hour: away for another", said[1])
expect((memory.life.leave.tries or 0) == 0, "and its three tries at a town are new", memory.life.leave.tries)
-- The hour up and nobody seen there: over.
life, quest = setup()
memory.life.leave = { till = 500, map = 0, from = "Tarren Mill", level = 38, to = side.hubs[3], there = true }
expect(life.leave_zone(o(500), side) == false and memory.life.leave == nil, "the hour up, nobody seen there: over")
-- No other town of ours on the map: a town a ride reaches, its levels nearest ours.
life, quest = setup()
do
  local ride = include("ride")
  ride.allow = true
  ride.route = function(_, to) return to.map == 1 and { name = "Undercity-Orgrimmar zeppelin", to = to.name } or nil end
  local lone = { hubs = { side.hubs[1], side.hubs[4], { name = "Razor Hill", map = 1, x = 340, y = -4686, z = 16, from = 5, to = 12 } } }
  memory.life.leave = { till = 14400 + 400, map = 0, from = "Tarren Mill", level = 38 }
  said = {}
  expect(life.leave_zone(o(400), lone) == false and memory.life.ride and memory.life.ride.to == "Splintertree Post" and has("to the Undercity-Orgrimmar zeppelin, for Splintertree Post"),
         "no other town here: the ride to the town nearest our level", said[1])
  ride.allow = false
  life, quest = setup()
  include("ride").route = ride.route
  memory.life.leave = { till = 14400 + 400, map = 0, from = "Tarren Mill", level = 38 }
  expect(life.leave_zone(o(400), lone) == false and memory.life.ride == nil, "not allowed to ride: none set")
end
-- A policy with one hub (a resident's inn) and a list of towns: the town to leave for comes from the towns.
life, quest = setup()
do
  local inn = { name = "Tarren Mill Inn", map = 0, x = 0, y = -900, z = 0, from = 1, to = 80 }
  local res = { hubs = { inn }, towns = side.hubs }
  memory.life.leave = { till = 14400 + 400, map = 0, from = "Tarren Mill Inn", level = 38 }
  said = {}
  expect(life.leave_zone(o(400), res) == true and has("leaving for Hammerfall"), "one hub and a list of towns: leaves for a town of the list", said[1])
  life, quest = setup()
  memory.life.leave = { till = 14400 + 400, map = 0, from = "Tarren Mill Inn", level = 38 }
  said = {}
  expect(life.leave_zone(o(400), { hubs = { inn } }) == false and has("no other town of ours is free"), "one hub and no list: as before, none found", said[1])
  -- The hour up: the town left is found among the hubs though it is not in the towns.
  life, quest = setup()
  memory.life.leave = { till = 500, map = 0, from = "Tarren Mill Inn", level = 38, to = side.hubs[3], there = true }
  board.foesseen = { other = { seen = { ["Tarren Mill Inn"] = 1000000 + 100 } } }
  said = {}
  life.leave_zone(o(500), res)
  expect(memory.life.leave and memory.life.leave.till == 500 + 14400, "held still: the inn found among the hubs, away for another hour", said[1])
end
-- No town to leave for and no ride: when nothing else is found to do, the ground is open again.
do
  local lone = { hubs = { side.hubs[1] } }
  local function held()
    life, quest = setup()
    quest.contest(o(10), 0, -900, 1500, 14400)
    quest.contest({ map = 1, tick = 10 }, 0, 0, 1500, 14400)
    memory.life.leave = { till = 10 + 14400, map = 0, from = "Tarren Mill", level = 38 }
  end
  held()
  expect(life.no_way_out(o(20)) == false and quest.contested(o(20), side.hubs[1]), "not yet asked where to go: closed")
  life.leave_zone(o(20), lone)
  memory.life.ride = { name = "a boat" }
  expect(life.no_way_out(o(21)) == false and quest.contested(o(21), side.hubs[1]), "on the way to a ride: closed")
  memory.life.ride = nil
  expect(life.no_way_out(o(22)) == true and memory.life.leave == nil and not quest.contested(o(22), side.hubs[1]) and has("open to us again"),
         "no town, no ride: open again, and the leave is over", said[#said])
  expect(quest.contested({ map = 1, tick = 22 }, { x = 10, y = 10 }), "ground closed on another map stays closed")
  held()
  life.leave_zone(o(20), side)
  expect(life.no_way_out(o(21)) == false and quest.contested(o(21), side.hubs[1]), "a town to leave for: closed")
end
-- No town left here that suits our level: the ride to one on another map nearer our level.
do
  local function with_ride(allow)
    life, quest = setup()
    local ride = include("ride")
    ride.allow = allow
    ride.route = function(_, to) return type(to) == "table" and to.map == 1 and { name = "Undercity-Orgrimmar zeppelin", to = to.name } or nil end
    memory.life.leave = { till = 14400 + 400, map = 0, from = "Tarren Mill", level = 40 }
    said = {}
  end
  -- Dunhil, 30: Tarren Mill held, Hammerfall closed too; the Sepulcher (10 to 20) is all that is left here.
  with_ride(true)
  quest.contest(o(390, 30), -900, -3500, 1500, 14400)
  expect(life.leave_zone(o(400, 30), side) == false and memory.life.ride and memory.life.ride.to == "Splintertree Post" and
         has("no town here suits level 30: to the Undercity-Orgrimmar zeppelin, for Splintertree Post"), "every town of our level closed: the ride", said[1])
  expect(life.leave_zone(o(401, 30), side) == false and #said == 1, "and said once; the ride is ride_away's to steer", #said)
  -- Not allowed to ride: the town that is left, as before.
  with_ride(false)
  quest.contest(o(390, 30), -900, -3500, 1500, 14400)
  expect(life.leave_zone(o(400, 30), side) == true and has("leaving for The Sepulcher") and memory.life.ride == nil, "no ride allowed: the town left here", said[1])
  -- Hammerfall free and of our level: walked to, no ride.
  with_ride(true)
  expect(life.leave_zone(o(400, 30), side) == true and has("leaving for Hammerfall") and memory.life.ride == nil, "a town of our level free here: no ride", said[1])
  -- No way to the town chosen: not that one again; the next choice (here the ride).
  with_ride(true)
  wb.move_to = function() return false, "no path" end
  life.leave_zone(o(400, 30), side)
  for t = 401, 420 do life.leave_zone(o(t, 30), side) end
  expect(has("no way on to Hammerfall") and memory.life.ride and memory.life.ride.to == "Splintertree Post", "no way to Hammerfall: the ride, not standing", said[#said])
  -- The hour up and held still: the choice is made anew.
  with_ride(false)
  memory.life.leave = { till = 500, map = 0, from = "Tarren Mill", level = 40, to = false, there = true }
  board.foesseen = { other = { seen = { ["Tarren Mill"] = 1000000 + 100 } } }
  life.leave_zone(o(500, 30), side)
  expect(memory.life.leave.to and memory.life.leave.to.name == "Hammerfall", "held still: chosen anew, where none was found before", said[#said])
end
-- A far place (hub.far) is walked to only within 8,000 yd.
do
  local far = { hubs = { side.hubs[1], side.hubs[2],
    { name = "Grom'gol Base Camp", map = 0, x = -12434, y = 212, z = 2, from = 30, to = 40, far = true },
    { name = "Kargath", map = 0, x = -6650, y = -2149, z = 245, from = 28, to = 45, far = true } } }
  life, quest = setup()
  memory.life.leave = { till = 14400 + 400, map = 0, from = "Tarren Mill", level = 40 }
  said = {}
  expect(life.leave_zone(o(400, 30), far) == true and has("leaving for Kargath"), "a far place of our level 6,700 yd off: taken; one 12,000 yd off: not", said[1])
  far.hubs[4] = nil
  life, quest = setup()
  memory.life.leave = { till = 14400 + 400, map = 0, from = "Tarren Mill", level = 40 }
  said = {}
  expect(life.leave_zone(o(400, 30), far) == true and has("leaving for The Sepulcher"), "only the one 12,000 yd off fits: not walked to", said[1])
end
-- Out of a town's country by its own way in (hub.via), toward a place beyond it.
do
  local tm = { name = "Tarren Mill", map = 0, x = 0, y = -900, z = 0, from = 19, to = 30, via = { map = 0, x = 150, y = 1100, z = 0 } }
  local brill = { name = "Brill", map = 0, x = 2267, y = 245, z = 0, from = 5, to = 12 }
  local ham = { name = "Hammerfall", map = 0, x = -900, y = -3500, z = 0, from = 30, to = 40 }
  local sd = { hubs = { tm, brill, ham } }
  life, quest = setup()
  local went = {}
  wb.move_to = function(x, y) went[#went + 1] = { x = x, y = y } return true end
  local mem = {}
  expect(life.out_by_via(o(400, 26), sd, brill, mem) == true and went[1] and math.abs(went[1].x - 150) < 60 and math.abs(went[1].y - 1100) < 60,
         "from by Tarren Mill toward Brill: first to Tarren Mill's way point", went[1] and (went[1].x .. " " .. went[1].y))
  mem = {}
  went = {}
  expect(life.out_by_via(o(400, 30), sd, ham, mem) == false and mem.via_done and #went == 0, "toward Hammerfall, which the way point leads away from: straight")
  local ob = o(401, 26) ob.x, ob.y = 150, 1090
  mem = {}
  expect(life.out_by_via(ob, sd, brill, mem) == false and mem.via_done, "at the way point: passed, and on to the town")
  expect(life.out_by_via(o(402, 26), sd, brill, mem) == false, "once passed, not asked again")
  -- The real places: the road point is further from Brill and the tower than the town is.
  tm.x, tm.y, tm.via = -6, -942, { map = 0, x = -512, y = 702, z = 90 }
  local at_tm = function(t, l) local ob = o(t, l) ob.x, ob.y = -6, -942 return ob end
  mem, went = {}, {}
  expect(life.out_by_via(at_tm(410, 30), sd, { map = 0, x = 2064, y = 289, z = 91 }, mem) == true and went[1] and went[1].y > 600,
         "from Tarren Mill to the Tirisfal tower: by the road point west, though it is further from the tower", went[1] and went[1].y)
  -- Passed, then back in the town (a hearthstone): asked again after ten minutes, not before.
  mem, went = { via_done = 1000 }, {}
  expect(life.out_by_via(at_tm(2000, 30), sd, { map = 0, x = 2064, y = 289, z = 91 }, mem) == false and #went == 0, "passed four minutes ago: not asked again")
  expect(life.out_by_via(at_tm(3500, 30), sd, { map = 0, x = 2064, y = 289, z = 91 }, mem) == true and went[1] and went[1].y > 600,
         "passed over ten minutes ago and back in the town: by the point again", went[1] and went[1].y)
  mem, went = { via_done = true }, {}
  expect(life.out_by_via(at_tm(3600, 30), sd, { map = 0, x = 2064, y = 289, z = 91 }, mem) == true, "an old `true` from before a reload: asked again")
  local by_pt = o(3700, 30) by_pt.x, by_pt.y = -400, 600
  mem, went = {}, {}
  expect(life.out_by_via(by_pt, sd, { map = 0, x = 2064, y = 289, z = 91 }, mem) == false and #went == 0, "within 400 yd of the point: straight on")
  -- A point before the way point (via.first), for those further off it than that point is.
  tm.via.first = { map = 0, x = -151, y = -695, z = 67 }
  local south = o(5000, 30) south.x, south.y = -863, -1483
  mem, went = {}, {}
  expect(life.out_by_via(south, sd, { map = 0, x = 2064, y = 289, z = 91 }, mem) == true and went[1] and math.abs(went[1].x + 151) < 60 and math.abs(went[1].y + 695) < 60,
         "from south of the town: to the first point, not straight to the road point", went[1] and (went[1].x .. " " .. went[1].y))
  local at_first = o(5100, 30) at_first.x, at_first.y = -150, -690
  went = {}
  expect(life.out_by_via(at_first, sd, { map = 0, x = 2064, y = 289, z = 91 }, mem) == true and went[1] and went[1].y > 600,
         "at the first point: on to the road point", went[1] and went[1].y)
  local west = o(5200, 30) west.x, west.y = -400, -100
  mem, went = {}, {}
  expect(life.out_by_via(west, sd, { map = 0, x = 2064, y = 289, z = 91 }, mem) == true and went[1] and went[1].y > 600,
         "already nearer the road point than the first point is: straight to the road point", went[1] and went[1].y)
  -- A point that says which places it serves (via.north_of).
  tm.via.north_of = 0
  local tower, kargath = { map = 0, x = 2064, y = 289, z = 91 }, { map = 0, x = -6650, y = -2149, z = 245 }
  local function from(t, x, y) local ob = o(t, 30) ob.x, ob.y = x, y return ob end
  mem, went = {}, {}
  expect(life.out_by_via(from(6000, 347, -853), sd, tower, mem) == true and went[1] and math.abs(went[1].x + 151) < 60,
         "350 yd east of the town, for the tower: by the points west", went[1] and (went[1].x .. " " .. went[1].y))
  mem, went = {}, {}
  expect(life.out_by_via(from(6100, -759, -1525), sd, kargath, mem) == false and #went == 0, "for Kargath, far south: not by the points west", went[1] and went[1].y)
  mem, went = {}, {}
  expect(life.out_by_via(from(6200, 1200, 500), sd, tower, mem) == false and #went == 0, "past the point, on the tower's side: not sent back", went[1] and went[1].y)
  tm.via.north_of = nil
  tm.via.first = nil
  mem, went = {}, {}
  ham.x, ham.y = -912, -3525
  expect(life.out_by_via(at_tm(411, 30), sd, ham, mem) == false and #went == 0, "to Hammerfall, east: not by the road west")
end
-- A far place beyond 8,000 yd is in reach when a flight path we know sets us down by it.
do
  life, quest = setup()
  local travel = include("travel")
  local grom = { name = "Grom'gol Base Camp", map = 0, x = -12434, y = 212, z = 2, from = 30, to = 40, far = true }
  local keep = travel.reaches
  travel.reaches = function() return false end
  expect(life.too_far(o(400, 30), grom, 12000) == true, "12,000 yd off and no flight to it: too far")
  travel.reaches = function() return true, nil end
  expect(life.too_far(o(401, 30), grom, 12000) == true, "a node by it but none to start from: too far")
  travel.reaches = function() return true, 5000 end
  expect(life.too_far(o(402, 30), grom, 12000) == true, "the flight starts 5,000 yd from us: too far")
  travel.reaches = function() return true, 900 end
  expect(life.too_far(o(403, 30), grom, 12000) == false, "a flight from 900 yd off sets us down by it: in reach")
  expect(life.too_far(o(404, 30), grom, 6000) == false, "within 8,000 yd: in reach whatever the flights")
  grom.far = nil
  travel.reaches = function() return false end
  expect(life.too_far(o(405, 30), grom, 12000) == false, "not a far place: never asked")
  travel.reaches = nil
  grom.far = true
  expect(life.too_far(o(406, 30), grom, 12000) == true, "a travel.lua without reaches: as before")
  travel.reaches = keep
end
-- A town near by whose way ends short of it (a cliff between): passed over.
do
  local lard = { name = "Lard", map = 0, x = 1600, y = -800, z = 0, from = 30, to = 40 }
  local sd = { hubs = { side.hubs[1], side.hubs[3], lard } }
  local walks
  local function near(t) local ob = o(t) ob.x = 300 return ob end
  local function leaving(path)
    life, quest = setup()
    walks = {}
    wb.path = path
    wb.move_to = function(x, y) walks[#walks + 1] = x return true end
    quest.contest(o(390), 0, -900, 1500, 14400)
    memory.life.leave = { till = 400 + 14400, map = 0, from = "Tarren Mill", level = 38 }
  end
  leaving(function(x) return { points = { { 0, 0, 0 }, { 1000, -800, 0 } }, partial = x == 1600 } end)
  life.leave_zone(near(400), sd)
  expect(has("the way ends short of Lard") and #walks == 0, "the way ends 600 yd short: not begun", said[#said])
  life.leave_zone(near(401), sd)
  expect(memory.life.leave.to and memory.life.leave.to.name == "Hammerfall", "and the next town chosen", said[#said])
  leaving(function() return { points = { { 1550, -800, 0 } }, partial = true } end)
  expect(life.leave_zone(near(400), sd) == true and #walks == 1 and not has("ends short"), "ends 50 yd short: walked", said[#said])
  leaving(function() return { points = { { 1600, -800, 0 } }, partial = false } end)
  expect(life.leave_zone(near(400), sd) == true and #walks == 1, "a whole way: walked", said[#said])
  leaving(function() return nil, "planning" end)
  expect(life.leave_zone(near(400), sd) == true and #walks == 0, "still planned: waited on")
  life.leave_zone(near(521), sd)
  expect(memory.life.leave.looked == "Lard" and not has("ends short"), "no answer in half a minute: left to the walk (travel.lua)", said[#said])
  local far = near(400) far.x = -10
  leaving(function() return { points = { { 0, 0, 0 } }, partial = true } end)
  sd.hubs[2] = lard
  expect(life.leave_zone(far, sd) == true and #walks == 1, "1,600 yd off: too far to tell, walked", said[#said])
end
if bad > 0 then error(bad .. " wrong") end
