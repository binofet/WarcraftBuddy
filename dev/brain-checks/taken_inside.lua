-- A finished quest whose taker is inside a dungeon is not carried to its marker
-- outside, however near we are (world/quest.lua, taken_inside).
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
local BAELOG, ELSE = { kind = "creature", entry = 6906, ender = true }, { kind = "creature", entry = 4568, ender = true }
local g = try({ y = -4750, enders = { BAELOG } })
expect(not there(g), "its taker inside Uldaman, the marker 190 yards off: not walked to", g and g.y)
expect(not there(try({ y = -4750, enders = { BAELOG }, seen = { x = -840, y = -4930 } })), "another who takes quests seen by the marker: still not")
expect(there(try({ y = -4750, enders = { BAELOG, ELSE } })), "one more taker, not in a dungeon: walked to")
expect(there(try({ y = -4750, enders = { ELSE } })), "a taker of whom nothing is known: looked at, as before")
expect(there(try({ y = -4750, enders = { { kind = "object", entry = 6906, ender = true } } })), "an object of the same number: not mistaken for him")
expect(there(try({ y = -4750, enders = { { kind = "creature", entry = 6906, ender = false }, ELSE } })), "he only gives it: walked to")
-- On the dungeon's own map (the check's map is 1: said to be his).
local real = include
function include(n) local m = real(n) if n == "dungeon_takers" then m.creature[6906] = 1 end return m end
expect(there(try({ y = -4750, enders = { BAELOG } })), "in the dungeon with him: walked to")
if bad > 0 then error(bad .. " wrong") end
