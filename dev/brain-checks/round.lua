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
if bad > 0 then error(bad .. " wrong") end
