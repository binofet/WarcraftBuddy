-- Rest by our inn when it is near: residents killed by players while resting
-- (53, 23 Dec) all ate where the fight ended, 100-600 yd from an inn. Home
-- 100-600 yd off: walked to first, then eaten there; nearer or farther:
-- eaten where we stand; a walk that goes nowhere: eaten where we stand.
local inc = {}
function include(n)
  if inc[n] == nil then
    local f = loadfile(BRAINS .. "/world/" .. n .. ".lua") or assert(loadfile(BRAINS .. "/" .. n .. ".lua"))
    inc[n] = f()
  end
  return inc[n]
end
memory = {}
local moved, ate, home = 0, 0, { 0, -850, -540, 50 }
wb = setmetatable({ log = function() end, name = "Elnbel",
  home = function() return home[1], home[2], home[3], home[4] end,
  path = function(x, y, z) return { points = { { x, y, z } } } end,
  move_to = function() moved = moved + 1 return true end,
  use_item = function() ate = ate + 1 return true end,
  spell = function() return nil end },
  { __index = function() return function() end end })
local errands = include("errands")
local travel = include("travel")
include("class").rest = function() return false end   -- no healer here
travel.faction = "alliance"
local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local function obs(t, x, y)
  return { map = 0, x = x, y = y, z = 50, tick = t, guid = "0000000000001234", level = 20, class = 1, health = 40, max_health = 100, power = 0, max_power = 100,
           units = {}, objects = {}, auras = {}, quests = {}, errands = {}, money = 500, free_slots = 5,
           items = { { entry = 4593, guid = 3, count = 5, bag = 0, slot = 1 } } }
end
local function fresh() memory, moved, ate = {}, 0, 0 errands.see(obs(1, -850, -540)) end

fresh()
expect(errands.rest(obs(10, -850, -840)) and moved > 0 and ate == 0, "inn 300 yd off: walked there, not eaten here", ate)
local t = 11
for i = 1, 5 do errands.rest(obs(t, -850, -840 + i * 50)) t = t + 1 end
expect(ate == 0, "still on the way: not eaten", ate)
moved = 0
errands.rest(obs(t, -850, -560))
errands.rest(obs(t + 1, -850, -560))
expect(moved == 0, "at the inn: the walk ends", moved)

fresh()
errands.rest(obs(10, -850, -580))
expect(moved == 0, "inn 40 yd off: rested where we stand", moved)

fresh()
errands.rest(obs(10, -850, -1340))
expect(moved == 0, "inn 800 yd off: rested where we stand", moved)

fresh()
home = { 1, -850, -540, 50 }
errands.rest(obs(10, -850, -840))
expect(moved == 0, "home on another map: rested where we stand", moved)
home = { 0, -850, -540, 50 }

fresh()
errands.rest(obs(10, -850, -840))
moved = 0
for tt = 11, 500 do errands.rest(obs(tt, -850, -840)) end
local inn = memory.errands.resting and memory.errands.resting.inn
expect(memory.errands.inn_failed and not inn, "a walk that does not get there: rested where we stand, and not walked again", tostring(inn))
if bad > 0 then error("failed: " .. bad) end
