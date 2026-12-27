-- Out of its own Ice Block the class fights on at once: the ten seconds in it are not the three seconds
-- without a press after which one swings its weapon (life.lua, engage). One that could press and does not: swings.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
memory = {}
local worn, swung, fought = nil, 0, 0
wb = setmetatable({ name = "Hulzin", log = function() end, creature = function() return { rank = 0, type = 7 } end,
  spell = function(i) return i == 45438 and { name = "Ice Block", auras = { 12, 39, 39 } } or i == 900 and { name = "a slow", auras = { 33, 0, 0 } } or nil end,
  auras = function(g) return g == "me" and worn and { { spell = worn, harmful = false } } or {} end,
  attack = function() swung = swung + 1 end }, { __index = function() return function() end end })
local life, class = include("life"), include("class")
class.fight = function() fought = fought + 1 return true end
local function tick(t)
  local foe = { guid = "F", entry = 5, name = "one", level = 30, x = 3, y = 0, z = 0, distance = 3, bearing = 0, hostile = true, dead = false, targeting_me = true,
                health = 400 - t % 50, max_health = 400, unit_flags = 0, npc_flags = 0 }
  life.engage({ tick = t, map = 1, x = 0, y = 0, z = 0, level = 34, race = 7, class = 8, units = { foe }, objects = {}, quests = {}, party = {}, auras = {}, items = {}, health = 90,
                max_health = 1000, power = 900, max_power = 1000, in_combat = true, moving = false, guid = "me", errands = {}, presses = { { id = 1, spell = 45438, stage = "launched" } } }, foe)
end
worn = 45438
for t = 100, 140 do tick(t) end
worn, swung, fought = nil, 0, 0
tick(141)
expect(fought == 1 and swung == 0, "the tick after the block: the class fights", fought .. " fights, " .. swung .. " swings")
fought, swung = 0, 0
for t = 142, 160 do tick(t) end
expect(swung > 0, "free and nothing pressed for more than three seconds: it swings, as before", swung)
memory, worn = {}, 900
swung = 0
for t = 200, 220 do tick(t) end
expect(swung > 0, "a slow on it is no excuse: it swings", swung)
if bad > 0 then error(bad .. " wrong") end
