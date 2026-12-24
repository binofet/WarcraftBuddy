-- White pieces put on by themselves (combat.gear_up): into an empty place, or
-- over a worse white or grey one; never a kind the class does not wear, never
-- over a scored green it is not worth more than, and a weapon only of a kind
-- already held. Against a stand-in harness.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

-- Item facts by entry: class 4 armour (subclass 1 cloth, 2 leather, 4 plate), class 2 weapon.
local FACTS = {
  [10] = { inventory_type = 7, class = 4, subclass = 2, item_level = 10, quality = 1 },                 -- white leather legs
  [11] = { inventory_type = 7, class = 4, subclass = 1, item_level = 10, quality = 1 },                 -- white cloth legs
  [12] = { inventory_type = 7, class = 4, subclass = 4, item_level = 10, quality = 1 },                 -- white plate legs
  [13] = { inventory_type = 7, class = 4, subclass = 2, item_level = 5, quality = 1 },                  -- worse white leather legs
  [14] = { inventory_type = 7, class = 4, subclass = 2, item_level = 8, quality = 2, stats = { [3] = 4 } },   -- green leather legs, agility
  [15] = { inventory_type = 7, class = 4, subclass = 2, item_level = 12, quality = 1, required_level = 30 },
  [20] = { inventory_type = 13, class = 2, subclass = 15, item_level = 12, quality = 1, dps = 6 },      -- white dagger
  [21] = { inventory_type = 13, class = 2, subclass = 15, item_level = 6, quality = 1, dps = 3 },       -- worse dagger, worn
  [22] = { inventory_type = 13, class = 2, subclass = 7, item_level = 14, quality = 1, dps = 7 },       -- white sword
}
local equipped
wb = setmetatable({
  item = function(e) return FACTS[e] end, equip = function(g) equipped = g return true end,
  log = function() end, spell = function() return nil end,
}, { __index = function() return function() end end })
memory = {}
local combat = include("combat")

local function item(guid, entry, worn, slot)
  local f = FACTS[entry]
  return { guid = guid, entry = entry, quality = f.quality, inventory_type = f.inventory_type, worn = worn, slot = slot or 30, bag = worn and 255 or 0 }
end
local function dress(class, level, items)
  memory, equipped = {}, nil
  combat.gear_up({ tick = 100, class = class, level = level, items = items, in_combat = false, dead = false, ghost = false })
  return equipped
end

local ROGUE, MAGE, WARRIOR = 4, 8, 1
expect(dress(ROGUE, 10, { item("a", 10) }) == "a", "a rogue with bare legs puts on white leather", equipped)
expect(dress(ROGUE, 10, { item("a", 11) }) == nil, "but never cloth, not its heaviest armour", equipped)
expect(dress(MAGE, 10, { item("a", 12) }) == nil, "a mage never plate", equipped)
expect(dress(ROGUE, 10, { item("a", 10), item("w", 13, true, 6) }) == "a", "over a worse white piece", equipped)
expect(dress(ROGUE, 10, { item("a", 13), item("w", 10, true, 6) }) == nil, "not over a better white one", equipped)
expect(dress(ROGUE, 10, { item("a", 10), item("w", 14, true, 6) }) == nil, "not over a green it cannot be scored against", equipped)
expect(dress(ROGUE, 10, { item("a", 15) }) == nil, "not above our level", equipped)
expect(dress(ROGUE, 10, { item("d", 20), item("w", 21, true, 15) }) == "d", "a better dagger for the rogue that holds one", equipped)
expect(dress(ROGUE, 10, { item("s", 22), item("w", 21, true, 15) }) == nil, "never a sword for a dagger, a kind it may not use", equipped)
expect(dress(WARRIOR, 10, { item("d", 20) }) == nil, "no weapon of a kind not held", equipped)
memory, equipped = {}, nil
combat.gear_up({ tick = 100, class = ROGUE, level = 10, items = { item("a", 10) }, in_combat = false }, 4)
expect(equipped == nil, "a policy asking for epics only: no whites", equipped)
if bad > 0 then error(bad .. " wrong") end
