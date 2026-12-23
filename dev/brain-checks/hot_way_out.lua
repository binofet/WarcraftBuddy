-- Past level 5, among ground over us, the least hot way out is taken once two
-- other goals were refused in two minutes (Dunsyn, 19, Ashenvale, 23 Dec: the
-- Crossroads over level 29 ground, hubs over 32 and 25, thirty quest spots over
-- 29, every one refused for 47 minutes). A hotter way is still refused; at
-- level 5 and under, and with refusals far apart, nothing changes.
local inc = {}
function include(n)
  if inc[n] == nil then
    local f = loadfile(BRAINS .. "/world/" .. n .. ".lua") or assert(loadfile(BRAINS .. "/" .. n .. ".lua"))
    inc[n] = f()
  end
  return inc[n]
end
memory = {}
local said, high = {}, 29
local LEVEL = {}            -- goal x -> the hottest ground on its way
wb = setmetatable({
  log = function(t) said[#said + 1] = t end, name = "Dunsyn",
  path = function(x, y)
    high = LEVEL[x] or 20
    return { points = { { 2300, -2955, 90 }, { 2100, -3000, 90 }, { 1800, -3000, 90 }, { x, y, 90 } } }
  end,
  ground_levels = function() return high - 2, high end,
  cooldown = function() return 999 end,
  home = function() return 1, -440, -2640 end,
}, { __index = function() return function() end end })
local travel = include("travel")

local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local function obs(tick, level)
  return { map = 1, x = 2427, y = -2955, z = 90, tick = tick, level = level, units = {}, objects = {}, items = {} }
end
local function goal(x, lvl) LEVEL[x] = lvl return { map = 1, x = x, y = -2700, z = 90 } end
-- Asks for a goal until an answer other than "going" or the walk is sent; "taken" when sent.
local function ask(tick, level, g)
  for i = 0, 40 do
    local how = travel.to(obs(tick + i, level), g, 5)
    if how ~= "going" then return how end
    if said[#said] and said[#said]:find("taken", 1, true) and not said[#said]:find("not taken", 1, true) then return "taken" end
  end
  return "going"
end

local crossroads, hub32, hub25 = goal(-440, 29), goal(826, 32), goal(2342, 25)
expect(ask(1000, 19, crossroads) == "stuck", "the Crossroads over level 29 ground: refused")
expect(ask(1050, 19, hub32) == "stuck", "a hub over 32: refused")
expect(ask(1100, 19, hub25) == "taken", "a hub over 25, the least of three in two minutes: taken")

memory, said = {}, {}
local q30, q29 = goal(1426, 30), goal(1224, 29)
ask(1000, 19, crossroads) ask(1050, 19, hub32)
expect(ask(1100, 19, q30) == "stuck", "a way over 30, hotter than the Crossroads: refused")
expect(ask(1150, 19, q29) == "taken", "then one over 29, the least so far: taken")

memory, said = {}, {}
ask(1000, 19, crossroads) ask(1600, 19, hub32)
expect(ask(2200, 19, hub25) == "stuck", "refusals over two minutes apart: still refused")

memory, said = {}, {}
local n1, n2, n3 = goal(-450, 9), goal(830, 10), goal(2350, 8)
ask(1000, 5, n1) ask(1050, 5, n2)
expect(ask(1100, 5, n3) == "stuck", "level 5: refused, the hearthstone's business (walled.lua)")
if bad > 0 then error("failed: " .. bad) end
