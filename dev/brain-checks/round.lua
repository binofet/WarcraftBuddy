-- Hub first (world/quest.lua M.round): a goal far from the last costs more,
-- less the nearer its quest is to done; a far finished one wins in time.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
memory = {}
local where = {}
wb = setmetatable({ name = "Dungor", log = function() end,
  quest = function(id) return { level = 22 } end,
  quest_poi = function(id) local w = where[id] return w and { { objective = w.done and -1 or 0, map = 1, x = w.x, y = w.y, points = {} } } or {} end,
  quest_givers = function() return {} end },
  { __index = function() return function() end end })
local quest = include("quest")
local function obs(tick, x, y, quests)
  return { tick = tick, map = 1, x = x, y = y, z = 0, level = 22, moving = false, units = {}, objects = {}, party = {}, quests = quests, items = {} }
end
local function work(id, have, need) return { id = id, objectives = { { kind = "creature", id = 9000 + id, have = have, need = need, done = have >= need } } } end
local function pick(o)
  memory.quest.goal = nil
  quest.round(o, function() return "going" end)
  return memory.quest.goal and memory.quest.goal.quest
end
quest.round(obs(1, 0, 0, {}), function() return "going" end)   -- the store
-- At Ratchet (0,0), the last goal here; work at 700 yd here, work at 600 yd in a far hub (1,300 from the last goal).
where[1], where[2] = { x = 700, y = 0 }, { x = -600, y = 0 }
memory.quest.base = { map = 1, x = 300, y = 0, tick = 1 }
local a = pick(obs(10, 0, 0, { work(1, 0, 10), work(2, 0, 10) }))
expect(a == 1, "the hub we work in first, though the other is a little nearer", a)
memory.quest.base = nil
local b = pick(obs(10, 0, 0, { work(1, 0, 10), work(2, 0, 10) }))
expect(b == 2, "with no last goal: the nearest, as before", b)
memory.quest.base = { map = 1, x = 300, y = 0, tick = 1 }
local c = pick(obs(10, 0, 0, { work(1, 0, 10), work(2, 9, 10) }))
expect(c == 2, "a nearly done one in the far hub still wins", c)
memory.quest.base = { map = 1, x = 300, y = 0, tick = 10 - 4801 }
local old = pick(obs(10, 0, 0, { work(1, 0, 10), work(2, 0, 10) }))
expect(old == 2, "a last goal over twenty minutes old weighs nothing", old)
-- A finished one in the far hub: waits for local work at first, wins after a while.
where[3] = { x = -1200, y = 0, done = true }
memory.quest.ready = nil
memory.quest.base = { map = 1, x = 300, y = 0, tick = 100 }
local f = { work(1, 0, 10), { id = 3, objectives = {}, complete = true } }
local early = pick(obs(100, 0, 0, f))
memory.quest.base = { map = 1, x = 300, y = 0, tick = 4000 }
local late = pick(obs(4000, 0, 0, f))
expect(early == 1 and late == 3, "a far finished one: local work first, then it", tostring(early) .. " " .. tostring(late))
-- An offered quest whose work all lies over 1,500 yd off is not taken; one with
-- work near is; one we know nothing of is.
local needs = { [70] = { { kind = "creature", target = 7001, count = 5 } }, [71] = { { kind = "creature", target = 7101, count = 5 } } }
local spawn = { [7001] = { { x = 3000, y = 0, z = 0 } }, [7101] = { { x = 400, y = 0, z = 0 } } }
wb.quest = function(id) return { level = 22, needs = needs[id] or {} } end
wb.spawns = function(entry) return spawn[entry] or {} end
local here = obs(10, 0, 0, {})
expect(quest.work_far(here, 70) == true, "work 3,000 yd off: far")
expect(quest.work_far(here, 71) == false, "work 400 yd off: not far")
expect(quest.work_far(here, 72) == false, "nothing known of it: not far")
-- Taken a few minutes ago: not dropped for its far work yet.
local dropped = {}
wb.quest_drop = function(id) dropped[#dropped + 1] = id return true end
local zone = obs(200000, 0, 0, {})
for i = 1, 11 do zone.quests[i] = { id = 80 + i, objectives = { { kind = "creature", id = 7001, have = 0, need = 5 } } } end
memory.quest.on_map, memory.quest.room_at, memory.quest.toil = { map = 1, since = 0 }, nil, nil
memory.quest.taken = {}
for i = 1, 11 do memory.quest.taken[80 + i] = 200000 - 600 end
expect(not quest.make_room(zone, memory.quest) and #dropped == 0, "all taken in the last fifteen minutes: none dropped", dropped[1])
-- Nothing to drop: not looked for again for a minute (the look places every
-- quest in the log, and ran on every tick: Thrall's profile, 24 Dec).
local looks, real_spawns = 0, wb.spawns
wb.spawns = function(entry) looks = looks + 1 return real_spawns(entry) end
local busy = obs(200000, 0, 0, {})
for i = 1, 11 do busy.quests[i] = { id = 60 + i, objectives = { { kind = "creature", id = 7101, have = 0, need = 5 } } } end
memory.quest.room_none = nil
quest.make_room(busy, memory.quest)
local first = looks
expect(first > 0 and #dropped == 0, "eleven old quests with work 400 yd off: looked at, none dropped", first)
for t = 1, 100 do busy.tick = 200000 + t quest.make_room(busy, memory.quest) end
expect(looks == first, "nothing to drop: a hundred ticks without placing a quest again", looks - first)
busy.tick = 200000 + 241
quest.make_room(busy, memory.quest)
expect(looks > first and #dropped == 0, "a minute on: looked for again", looks - first)
wb.spawns = real_spawns
memory.quest.room_none = nil
memory.quest.taken[81] = 200000 - 4000
expect(quest.make_room(zone, memory.quest) and dropped[1] == 81, "the one taken long ago: dropped", dropped[1])
-- A finished quest over 2,000 yd off is handed in when nothing nearer is left;
-- not while there is work nearer, and not past 4,500 yd.
do
  wb.quest = function(id) return { level = 22, needs = {} } end
  where[95] = { x = 3000, y = 0, done = true }
  where[96] = { x = 400, y = 0 }
  where[97] = { x = 5000, y = 0, done = true }
  memory.quest.base, memory.quest.ready, memory.quest.been = nil, nil, {}
  local fin = { id = 95, objectives = {}, complete = true }
  local near = pick(obs(500000, 0, 0, { fin, work(96, 0, 10) }))
  expect(near == 96, "work nearer: that first", near)
  local alone = pick(obs(500010, 0, 0, { fin }))
  expect(alone == 95, "nothing nearer: the hand-in 3,000 yd off", alone)
  local too = pick(obs(500020, 0, 0, { { id = 97, objectives = {}, complete = true } }))
  expect(too == nil, "4,500 yd and more: still waits", too)
end
-- Unfinished work over 1,500 yd off: only for a policy that asks, only with
-- nothing nearer, up to 4,000 yd and our level; no way to it, an hour's rest.
do
  local level = 22
  wb.quest = function(id) return { level = id == 104 and level or 22, needs = {} } end
  where[101], where[102], where[103], where[104] = { x = 3000, y = 0 }, { x = 400, y = 0 }, { x = 4300, y = 0 }, { x = 2000, y = 0 }
  memory.quest.base, memory.quest.ready, memory.quest.been = nil, nil, {}
  expect(pick(obs(600000, 0, 0, { work(101, 0, 10) })) == nil, "work 3,000 yd off, not asked for: left, as before")
  quest.far_work = true
  expect(pick(obs(600010, 0, 0, { work(101, 0, 10) })) == 101, "asked for and nothing nearer: to it")
  expect(pick(obs(600020, 0, 0, { work(101, 0, 10), work(102, 0, 10) })) == 102, "work nearer: that first")
  expect(pick(obs(600030, 0, 0, { work(103, 0, 10) })) == nil, "4,300 yd: too far")
  level = 23
  expect(pick(obs(600040, 0, 0, { work(104, 0, 10) })) == nil, "a level over us: not that far for it")
  level = 22
  memory.quest.goal = nil
  quest.round(obs(600050, 0, 0, { work(101, 0, 10) }), function() return "stuck" end)
  memory.quest.been = {}
  expect(memory.quest.work_off and memory.quest.work_off[101] == 600050 + 14400 and pick(obs(600060, 0, 0, { work(101, 0, 10) })) == nil, "no way to it: rests an hour")
  expect(pick(obs(600050 + 14401, 0, 0, { work(101, 0, 10) })) == 101, "the hour over: again")
  quest.far_work = false
end
-- Finished quests nobody here takes don't fill the log's room for work.
do
  local dropped = {}
  wb.quest_drop = function(id) dropped[#dropped + 1] = id return true end
  local z = obs(700000, 0, 0, {})
  for i = 1, 6 do z.quests[i] = { id = 200 + i, objectives = {}, complete = true } end
  z.quests[7] = { id = 80, objectives = { { kind = "creature", id = 7001, have = 0, need = 5 } } }
  memory.quest.on_map, memory.quest.room_at, memory.quest.room_none, memory.quest.toil, memory.quest.taken = { map = 1, since = 0 }, nil, nil, nil, {}
  expect(not quest.make_room(z, memory.quest) and #dropped == 0, "six finished and one far: the far one kept", dropped[1])
end
-- A failed quest is dropped after a minute failed.
do
  local dropped = {}
  wb.quest_drop = function(id) dropped[#dropped + 1] = id return true end
  local o = obs(400000, 0, 0, { { id = 91, failed = true, objectives = {} } })
  memory.quest.failed_drop, memory.quest.failed_seen = nil, nil
  quest.make_room(o, memory.quest)
  expect(#dropped == 0, "failed just now: kept a minute (an escort may restart)", #dropped)
  o.tick = 400000 + 241
  quest.make_room(o, memory.quest)
  expect(dropped[1] == 91, "failed a minute: dropped", dropped[1])
end
if bad > 0 then error(bad .. " wrong") end
