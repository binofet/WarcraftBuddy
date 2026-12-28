-- The hunting ground nearest by the way there, not by the line (world/quest.lua, M.graze): a long way is no refusal.
-- Zagsyn (38), 26 Dec 19:57: fifteen grounds in 27 seconds, each given up after 1.7 for a way longer than the line.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, t, x, y, left, places = {}, 1000, 0, 0, 0, {}
wb = setmetatable({ name = "Zagsyn", log = function(s) said[#said + 1] = s end, spawns = function() return places end }, { __index = function() return function() end end })
local quest
local function obs() return { tick = t, map = 0, x = x, y = y, z = 0, level = 38, class = 1, race = 2, health = 100, max_health = 100, units = {}, objects = {}, quests = {}, party = {}, presses = {},
                              moving = true, move_remaining = left } end
-- longer(g): yards by the way over the line, to begin with. We are carried straight on; what is left of the way shrinks.
local function run(ticks, longer)
  inc, memory, said, t, x, y, left = {}, {}, {}, 1000, 0, 0, 0
  quest = include("quest")
  quest.contest(obs(), 9e5, 9e5, 1, 1)
  memory.quest.spots = { [77] = { level = 38, wild = true } }
  local on, there = nil, {}
  local function go(_, g)
    if on ~= g.key then on, left = g.key, math.sqrt((g.x - x) ^ 2 + (g.y - y) ^ 2) + longer(g) end
    left = left - 1.75
    if left < 25 then x, y, there[#there + 1] = g.x, g.y, g on = nil return "there" end
    return "going"
  end
  for _ = 1, ticks do t = t + 1 quest.graze(obs(), go) if #there > 0 then break end end
  local n = 0
  for _, s in ipairs(said) do if s:find("creatures of our level at", 1, true) then n = n + 1 end end
  return there[1], n
end
-- One field of fifteen, 1,000 yd off, all behind the mountain: the way is 4,000.
for i = 1, 15 do places[i] = { x = 1000 + i * 40, y = 0, z = 0 } end
local at, n = run(4000, function() return 3000 end)
expect(at and at.x == 1040 and n == 1, "all behind one mountain: to the first, and there", tostring(at and at.x) .. " after " .. n)
-- Another field the other way, farther by the line and near by the way.
for i = 1, 15 do places[15 + i] = { x = -1500 - i * 40, y = 0, z = 0 } end
at, n = run(4000, function(g) return g.x > 0 and 3000 or 100 end)
expect(at and at.x == -1540 and n == 2, "another field nearer by the way: one turn, and there", tostring(at and at.x) .. " after " .. n)
-- That one farther still: back to the first, and no third time.
at, n = run(6000, function(g) return g.x > 0 and 3000 or 5000 end)
expect(at and at.x == 1040 and n == 3, "that one farther still: back to the first, and there", tostring(at and at.x) .. " after " .. n)
at, n = run(2000, function() return 10 end)
expect(at and at.x == 1040 and n == 1, "a straight way: as before", tostring(at and at.x) .. " after " .. n)
-- Kept from before, or another shape.
memory.quest.graze_ways = 5
expect(pcall(function() for _ = 1, 20 do t = t + 1 quest.graze(obs(), function() return "going" end) end end), "another shape in the memory: no error")
if bad > 0 then error(bad .. " wrong") end
