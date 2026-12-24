-- A mage in a raid: Frostbolt at one boss on a tank, however near he is; the
-- burst about us only for three and more. Alone, as before.
local inc
function include(n) if inc[n] == nil then inc[n] = assert(loadfile(BRAINS.."/"..n..".lua"))() end return inc[n] end
local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local cone, burst, bolt = "Cone of Cold", "Arcane Explosion", "Frostbolt"
local function first(unpressed, near)
  inc, memory = { bars = false }, {}
  local mage = include("classes/mage")
  local cast
  local e = { guid = "e", hostile = true, health = 1000, max_health = 1000, distance = 6 }
  local units = { e }
  for i = 2, near do units[i] = { guid = "e" .. i, hostile = true, health = 1000, max_health = 1000, distance = 6 } end
  if unpressed then memory.unpressed = 5 end
  wb = {}
  local no = function() return false end
  local c = setmetatable({ enemy = e, dist = 6, hp = 1, mana = 1, obs = { tick = 5, in_combat = true, moving = false, units = units, presses = {} },
    known = function() return true end, cast = function(n) cast = cast or n return n == cone or n == burst or n == bolt end },
    { __index = function() return no end })
  mage.ranged(c)
  c.cast = function(n) if n == cone or n == burst or n == bolt then cast = cast or n return true end return false end
  mage.fight(c)
  return cast
end
expect(first(true, 1) == bolt, "raid, one boss near: Frostbolt", first(true, 1))
expect(first(true, 2) == bolt, "raid, two near: Frostbolt", first(true, 2))
expect(first(true, 3) == cone, "raid, three near: all of them", first(true, 3))
expect(first(false, 1) == cone, "alone: as before", first(false, 1))
if bad > 0 then error("failed: " .. bad) end
