-- A long way the planner cut short is judged only as far as it goes, and
-- again near its end: Dundan (26, Horde) was judged fair at Splintertree for
-- 3,215 yd to Ratchet on a way that stopped short of Astranaar, and died to
-- two level-40 Astranaar Sentinels 2,035 yd short (23 Dec).
local inc = {}
function include(n)
  if inc[n] == nil then
    local f = loadfile(BRAINS .. "/world/" .. n .. ".lua") or assert(loadfile(BRAINS .. "/" .. n .. ".lua"))
    inc[n] = f()
  end
  return inc[n]
end
memory = {}
local said, moved = {}, 0
local leg = 1
wb = setmetatable({
  log = function(t) said[#said + 1] = t end, name = "Dundan",
  -- First leg: Splintertree west, cut short at 2400 -1300 (partial). Second
  -- leg, from there: on through the Sentinels' cell at 2130 -1200.
  path = function()
    if leg == 1 then return { partial = true, points = { { 2300, -2500, 100 }, { 2400, -1900, 100 }, { 2400, -1300, 100 } } } end
    return { points = { { 2300, -1250, 100 }, { 2130, -1200, 100 }, { 1800, -900, 100 }, { 878, 365, 92 } } }
  end,
  ground_levels = function(map, x, y, who) if x >= 2100 and x < 2150 and y >= -1200 and y < -1150 then return 40, 40 end return 22, 24 end,
  move_to = function() moved = moved + 1 return true end,
}, { __index = function() return function() end end })
local travel = include("travel")
local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local function told(t) for _, l in ipairs(said) do if string.find(l, t, 1, true) then return true end end end
local ratchet = { map = 1, x = 878, y = 365, z = 92 }
local function o(t, x, y) return { map = 1, x = x, y = y, z = 100, tick = t, level = 26, race = 2, units = {}, objects = {}, items = {} } end

-- Walked north along the first leg, called every 10 ticks as the brain does.
local function walk(t0, y0, y1, step)
  local t, y = t0, y0
  while (step < 0 and y > y1) or (step > 0 and y < y1) do
    travel.to(o(t, 2400, y), ratchet, 5)
    t, y = t + 10, y + step
  end
  return t
end
travel.to(o(1000, 2400, -2500), ratchet, 5)
expect(moved >= 1 and not told("crosses ground"), "the first leg, cut short before Astranaar: walked", said[1])
leg = 2
local t = walk(1010, -2500, -1550, 10)
expect(not told("crosses ground"), "until 250 yd from where it was cut: not judged again", said[#said])
walk(t, -1550, -1400, 10)
expect(told("crosses ground of level 40"), "near the cut: the rest judged, the Sentinels seen", said[#said])

-- A way that reaches its goal is judged once, as before.
memory, said, moved, leg = {}, {}, 0, 2
wb.ground_levels = function() return 22, 24 end
travel.to(o(1000, 2310, -1260), ratchet, 5)
travel.to(o(1300, 2000, -1000), ratchet, 5)
local asked = 0
wb.path = function() asked = asked + 1 return { points = { { 878, 365, 92 } } } end
travel.to(o(1400, 1900, -950), ratchet, 5)
expect(asked <= 1 and not told("crosses ground"), "a whole way: judged once", asked)

if bad > 0 then error("failed: " .. bad) end
