-- Goals refused for hot ground on the way are each remembered for a minute,
-- not only the last: asked in turn, two or more were judged anew every time
-- (Zosdan, 24 Dec: the same thirty goals refused 34 times each, four routes
-- and three bends a time).
local inc = {}
function include(n)
  if inc[n] == nil then
    local f = loadfile(BRAINS .. "/world/" .. n .. ".lua") or assert(loadfile(BRAINS .. "/" .. n .. ".lua"))
    inc[n] = f()
  end
  return inc[n]
end
memory = {}
local said, routes = {}, 0
wb = setmetatable({
  log = function(t) said[#said + 1] = t end, name = "Zosdan",
  -- Every way leads east through ground of level 54.
  path = function(x, y, z) routes = routes + 1 return { points = { { 500, 0, 0 }, { 1000, 0, 0 }, { x, y, z } } } end,
  ground_levels = function(map, x, y) if x > 400 and x < 1100 then return 54, 54 end return 17, 18 end,
  move_to = function() return true end,
  cooldown = function() return 999 end,          -- the hearthstone is not ready: no way home
}, { __index = function() return function() end end })
local travel = include("travel")
local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local function count(t) local n = 0 for _, l in ipairs(said) do if string.find(l, t, 1, true) then n = n + 1 end end return n end
local function o(t) return { map = 0, x = 0, y = 0, z = 0, tick = t, level = 17, race = 1, units = {}, objects = {}, items = {} } end
local goals = { { map = 0, x = 3000, y = 0, z = 0 }, { map = 0, x = 3000, y = 900, z = 0 }, { map = 0, x = 3000, y = -900, z = 0 } }
-- Asked in turn, three seconds each as a caller does, five rounds: 45 s.
local t = 1000
local function rounds(n)
  for _ = 1, n do
    for _, g in ipairs(goals) do
      for _ = 1, 12 do travel.to(o(t), g, 5) t = t + 1 end
    end
  end
end
rounds(5)
expect(count("not taken") == 3, "three hot goals asked in turn for 45 s: each refused once", count("not taken"))
local first = routes
expect(first <= 3 * 4, "and each judged once: four routes a goal at most", first)
-- A minute on, each is judged again (the way out counts refusals of the last two minutes).
t = 1000 + 300
rounds(1)
expect(count("not taken") == 6 and routes > first, "a minute on: judged again, once each", count("not taken"))
-- The last one refused is still kept ten minutes, as before.
said = {}
for u = 1600, 1700 do travel.to(o(u), goals[3], 5) end
expect(count("not taken") == 0, "the last refused: ten minutes, as before", count("not taken"))
-- A memory of another shape is no error.
memory.travel.hot_goals = "x"
local ok = pcall(travel.to, o(5000), goals[1], 5)
memory.travel.hot_goals = { 3, { map = 0 } }
ok = ok and pcall(travel.to, o(9000), goals[2], 5)
expect(ok, "hot_goals of another shape in memory: no error")
-- The circles round hot ground are told to the planner only for the goal
-- whose way crossed it: another goal's way is planned without them (and
-- judged afresh), so old refusals do not close the road to somewhere else.
do
  memory = {}
  local told = {}
  rawset(wb, "avoid", function(list) told = list end)
  local function near_hot() for _, c in ipairs(told) do if c[1] > 400 and c[1] < 1100 then return true end end return false end
  t = 50000
  for _ = 1, 2 do travel.to(o(t), goals[1], 5) t = t + 1 end
  expect(near_hot(), "the way east crosses hot ground: its circle is told while that goal is asked", #told)
  local west = { map = 0, x = -3000, y = 0, z = 0 }
  for _ = 1, 4 do travel.to(o(t), west, 5) t = t + 1 end
  travel.beware(o(t), nil)
  expect(not near_hot(), "another goal, to the west: planned without the east's circles", #told)
  travel.to(o(t), goals[1], 5) t = t + 1
  travel.beware(o(t), nil)
  expect(near_hot(), "the first goal asked again: its circles are told again", #told)
  memory.travel.hot = { { map = 0, x = 700, y = 0, level = 54 } }
  memory.travel.x, memory.travel.y = west.x, west.y
  memory.travel.told = nil
  local ok = pcall(travel.beware, o(t), nil)
  expect(ok and not near_hot(), "a circle kept before circles had a goal: told to nobody, no error", #told)
end
if bad > 0 then error(bad .. " wrong") end
