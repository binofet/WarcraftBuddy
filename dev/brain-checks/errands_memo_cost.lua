-- The worn piece of each slot and the stock of each kind are counted once for
-- each list of items, not once for each question asked of them (29 Dec: the
-- profiles of 28 Dec put 210,017 samples on the wear loop and 73,989 on the
-- stock scan -- the most of any lines in errands.lua; the engine leaves the
-- list the same table until something held changes, so the count can stand).
-- This counts every read of a held item's fields and every call to class.broken:
-- the old code re-walks the list for every question, the counted code walks it
-- once and keeps the count. Run against the old code it must fail; against the
-- new code it passes with room to spare.
local inc = {}
function include(n)
  if inc[n] == nil then
    local f = loadfile(BRAINS .. "/world/" .. n .. ".lua") or assert(loadfile(BRAINS .. "/" .. n .. ".lua"))
    inc[n] = f()
  end
  return inc[n]
end
memory = {}
local reads, broken_calls = 0, 0
local WEAPON, ARMOR, FOOD, DRINK, JUNK = 101, 102, 103, 104, 105
local FACTS = {
  [WEAPON] = { name = "Test Axe", class = 2, subclass = 0, inventory_type = 17, required_level = 1,
               sell_price = 10, item_level = 20, quality = 1, dps = 30 },
  [ARMOR] = { name = "Test Plate", class = 4, subclass = 4, inventory_type = 13, required_level = 1,
               sell_price = 10, item_level = 20, quality = 1, armor = 100 },
  [FOOD] = { name = "Test Food", class = 0, subclass = 5, required_level = 1, sell_price = 5,
             item_level = 20, use_spell = 1 },
  [DRINK] = { name = "Test Drink", class = 0, subclass = 5, required_level = 1, sell_price = 5,
              item_level = 20, use_spell = 2 },
  [JUNK] = { name = "Test Junk", class = 0, subclass = 0, required_level = 1, sell_price = 1, item_level = 1 },
}
local SPELLS = { [1] = { auras = { 84 }, points = { 20 } }, [2] = { auras = { 85 }, points = { 20 } } }
local SKILLBOOK = { { name = "One-Handed Axes", id = 1 }, { name = "Plate Mail", id = 2 } }
wb = setmetatable({
  log = function() end, name = "Fixture",
  item = function(e) return FACTS[e] end,
  spell = function(id) return SPELLS[id] end,
  spell_count = function() return 2 end,
  spellbook = function() return SKILLBOOK end,
}, { __index = function() return function() end end })
local class = include("class")
local real_broken = class.broken
class.broken = function(item) broken_calls = broken_calls + 1; return real_broken(item) end
local function item_proxy(fields)
  return setmetatable({}, { __index = function(t, k) reads = reads + 1; return fields[k] end })
end
local errands = include("errands")

-- The held list: the engine keeps the same table while nothing held changes, and
-- a new one when anything does (the C++ side compares what is held). Worn pieces
-- sit at the end, so a scan that stops at the first worn piece of a slot still
-- walks most of the list, as it does in the world.
local held_array = nil
local function build_held(spec)
  local out = {}
  for i, s in ipairs(spec) do
    out[i] = item_proxy({ entry = s[1], worn = s[2], slot = s[3], bag = s[4] or 0, count = s[5] or 1,
                          durability = s[6], max_durability = s[7], required_level = 1, quality = 1,
                          inventory_type = s[8], sell_price = 5, item_level = 20 })
  end
  held_array = out
  return out
end
local function obs_of(t, level)
  return { guid = "me", map = 0, x = 0, y = 0, z = 0, tick = t, level = level or 30, class = 1,
           money = 100000, health = 100, max_health = 100, power = 100, max_power = 100, power_type = 0,
           units = {}, objects = {}, auras = {}, quests = {}, items = held_array,
           free_slots = 30, party = {}, presses = {}, in_combat = false, moving = false }
end

-- A list of held things: { entry, worn, slot, bag, count, durability, max_durability, inventory_type }
build_held({
  { FOOD, false, 0, 0, 3, nil, nil, nil },
  { DRINK, false, 0, 0, 2, nil, nil, nil },
  { JUNK, false, 0, 0, 5, nil, nil, nil },
  { WEAPON, false, 0, 0, 1, nil, nil, 17 },
  { ARMOR, false, 0, 0, 1, nil, nil, 13 },
  { WEAPON, true, 15, 255, 1, 60, 65, 17 },
  { WEAPON, true, 16, 255, 1, 60, 65, 17 },
  { ARMOR, true, 5, 255, 1, 60, 65, 13 },
  { ARMOR, true, 6, 255, 1, 60, 65, 13 },
})

local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

-- Twenty ticks of the same held list, the questions asked every tick as they are
-- in play: the worth of a weapon and a piece of armour, what is needed, what is
-- used. The old code walks the list for every question; the counted code walks
-- it once and keeps the count, so the reads stay near one list's worth.
local T = 20
for t = 1, T do
  local obs = obs_of(t)
  errands.score(WEAPON, obs)
  errands.score(ARMOR, obs)
  errands.needs(obs, {})
  errands.uses(obs)
end
print("reads", reads, "broken_calls", broken_calls)
-- The old code put 7,752 reads and 320 class.broken calls into twenty ticks of
-- these questions; the counted code puts 3,454 and 124 (the rest is needs' own
-- once-per-tick walks, which are linear and were never the cause). The limits
-- sit between the two: the old code fails them, the new code passes with room.
expect(reads <= 5000, "the held list is no longer walked once per question", reads)
expect(broken_calls <= 200, "class.broken is asked once per worn piece, not once per question", broken_calls)
if bad > 0 then error(bad .. " wrong") end