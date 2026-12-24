-- Exploring (world/quest.lua M.explore): never a look among creatures more
-- than two levels above us, seen or known to spawn there.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
memory = {}
local spawns = {}
wb = setmetatable({ name = "Henmir", log = function() end, spawns = function(entry) return spawns[entry] or {} end },
                  { __index = function() return function() end end })
local quest = include("quest")
local obs = { tick = 100, map = 1, x = 0, y = 0, z = 0, level = 2, moving = false, units = {}, objects = {}, quests = {}, party = {} }
local function near(goal, x, y, r) return math.sqrt((goal.x - x) ^ 2 + (goal.y - y) ^ 2) < r end
-- Sprites of level 6 seen east of us, and known to spawn north.
memory.quest = nil
local q = (function() quest.explore(obs, function() return "going" end, { x = 0, y = 0 }, 1) return memory.quest end)()
q.look, q.cells = nil, {}
q.spots[7] = { level = 6, { map = 1, x = 120, y = 0, z = 0 } }
spawns[7] = { { map = 1, x = 0, y = 120, z = 0 } }
q.spots[8] = { level = 3, { map = 1, x = -120, y = 0, z = 0 } }      -- One above us: fine to go near.
local looks, among, ours = 0, 0, 0
for i = 1, 60 do
  q.look = nil
  if quest.explore(obs, function() return "going" end, { x = 0, y = 0 }, 200) and q.look then
    looks = looks + 1
    local g = q.look
    if near(g, 120, 0, 50) or near(g, 0, 120, 50) then among = among + 1 end
    if near(g, -120, 0, 50) then ours = ours + 1 end
    q.cells[g.key] = obs.tick
  end
end
expect(looks > 20, "looks found round us", looks)
expect(among == 0, "none among level-6 creatures, seen or spawning", among)
expect(ours > 0, "creatures one above us do not keep us off", ours)
-- At level 5, the same creatures are fair ground.
obs.level, q.cells, among = 5, {}, 0
for i = 1, 60 do
  q.look = nil
  if quest.explore(obs, function() return "going" end, { x = 0, y = 0 }, 200) and q.look then
    if near(q.look, 120, 0, 50) or near(q.look, 0, 120, 50) then among = among + 1 end
    q.cells[q.look.key] = obs.tick
  end
end
expect(among > 0, "at level 5 they are fair ground", among)
-- "Going" without a step: after two seconds that cell is given up, another chosen.
obs.level, q.cells, q.look = 2, {}, nil
quest.explore(obs, function() return "going" end, { x = 0, y = 0 }, 200)
local first = q.look and q.look.key
for t = 1, 10 do obs.tick = obs.tick + 1 quest.explore(obs, function() return "going" end, { x = 0, y = 0 }, 200) end
expect(first and q.cells[first] and q.look and q.look.key ~= first, "standing while 'going': the cell given up, another chosen", first)
if bad > 0 then error(bad .. " wrong") end
