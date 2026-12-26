-- A finished quest is not carried to a point where none of its takers stands
-- (world/quest.lua, takers_at): within a trip's length too.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local function try(over)
  local W = { poi = { x = -837, y = -4939 }, spawns = {}, enders = { { kind = "creature", entry = 4568, ender = true } }, asked = 0, x = -860, y = -3900 }
  for k, v in pairs(over or {}) do W[k] = v end
  inc, memory = {}, {}
  wb = setmetatable({ log = function() end, quest = function() return { level = 15, objectives = "Speak with Anastasia.", needs = {} } end,
    quest_poi = function() return { { objective = -1, map = 1, x = W.poi.x, y = W.poi.y, points = {} } } end,
    quest_givers = function() W.asked = W.asked + 1 return W.enders end, spawns = function() return W.spawns end, object_spawns = function() return {} end },
    { __index = function() return function() end end })
  local quest = include("quest")
  local function obs(t) return { tick = t, map = 1, x = W.x, y = W.y, z = 0, level = 28, class = 8, race = 8, health = 100, max_health = 100, power = 100, max_power = 100, units = {}, objects = {}, party = {}, presses = {}, items = {}, auras = {},
    errands = {}, moving = true, move_remaining = 50, in_combat = false, quests = { { id = 1959, complete = true, failed = false, objectives = {} } } } end
  quest.see(obs(1000))
  if W.seen then memory.quest.givers[77] = { map = 1, x = W.seen.x, y = W.seen.y, z = 0, mark = "reward", name = "Somebody" } end
  memory.quest.from[1959] = { map = 1, x = W.poi.x, y = W.poi.y, z = 20 }          -- given there
  local went
  for t = 1001, 1040 do quest.round(obs(t), function(_, g) went = g return "going" end) end
  return went, W
end
local function there(g) return g ~= nil and g.y < -4800 end
local g, W = try()
expect(not (g and g.y < -4800), "its taker on another map: the point is not walked to", g and g.y)
expect(W.asked < 200, "asked of the list a few times, not over and over", W.asked)
expect(there(try({ spawns = { { x = -830, y = -4900, z = 20 } } })), "a taker there: walked to")
expect(there(try({ enders = {} })), "takers not known: walked to, as before")
expect(there(try({ seen = { x = -840, y = -4930 } })), "somebody seen there who takes a quest: walked to")
expect(there(try({ y = -4750 })), "190 yards off: looked at all the same")
-- Looked at once from near by, then left for a day.
local function visits(how, over, hours)
  local _, W = try(over)
  local quest, n, last = inc.quest, 0, nil
  memory.quest.goal, memory.quest.been, memory.quest.nobody = nil, {}, nil
  W.y = -4750
  for t = 2000, 2000 + hours * 14400, 20 do
    for i = 0, 3 do
      quest.round({ tick = t + i, map = 1, x = W.x, y = W.y, z = 0, level = 28, class = 8, race = 8, health = 100, max_health = 100, power = 100, max_power = 100, units = {}, objects = {}, items = {}, auras = {}, party = {},
        errands = {}, moving = true, move_remaining = 50, in_combat = false, quests = { { id = 1959, complete = true, failed = false, objectives = {} } } },
        function(_, g) if there(g) then if not last or t - last > 40 then n = n + 1 end last = t return how end return "going" end)
    end
  end
  return n
end
expect(visits("stuck", nil, 6) == 1, "no way there: once in six hours", visits("stuck", nil, 6))
expect(visits("there", nil, 6) == 1, "nobody there: once in six hours", visits("there", nil, 6))
expect(visits("there", nil, 25) == 2, "and again after a day", visits("there", nil, 25))
expect(visits("there", { enders = {} }, 6) > 3, "takers not known: again and again, as before", visits("there", { enders = {} }, 6))
expect(visits("there", { seen = { x = -840, y = -4930 } }, 6) > 3, "somebody seen there who takes a quest: as before", visits("there", { seen = { x = -840, y = -4930 } }, 6))
if bad > 0 then error(bad .. " wrong") end
