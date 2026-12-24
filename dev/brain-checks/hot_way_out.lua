-- Past level 5, among ground over us, the least hot way out is taken once two
-- other goals were refused in two minutes (Dunsyn, 19, Ashenvale, 23 Dec: every
-- way refused for 47 minutes). But once in ten minutes only, and never over
-- ground more than five levels over us (the residents' first hour: 396 ways
-- taken, 71 by Mugsyn, deaths up from 28 to 42 in a hundred calls); boxed in
-- otherwise, the hearthstone when it is ready. At level 5 and under, and with
-- refusals far apart, nothing changes.
local inc = {}
function include(n)
  if inc[n] == nil then
    local f = loadfile(BRAINS .. "/world/" .. n .. ".lua") or assert(loadfile(BRAINS .. "/" .. n .. ".lua"))
    inc[n] = f()
  end
  return inc[n]
end
memory = {}
local said, high, cd, used = {}, 29, 999, 0
local LEVEL = {}            -- goal x -> the hottest ground on its way
wb = setmetatable({
  log = function(t) said[#said + 1] = t end, name = "Dunsyn",
  path = function(x, y)
    high = LEVEL[x] or 20
    return { points = { { 2300, -2955, 90 }, { 2100, -3000, 90 }, { 1800, -3000, 90 }, { x, y, 90 } } }
  end,
  ground_levels = function() return high - 2, high end,
  cooldown = function() return cd end,
  use_item = function() used = used + 1 return true end,
  home = function() return 1, -440, -2640 end,
}, { __index = function() return function() end end })
local travel = include("travel")
travel.faction = "horde"         -- the observations here carry no race

local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local function obs(tick, level)
  return { map = 1, x = 2427, y = -2955, z = 90, tick = tick, level = level, units = {}, objects = {},
           items = { { entry = 6948, guid = 9 } } }
end
local function goal(x, lvl) LEVEL[x] = lvl return { map = 1, x = x, y = -2700, z = 90 } end
-- Asks for a goal until an answer other than "going", the walk is taken or the hearthstone used.
local function ask(tick, level, g)
  for i = 0, 40 do
    local how = travel.to(obs(tick + i, level), g, 5)
    if used > 0 then return "home" end
    if how ~= "going" then return how end
    if said[#said] and said[#said]:find("ways out: taken", 1, true) then return "taken" end
  end
  return "going"
end
local function fresh() memory, said, used, cd = {}, {}, 0, 999 end

local a, b, c, d, e = goal(-440, 31), goal(826, 32), goal(2342, 29), goal(1426, 30), goal(1224, 29)
fresh()
expect(ask(1000, 24, a) == "stuck", "level 24, the way over 31: refused")
expect(ask(1050, 24, b) == "stuck", "the way over 32: refused")
expect(ask(1100, 24, c) == "taken", "the way over 29, five over and the least of three: taken")
expect(ask(1200, 24, a) == "stuck" and ask(1250, 24, b) == "stuck" and ask(1300, 24, d) == "stuck" and ask(1350, 24, e) == "stuck",
       "boxed in again within ten minutes: nothing taken")
cd = 0
expect(ask(1400, 24, goal(-1050, 31)) == "home", "then the hearthstone, once ready")

fresh()
ask(1000, 24, a) ask(1050, 24, b)
expect(ask(1100, 24, d) == "stuck", "a way over 30, six over us though the least: refused")
expect(ask(1150, 24, e) == "taken", "then one over 29: taken")
ask(3600, 24, a) ask(3650, 24, b)
expect(ask(3700, 24, goal(1100, 29)) == "taken", "ten minutes on: a way out taken again")

fresh()
local h29, h32, h25 = goal(-460, 29), goal(840, 32), goal(2360, 25)
ask(1000, 19, h29) ask(1050, 19, h32)
expect(ask(1100, 19, h25) == "stuck", "Dunsyn, 19: the least is six over, refused")
cd = 0
expect(ask(1150, 19, goal(1000, 29)) == "home", "and with the hearthstone ready: home")

fresh() cd = 0
ask(1000, 24, a) ask(1600, 24, b)
expect(ask(2200, 24, c) == "stuck" and used == 0, "refusals over two minutes apart: refused, no hearthstone")

fresh() cd = 0
local n1, n2, n3 = goal(-450, 9), goal(830, 10), goal(2350, 8)
ask(1000, 5, n1) ask(1050, 5, n2)
expect(ask(1100, 5, n3) == "stuck" and used == 0, "level 5: refused, the hearthstone's business is walled.lua's")
if bad > 0 then error("failed: " .. bad) end
