-- A mage with no water left is not dry: it makes its own at the next rest. Any
-- other caster is, and so is a mage with no room for it or without the spell.
-- (Gardan's five, the gate of Stratholme, 27 Dec 2026, 06:32:39: home by the
-- stone for a mage at full mana.)
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local knows = true
wb = setmetatable({ name = "Garsyn", items = function() return {} end,
  spellbook = function() return knows and { { id = 10140, name = "Conjure Water" } } or {} end, spell_count = function() return knows and 1 or 0 end },
  { __index = function() return function() end end })
memory = {}
local camp = include("camp")
local function dry(class, slots) return camp.dry({ tick = 1, class = class, free_slots = slots, power_type = 0, power = 7000, max_power = 7000, items = {}, presses = {}, auras = {} }) end
expect(dry(8, 20) == false, "a mage that can make water: not dry", "dry")
expect(dry(8, 1) == true, "a mage with full bags: dry", "not dry")
expect(dry(5, 20) == true, "a priest with none: dry, as before", "not dry")
knows = false
for k in pairs(inc) do inc[k] = nil end
camp = include("camp")
expect(dry(8, 20) == true, "a mage without the spell: dry", "not dry")
if bad > 0 then error("failed: " .. bad) end
