-- At a rest the strongest water and food we hold are taken, not the last in the bags (camp.lua, stock).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
-- As Spell.dbc has them: the first effect restores (85 mana, 84 health), the second holds the amount.
local GIVES = { [430] = { 85, 42 }, [1133] = { 85, 249 }, [1135] = { 85, 332 }, [1137] = { 85, 489 }, [433] = { 84, 61 }, [1127] = { 84, 552 } }
local used
wb = setmetatable({
  log = none, spellbook = function() return {} end, cooldown = function() return 0 end,
  item = function() return { class = 0, subclass = 5 } end,
  spell = function(id) local g = GIVES[id] return g and { name = g[1] == 85 and "Drink" or "Food", effects = { 6, 6, 0 }, points = { 0, g[2], 1 }, auras = { g[1], 226, 0 }, targets = { 1, 1, 0 } } or nil end,
  use_item = function(g) used = g return true end,
}, { __index = function() return none end })
memory = {}
local camp = include("camp")
local function rest(items, mana, hp, level)
  memory, used = {}, nil
  camp.consume({ tick = 100, time = 25, guid = "ME", level = level or 43, class = 5, in_combat = false, moving = false, power_type = 0, power = mana * 36, max_power = 3600,
                 health = hp * 16, max_health = 1600, items = items, units = {}, party = {}, auras = {}, presses = {}, money = 0 }, true)
  return used
end
local function it(guid, spell, level, count) return { guid = guid, entry = spell, use_spell = spell, required_level = level, count = count or 20, worn = false } end
expect(rest({ it("JUICE", 1135, 35), it("SPRING", 1133, 25), it("PUDDLE", 430, 1) }, 12, 100) == "JUICE", "three waters, the weakest last in the bags: the strongest", used)
expect(rest({ it("PUDDLE", 430, 1), it("JUICE", 1135, 35) }, 12, 100) == "JUICE", "and where it is the last", used)
expect(rest({ it("DEW", 1137, 45), it("SPRING", 1133, 25) }, 12, 100, 43) == "SPRING", "one above our level is not taken", used)
expect(rest({ it("STEW", 1127, 35), it("CRUST", 433, 1), it("SPRING", 1133, 25) }, 100, 40) == "STEW", "food the same", used)
if bad > 0 then error("failed: " .. bad) end
