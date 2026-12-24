-- Exploring (world/quest.lua M.explore) stays within the instruction budget
-- with nothing open around us: Fustok, 21, in the Wetlands, ran out of it
-- twice a minute for 15 hours (23-24 Dec). Every cell closed by strong
-- creatures; each call widened the ring by a round, and each unplaced quest
-- called again in the same tick.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
memory = {}
wb = setmetatable({ name = "Fustok", log = function() end, spawns = function() return {} end },
                  { __index = function() return function() end end })
local quest = include("quest")
local obs = { tick = 100, map = 0, x = -3596, y = -1979, z = 157, level = 21, moving = false, units = {}, objects = {}, quests = {}, party = {} }
local go = function() return "going" end
quest.explore(obs, go, obs, 1)
local q = memory.quest
q.look, q.cells = nil, {}
-- Level 24 creatures every 60 yd for 2 km round: no cell open.
local camp = { level = 24 }
for x = -2000, 2000, 60 do
  for y = -2000, 2000, 60 do camp[#camp + 1] = { map = 0, x = obs.x + x, y = obs.y + y, z = 0 } end
end
q.spots[2] = camp
-- A long-kept memory: rounds grown on every call all night.
q.rounds = 900
-- Cells looked at: each is asked of q.cells once.
local scans = 0
local function watch() q.cells = setmetatable({}, { __index = function() scans = scans + 1 end }) end
-- As the search does: one call per unplaced quest, all in one tick.
obs.tick = obs.tick + 1
watch()
local found
for i = 1, 10 do found = quest.explore(obs, go, obs, 220 + 160 * (q.rounds or 0)) or found end
expect(not found, "nothing open: no look", found)
-- 1020 yd in 40 yd squares: 53 by 53. Rounds 900 asked for 144 220 yd.
expect(scans > 0 and scans <= 53 * 53, "ten asks in a tick from rounds 900: one grid of at most 53 x 53", scans)
expect(q.rounds <= 5, "rounds held at five", q.rounds)
for t = 1, 20 do obs.tick = obs.tick + 1 quest.explore(obs, go, obs, 220 + 160 * (q.rounds or 0)) end
expect(q.rounds <= 5, "twenty ticks more: still five", q.rounds)
-- Open ground again: a look is found, as before.
q.spots[2], q.cells = nil, {}
obs.tick = obs.tick + 1
expect(quest.explore(obs, go, obs, 220 + 160 * (q.rounds or 0)) and q.look, "open ground: a look found", q.look)
if bad > 0 then error(bad .. " wrong") end
