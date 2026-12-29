-- Far from the road that leads from the ship to Maraudon's door: back to it where a whole way leads there
-- (dungeon/road.lua; four fives of residents, 29 Dec 2026, stood at 6805 -786 until their runs were given up).
local inc, bad = {}, 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local partial, late, level, asked = false, 0, 20, 0
wb = { log = function() end,
  path = function(x, y, z) asked = asked + 1 if asked <= late then return nil, "planning" end return { partial = partial, length = 2000, points = { { 6805, -786, 69 }, { x, y, z } } } end,
  ground_levels = function() return 10, level end }
local R = include("road")
local row = include("instances").instances.mara
local out, road = row.outside, row.across.alliance.road
local said
local function by(at, ticks, only, tick0)
  local on, hold
  for t = 1, ticks do
    on, hold = R.by({ tick = (tick0 or 100) + t, x = at.x, y = at.y, z = at.z, map = 1, level = 46, race = 1 }, out.meet, out, road, function(_, s) said[#said + 1] = s end, only)
  end
  return on, hold
end
local function fresh() said, asked, memory = {}, 0, {} partial, late, level = false, 0, 20 end
local HILLS = { x = 6805.3, y = -786.4, z = 69.3 }
fresh()
local on = by(HILLS, 5, true)
expect(on and on.x == road.by[1].x, "1,650 yards off: back to its first place", table.concat(said, " | "))
fresh() late = 3
local a, hold = by(HILLS, 2, true)
expect(a == nil and hold == true, "the planner still at it: we wait", tostring(a) .. tostring(hold))
a = by(HILLS, 4, true, 200)
expect(a and a.x == road.by[1].x, "then on", table.concat(said, " | "))
fresh() late = 100000
a, hold = by(HILLS, 200, true)
expect(a == nil and not hold, "no answer in thirty seconds: no longer waited for", tostring(hold))
fresh() partial = true
a, hold = by(HILLS, 5, true)
expect(a == nil and not hold and #said == 1, "no whole way: as before, said once", table.concat(said, " | "))
fresh() level = 54
a = by(HILLS, 5, true)
expect(a == nil and #said == 1, "over ground eight levels above us: not walked", table.concat(said, " | "))
fresh()
a = by(HILLS, 5, nil)
expect(a == nil and #said == 0, "a road from an inn: from far off as before", table.concat(said, " | "))
fresh()
a = by({ x = 6420, y = 820, z = 6 }, 5, true)
expect(a and a.x == road.by[1].x, "by the ship: on the road at once", table.concat(said, " | "))
fresh()
a = by({ x = -7149, y = -3765, z = 9 }, 5, true)
expect(a == nil and #said == 0, "in Tanaris, the door nearer than the road: straight", table.concat(said, " | "))
fresh() memory.road = { inn = road.x, leg = 1, x = HILLS.x, y = HILLS.y, back = "x" }
expect(pcall(by, HILLS, 3, true), "memory of another shape: no error")
if bad > 0 then error("failed: " .. bad) end
