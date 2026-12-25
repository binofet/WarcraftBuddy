-- A hand-in whose taker stands on a ledge: given up at once, and talking to
-- it is left for longer each time (world/quest.lua, round and talk_to).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local route
wb = setmetatable({ name = "Lerzin", log = function() end, path = function() return route end, approach = function() return false, "no way" end,
  move_to = function() return false, "no way" end, quest = function() return { level = 18 } end,
  quest_poi = function() return {} end,
  quest_givers = function() return { { entry = 5767, kind = "creature", ender = true } } end,
  spawns = function() return { { map = 1, x = 0, y = 0, z = 97 } } end }, { __index = function() return function() end end })
memory = {}
local quest = include("quest")
local function obs(t, x) return { tick = t, map = 1, x = x, y = 0, z = 83, level = 18, moving = false, units = {}, objects = {}, party = {}, items = {}, errands = {}, presses = {}, auras = {},
  health = 100, max_health = 100, quests = { { id = 1486, complete = true, objectives = {} } } } end
-- Ticks of the first ten minutes with the hand-in walked to.
local function ticks(x)
  memory = {}
  quest.round(obs(1, x), function() return "going" end)          -- the store
  memory.quest.givers = { [5767] = { name = "Nalpak", mark = "reward", map = 1, x = 0, y = 0, z = 97 } }
  local walks = 0
  for t = 1, 2400 do quest.round(obs(t, x), function() walks = walks + 1 return "going" end) end
  return walks
end
route = { partial = true, points = { { 9, 0, 83 }, { 1, 0, 83 } } }
local n = ticks(5)
expect(n > 0 and n < 60, "the way ends 14 yd below: given up at once", n)
route = { partial = true, points = { { 9, 0, 97 }, { 3, 0, 97 } } }
expect(ticks(5) > 200, "a counter between, three yards: walked to as before")
route = { partial = true, points = { { 90, 0, 83 }, { 80, 0, 83 } } }
n = ticks(150)
expect(n > 200, "150 yd off: a way cut short says nothing", n)
-- Talking to it.
memory = {}
quest.round(obs(1, 5), function() return "going" end)
local unit = { guid = "nalpak", entry = 5767, name = "Nalpak", quest = "reward", distance = 14, x = 0, y = 0, z = 97, npc_flags = 2, unit_flags = 0 }
local busy, starts, last = 0, 0, -99
for t = 10, 14400 do
  local o = obs(t, 5) o.units = { unit }
  if quest.talk(o) then busy = busy + 1 if t - last > 100 then starts = starts + 1 end last = t end
end
expect(starts >= 2 and starts <= 3, "an hour under it: tried two or three times, not every five minutes", starts .. ", " .. busy .. " ticks")
if bad > 0 then error(bad .. " wrong") end
