-- A quest we handed in is noted as finished once it has left the log, on each tick and inside a dungeon too (world/quest.lua,
-- settle). From 03:36 to the repair on 28 Dec another function of the same name lay over it, and none was noted.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
wb = setmetatable({ name = "Barmir", log = function() end, spawns = function() return {} end }, { __index = function() return function() end end })
memory = { stats = { xp = 0, deaths = 0 } }
local quest = include("quest")
local t = 1000
local function obs(log) t = t + 1 return { tick = t, map = 0, x = 0, y = 0, z = 0, level = 40, class = 1, race = 3, health = 100, max_health = 100, units = {}, objects = {}, quests = log, party = {}, presses = {}, items = {}, auras = {}, errands = {}, spells = {} } end
for name, tick in pairs({ step = function(o) quest.step(o, function() return "going" end) end, inside = quest.inside }) do
  memory.quest = nil
  quest.contest(obs({}), 9e5, 9e5, 1, 1)
  local q = memory.quest
  local before = q.done
  q.handing, q.skip = { id = 26, tick = t }, { giver = t + 14400 }
  tick(obs({ { id = 26, complete = true, objectives = {}, needs = {}, title = "x", level = 40 } }))
  expect(q.done == before and q.handing, name .. ": still in the log, not yet finished", q.done)
  tick(obs({}))
  expect(q.done == before + 1 and q.finished and q.finished[26] and not q.handing, name .. ": out of the log, finished", q.done)
  expect(q.skip.giver == nil, name .. ": the givers are asked anew, the next of the chain may be there", q.skip.giver)
end
if bad > 0 then error(bad .. " wrong") end
