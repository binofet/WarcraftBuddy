-- Class quests (world/quest.lua): a quest from our class's trainer, or from
-- the ender of one, is taken whatever its level (the trainer shows it as
-- "low level", status 2), is never grey to round() and never dropped for room.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, taken, dialog, dropped
local function has(t) for _, l in ipairs(said) do if l:find(t, 1, true) then return true end end return false end
local function setup()
  inc, memory, said, taken, dialog, dropped = {}, {}, {}, {}, nil, {}
  wb = setmetatable({ name = "Mugdan", log = function(t) said[#said + 1] = t end,
    services = function(flags, class) if flags == 0x20 and class == 1 then return { { entry = 3354, x = 0, y = 0 } } end return {} end,
    quest_givers = function(id) if id == 1505 then return { { kind = "creature", entry = 4983, ender = true } } end return {} end,
    quest = function(id) return { level = 10, needs = {} } end,
    quest_hello = function() end,
    dialog = function() return dialog end,
    quest_accept = function(npc, id) taken[#taken + 1] = id end,
    quest_drop = function(id) dropped[#dropped + 1] = id end,
    quest_poi = function() return {} end },
    { __index = function() return function() end end })
  return include("quest")
end
local function obs(tick, units, quests)
  return { tick = tick, map = 1, x = 0, y = 0, z = 0, level = 30, class = 1, moving = false, units = units or {}, objects = {},
           party = {}, quests = quests or {}, items = {}, presses = {}, auras = {}, errands = {}, free_slots = 10 }
end
local function npc(entry, status) return { guid = "n" .. entry, entry = entry, name = "N" .. entry, quest_status = status, hostile = false, distance = 2, x = 1, y = 0, z = 0, npc_flags = 0x2 } end
local function talk_twice(quest, unit)
  quest.step(obs(100, { unit }), function() return "there" end)
  dialog = { npc = unit.guid, quests = { { id = unit.offer, on_offer = true, level = 10 } } }
  quest.step(obs(101, { unit }), function() return "there" end)
end

-- Our warrior trainer shows the level-10 quest as low level: talked to, taken, marked.
local quest = setup()
local trainer = npc(3354, 2) trainer.offer = 1505
talk_twice(quest, trainer)
expect(taken[1] == 1505, "at our class trainer, a level-10 quest at 30: taken", taken[1])
expect(quest.class_quest(1505) and has("quest 1505 is a class quest"), "marked a class quest, said")
-- Its ender gives the next step: also a class quest.
local ender = npc(4983, 2) ender.offer = 1498
memory.quest.skip = {}
talk_twice(quest, ender)
expect(taken[2] == 1498 and quest.class_quest(1498), "the next step at the ender of a class quest: taken, marked", taken[2])

-- Another giver showing a low-level quest: not talked to, nothing taken.
quest = setup()
local other = npc(5000, 2) other.offer = 900
talk_twice(quest, other)
expect(#taken == 0, "a low quest at any other giver: left", #taken)
-- And the same grey quest offered as an offer elsewhere is still refused.
quest = setup()
local plain = npc(5001, 8) plain.offer = 901
talk_twice(quest, plain)
expect(#taken == 0, "a grey quest offered by another giver: still refused", #taken)

-- Never grey to round(), never dropped for room.
quest = setup()
quest.round(obs(1, {}, {}), function() return "going" end)
local q = memory.quest
q.classq = { [1498] = true }
wb.quest_poi = function(id) return { { objective = 0, map = 1, x = 300, y = 0, points = {} } } end
q.goal = nil
local went
quest.round(obs(10, {}, { { id = 1498, objectives = { { kind = "creature", id = 4000, have = 0, need = 5, done = false } } } }), function(_, g) went = g return "going" end)
expect(went and went.quest == 1498, "a class quest of level 10 at 30: worked, not grey", went and went.quest)
-- A full log of grey work: the class quest is not the one dropped.
quest = setup()
quest.round(obs(1, {}, {}), function() return "going" end)
q = memory.quest
q.classq = { [1498] = true }
q.on_map = { map = 1, since = 0 }
q.taken = {}
local full = {}
for i = 1, 10 do full[i] = { id = 2000 + i, objectives = { { kind = "creature", id = 4000 + i, have = 0, need = 5, done = false } } } end
full[11] = { id = 1498, objectives = { { kind = "creature", id = 4000, have = 0, need = 5, done = false } } }
wb.quest = function(id) return { level = id == 1498 and 10 or 12, needs = {} } end
quest.make_room(obs(10000, {}, full), q)
expect(dropped[1] and dropped[1] ~= 1498, "making room: a grey ordinary quest dropped, not the class quest", dropped[1])

if bad > 0 then error(bad .. " wrong") end
