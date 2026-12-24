-- class.lua M.escape: with no chaser the class's own escape is not asked
-- (the class files index it); the racials still are.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
memory = {}
wb = setmetatable({ name = "Mugdan", log = function() end }, { __index = function() return function() end end })
local class = include("class")
local asked = 0
-- A class file that reads its chaser, as the melee ones do.
inc["classes/warrior"] = { escape = function(c, chaser) asked = asked + 1 return chaser.guid ~= nil end }
local o = { guid = "me", tick = 10, class = 1, level = 30, health = 100, max_health = 100, power = 0, max_power = 100, units = {}, auras = {},
            presses = {}, items = {}, spells = {}, moving = true, x = 0, y = 0, z = 0, map = 0 }
local ok, err = pcall(class.escape, o, nil, { slowed = true, foes = 0 })
expect(ok, "no chaser: no error", err)
expect(asked == 0, "no chaser: the class's escape not asked", asked)
local ok2 = pcall(class.escape, o, { guid = "f1", x = 5, y = 0, z = 0, distance = 5 }, { slowed = true, foes = 1 })
expect(ok2 and asked == 1, "a chaser: the class's escape asked", asked)
if bad > 0 then error(bad .. " wrong") end
