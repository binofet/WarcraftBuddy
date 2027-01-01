-- Finished quests taken over the sea: a trip only where it earns more for the time than our own last hour did, there and
-- back; and off any ride those by the way are handed in first (world/over_sea.lua; 26 Dec: 480 such in 300 logs).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local client = assert(loadfile(BRAINS .. "/../../dev/brain-checks/client/strict.lua"))()
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, high = {}, nil
wb = setmetatable({ name = "Dunzin", log = function(t) said[#said + 1] = t end, kept = function() return {} end, keep = function() end,
                    ground_levels = function(m, x, y) if high and m == high.map and math.abs(x - high.x) < 50 then return 40, 60 end return 10, 20 end,
                    transports = function() return {} end, board = function() end, alight = function() end, riding = function() end },
                  { __index = function() return function() end end })
local sea, ride, quest
local HUBS = { { name = "Crossroads", map = 1, x = -440, y = -2640, z = 96, from = 10, to = 30 }, { name = "Tarren Mill", map = 0, x = -20, y = -900, z = 57, from = 20, to = 35 } }
local function obs(t, over)
  local o = { guid = "0x0000000000000a01", tick = t, time = t / 4, map = 1, x = 1300, y = -4600, z = 54, race = 2, class = 1, level = 25, health = 100, max_health = 100, units = {}, objects = {},
              party = {}, items = {}, errands = {}, presses = {}, auras = {}, quests = {} }
  for k, v in pairs(over or {}) do o[k] = v end
  return o
end
local function held(...) local l = {} for i, id in ipairs({ ... }) do l[i] = { id = id, complete = true, objectives = {} } end return l end
-- an hour behind us with so much experience
local shipped
local function start(xp)
  inc, said, high = {}, {}, nil
  memory = { stats = { deaths = 0, idle = 0, stuck = 0 }, life = {} }
  quest, ride, sea = include("quest"), include("ride"), include("over_sea")
  shipped = sea.sides.horde == true and not sea.sides.alliance
  sea.sides = { horde = true, alliance = true }      -- as shipped the Horde only; the rule itself is checked here
  ride.side, ride.allow = "horde", true
  quest.talk(obs(1))
  for i = 0, 61 do sea.note(obs(1000 + i * 240), 5000 + xp * i / 60) end
  return 1000 + 61 * 240
end
local side = { hubs = HUBS }
-- 493 and 1065 are taken in Tarren Mill's fields (Hillsbrad), 2,500 yd from the zeppelin's tower in Tirisfal.
local t = start(1000)
expect(math.abs(sea.own(obs(t)) * 3600 - 1000) < 1, "the last hour's experience", sea.own(obs(t)) * 3600)
local r = sea.choose(obs(t, { quests = held(493, 1065) }), side)
expect(r and r.to.map == 0 and #r.hand_in == 2, "a poor hour and two quests over there: the zeppelin", r and r.name)
-- 5762 is taken in Stranglethorn's south of the same continent: with it the trip is worth less, so it is left out.
memory.over_sea.at = nil
local real, all = ride.other_land, ride.ROUTES
ride.other_land, ride.ROUTES = function() return false end, { all[1] }      -- by the Undercity only
r = sea.choose(obs(t, { quests = held(493, 1065, 5762) }), side)
expect(r and #r.hand_in == 2 and r.hand_in[1].id ~= 5762 and r.hand_in[2].id ~= 5762, "one very far off beside them: the two without it", r and #r.hand_in)
ride.other_land, ride.ROUTES = real, all
t = start(20000)
expect(not sea.choose(obs(t, { quests = held(493, 1065) }), side), "a good hour: not")
t = start(1000)
expect(not sea.choose(obs(t, { quests = held(3765) }), side), "taken on this side: not over the sea")
expect(not sea.choose(obs(t + 240, { quests = { { id = 493, objectives = {} } } }), side), "not finished: not")
expect(not sea.choose(obs(t + 480, { quests = held(493, 1065) }), { hubs = { HUBS[1] } }), "no town for us over there: not")
-- No town over there for our level: by the stone home, when it is in the bags and ready by the time we step off (181 s and the way to the tower).
do
  local few, left, at = { hubs = { HUBS[1] } }, 0, { 1, -440, -2640, 96 }
  local real_home, real_cooldown = rawget(wb, "home"), rawget(wb, "cooldown")
  wb.home, wb.cooldown = function() return unpack(at) end, function(spell) return spell == 8690 and left or 0 end
  local stone = { { entry = 6948, guid = "stone", count = 1 } }
  local function try(o) memory.over_sea.at = nil o = o or {} o.quests, o.items = held(493, 1065), o.items or stone return sea.choose(obs(t + 480, o), few) end
  local r = try()
  expect(r and #r.hand_in == 2, "no town for us over there, the stone ready: by it home", r)
  left = 150
  expect(try(), "ready before we step off: too")
  left, said, memory.over_sea.barred = 1700, {}, nil
  expect(not try() and #said == 1 and said[1]:find("no town there for level 25, and the stone not ready", 1, true), "not ready by then: not, and said why", said[1])
  expect(not try() and #said == 1, "said once an hour", #said)
  left = 0
  expect(not try({ items = {} }), "no stone in the bags: not")
  at = { 0, -20, -900, 57 }
  expect(not try(), "the stone's home over there: not")
  at = {}
  expect(not try(), "the stone's home not known: not")
  wb.home, wb.cooldown = real_home, real_cooldown
end
expect(not sea.choose(obs(t + 720, { quests = held(493, 1065) }), { hubs = HUBS, towns = {} }), "a resident lives where it lives: not")
expect(not sea.choose(obs(t + 960, { quests = held(493, 1065), party = { { name = "a" } } }), side), "in a party: not")
for i, m in ipairs({ { "quest", "trip" }, { "mount", "trip" }, { "errands", "far" }, { "errands", "broken" }, { "travel", "tunnel" }, { "travel", "sail" }, { "life", "leave" } }) do
  memory[m[1]] = memory[m[1]] or {}
  memory[m[1]][m[2]] = { at = t + 960 }      -- (as travel.lua notes the tunnel: under way this minute)
  memory.over_sea.at = nil
  expect(not sea.choose(obs(t + 960, { quests = held(493, 1065) }), side), "in the middle of " .. m[1] .. "." .. m[2] .. ": not")
  memory[m[1]][m[2]] = nil
end
local by = r.name
memory.over_sea.at, memory.over_sea.no_way = nil, { ["493 " .. by] = 25, ["1065 " .. by] = 25 }
expect(not sea.choose(obs(t + 960, { quests = held(493, 1065) }), side), "no way found to them at this level: not")
memory.over_sea.at, memory.over_sea.no_way = nil, { ["493 another boat"] = 25, ["1065 another boat"] = 25, [493] = 25 }
expect(sea.choose(obs(t + 960, { quests = held(493, 1065) }), side), "no way from another ride's pier: by this one still")
memory.over_sea.no_way = { ["493 " .. by] = 25, ["1065 " .. by] = 25 }
memory.over_sea.at = nil
expect(sea.choose(obs(t + 960, { quests = held(493, 1065), level = 26 }), side), "a level on: again")
high = { map = 0, x = -7 }
expect(not sea.choose(obs(t + 1200, { quests = held(493, 1065) }), side), "ground far over us there: not")
high = nil
-- Ground far over us halfway from the tower to Tarren Mill: known before the ride, said once.
high, memory.over_sea.at, memory.over_sea.no_way = { map = 0, x = 1000 }, nil, nil
local function told() local k = 0 for _, l in ipairs(said) do if l:find("not taken over the sea: ground of level 60", 1, true) then k = k + 1 end end return k end
ride.other_land, ride.ROUTES = function() return false end, { all[1] }
expect(not sea.choose(obs(t + 1200, { quests = held(493) }), side) and told() == 1, "ground far over us on the way: not, before the ride", told())
memory.over_sea.at = nil
expect(not sea.choose(obs(t + 1201, { quests = held(493) }), side) and told() == 1, "and judged once a level", told())
high, memory.over_sea.no_way = nil, nil
ride.other_land, ride.ROUTES = real, all
sea.sides.horde = nil
expect(not sea.choose(obs(t + 1440, { quests = held(493, 1065) }), side), "a side not yet agreed: not")
expect(sea.input("sea trips on"), "switched on by name")
memory.over_sea.at = nil
expect(sea.choose(obs(t + 1442, { quests = held(493, 1065) }), side), "one by name: goes though its side does not")
sea.input("sea trips off")
memory.over_sea.at = nil
expect(not sea.choose(obs(t + 1443, { quests = held(493, 1065) }), side) and not sea.input("why"), "and off again")
memory.over_sea.hour, memory.over_sea.trial = nil, nil
sea.sides.horde = true
expect(not sea.choose(obs(t + 1680, { quests = held(493, 1065) }), side), "no whole hour known: not")
-- Off the ride: those chosen, and what lies by the way of another ride.
t = start(1000)
local over = { map = 0, x = 2064, y = 289, z = 97, quests = held(493, 1065) }
sea.landed(obs(t, over), {}, HUBS[2])
expect(memory.over_sea.list and #memory.over_sea.list == 2, "another ride: the two by the way to the town", memory.over_sea.list and #memory.over_sea.list)
local to
local function walk(_, p) to = p return "going" end
expect(sea.step(obs(t + 1, over), walk) and to and (to.id == 493 or to.id == 1065), "to the first of them", to and to.id)
over.quests = held(1065)
expect(sea.step(obs(t + 2, over), walk) and #memory.over_sea.list == 1, "one handed in: the other", #memory.over_sea.list)
memory.stats.deaths = 1
expect(not sea.step(obs(t + 3, over), walk) and said[#said]:find("killed on the way", 1, true), "killed on the way: without it", said[#said])
expect(not sea.step(obs(t + 4, over), walk) and memory.over_sea.list == nil, "and on with the day")
sea.landed(obs(t + 5, over), { hand_in = { { id = 1065, map = 0, x = -7, y = -899, z = 58, xp = 1350, level = 18 } } }, HUBS[2])
local n, tick = 0, t + 8
while sea.step(obs(tick, over), function() return "there" end) and n < 500 do n, tick = n + 1, tick + 1 end
expect(n == 120 and said[#said]:find("not taken", 1, true), "there and nobody takes it: half a minute, no longer", n .. " " .. said[#said])
-- No way on over there: remembered with the ride we came by.
sea.landed(obs(t + 200, over), { name = "the boat", hand_in = { { id = 1065, map = 0, x = -7, y = -899, z = 58, xp = 1350, level = 18 } } }, HUBS[2])
sea.step(obs(t + 201, over), function() return "stuck" end)
expect(memory.over_sea.no_way["1065 the boat"] == 25, "no way there: by that ride", said[#said])
-- The taker is marked four seconds after the arrival (the server is asked for it only then): waited for and spoken to.
memory.over_sea.list, memory.over_sea.there = { { id = 1065, map = 0, x = -7, y = -899, z = 58, xp = 1350, level = 18 } }, nil
local talks, real_talk = 0, quest.talk
quest.talk = function(o) if o.tick >= t + 316 then talks = talks + 1 return true end return false end
local stays = true
for i = 0, 20 do stays = sea.step(obs(t + 300 + i, over), function() return "there" end) and stays end
expect(stays and talks > 0, "spoken to once it is marked", talks)
quest.talk = real_talk
memory.over_sea.list = nil
-- The town over there is no home while the way back is open.
expect(sea.away(), "handed in, not yet home: still away")
-- There and back: home by the stone once all is handed in; not off a ride of another kind.
local homed, stone = 0, false
local tv = include("travel")
tv.home = function() homed = homed + 1 return stone end
wb.home = function() return 1, -440, -2640 end
expect(sea.step(obs(t + 100, over), walk) == false and homed == 1, "handed in, the stone not ready: on with the day", homed)
for i = 1, 100 do sea.step(obs(t + 100 + i, over), walk) end
expect(homed == 1, "asked once a minute", homed)
stone = true
expect(sea.step(obs(t + 400, over), walk) == true and homed == 2, "ready: home", homed)
expect(sea.step(obs(t + 700, { map = 1 }), walk) == false and memory.over_sea.back == nil, "home: over", memory.over_sea.back)
sea.landed(obs(t + 800, { map = 0, quests = {} }), {}, HUBS[2])
sea.step(obs(t + 801, over), walk)
expect(homed == 2, "another ride: no stone", homed)
for _, shape in ipairs({ 5, { hour = 5, list = 5 }, { hour = { 1 }, list = { 5 } } }) do
  memory.over_sea = shape
  expect(pcall(function() sea.note(obs(t + 100), 5) sea.step(obs(t + 100, over), walk) sea.choose(obs(t + 100, over), side) end), "another shape in the memory: no error")
end
-- The switch goes off while one is aboard: what it set out for is still handed in, and the stone brings it home.
sea.sides = {}
memory.over_sea.list, memory.over_sea.back = nil, nil
sea.landed(obs(t + 900, { map = 0, quests = held(493) }), { hand_in = { { id = 493, map = 0, x = 10, y = 0, z = 0, xp = 1000, level = 25 } } }, HUBS[2])
expect(memory.over_sea.list and #memory.over_sea.list == 1 and memory.over_sea.back, "switched off while aboard: handed in, then home")
sea.landed(obs(t + 901, { map = 0, quests = held(493) }), {}, HUBS[2])
expect(not memory.over_sea.list and not memory.over_sea.back, "switched off, another ride: nothing")
-- Nothing earned in the last hour, so no way is too far; but the Undercity (513) is another land from Grom'gol, and
-- ground far over us is not walked into.
t = start(0)
local gromgol = { map = 0, x = -12450, y = 249, z = 26, level = 32, quests = held(513) }
sea.landed(obs(t, gromgol), {}, HUBS[2])
expect(not memory.over_sea.list, "off at Grom'gol with one for the Undercity: not on foot", memory.over_sea.list and #memory.over_sea.list)
over.quests = held(1065)
sea.landed(obs(t + 1, over), {}, HUBS[2])
expect(memory.over_sea.list and #memory.over_sea.list == 1, "one on the same land: still")
memory.over_sea.list, high = nil, { map = 0, x = 1000 }
sea.landed(obs(t + 2, over), {}, HUBS[2])
expect(not memory.over_sea.list, "ground far over us on the way: not")
high = nil
-- Killed before the ride: the trip is off, by that ride until the next level; through life.lua, which walks it.
t = start(1000)
local life = include("life")
local quests = held(493, 1065)
memory.life.settled = true
memory.over_sea.at = nil
local way = sea.choose(obs(t, { quests = quests }), side)
memory.life.ride = way
expect(way and not sea.fallen(obs(t + 1, { quests = quests }), way), "nobody died: on")
memory.stats.deaths = memory.stats.deaths + 1
expect(not sea.fallen(obs(t + 2, { map = 0, quests = quests }), way), "killed over there: the landing's own rule")
wb.riding = function() return "0xf12" end
expect(not sea.fallen(obs(t + 2, { quests = quests }), way), "aboard: rides on")
wb.riding = function() end
expect(not life.ride_away(obs(t + 3, { quests = quests }), side) and memory.life.ride == nil and said[#said]:find("killed on the way to the", 1, true), "killed on the way to the ride: the trip is off", said[#said])
memory.over_sea.at = nil
expect(not sea.choose(obs(t + 300, { quests = quests }), side), "not by it again at this level")
memory.over_sea.at = nil
expect(sea.choose(obs(t + 600, { quests = quests, level = 26 }), side), "a level on: again")
memory.stats.deaths = 99
expect(not sea.fallen(obs(t + 700), { name = way.name, from = way.from, to = way.to }), "a ride for no quest, or begun before this: as it was")
-- A way that killed ours is left, by the outcomes all have posted.
local board
wb.posters = function(b) assert(b == "seaways") local l = {} for n in pairs(board) do l[#l + 1] = n end return l end
wb.posted = function(b, n) assert(n == string.lower(n)) return board[n] or {} end
wb.post = function(b, e) assert(#b <= 24 and not b:find("[^%w]")) board[string.lower(wb.name)] = e return true end
local function try(entries, level, ids)
  local at = start(1000)
  board = entries
  local o = { quests = held(unpack(ids or { 493, 1065 })), level = level }
  local first = sea.choose(obs(at, o), side)
  memory.over_sea.at = nil
  return first or sea.choose(obs(at + 240, o), side), first, at
end
local name = by
local got, first = try({ a = { ["493 " .. name] = { killed = 25 } } }, 25)
expect(got and not first and #got.hand_in == 1 and got.hand_in[1].id == 1065, "one of ours killed on the way to it, none came through: the other alone", got and #got.hand_in)
got = try({ a = { ["493 " .. name] = { killed = 25 } }, b = { ["493 " .. name] = { paid = 24 } } }, 25)
expect(got and #got.hand_in == 1, "as many killed as came through: not", got and #got.hand_in)
got = try({ a = { ["493 " .. name] = { killed = 25 } }, b = { ["493 " .. name] = { paid = 24 } }, c = { ["493 " .. name] = { paid = 25 } } }, 25)
expect(got and #got.hand_in == 2, "more came through than were killed: taken", got and #got.hand_in)
got = try({ a = { ["493 " .. name] = { killed = 24 } } }, 25)
expect(got and #got.hand_in == 2, "killed at a lower level than ours, by nobody known: taken", got and #got.hand_in)
got = try({ a = { ["493 " .. name] = { killed = 24, by = 26 } } }, 25)
expect(got and #got.hand_in == 1, "killed at a lower level by one over us: not", got and #got.hand_in)
got = try({ dunzin = { ["493 " .. name] = { killed = 25, by = 27 } }, b = { ["493 " .. name] = { paid = 24 } }, c = { ["493 " .. name] = { paid = 25 } } }, 25)
expect(got and #got.hand_in == 1, "it killed us ourselves: not again, however many came through", got and #got.hand_in)
got = try({ a = { ["493 " .. name] = { killed = 25 } }, b = { ["493 " .. name] = { paid = 28 } }, c = { ["493 " .. name] = { paid = 29 } } }, 25)
expect(got and #got.hand_in == 1, "who came through at a higher level says nothing for us", got and #got.hand_in)
got = try({ a = { ["493 another boat"] = { killed = 25 } } }, 25)
expect(got and #got.hand_in == 2, "killed on the way from another pier: taken", got and #got.hand_in)
got = try({ a = "x", b = { ["493 " .. name] = 5 }, c = { ["493 " .. name] = { killed = "x" } } }, 25)
expect(got and #got.hand_in == 2, "entries of another shape: passed over", got and #got.hand_in)
expect(not try({}, 30, { 502 }), "502 by the camp of Dalaran at 30: not (the log of 27 Dec)", got)
expect(table.concat(said, "|"):find("quest 502 not taken over the sea: 3 of ours killed", 1, true), "and says why", said[#said])
expect(not try({ zesnus = { ["502 Undercity-Orgrimmar zeppelin"] = { killed = 31 } } }, 31, { 502 }), "nor at 31, where it had been let through (Zesnus)")
expect(table.concat(said, "|"):find("4 of ours killed", 1, true), "for the deaths, his own and the three of the log", said[#said])
got = try({ a = { ["493 " .. name] = { killed = 24, by = 26 } } }, 26)
expect(got and #got.hand_in == 1, "at the level of the strongest that did it: not", got and #got.hand_in)
got = try({ a = { ["493 " .. name] = { killed = 24, by = 26 } } }, 27)
expect(got and #got.hand_in == 2, "above it: taken", got and #got.hand_in)
-- What we post ourselves.
local _, _, at = try({ dunzin = { ["7 x"] = { paid = 3 } } }, 25)
local land = { map = 0, x = 2064, y = 289, z = 97, quests = held(493, 1065) }
memory.over_sea.list = nil
sea.landed(obs(at, land), { name = name, hand_in = { { id = 493, map = 0, x = -7, y = -899, z = 58, xp = 1, level = 20 }, { id = 1065, map = 0, x = -7, y = -899, z = 58, xp = 1, level = 18 } } }, HUBS[2])
land.quests = held(1065)
sea.step(obs(at + 1, land), walk)
expect(board.dunzin["493 " .. name].paid == 25 and board.dunzin["7 x"].paid == 3 and not board.dunzin["1065 " .. name], "handed in: posted, beside what we had posted before")
memory.stats.deaths = memory.stats.deaths + 1
sea.step(obs(at + 2, land), walk)
expect(board.dunzin["1065 " .. name].killed == 25, "killed on the way: posted")
memory.life.felled = { by = 33 }
sea.landed(obs(at + 3, land), { name = name, hand_in = { { id = 1065, map = 0, x = -7, y = -899, z = 58, xp = 1, level = 18 } } }, HUBS[2])
memory.stats.deaths = memory.stats.deaths + 1
sea.step(obs(at + 4, land), walk)
expect(board.dunzin["1065 " .. name].by == 33, "with the level of the strongest that did it")
board.dunzin["1065 " .. name], memory.life.felled = nil, { by = 33, players = true }
sea.landed(obs(at + 5, land), { name = name, hand_in = { { id = 1065, map = 0, x = -7, y = -899, z = 58, xp = 1, level = 18 } } }, HUBS[2])
memory.stats.deaths = memory.stats.deaths + 1
sea.step(obs(at + 6, land), walk)
expect(board.dunzin["1065 " .. name] == nil, "killed by players: nothing said of the way")
expect(shipped, "as shipped: the Horde only")
if bad > 0 then error(bad .. " wrong") end
