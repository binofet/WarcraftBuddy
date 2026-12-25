-- Who of the Alliance may take a boat of ride.lua's (alliance.lua): everyone,
-- but nobody while on Teldrassil, whose own crossing is travel.sail's.
local inc = {}
local quiet = { __index = function() return function() end end }
local real = { ride = true, travel = true }
function include(n)
  if inc[n] == nil then inc[n] = real[n] and assert(loadfile(BRAINS .. "/world/" .. n .. ".lua"))() or setmetatable({}, quiet) end
  return inc[n]
end
memory = { travel = {} }
wb = setmetatable({ name = "Fushil", log = function() end }, quiet)
assert(loadfile(BRAINS .. "/world/alliance.lua"))()
local ride = include("ride")
local asked
inc.life.decide = function() asked = ride.allowed() end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local function at(map, x, y, level)
  asked = nil
  decide({ tick = 1, map = map, x = x, y = y, z = 5, level = level, units = {}, errands = {}, auras = {}, objects = {} })
  return asked
end
expect(at(530, -2000, -11900, 23) == true, "a newcomer on the Draenei's islands", asked)
expect(at(1, 6407, 516, 23) == true, "at Auberdine", asked)
expect(at(0, -9465, 65, 16) == true, "in Elwynn", asked)
expect(at(1, 9823, 966, 11) == false, "on Teldrassil: not", asked)
expect(at(1, 6407, 516, 12) == true, "and again once off it", asked)
expect(ride.side == "alliance", "only our side's boats", ride.side)
if bad > 0 then error(bad .. " wrong") end
