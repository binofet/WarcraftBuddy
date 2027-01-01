-- Those of 58 and more go to Outland on their own feet (world/outland.lua): by Nethergarde or Stonard to the Dark Portal, the
-- first quests, and by the flight they earn to Honor Hold or Thrallmar, which is their town from then on. On 31 Dec 62
-- residents of 58 to 64 were all in Azeroth. The world here is a stand-in: a walk goes 100 yd a tick, whatever the ground.
local inc = {}
local function fresh() inc = {} end
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, kept, dropped, hello, chosen, stone = {}, {}, {}, 0, nil, 0
local function has(t) for _, s in ipairs(said) do if string.find(s, t, 1, true) then return s end end end
local none = function() end
local dialog
local function world(name)
  wb = setmetatable({ name = name or "Ondan", log = function(t) said[#said + 1] = t end,
    kept = function() return kept end, keep = function(k) kept = k return true end,
    transports = function() return {} end, board = none, alight = none, riding = none,
    spellbook = function() return {} end, spell_count = function() return 0 end, services = function() return {} end,
    sellers = function() return {} end, spawns = function() return {} end, cooldown = function() return 0 end,
    xp = function() return 0, 100 end,
    quest = function(id) return { level = id == 5 and 40 or 55 } end, quest_drop = function(id) dropped[#dropped + 1] = id end,
    quest_hello = function() hello = hello + 1 end, dialog = function() return dialog end,
    gossip_select = function(_, i) chosen = i end }, { __index = function() return none end })
end

-- 1. Today's policies in Outland: the newcomers' lists have no town there, so nothing there was theirs.
for _, p in ipairs({ { "alliance", 1, "Honor Hold" }, { "horde", 2, "Thrallmar" } }) do
  fresh() world() memory = {}
  assert(loadfile(BRAINS .. "/world/" .. p[1] .. ".lua"))()
  local hubs
  include("life").decide = function(_, side) hubs = side.hubs end
  local function at(map, x, y, level)
    hubs = nil
    decide({ tick = 1, time = 1, map = map, x = x, y = y, z = 5, race = p[2], class = 1, level = level, units = {}, errands = {}, auras = {}, objects = {}, items = {}, party = {}, quests = {}, presses = {} })
    return hubs or {}
  end
  local h = at(530, -248, 1000, 61)
  expect(#h == 1 and h[1].name == p[3] and h[1].map == 530, p[1] .. ": in Hellfire at 61 its town is " .. p[3], h[1] and h[1].name)
  h = at(0, -10000, -3000, 61)
  expect(#h > 1, "and in Azeroth its own list again", #h)
end

-- 2. A resident come to Outland takes its home there.
do
  fresh() world("Sordan") memory = {}
  local OLD = { entry = 16256, map = 0, x = 2269, y = -5345, z = 87, name = "Jessica Chambers" }
  local NEW = { entry = 16826, x = -708, y = 2739, z = 95 }
  wb.services = function(flags) return flags == 0x10000 and { { entry = NEW.entry, x = NEW.x, y = NEW.y, z = NEW.z, distance = 450 } } or {} end
  wb.creature = function(e) return { name = e == NEW.entry and "Sid Limbardi" or "Jessica Chambers" } end
  wb.home = function() return 0, OLD.x, OLD.y, OLD.z, 1 end
  wb.path = function(x, y, z) return { length = 450, points = { { x, y, z } }, partial = false } end
  kept = { resident = { inn = OLD, home = OLD.entry } }
  assert(loadfile(BRAINS .. "/world/resident.lua"))()
  memory.outland = { arrived = true }
  for t = 1, 12 do
    decide({ tick = t, time = t / 4, guid = "0000000000000169", map = 530, x = -400, y = 2600, z = 90, facing = 0, race = 1, health = 4000, max_health = 4000, power = 0, max_power = 100,
             power_type = 1, level = 61, class = 1, money = 0, free_slots = 12, items = {}, units = {}, party = {}, errands = {}, presses = {}, auras = {}, quests = {}, objects = {},
             in_combat = false, moving = false, move_remaining = 0, dead = false, ghost = false })
  end
  local inn = memory.resident and memory.resident.inn
  expect(inn and inn.entry == NEW.entry and inn.map == 530, "a resident of the Plaguelands, come to Outland: Honor Hold is its town", inn and inn.name)
end

if not loadfile(BRAINS .. "/world/outland.lua") then error("no world/outland.lua: nobody goes to Outland; " .. bad .. " wrong") end

-- 3. The journey.
local o, out, quest, ride, given, refuse
local SIDE = {
  alliance = { race = 1, first = 10119, second = 10288, third = 10140, flier = 18931, name = "Amish Wildhammer", x = -323.8, y = 1027.6, town = { -708, 2739 }, says = "Send me to Honor Hold!" },
  horde = { race = 2, first = 9407, second = 10120, third = 10289, flier = 18930, name = "Vlagga Freyfeather", x = -176.4, y = 1028.5, town = { 191, 2611 }, says = "Send me to Thrallmar!" },
}
local us
local function near(x, y, d) return math.sqrt((o.x - x) ^ 2 + (o.y - y) ^ 2) < d end
local function holds(id) for i, q in ipairs(o.quests) do if q.id == id then return i end end end
local seen = {}                                          -- where the walk was sent, in order
local function walk(_, p, close)
  local key = math.floor(p.x) .. " " .. math.floor(p.y)
  if seen[#seen] ~= key then seen[#seen + 1] = key end
  local d = math.sqrt((o.x - p.x) ^ 2 + (o.y - p.y) ^ 2)
  if refuse and refuse(p) then return "failed" end
  if p.map and p.map ~= o.map then return "failed" end
  if d <= (close or 5) then return "there" end
  local k = math.min(1, 100 / d)
  o.x, o.y = o.x + (p.x - o.x) * k, o.y + (p.y - o.y) * k
  return "going"
end
local function start(side, level, map, x, y, over)
  fresh() world() us = SIDE[side]
  memory = { stats = { deaths = 0 }, life = {} }
  said, dropped, hello, chosen, stone, dialog, seen, refuse, given = {}, {}, 0, nil, 0, nil, {}, nil, true
  o = { guid = "0x0a", tick = 1000, time = 250, map = map, x = x, y = y, z = 50, race = us.race, class = 1, level = level, health = 100, max_health = 100, power = 100, max_power = 100,
        power_type = 1, money = 1000, free_slots = 10, units = {}, objects = {}, party = {}, items = {}, errands = {}, presses = {}, auras = {}, quests = {}, in_combat = false, moving = false }
  for k, v in pairs(over or {}) do o[k] = v end
  out, quest, ride = include("outland"), include("quest"), include("ride")
  ride.side, ride.allow = side, true
  quest.talk(o)                                          -- its store made
  local travel = include("travel")
  travel.home = function() stone = stone + 1 return true end
  -- The givers' world: the first by the portal, the next two at the head of the stair.
  local function finish(id) table.remove(o.quests, holds(id)) memory.quest.finished = memory.quest.finished or {} memory.quest.finished[id] = true end
  quest.look_round = function()
    local function take(id) if given and not holds(id) and not (memory.quest.finished or {})[id] then o.quests[#o.quests + 1] = { id = id, complete = true, objectives = {} } return true end end
    if o.map == 0 and near(-11816, -3192, 30) then return take(us.first) or false end
    if o.map == 530 and (memory.quest.finished or {})[us.first] and near(-248, 1000, 250) then
      return take((memory.quest.finished or {})[us.second] and us.third or us.second) or false
    end
    return false
  end
  quest.deliver = function()
    if o.map ~= 530 then return false end
    for _, id in ipairs({ us.first, us.second }) do if holds(id) then finish(id) return true end end
    return false
  end
  ride.step = function(_, r, go)
    if go(o, r.from, 5) == "going" then return "going" end
    o.map, o.x, o.y = r.to.map, r.to.x, r.to.y
    return "there"
  end
end
local flown
local function run(n, each)
  local last
  for _ = 1, n do
    o.tick, o.time = o.tick + 1, o.time + 0.25
    o.units = o.map == 530 and { { guid = "flier", entry = us.flier, name = us.name, x = us.x, y = us.y, z = 54, distance = math.sqrt((o.x - us.x) ^ 2 + (o.y - us.y) ^ 2), npc_flags = 3 } } or {}
    if hello > 0 and holds(us.third) then dialog = { npc = "flier", options = { { index = 0, text = "I have a question." }, { index = 1, text = us.says } } } end
    last = out.step(o, walk)
    if o.map == 0 and near(-11908.9, -3209.1, 1.9) then o.map, o.x, o.y = 530, -248, 922 end      -- the client's trigger
    if chosen == 1 then flown, chosen, o.x, o.y = true, nil, us.town[1], us.town[2] end
    if each then each() end
  end
  return last
end

start("alliance", 61, 0, 2269, -5345)
expect(out.everyone == true, "as shipped everyone of the level goes", out.everyone)
run(20)
expect(out.on() and has("to Outland by the Dark Portal"), "unasked", table.concat(said, " | "))
start("alliance", 61, 0, 2269, -5345)
out.everyone = false
expect(run(500) == false and #said == 0, "with the switch off nobody goes unasked", said[1])
expect(out.input("outland on") and kept.outland == true, "told to: kept for a restart", kept.outland)
expect(not out.input("outland maybe"), "another word is not ours")
flown = false
run(1500)
expect(has("to Outland by the Dark Portal"), "61, from Light's Hope: sets out", table.concat(said, " | "))
local by, giver = nil, nil
for i, k in ipairs(seen) do if k == "-11004 -3380" then by = by or i elseif k == "-11816 -3192" then giver = giver or i end end
expect(by and giver and by < giver, "by Nethergarde, then to the giver by the portal", table.concat(seen, ", "))
expect(has("through the Dark Portal"), "through it on foot", table.concat(said, " | "))
expect(flown and has("said to Amish Wildhammer: Send me to Honor Hold!"), "both quests at the stair, and the flight by the right line", table.concat(said, " | "))
expect(has("in Outland, by Honor Hold") and not out.on() and out.settled(o) and not out.settled(o), "there: over, and a new home asked for once", table.concat(said, " | "))
local n = #said
run(3000)
expect(#said == n and not out.on(), "and it stays there", said[#said])
expect(out.hubs(o) and out.hubs(o)[1].name == "Honor Hold", "with Honor Hold to live by")
-- A visit to the stair later is no journey.
o.x, o.y = -248, 1000
run(500)
expect(not out.on() and #said == n, "back at the stair for a quest: not begun again", said[#said])

for _, from in ipairs({ { 1, 1633, -4439, "Orgrimmar" }, { 1, -6839, 760, "Silithus" }, { 0, 2269, -5345, "Light's Hope" } }) do
  start("horde", 61, from[1], from[2], from[3])
  out.everyone = true kept = {} flown = false
  run(2500)
  expect(flown and has("in Outland, by Thrallmar"), "Horde of 61 from " .. from[4] .. ": to Thrallmar", table.concat(said, " | ") .. " / " .. table.concat(seen, ", "))
end

-- The Deeprun tunnel, weighed on some walk long ago and flown instead, is no journey (Sormir); on the way to its door is one.
for _, c in ipairs({ { { into = "south", air = true, at = 900 }, true, "weighed just now, and flown: goes" }, { { into = "south", at = 1 }, true, "on foot to it, long ago: goes" },
                     { { into = "south", at = 990 }, false, "on foot to its door now: not" } }) do
  start("alliance", 63, 0, -5253, -1289)
  memory.travel = memory.travel or {}
  memory.travel.tunnel = { into = c[1].into, air = c[1].air, at = c[1].at, x = -3828, y = -832 }
  run(1)
  expect(out.on() == c[2], "the tunnel " .. c[3], table.concat(said, " | "))
end

-- No try while the ship that could not be reached rests.
start("horde", 61, 1, 1633, -4439)
memory.ride = { failed_till = 1000 + 7000 }
run(20)
expect(not out.on() and #said == 0, "from Kalimdor, the ships at rest: not yet", table.concat(said, " | "))

-- Who does not go.
local function stays(what, side, level, over, prepare)
  start(side, level, 0, 2269, -5345, over)
  out.everyone = true kept = {}
  if prepare then prepare() end
  run(700)
  expect(not out.on() and #said == 0, what, table.concat(said, " | "))
  raider_base = nil
end
stays("57: not yet", "alliance", 57)
stays("in a party: not", "alliance", 61, { party = { { name = "Kerbel" } } })
stays("a quest to hand in is on its way: that first", "alliance", 61, nil, function() memory.quest.goal = { complete = true } end)
stays("a raider: only by the word", "alliance", 61, nil, function() raider_base = {} end)
stays("an artisan: only by the word", "alliance", 61, nil, function() memory.artisan = { on = true } end)
stays("told off: not, though everyone goes", "alliance", 61, nil, function() kept = { outland = false } end)
stays("a town here with more for our level: stays", "alliance", 61, nil, function()
  include("town_quests").alliance[1] = { 61, { 99 }, 0, 2269, -5345 }
  include("quest_places").best = function() return { x = 1, y = 1 } end
end)
start("alliance", 61, 0, 2269, -5345) kept = { outland = true }
run(20)
expect(out.on(), "the word outlives a restart", table.concat(said, " | "))
expect(include("over_sea").free(o) == false, "and no sea trip begins on the way")
out.input("outland off")
expect(not out.on() and kept.outland == false, "\"outland off\" ends it on the way")

-- A full log gives up the lowest unfinished one.
start("alliance", 61, 0, -11004, -3300) kept = { outland = true }
for i = 1, quest.LOG_FULL do o.quests[i] = { id = i, objectives = {} } end
wb.quest_drop = function(id) dropped[#dropped + 1] = id table.remove(o.quests, holds(id)) end
run(400)
expect(#dropped == 1 and dropped[1] == 5, "a full log: the lowest goes, one only", table.concat(dropped, ","))
expect(o.map == 530, "and on", o.map)

-- A log full of finished ones whose takers were never reached: the lowest of them goes.
start("alliance", 61, 0, -11004, -3300) kept = { outland = true }
for i = 1, quest.LOG_FULL do o.quests[i] = { id = i, complete = true, objectives = {} } end
wb.quest_drop = function(id) dropped[#dropped + 1] = id table.remove(o.quests, holds(id)) end
run(400)
expect(#dropped == 1 and dropped[1] == 5 and o.map == 530, "a log full of finished ones: the lowest goes, and on", table.concat(dropped, ",") .. " " .. o.map)
-- Kept away from a town that players hold: no reason to stay on its land.
start("alliance", 62, 0, 2747, -5406) kept = { outland = true }
memory.life.leave = { till = 1000 + 14400, map = 0, from = "Innkeeper Anderson" }
expect(include("over_sea").free(o) == false, "a leave is on: no sea trip")
run(20)
expect(out.on() and not memory.life.leave, "but to Outland, and the leave is over", table.concat(said, " | "))

-- The quests of the old world are dropped on arrival, before the town's own are looked for; and by those who live here already.
-- (As the client: wb.spawns tells of the map we stand on only, and names no map.)
local function people()
  wb.quest_givers = function(id) return { { kind = "creature", entry = id, ender = true } } end
  wb.spawns = function(e) return o.map == 530 and e >= 100 and { { x = -700, y = 2700, z = 95, distance = 1 } } or e == 50 and o.map == 530 and { { x = -4000, y = -11800, z = 1, distance = 9 } } or {} end
  wb.quest_drop = function(id) dropped[#dropped + 1] = id if holds(id) then table.remove(o.quests, holds(id)) end end
end
start("alliance", 61, 0, -11004, -3300) kept = { outland = true } people()
o.quests = { { id = 7, complete = true, objectives = {} }, { id = 8, objectives = {} }, { id = 50, objectives = {} }, { id = 9, objectives = {} } }
quest.class_quest = function(id) return id == 9 end
run(900)
table.sort(dropped)
expect(has("in Outland, by Honor Hold") and table.concat(dropped, ",") == "7,8,50", "arrived: those of Azeroth and the draenei's isles go, a class's own stays", table.concat(dropped, ","))
start("alliance", 64, 530, -708, 2739) kept = {} people()
wb.home = function() return 530, -708, 2739, 95 end
o.quests = { { id = 7, complete = true, objectives = {} }, { id = 10058, objectives = {} }, { id = 8, objectives = {} } }
run(60)
expect(table.concat(dropped, ",") == "7,8" and holds(10058), "living here already: the same", table.concat(dropped, ","))
start("alliance", 64, 530, -708, 2739) kept = {} people()
wb.home = function() return 0, -8867, 673, 97 end
o.quests = { { id = 7, objectives = {} } }
run(60)
expect(#dropped == 0, "a visitor whose home is in Azeroth keeps them", table.concat(dropped, ","))

-- What goes wrong.
start("alliance", 61, 0, -11004, -3300) kept = { outland = true } given = false
run(400)
expect(has("not to Outland: quest 10119 not given; 10 minutes without") and o.map == 0, "the first quest not given: not through, and a rest", table.concat(said, " | "))
run(1700)
expect(#said == 2, "ten minutes of rest", table.concat(said, " | "))
run(1200)
expect(has("60 minutes without"), "then again, and longer after it", table.concat(said, " | "))
start("alliance", 61, 0, 2269, -5345) kept = { outland = true }
run(20)
memory.stats.deaths = 1
run(2)
expect(out.on() and not has("not to Outland"), "killed once on the way: on", table.concat(said, " | "))
memory.stats.deaths = 2
run(2)
expect(has("not to Outland: killed twice on the way") and not out.on(), "twice: not on into it", table.concat(said, " | "))
start("horde", 61, 0, -11004, -3300) kept = { outland = true }
run(2)
o.map, o.x, o.y, memory.stats.deaths = 1, 1633, -4439, 1
run(5)
expect(has("to Outland: first the Orgrimmar-Grom'gol zeppelin"), "carried home over the sea by the stone: the ship again", table.concat(said, " | "))
start("alliance", 61, 0, -11004, -3300) kept = { outland = true }
refuse = function(p) return p.x == -11909 end
run(400)
expect(has("no way into the portal"), "no way into the portal: said", table.concat(said, " | "))
-- No one flies us, and the ground is not for us: home by the stone.
start("alliance", 61, 0, -11004, -3300) kept = { outland = true }
us = setmetatable({ says = "Farewell." }, { __index = us })
refuse = function(p) return p.map == 530 and p.y > 2000 end
run(1500)
expect(has("nobody flies us to Honor Hold") and stone > 0 and not out.on(), "no flight by a word, no way on foot: home by the stone", table.concat(said, " | ") .. " stone " .. stone)
-- Woken at the stair with the journey forgotten.
start("alliance", 61, 530, -248, 930) kept = { outland = true } flown = false
o.quests = { { id = 10119, complete = true, objectives = {} } }
run(800)
expect(flown and has("in Outland, by Honor Hold"), "a restart at the stair: on from there", table.concat(said, " | "))

-- 4. What stands round it.
expect(ride.other_land({ map = 530, x = -4264, y = -11330 }, { map = 530, x = -248, y = 1000 }), "from Outland no pier of the draenei's isles is ours")
expect(not ride.other_land({ map = 530, x = -4264, y = -11330 }, { map = 530, x = -2000, y = -11900 }), "on the isles it is")
do
  start("horde", 61, 530, 191, 2611)
  local went
  expect(include("life").leave_by_orb(o, { faction = "horde", hubs = {} }, function() went = true return "going" end) == false and not went, "nobody walks from Outland to Silvermoon's orb")
end
-- life.lua gives it its tick, calm and well.
do
  start("alliance", 61, 0, 2269, -5345)
  local asked = 0
  memory = {}
  out.step = function() asked = asked + 1 return true end
  local got = include("life").decide(o, { faction = "alliance", hubs = {} })
  expect(asked == 1, "life.lua asks it once a tick", asked .. " " .. tostring(got))
end
if bad > 0 then error(bad .. " wrong") end
