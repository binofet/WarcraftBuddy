-- The orb from Silvermoon to the Undercity (world/life.lua): for the Horde alone.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said = {}
wb = setmetatable({ name = "Elngor", log = function(t) said[#said + 1] = t end }, { __index = function() return function() end end })
memory = { life = {}, stats = {} }
local life = include("life")
local went
local function walk(_, place) went = place return "going" end
local function o(race, level)
  return { tick = 10, map = 530, x = -2000, y = -11900, z = 20, race = race, level = level, in_combat = false, moving = false, units = {}, objects = {}, errands = {} }
end
local function try(side, race, level)
  memory.life, went = {}, nil
  return life.leave_by_orb(o(race, level), side, walk)
end
local watch = { { name = "Blood Watch", map = 530, x = -1900, y = -11900, z = 10, from = 10, to = 20 } }
local quill = { { name = "Tranquillien", map = 530, x = 7500, y = -6800, z = 90, from = 10, to = 20 } }
expect(try({ faction = "alliance", hubs = watch }, 11, 23) == false and not went, "a Draenei of 23, no town left there: not to the orb", went and went.x)
expect(try({ hubs = watch }, 11, 23) == false and not went, "a policy that names no side: known by race", went and went.x)
expect(try({ faction = "horde", hubs = quill }, 10, 23) == true and went and went.x == 10032, "a Blood Elf of 23: to the orb, as before", went and went.x)
expect(try({ hubs = quill }, 10, 23) == true and went, "and by race")
expect(try({ faction = "horde", hubs = quill }, 10, 18) == false, "a Blood Elf of 18, a town for it there: stays")
if bad > 0 then error(bad .. " wrong") end
