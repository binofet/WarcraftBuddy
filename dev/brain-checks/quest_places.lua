-- Where to go for quests comes from the published quest data (world/quest_places.lua), not from a list of towns:
-- for four of ours in Thousand Needles, by what each had finished on 26 Dec, Mirage Raceway must come out by itself.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local client = assert(loadfile(BRAINS .. "/../../dev/brain-checks/client/strict.lua"))()
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, kept = {}, {}
wb = setmetatable({ name = "Dungor", log = function(t) said[#said + 1] = t end, kept = function() return kept end, keep = function(k) kept = client.kept(k) end },
                  { __index = function() return function() end end })
-- { name, finished (quest ids), in the log, ... }
local WHO = {
  { name = "Dungor", race = 6, class = 7, level = 32, map = 1, x = -5018, y = -1869,
    finished = { 25, 499, 501, 502, 509, 546, 547, 775, 861, 865, 868, 876, 896, 1060, 1130, 1483, 1520, 1521, 1530, 1532, 2986, 4542, 4767, 4821, 4841, 4865, 5062, 5064, 5147, 5881, 6382, 6383, 6503, 6541, 6961, 6964, 7061, 8768, 9431, 9534 },
    log = { 513, 5151, 5361, 14100, 6626, 6581 } },
  { name = "Dunmir", race = 6, class = 11, level = 31, map = 1, x = -4920, y = -1095,
    finished = { 25, 496, 499, 501, 502, 516, 546, 549, 749, 751, 775, 861, 865, 868, 876, 896, 899, 1060, 1087, 1130, 1483, 4542, 4767, 4821, 4841, 4865, 5062, 5064, 5147, 5881, 5926, 6282, 6283, 6382, 6383, 6393, 6964, 7061, 8768, 9431 },
    log = { 6126, 27, 1098, 5922, 6581, 5151 } },
  { name = "Dunfay", race = 2, class = 9, level = 32, map = 1, x = -4962, y = -941,
    finished = { 496, 499, 501, 502, 509, 513, 516, 546, 868, 878, 893, 899, 1058, 1087, 1130, 1131, 1146, 1361, 1362, 1483, 1491, 1507, 1508, 1509, 1510, 1511, 1512, 1515, 4737, 4767, 4865, 5052, 5062, 5147, 5361, 5881, 6282, 6283, 6382, 7061, 8768, 8828, 9431 },
    log = { 1088, 6963, 1098, 9534, 1801, 1796, 1367, 1368 } },
  { name = "Dunhil", race = 6, class = 1, level = 35, map = 1, x = -5018, y = -1869,
    finished = { 25, 509, 513, 533, 535, 547, 552, 553, 655, 675, 749, 751, 775, 861, 865, 868, 876, 878, 879, 889, 893, 896, 899, 906, 1060, 1130, 1131, 1153, 1361, 1431, 1718, 1824, 1825, 4767, 5042, 5043, 5044, 5045, 5046, 5052, 5147, 6382, 6383, 6441, 6503, 6544, 6961, 6963, 6964, 8828, 9431, 9534 },
    log = { 8170, 5361, 676, 1362, 1432, 556, 518, 503, 544 } },
}
local places, life, quest
local function start(who, level)
  inc, memory, said, kept = {}, { stats = { idle = 0, stuck = 0 }, life = {} }, {}, {}
  quest = include("quest")
  local o = { guid = "0x0000000000000a01", tick = 1000, time = 250, map = who.map, x = who.x, y = who.y, z = 0, race = who.race, class = who.class, level = level or who.level, health = 100, max_health = 100,
              units = {}, objects = {}, party = {}, items = {}, errands = {}, presses = {}, auras = {}, quests = {} }
  for i, id in ipairs(who.log or {}) do o.quests[i] = { id = id, objectives = {} } end
  quest.talk(o)
  memory.quest.finished = {}
  for _, id in ipairs(who.finished or {}) do memory.quest.finished[id] = true end
  places, life = include("quest_places"), include("life")
  return o
end
local function raceway(p) return p and (p.x + 6225) ^ 2 + (p.y + 3900) ^ 2 < 150 ^ 2 end
for _, who in ipairs(WHO) do
  local o = start(who)
  local p, before = places.best(o), {}
  while p and not raceway(p) and #before < 5 do before[#before + 1] = p.name places.vain(o, p) p = places.best(o) end
  expect(raceway(p) and p.n >= 5 and #before <= 1, who.name .. ": Mirage Raceway, first or after one nearer", (p and p.name or "none") .. " after " .. table.concat(before, ", "))
end
-- What the data says is asked: level, race, what comes before, what is done.
local tauren = { race = 6, class = 1, level = 32, map = 1, x = -6300, y = -3800 }
local function has(o, id) for _, g in ipairs(places.givers(o)) do for _, i in ipairs(g.ids) do if i == id then return true end end end return false end
local o = start(tauren)
expect(has(o, 1110) and not has(o, 1111), "at 32: Rocket Car Parts, not Wharfmaster Dizzywig (36, from 30, after it is in reach of the level)")
o = start(tauren, 27)
expect(not has(o, 1110), "at 27: not yet (from 28)")
o = start(tauren, 40)
expect(not has(o, 1110), "at 40: gone grey")
o = start({ race = 6, class = 1, level = 32, map = 1, x = -6300, y = -3800, finished = { 1110 } })
expect(not has(o, 1110), "done: not again")
-- Put back by ourselves for want of work within reach: not gone back for within the hour, and not "not to be had" (26 Dec).
o = start(tauren)
expect(has(o, 1110), "open to us")
memory.quest.put_back = { [1110] = o.tick }
o.tick = o.tick + 400
expect(not has(o, 1110), "put back a moment ago: not gone back for")
o.tick = o.tick + 14400
expect(has(o, 1110), "an hour on: open again")
o = start({ race = 6, class = 1, level = 38, map = 1, x = -6300, y = -3800 })
expect(not has(o, 1112), "one that comes after another: not before that is done")
o = start({ race = 6, class = 1, level = 36, map = 1, x = -6300, y = -3800, finished = { 1111, 1114 } })
expect(has(o, 1115), "and after it: yes")
expect(#places.givers({ tick = 1, map = 33, level = 20, race = 6, quests = {} }) == 0, "in a dungeon: nothing, and no error")
-- The whole way: chosen, held to though work comes in reach, each giver asked, what was not had not counted again.
local side = { hubs = {} }
o = start(tauren)
o.x, o.y = -5000, -1900
local going = 0
wb.move_to = function(x, y)             -- two yards a tick, about a run
  local d = math.sqrt((x - o.x) ^ 2 + (y - o.y) ^ 2)
  if d > 0 then o.x, o.y = o.x + (x - o.x) / d * math.min(d, 2), o.y + (y - o.y) / d * math.min(d, 2) end
  return true
end
expect(life.quest_place(o, side) == nil, "nothing chosen: nothing done")
expect(life.seek_quests(o, side) == true and type(memory.life.quest_place) == "table" and said[#said]:find("no quest to do here: to ", 1, true), "no quest to do: a place chosen, and said", said[#said])
memory.life.quest_place = { map = 1, x = -6233, y = -3856, z = -59, name = "Kravel Koalbeard", n = 7, ends = 0 }
for t = 1001, 1040 do o.tick = t if life.quest_place(o, side) == "travel" then going = going + 1 end end
expect(going == 40 and life.seek_quests(o, side) == false, "on the way: held to, nothing else chosen", going)
o.x, o.y, o.z = -6233, -3856, -59
local asked = {}
for t = 1041, 1400 do
  o.tick = t
  local how = life.quest_place(o, side)
  if how ~= "quest" then break end
  local g = memory.quest.offer_out and memory.quest.givers[memory.quest.offer_out.entry]
  if g then asked[g.name] = true o.x, o.y, o.z = g.x, g.y, g.z end
end
expect(asked["Fizzle Brassbolts"] and memory.life.quest_place == nil, "there: gone to the others too, and then an end")
expect(not has(o, 1110) and kept.quest_places and kept.quest_places.not_had[1110], "not to be had there: not counted again, and kept")
local again = start(tauren, 33)
memory.quest_places = { not_had = { [1110] = { level = 32, times = 1 } } }
expect(has(again, 1110), "the next level: once more")
memory.quest_places = { not_had = { [1110] = { level = 32, times = 2 } }, struck = 1 }
expect(not has(again, 1110), "twice in vain: no more")
-- A log with no room: nothing to take, so nowhere to go for it; with room for one, all count (one done makes room).
o = start(tauren)
for i = 1, 11 do o.quests[i] = { id = 90000 + i, objectives = {} } end
expect(places.best(o) == nil, "the log full: nowhere to go for more")
o.quests[11] = nil
expect(places.best(o) ~= nil, "room for one: somewhere to go")
-- Come and gone with nothing changed: not the same place the next minute.
o = start(tauren)
o.x, o.y, o.z = -6233, -3856, -59
wb.quest_givers = function(id) return { { kind = "creature", entry = 4452, ender = true } } end
wb.spawns = function() return { { x = -6233, y = -3856, z = -59 } } end
for i = 1, 11 do o.quests[i] = { id = 90000 + i, objectives = {}, complete = true } end
local first = places.best(o)
expect(first and first.ends == 11, "finished ones are taken there: a place to go", first and first.ends)
memory.life.quest_place = first
for t = 1001, 1010 do o.tick = t if life.quest_place(o, side) == nil then break end end
expect(memory.life.quest_place == nil and places.best(o) == nil, "nobody took them: left for a while")
wb.quest_givers, wb.spawns = nil, nil
-- Killed on the way: given up, not walked into again.
o = start(tauren)
o.x, o.y = -5000, -1900
memory.life.quest_place = { map = 1, x = -6233, y = -3856, z = -59, name = "Kravel Koalbeard", n = 7, ends = 0, deaths = 0 }
expect(life.quest_place(o, side) == "travel", "on the way")
memory.stats.deaths = 1 o.tick = 1100
expect(life.quest_place(o, side) == nil and memory.life.quest_place == nil and not raceway(places.best(o)), "killed on the way: given up and left for a while")
memory.life.quest_place = { map = 1, x = -6233, y = -3856, z = -59, name = "Kravel Koalbeard" }
expect(life.quest_place(o, side) == "travel", "one set out for before this was counted: held to as before")
-- What a wider choice would say, for the log: once, until it says something else.
o = start(tauren)
local text = places.wider(o)
expect(text and text:find("here, any level: ", 1, true) and text:find("over the sea: ", 1, true) and places.wider(o) == nil, "a wider choice, for the log: said once", text)
print("     ", text)
expect(#places.givers(o) > 0 and places.best(o) ~= nil, "and the choice itself is as before")
expect(places.wider({ tick = 1, map = 33, level = 20, race = 6, quests = {}, x = 0, y = 0 }) == nil, "in a dungeon: nothing")
-- No way there.
o = start(tauren)
local p = places.best(o)
expect(places.vain(o, p) == 2400 and not raceway(places.best(o)), "no way: ten minutes without, and without all about it")
o.tick = o.tick + 2401
expect(raceway(places.best(o)), "then again")
expect(places.vain(o, places.best(o)) == 14400, "in vain again: an hour")
-- A resident keeps to its town; an old or broken memory is no error.
o = start(tauren)
expect(life.seek_quests(o, { hubs = {}, towns = {} }) == false, "a resident: its own town's matter")
memory.life.quest_place, memory.quest_places = { map = 1 }, "x"
expect(pcall(life.quest_place, o, side) and pcall(places.best, o), "a memory of another shape: no error")
if bad > 0 then error(bad .. " wrong") end
