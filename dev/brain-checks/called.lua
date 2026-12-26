-- Verog the Dervish (quest 851) stands nowhere: he is called when Kolkar near
-- his tent die. They are hunted there (world/quest.lua, CALLED).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
memory = {}
local dropped, item = 0, 5023
local spawns = { [3274] = { { x = -1290, y = -2725, z = 100 }, { x = -1210, y = -3300, z = 95 } }, [3275] = { { x = -1210, y = -2680, z = 105 } } }
wb = setmetatable({ name = "Mistok", log = function() end, quest = function() return { level = 18 } end, item_name = function() return "Verog's Head" end,
  creature = function() return { quest_items = {}, rank = 0, type = 7 } end,
  item_sources = function(i) return i == 5023 and { { kind = "creature", entry = 3395, chance = 100 } } or {} end,
  spawns = function(e) return spawns[e] or {} end, quest_givers = function() return {} end, quest_drop = function() dropped = dropped + 1 return true end,
  quest_poi = function() return { { objective = 0, map = 1, x = -1210, y = -2726, points = {} } } end }, { __index = function() return function() end end })
local quest = include("quest")
local function obs(t, x, y) return { tick = t, map = 1, x = x, y = y, z = 100, level = 18, moving = true, move_remaining = 90, units = {}, objects = {}, party = {}, items = {}, errands = {},
  health = 100, max_health = 100, quests = { { id = 851, objectives = { { kind = "item", id = item, have = 0, need = 1 } } } } } end
quest.round(obs(1, -470, -2600), function() return "going" end)
local prey = quest.prey(obs(2, -470, -2600))
expect(prey[3274] and prey[3275] and prey[3397] and prey[3395], "the three kinds that call him are hunted, and he")
local seen, far = {}, 0
for t = 10, 1500, 4 do
  memory.quest.goal = nil
  quest.round(obs(t, -1000, -2700), function(_, g) seen[g.x .. " " .. g.y] = true if g.y < -3100 then far = far + 1 end return "there" end)
end
expect(seen["-1290 -2725"] or seen["-1210 -2680"], "gone to where they stand by his tent")
expect(far == 0, "not to those of them 570 yd from it", far)
memory.quest.goal, memory.quest.effort = nil, { [851] = { sum = 0, spent = 5000, times = 1 } }
quest.round(obs(4000, -1000, -2700), function() return "going" end)
expect(dropped == 0 and not memory.quest.effort[851].till, "twenty minutes on the way: still at it", dropped)
memory.quest.goal, memory.quest.effort = nil, { [851] = { sum = 0, spent = 9700, times = 1 } }
quest.round(obs(4400, -1000, -2700), function() return "going" end)
expect(dropped == 1, "forty, the second time: dropped", dropped)
item, dropped = 5024, 0
memory.quest.goal, memory.quest.effort, memory.quest.dropped = nil, { [851] = { sum = 0, spent = 2500, times = 1 } }, nil
quest.round(obs(5000, -1000, -2700), function() return "going" end)
expect(dropped == 1 and not quest.prey(obs(5001, -1000, -2700))[3274], "any other item: ten minutes, and no Kolkar for it", dropped)
if bad > 0 then error(bad .. " wrong") end
