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
expect(has("hand-in trip to 3000 0: the way passes for level 19"), "the way judged and said")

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

-- Arrival logged; the trip ends there.
quest = setup()
where[1483] = { x = 3000, y = 0, done = true }
quest.round(obs(100, 0, 0, { done(1483) }), go)
state = "there"
quest.round(obs(2000, 2995, 0, { done(1483) }), go)
expect(memory.quest.trip == nil and has("hand-in trip arrived at 3000 0"), "arrived: logged, ended")

-- The way not passed: given up for an hour, said.
quest = setup()
where[1483] = { x = 3000, y = 0, done = true }
quest.round(obs(100, 0, 0, { done(1483) }), go)
state = "stuck"
quest.round(obs(104, 0, 0, { done(1483) }), go)
expect(memory.quest.trip == nil and has("given up for an hour: the way is not passed"), "the way refused: given up, said")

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

if bad > 0 then error(bad .. " wrong") end
