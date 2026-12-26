-- Running on the spot is told of (world/travel.lua): fifty routes from one
-- place with nothing gained, once in ten minutes, with the goals.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, xp, routes, me, travel
local function setup(old)
  inc, memory, said, xp, routes, me = {}, { travel = old }, {}, 0, 0, { x = -8827, y = 1273 }
  wb = setmetatable({ name = "Jixzin", log = function(l) said[#said + 1] = l end, xp = function() return xp, 1000 end,
    path = function(x, y, z) return { points = { { x, y, z } } } end, ground_levels = function() return 5, 5 end,
    move_to = function() routes = routes + 1 return true, 1 end, cooldown = function() return 999 end },
    { __index = function() return function() end end })
  travel = include("travel")
end
local function lines() local n, last = 0, nil for _, l in ipairs(said) do if l:find("running on the spot", 1, true) then n, last = n + 1, l end end return n, last end
local EAST, WEST = { map = 0, x = -8327, y = 1273, z = 0 }, { map = 0, x = -9327, y = 1273, z = 0 }
-- To one giver for six ticks, then to another: four yards this way and back. A
-- third in turn with them: two alone are parted before it is told (pacing_ended.lua).
local NORTH = { map = 0, x = -8827, y = 1973, z = 0 }
local function pace(from, ticks, each)
  for t = from, from + ticks do
    local east = math.floor(t / 6) % 2 == 0
    me.x = me.x + (east and 0.7 or -0.7)
    if each then each(t) end
    travel.to({ tick = t, map = 0, x = me.x, y = me.y, z = 0, level = 29, race = 7, guid = "0000000000000279", moving = true, move_remaining = 700,
      units = {}, objects = {}, items = {}, errands = {}, auras = {}, health = 100, max_health = 100, money = 0 }, east and (math.floor(t / 12) % 3 == 0 and NORTH or EAST) or (math.floor(t / 12) % 3 == 1 and NORTH or WEST), 5)
  end
end
setup()
pace(1000, 470)
expect(lines() == 0, "under two minutes of it: not yet", (lines()))
pace(1471, 200)
local n, last = lines()
expect(n == 1 and last:find("-8327 1273 (", 1, true) and last:find("-9327 1273 (", 1, true), "to and fro between two givers for over two minutes: told, with both goals", last)
pace(1672, 1500)
expect(lines() == 1, "not again within ten minutes", (lines()))
pace(3173, 1500)
expect(lines() == 2, "still at it ten minutes later: told again", (lines()))

setup()
pace(1000, 3000, function(t) if t % 300 == 0 then xp = xp + 40 end end)
expect(lines() == 0, "the same, with experience gained: hunting, not told", select(2, lines()))
setup()
pace(1000, 3000, function(t) if t % 100 == 0 then me.x = me.x + 80 end end)
expect(lines() == 0, "getting on, 80 yd every 25 s: not told", select(2, lines()))
setup({ pace = 7, paced = "x" })
pace(1000, 700)
expect(lines() == 1, "memory of another shape: no error", (lines()))
if bad > 0 then error(bad .. " wrong") end
