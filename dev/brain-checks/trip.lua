-- The hand-in trip (world/quest.lua round): finished quests over 1,500 yd
-- off are one trip per hub, kept through a death, given up for an hour after
-- two deaths on one stretch, arrived logged; others of ours near are called.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local where, said, told, state
local function has(t) for _, l in ipairs(said) do if l:find(t, 1, true) then return true end end return false end
local function setup()
  inc, memory, said, told, state = {}, {}, {}, {}, "going"
  where = {}
  wb = setmetatable({ name = "Dunbel", log = function(t) said[#said + 1] = t end,
    tell = function(peer, text) told[#told + 1] = { peer = peer, text = text } end,
    quest = function(id) return { level = 19, needs = {} } end,
    quest_poi = function(id) local w = where[id] return w and { { objective = w.done and -1 or 0, map = 1, x = w.x, y = w.y, points = {} } } or {} end,
    quest_givers = function() return {} end },
    { __index = function() return function() end end })
  local quest = include("quest")
  quest.round({ tick = 1, map = 1, x = 0, y = 0, z = 0, level = 19, moving = false, units = {}, objects = {}, party = {}, quests = {}, items = {} }, function() return "going" end)
  return quest
end
local function obs(tick, x, y, quests, units)
  return { tick = tick, map = 1, x = x, y = y, z = 0, level = 19, moving = false, units = units or {}, objects = {}, party = {}, quests = quests, items = {} }
end
local function done(id) return { id = id, objectives = {}, complete = true } end
local function work(id) return { id = id, objectives = { { kind = "creature", id = 9000 + id, have = 0, need = 10, done = false } } } end
local went
local function go(o, place) went = place return state end

-- Two finished quests ending at one hub 3,000 yd off: one trip for both.
local quest = setup()
where[1483], where[894] = { x = 3000, y = 0, done = true }, { x = 3040, y = 20, done = true }
local log = { done(1483), done(894) }
quest.round(obs(100, 0, 0, log), go)
local t = memory.quest.trip
expect(t and #t.quests == 2, "one trip for both quests ending at the hub", t and #t.quests)
expect(has("hand-in trip begun to 3000 0 for quests"), "begun, logged")
expect(went and went.x == 3000, "walking to it (nobody to call)", went and went.x)
quest.round(obs(101, 10, 0, log), go)
expect(not has("the way passes"), "not said before travel's judge has settled")
memory.travel = { judged = true, x = 3000, y = 0 }
quest.round(obs(102, 12, 0, log), go)
expect(has("hand-in trip to 3000 0: the way passes for level 19"), "the way judged, then said")

-- Kept through a death: after it, though work turns up near, still the trip.
quest.fell(obs(200, 800, 0, log), 1)
memory.quest.goal = nil
where[50] = { x = 300, y = 0 }
went = nil
quest.round(obs(400, 700, 0, { done(1483), done(894), work(50) }), go)
expect(went and went.x == 3000 and memory.quest.trip, "after a death: the trip again, not the work near", went and went.x)

-- A second death within 200 yd of the first: given up for an hour.
quest.fell(obs(500, 850, 50, log), 1)
expect(memory.quest.trip == nil and has("given up for an hour: died twice on the stretch 800 0 to 850 50"), "two deaths on one stretch: given up, logged")
went = nil
memory.quest.goal = nil
quest.round(obs(600, 700, 0, log), go)
expect(not (went and went.x == 3000), "that hub not taken again within the hour", went and went.x)

-- Arrival logged; the trip waits there for the hand-in, then is done.
quest = setup()
where[1483] = { x = 3000, y = 0, done = true }
quest.round(obs(100, 0, 0, { done(1483) }), go)
state = "there"
quest.round(obs(2000, 2995, 0, { done(1483) }), go)
expect(memory.quest.trip and has("hand-in trip arrived at 3000 0"), "arrived: logged, kept for the hand-in")
quest.round(obs(2010, 2995, 0, {}), go)
expect(memory.quest.trip == nil and has("hand-in trip: quest 1483 handed in") and has("hand-in trip done at 3000 0"), "handed in: said, done")
-- Nobody there to take it: given up after half a minute.
quest = setup()
where[1483] = { x = 3000, y = 0, done = true }
quest.round(obs(100, 0, 0, { done(1483) }), go)
state = "there"
quest.round(obs(2000, 2995, 0, { done(1483) }), go)
quest.round(obs(2121, 2995, 0, { done(1483) }), go)
expect(memory.quest.trip == nil and has("nobody took quests 1483, given up for an hour"), "nobody took it: given up, said")
-- An hour on, once more; in vain again: not walked to any more.
state = "going"
quest.round(obs(2121 + 14401, 0, 0, { done(1483) }), go)
expect(memory.quest.trip ~= nil, "after the hour: tried once more")
state = "there"
quest.round(obs(18000, 2995, 0, { done(1483) }), go)
quest.round(obs(18121, 2995, 0, { done(1483) }), go)
expect(memory.quest.trip == nil and has("nobody took quests 1483, given up for good"), "in vain twice: for good", said[#said])
state = "going"
quest.round(obs(18121 + 14401, 0, 0, { done(1483) }), go)
expect(memory.quest.trip == nil, "an hour later: not walked to again")
quest.round(obs(18121 + 115201, 0, 0, { done(1483) }), go)
expect(memory.quest.trip == nil, "nor eight hours later: only in passing")
-- To the taker's own spawn, not the quest's map point.
quest = setup()
where[1483] = { x = 3000, y = 0, done = true }
wb.quest_givers = function(id) return { { kind = "creature", entry = 7000, ender = true } } end
wb.spawns = function(entry) if entry == 7000 then return { { map = 1, x = 3100, y = 50, z = 0 }, { map = 1, x = 9000, y = 0, z = 0 } } end return {} end
went = nil
quest.round(obs(100, 0, 0, { done(1483) }), go)
expect(went and went.x == 3100 and memory.quest.trip.x == 3100, "to the taker's spawn near the point", went and went.x)

-- The way not passed: given up for an hour, said.
quest = setup()
where[1483] = { x = 3000, y = 0, done = true }
quest.round(obs(100, 0, 0, { done(1483) }), go)
state = "stuck"
memory.travel = { too_hot = { map = 1, x = 3000, y = 0, at = 103 } }
quest.round(obs(104, 0, 0, { done(1483) }), go)
expect(memory.quest.trip == nil and has("given up for an hour: travel's judge refused the way"), "the way refused: given up, said")
quest = setup()
where[1483] = { x = 3000, y = 0, done = true }
quest.round(obs(100, 0, 0, { done(1483) }), go)
state = "stuck"
quest.round(obs(104, 0, 0, { done(1483) }), go)
expect(memory.quest.trip == nil and has("given up for an hour: no way on"), "stuck otherwise: no way on")

-- Nearer than 1,500 yd: no trip.
quest = setup()
where[1483] = { x = 1200, y = 0, done = true }
quest.round(obs(100, 0, 0, { done(1483) }), go)
expect(memory.quest.trip == nil, "a hand-in 1,200 yd off is no trip")

-- The call: ours known; the caller waits for an answer, fifteen seconds at most.
quest = setup()
memory.band = { ours = { dunmir = true } }
where[1483] = { x = 3000, y = 0, done = true }
went = nil
quest.round(obs(100, 0, 0, { done(1483) }), go)
expect(#told == 1 and told[1].peer == "dunmir" and told[1].text == "world:trip 1483 1 3000 0 0 0", "the call told to ours", told[1] and told[1].text)
expect(went == nil, "waits for an answer", went and went.x)
quest.round(obs(161, 0, 0, { done(1483) }), go)
expect(went and went.x == 3000, "no answer in fifteen seconds: goes alone", went and went.x)
-- With an answer: waits until the mate stands near.
quest = setup()
memory.band = { ours = { dunmir = true } }
where[1483] = { x = 3000, y = 0, done = true }
went = nil
quest.round(obs(100, 0, 0, { done(1483) }), go)
quest.heard("Dunmir", "world:trip-join 1483")
quest.round(obs(170, 0, 0, { done(1483) }, { { name = "Dunmir", distance = 200 } }), go)
expect(went == nil, "a mate answered: waits for it past fifteen seconds", went and went.x)
quest.round(obs(200, 0, 0, { done(1483) }, { { name = "Dunmir", distance = 10 } }), go)
expect(went and went.x == 3000, "the mate near: goes", went and went.x)

-- Hearing a call: holding the quest finished, near the caller: answers, meets, goes.
quest = setup()
where[1483] = { x = 3000, y = 0, done = true }
quest.heard("Dunzin", "world:trip 1483 1 3000 0 100 0")
went = nil
quest.round(obs(100, 0, 0, { done(1483) }), go)
expect(#told == 1 and told[1].peer == "dunzin" and told[1].text == "world:trip-join 1483", "answers the call", told[1] and told[1].text)
expect(went and went.x == 100, "to the caller first", went and went.x)
quest.round(obs(110, 95, 0, { done(1483) }), go)
expect(went and went.x == 3000, "met: on to the hub", went and went.x)
-- The place joined has the height of who takes the quest: the call names none.
quest = setup()
wb.quest_givers = function() return { { kind = "creature", entry = 1, ender = true } } end
wb.spawns = function() return { { map = 1, x = 3000, y = 0, z = 397 } } end
where[1483] = { x = 3000, y = 0, done = true }
quest.heard("Dunzin", "world:trip 1483 1 3000 0 100 0")
went = nil
quest.round(obs(100, 0, 0, { done(1483) }), go)
expect(memory.quest.trip and memory.quest.trip.z == 397, "joined: the taker's own height", memory.quest.trip and memory.quest.trip.z)
-- Too far from the caller, or not holding it: no answer.
quest = setup()
where[1483] = { x = 3000, y = 0, done = true }
quest.heard("Dunzin", "world:trip 1483 1 3000 0 900 0")
memory.quest.goal = nil
quest.round(obs(100, 0, 0, { work(50) }), go)
expect(#told == 0, "not holding it: no answer", #told)

-- A spot closed by a death among three reaches 150 yd (Dundan at Bael'dun).
quest = setup()
memory.quest.mobbed = { map = 1, x = 0, y = 0, tick = 100, till = 3700 }
expect(quest.deadly(obs(200, 500, 500, {}), { x = 111, y = 0 }) == true, "111 yd from a mobbed spot: closed")
expect(quest.deadly(obs(200, 500, 500, {}), { x = 160, y = 0 }) == false, "160 yd: open")

-- Guards far over us ahead on a trip: given up, not walked into.
quest = setup()
where[1483] = { x = 3000, y = 0, done = true }
quest.round(obs(100, 0, 0, { done(1483) }), go)
local o = obs(200, 1000, 0, { done(1483) }, {
  { guid = "s1", name = "Astranaar Sentinel", hostile = true, level = 40, distance = 20, bearing = 0, x = 1020, y = 0, z = 0, entry = 6087 },
  { guid = "s2", name = "Astranaar Sentinel", hostile = true, level = 40, distance = 22, bearing = 0.1, x = 1022, y = 2, z = 0, entry = 6087 } })
o.moving, o.health, o.max_health, o.power, o.max_power, o.power_type, o.auras = true, 100, 100, 0, 100, 1, {}
quest.round(o, go)
expect(memory.quest.trip == nil and has("given up for an hour: enemies of level 40 ahead around 1021 1"), "level-40 guards ahead: the trip given up", said[#said])
went = nil
memory.quest.goal = nil
quest.round(obs(210, 1000, 0, { done(1483) }), go)
expect(not (went and went.x == 3000), "not taken again within the hour", went and went.x)
-- The way judged before a trip begins: ground over us on it, or no way:
-- not begun, and that hub rests four hours (hw, 24 Dec: 13 of 18 trips
-- ended by the judge or "no way on").
do
  local quest = setup()
  where[1483] = { x = 3000, y = 0, done = true }
  wb.path = function(x, y) return { points = { { 1500, 0, 0 }, { 3000, 0, 0 } }, partial = false } end
  wb.ground_levels = function(map, x, y) return 0, (x > 1400 and x < 1600) and 40 or 15 end
  went = nil
  quest.round(obs(100, 0, 0, { done(1483) }), go)
  expect(memory.quest.trip == nil and has("hand-in trip to 3000 0 for quest 1483 not begun: ground over us on the way at 1"),
         "ground of 40 at 1,500 yd for a level 19: not begun", said[#said])
  local off = false
  for _, v in pairs(memory.quest.trip_off or {}) do if v > 100 then off = true end end
  expect(off, "that hub rests")
  -- The same way clear: begun.
  quest = setup()
  where[1483] = { x = 3000, y = 0, done = true }
  wb.path = function(x, y) return { points = { { 1500, 0, 0 }, { 3000, 0, 0 } }, partial = false } end
  wb.ground_levels = function() return 0, 15 end
  quest.round(obs(100, 0, 0, { done(1483) }), go)
  expect(memory.quest.trip ~= nil and has("hand-in trip begun to 3000 0"), "a clear way: begun", said[#said])
  -- No way at all: not begun.
  quest = setup()
  where[1483] = { x = 3000, y = 0, done = true }
  wb.path = function() return nil, "no path" end
  wb.ground_levels = function() return 0, 15 end
  quest.round(obs(100, 0, 0, { done(1483) }), go)
  expect(memory.quest.trip == nil and has("not begun: no way there"), "no way: not begun", said[#said])
end
-- A way still planned: waited on half a minute, then rested ten minutes only.
do
  local quest = setup()
  where[1483] = { x = 3000, y = 0, done = true }
  wb.path = function() return nil, "planning" end
  wb.ground_levels = function() return 0, 15 end
  for t = 100, 160 do quest.round(obs(t, 0, 0, { done(1483) }), go) end
  expect(not has("not begun"), "planned for fifteen seconds: still waited on", said[#said])
  for t = 161, 230 do quest.round(obs(t, 0, 0, { done(1483) }), go) end
  local rest
  for _, v in pairs(memory.quest.trip_off or {}) do rest = v end
  expect(has("still planned after half a minute") and rest and rest < 230 + 2500, "still planned at half a minute: rests ten minutes", rest)
end
-- The taker known and not on this map (no spawn of it near the point): no trip.
do
  local quest = setup()
  where[438] = { x = 3000, y = 0, done = true }
  wb.quest_givers = function(id) return { { kind = "object", entry = 1593, ender = true } } end
  wb.object_spawns = function() return {} end
  quest.round(obs(100, 0, 0, { done(438) }), go)
  expect(memory.quest.trip == nil and has("not begun: its taker is not near that point on this map"), "the taker on another continent: not begun", said[#said])
end
-- A goal with no height: wb.path is asked with our own (it raises on a nil).
do
  local was, asked = wb.path, 0
  wb.path = function(x, y, z) asked = asked + 1 assert(type(z) == "number", "number expected, got nil") return { points = {} } end
  wb.ground_levels = wb.ground_levels or function() return nil end
  local ok, r = pcall(quest.way_passes, { map = 0, x = 0, y = 0, z = 7, tick = 1, level = 20, units = {} }, { x = 100, y = 100 })
  expect(ok and r == true and asked == 1, "a goal with no height: planned at our own height, no error", tostring(r))
  wb.path = was
end
-- A quest's marker has no height; its taker stands far above us: asked at the taker's.
do
  local quest = setup()
  where[310] = { x = 3000, y = 0, done = true }
  wb.quest_givers = function() return { { kind = "creature", entry = 1, ender = true } } end
  wb.spawns = function() return { { map = 1, x = 3010, y = 0, z = 397 } } end
  local asked
  wb.path = function(x, y, z)
    asked = z
    if z < 300 then return nil, "the destination is not on walkable ground" end
    return { points = { { 1500, 0, 0 }, { 3010, 0, 397 } }, partial = false }
  end
  quest.round(obs(100, 0, 0, { done(310) }), go)
  expect(asked == 397 and memory.quest.trip and not has("not begun"), "the taker 397 yd up: the way asked to there, the trip begun", tostring(asked) .. " " .. tostring(said[#said]))
  local me = { map = 0, x = 0, y = 0, z = 7, tick = 1, level = 20, units = {} }
  expect(quest.way_passes(me, { x = 3000, y = 0 }) == true, "no height known: not refused for ours")
  expect(quest.way_passes(me, { x = 3000, y = 0, z = 20 }) == false, "its own height, and not walkable: refused")
end

-- The way led up a spur and ended there, 1,000 yd short: not again from as far at this level (Dunhil, 26 Dec).
do
  local function spur()
    local quest = setup()
    where[5361] = { x = 3000, y = 0, done = true }
    quest.round(obs(100, 0, 0, { done(5361) }), go)
    state = "stuck"
    quest.round(obs(900, 2000, 0, { done(5361) }), go)
    state = "going"
    return quest
  end
  local quest = spur()
  expect(has("the way to 3000 0 ended at 2000 0 0, 1000 yd short: not again at this level"), "ended short: said", table.concat(said, " | "))
  -- where we stand, where the taker is, level: does the trip begin (long after the hour's rest)?
  local function begins(x, y, tx, ty, level, id)
    memory.quest.goal, memory.quest.trip, went = nil, nil, nil
    where = { [id or 5361] = { x = tx, y = ty, done = true } }
    local o = obs(40000, x, y, { done(id or 5361) })
    o.level = level or 19
    quest.round(o, go)
    return memory.quest.trip ~= nil
  end
  expect(not begins(0, 0, 3000, 0), "the same taker, hours later at the same level: not begun")
  expect(not begins(0, 0, 3100, 200, 19, 1362), "one near that taker: not begun either")
  expect(begins(0, 0, 0, 3000, 19, 77), "one elsewhere: begun")
  expect(begins(5000, 0, 3000, 0), "from its far side: begun")
  expect(begins(0, 0, 3000, 0, 20), "a level later: begun again")
  quest = spur()
  memory.quest.calls = { peer = { map = 1, x = 3000, y = 0, cx = 50, cy = 0 } }
  memory.quest.trip, memory.quest.goal = nil, nil
  quest.round(obs(40000, 0, 0, { done(5361) }), go)
  expect(not has("joining peer"), "nor joined when another calls for it")
  quest = setup()
  where[5361] = { x = 3000, y = 0, done = true }
  quest.round(obs(100, 0, 0, { done(5361) }), go)
  state = "stuck"
  quest.round(obs(900, 0, 5, { done(5361) }), go)
  state = "going"
  expect(not has("not again at this level") and begins(0, 0, 3000, 0), "stuck where it began: an hour's rest, as before")
end
if bad > 0 then error(bad .. " wrong") end
