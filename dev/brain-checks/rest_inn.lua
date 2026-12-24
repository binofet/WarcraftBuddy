-- Rest by our inn when it is near and enemy players are about: residents
-- killed by players while resting (53, 23 Dec) all ate where the fight ended.
-- Home 100-400 yd off and an enemy player seen in five minutes: walked to
-- first; nearer, farther, or nobody about: eaten where we stand. One line
-- per rest says which.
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
local said = {}
wb = setmetatable({ log = function(t) said[#said + 1] = t end, name = "Elnbel",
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
-- An enemy player in sight at tick 1 (errands.see remembers it), unless `quiet`.
local function fresh(quiet)
  memory, moved, ate, said = {}, 0, 0, {}
  local o = obs(1, -850, -540)
  if not quiet then o.units = { { is_player = true, hostile = true, guid = "p", x = -800, y = -540, z = 50, distance = 50, level = 20 } } end
  errands.see(o)
end
local function told(t) for _, l in ipairs(said) do if l:find(t, 1, true) then return l end end end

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
errands.rest(obs(10, -850, -990))
expect(moved == 0 and told("rest: here (players seen"), "inn 450 yd off (over 400), players about: rested here, and said", said[#said])

fresh(true)
errands.rest(obs(10, -850, -840))
expect(moved == 0 and told("rest: here (no players)"), "inn 300 yd off, no enemy player seen: rested here, no walk", said[#said])

fresh()
errands.rest(obs(1300, -850, -840))
expect(moved == 0 and told("rest: here (no players)"), "the player seen over five minutes ago: no walk", said[#said])

fresh()
errands.rest(obs(10, -850, -840))
expect(told("rest: walk 300 yd (players seen 2 s ago)"), "the walk is said, with how long ago the player was seen", said[1])

fresh(true)
memory.rally = { run = { x = 0, y = 0 } }
errands.see(obs(5, -850, -840))
errands.rest(obs(10, -850, -840))
expect(moved > 0, "a rally run call going on: counted as players about, walked", moved)

fresh()
errands.rest(obs(10, -850, -580))
expect(told("rest: at inn"), "already by the inn: said so", said[#said])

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
