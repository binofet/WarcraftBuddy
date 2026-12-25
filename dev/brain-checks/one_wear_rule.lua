-- One rule for what is better to wear: errands (wear, sell, buy, orders) and
-- combat.gear_up ask class.gain, so they never undo each other. (24 Dec: rogues
-- put a Shepherd's Girdle on by item level, and a Deviate Scale Belt back on by
-- the stat score, every five minutes.)
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local GIRDLE, DEVIATE = 3753, 6468
local FACTS = {   -- stats by the server's types: 7 stamina, 5 intellect, 3 agility, 31 hit
  [GIRDLE] = { class = 4, subclass = 2, inventory_type = 6, item_level = 34, armor = 56, quality = 2, sell_price = 9, stats = { [7] = 5, [5] = 5 } },
  [DEVIATE] = { class = 4, subclass = 2, inventory_type = 6, item_level = 23, armor = 51, quality = 2, required_level = 18, sell_price = 9, stats = { [7] = 3, [3] = 4, [31] = 1 } },
}
local equipped
local none = function() end
wb = setmetatable({ name = "Wearer", item = function(i) return FACTS[i] end, item_name = function(i) return "Item" .. i end,
  spell_count = function() return 1 end, spellbook = function() return { { name = "Leather" } } end, kept = function() return {} end, keep = function() return true end,
  posters = function() return {} end, equip = function(g) equipped = g return true end }, { __index = function() return none end })
wb.items = false
memory = {}
local errands, combat = include("errands"), include("combat")
local function obs(worn, bag, bag_dur, worn_dur)
  local o = { tick = 1000, time = 250, guid = "1", level = 39, class = 4, money = 9000, map = 0, x = 0, y = 0, z = 0, power_type = 3, free_slots = 9,
           units = {}, objects = {}, party = {}, errands = {}, presses = {}, auras = {}, in_combat = false,
           items = { { guid = "w", entry = worn, worn = true, bag = 255, slot = 5, count = 1, inventory_type = 6, quality = 2 },
                     { guid = "b", entry = bag, worn = false, bag = 0, slot = 30, count = 1, inventory_type = 6, quality = 2 } } }
  o.items[1].durability, o.items[1].max_durability = worn_dur or 30, 30
  o.items[2].durability, o.items[2].max_durability = bag_dur or 30, 30
  return o
end
local function errands_wants(o, entry) return errands.score(entry, o) > (FACTS[entry].sell_price or 0) end
local function gear_up(o) memory, equipped = {}, nil combat.gear_up(o) return equipped == "b" end

local o = obs(GIRDLE, DEVIATE)
expect(errands_wants(o, DEVIATE) and gear_up(o), "a rogue in a Shepherd's Girdle: both put the Deviate Scale Belt on", tostring(errands_wants(o, DEVIATE)))
o = obs(DEVIATE, GIRDLE)
expect(not errands_wants(o, GIRDLE), "in the Deviate Scale Belt: errands never puts the Girdle back on", "it would")
expect(not gear_up(o), "nor does gear_up", "it would")
-- Broken (durability 0): counts as nothing until mended (24 Dec: a Scout's
-- Blade at 0 of 65 put on again and again).
o = obs(GIRDLE, DEVIATE, 0)
expect(not gear_up(o), "a broken belt in the bags is not put on", "it is")
o = obs(GIRDLE, DEVIATE, 30, 0)
expect(errands.betters(o, DEVIATE) == nil, "a better one in the bags still stops an order", "it does not")
o = { tick = 1000, level = 39, class = 4, money = 9000, items = { { guid = "w", entry = DEVIATE, worn = true, bag = 255, slot = 5, count = 1, inventory_type = 6, quality = 2, durability = 0, max_durability = 30 } } }
expect(errands.betters(o, GIRDLE) == nil, "a Girdle is not bought for a rogue even against a broken belt", "it is")
o.items[1].entry = 9999
FACTS[9999] = { class = 4, subclass = 2, inventory_type = 6, item_level = 10, armor = 20, quality = 1, sell_price = 1, stats = {} }
FACTS[9998] = { class = 4, subclass = 2, inventory_type = 6, item_level = 8, armor = 15, quality = 1, sell_price = 1, stats = {} }
expect(errands.betters(o, 9998) ~= nil, "a broken belt worn: a plainer whole one is bought against nothing", "not bought")
-- A piece the server will not put on (a rank we lack): not again for an hour,
-- not every five minutes (24 Dec: a Sergeant's Cloak, 64 times in an hour).
do
  FACTS[9997] = { class = 4, subclass = 2, inventory_type = 16, item_level = 30, armor = 20, quality = 2, sell_price = 9, stats = {} }
  memory = {}
  local equips, id = 0, 0
  wb.equip = function() equips = equips + 1 return true end
  local function at(tick, failed)
    local o = obs(DEVIATE, 9997)
    o.items[2].inventory_type, o.tick, o.time = 16, tick, tick / 4
    if failed then id = id + 1 o.errands = { { kind = "equip", stage = "failed", code = failed, id = id, guid = "b" } } end
    errands.step(o, {}, 30)
  end
  at(2000)
  at(2004, 63)   -- a rank we lack
  for tick = 2008, 2008 + 4 * 60 * 30, 40 do at(tick) end
  expect(equips == 1, "refused by the server: not put on again within half an hour", equips)
  at(2004 + 14400 + 8)
  expect(equips == 2, "and tried again after an hour", equips)
end
-- A passing refusal (stunned, 37): the usual five minutes, not an hour.
do
  memory = {}
  local equips, id = 0, 0
  wb.equip = function() equips = equips + 1 return true end
  local function at(tick, failed)
    local o = obs(DEVIATE, 9997)
    o.items[2].inventory_type, o.tick, o.time = 16, tick, tick / 4
    if failed then id = id + 1 o.errands = { { kind = "equip", stage = "failed", code = failed, id = id, guid = "b" } } end
    errands.step(o, {}, 30)
  end
  at(2000)
  at(2004, 37)
  for tick = 2008, 2008 + 4 * 60 * 6, 40 do at(tick) end
  expect(equips == 2, "stunned when putting it on: tried again after five minutes", equips)
  -- Never usable (10): not better for us anywhere, so sold and not bought.
  memory = {}
  at(3000)
  at(3004, 10)
  local o = obs(DEVIATE, 9997)
  o.items[2].inventory_type = 16
  expect(memory.never_wear and memory.never_wear[9997] and not errands_wants(o, 9997) and errands.betters(o, 9997) == nil,
         "can never use that (10): sold, never bought", tostring(memory.never_wear))
end
if bad > 0 then error(bad .. " wrong") end
