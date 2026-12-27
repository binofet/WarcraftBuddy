-- A quest is taken and kept as far off as we would walk to its work; one put
-- back for its place may be taken again after an hour (world/quest.lua).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, taken, dropped, dialog, work_x, level
local function has(t) for _, l in ipairs(said) do if l:find(t, 1, true) then return true end end return false end
local function setup(far)
  inc, memory, said, taken, dropped, dialog, work_x, level = {}, {}, {}, {}, {}, nil, 1900, 26
  wb = setmetatable({ name = "Dunfay", log = function(t) said[#said + 1] = t end,
    quest = function() return { level = level, needs = { { kind = "creature", target = 3758, count = 16 } } } end,
    spawns = function() return { { x = work_x, y = 0, z = 0 } } end,
    quest_givers = function() return {} end, quest_poi = function() return {} end,
    quest_hello = function() end, dialog = function() return dialog end,
    quest_accept = function(_, id) taken[#taken + 1] = id end, quest_drop = function(id) dropped[#dropped + 1] = id end },
    { __index = function() return function() end end })
  local quest = include("quest")
  quest.far_work = far
  return quest
end
local function obs(tick, units, quests)
  return { tick = tick, map = 1, x = 0, y = 0, z = 0, level = 29, class = 9, moving = false, units = units or {}, objects = {}, party = {},
           quests = quests or {}, items = {}, presses = {}, auras = {}, errands = {}, free_slots = 10 }
end
local pixel = { guid = "p", entry = 12724, name = "Pixel", quest = "offer", quest_status = 8, hostile = false, distance = 2, x = 1, y = 0, z = 0, npc_flags = 2 }
local function ask(quest, tick)
  dialog = nil
  quest.talk_to(obs(tick, { pixel }), pixel)
  dialog = { npc = "p", quests = { { id = 6441, on_offer = true, level = level } } }
  quest.talk_to(obs(tick + 1, { pixel }), pixel)
  return taken[#taken] == 6441
end
local function held()
  local list = {}
  for i = 1, 11 do list[i] = { id = 6440 + i, objectives = { { kind = "creature", id = 3758, have = 0, need = 16, done = false } } } end
  return list
end
expect(ask(setup(true), 100), "work 1,900 yd off, a policy that walks to it: taken", said[#said])
expect(not ask(setup(false), 100) and has("too far off"), "a policy that does not: not taken", said[#said])
local quest = setup(true) work_x = 4500
expect(not ask(quest, 100), "4,500 yd off: not taken")
quest = setup(true) level = 31
expect(not ask(quest, 100), "far off and over our level: not taken")
-- Room in the log.
quest = setup(true)
quest.round(obs(1), function() return "going" end)
local q = memory.quest
q.on_map, q.taken = { map = 1, since = 0 }, {}
quest.make_room(obs(10000, {}, held()), q)
expect(#dropped == 0, "a full log, their work 1,900 yd off: kept", dropped[1])
work_x = 4500 q.room_none = nil
quest.make_room(obs(11000, {}, held()), q)
expect(#dropped == 1, "their work 4,500 yd off: one put back", #dropped)
local id = dropped[1]
q.put_back[6441], work_x = q.put_back[id], 1900
expect(not ask(quest, 12000), "within the hour: not taken again")
expect(ask(quest, 11000 + 14401), "after the hour, where its work is near enough: taken again", said[#said])
-- The old table, kept across a reload: forgotten once, then kept.
quest = setup(true)
quest.round(obs(1), function() return "going" end)
q = memory.quest
q.dropped = { [6441] = 28 }
quest.make_room(obs(2), q)
expect(ask(quest, 100), "a drop from before this change: forgotten", said[#said])
q.dropped = { [6441] = 28 }
quest.make_room(obs(200), q)
expect(q.dropped and q.dropped[6441] == 28, "one for being too hard since: kept")
if bad > 0 then error(bad .. " wrong") end
