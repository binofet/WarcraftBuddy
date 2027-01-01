-- Broken gear and the purse (world/errands.lua): one full repair of what we wear is kept back from lessons, and who wears a
-- broken piece and cannot pay sells what lies unused: greys, broken spares, scrolls, last the blue pieces.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local G = "F130000000000099"
-- Rakfay's things on 27 Dec, and the fields the client gives for them.
local ITEM = {
  [7691] = { name = "Embalmed Shroud", class = 4, subclass = 1, inventory_type = 1, item_level = 35, quality = 3, required_level = 30, sell_price = 2689, armor = 42 },
  [3020] = { name = "Enduring Cap", class = 4, subclass = 1, inventory_type = 1, item_level = 33, quality = 2, required_level = 28, sell_price = 2655, armor = 38 },
  [7728] = { name = "Beguiler Robes", class = 4, subclass = 1, inventory_type = 20, item_level = 34, quality = 3, required_level = 29, sell_price = 3223, armor = 50 },
  [2231] = { name = "Inferno Robe", class = 4, subclass = 1, inventory_type = 20, item_level = 44, quality = 3, required_level = 0, sell_price = 4386, armor = 53 },
  [900] = { name = "Better Robe", class = 4, subclass = 1, inventory_type = 20, item_level = 60, quality = 3, required_level = 45, sell_price = 9000, armor = 90 },
  [901] = { name = "Robe for later", class = 4, subclass = 1, inventory_type = 20, item_level = 58, quality = 3, required_level = 55, sell_price = 9000, armor = 90 },
  [2290] = { name = "Scroll of Intellect II", class = 0, subclass = 4, inventory_type = 0, item_level = 25, quality = 1, required_level = 20, sell_price = 75 },
  [11407] = { name = "Torn Bear Pelt", class = 12, subclass = 0, inventory_type = 0, item_level = 1, quality = 1, required_level = 0, sell_price = 108 },
  [6948] = { name = "Hearthstone", class = 15, subclass = 0, inventory_type = 0, item_level = 1, quality = 1, required_level = 0, sell_price = 0 },
  [5] = { name = "Grey", class = 15, subclass = 0, inventory_type = 0, item_level = 1, quality = 0, required_level = 0, sell_price = 5 },
}
local sold, bags, money = {}, {}, 0
wb = setmetatable({ log = function() end, name = "Rakfay", item = function(e) return ITEM[e] end,
  kept = function() return { errands = { mending = { paid = 398, points = 1000 } } } end, keep = function() return true end,
  vendor = function() return true end, vendor_items = function() return { npc = G, items = {} } end,
  spell_count = function() return 1 end, spellbook = function() return { { id = 9078, name = "Cloth" } } end, creature_name = function() return "Ott" end,
  sell = function(guid)
    for i, b in ipairs(bags) do if b.guid == guid then sold[#sold + 1] = ITEM[b.entry].name money = money + ITEM[b.entry].sell_price * b.count table.remove(bags, i) break end end
    return true
  end }, { __index = function() return function() end end })
local errands
local function worn(entry, slot, have, most) return { entry = entry, guid = "w" .. slot, count = 1, worn = true, slot = slot, bag = 255, durability = have, max_durability = most, inventory_type = ITEM[entry].inventory_type, quality = ITEM[entry].quality, sell_price = ITEM[entry].sell_price } end
local function held(entry, n, have, most) return { entry = entry, guid = "h" .. n, count = 1, slot = 22 + n, bag = 255, durability = have or 0, max_durability = most or 0, inventory_type = ITEM[entry].inventory_type, quality = ITEM[entry].quality, sell_price = ITEM[entry].sell_price } end
local function obs(t)
  return { map = 0, x = -10, y = 0, z = 35, tick = t, time = t / 4, level = 48, class = 9, race = 5, money = money, objects = {}, items = bags, auras = {}, bar = {},
           units = { { guid = G, entry = 843, distance = 2, x = -10, y = 0, z = 35, npc_flags = 128, health = 100 } },
           quests = {}, errands = {}, free_slots = 20, health = 100, max_health = 100, power = 100, max_power = 100, in_combat = false, moving = false }
end
local function visit(copper, things)
  inc, memory, sold, bags, money = {}, {}, {}, things, copper
  errands = include("errands")
  errands.see(obs(1))
  local m = memory.errands
  m.npcs[843] = { entry = 843, map = 0, x = -10, y = 0, z = 35, sells = true, met = true, stock = {} }
  m.job = { entry = 843, name = "Ott", wanted = { sell = "strong" }, since = 1 }
  for t = 4, 300 do errands.step(obs(t), {}, 100) if not m.job then break end end
  return table.concat(sold, ", ")
end
local function rags() return { worn(7691, 0, 0, 50), worn(2231, 4, 0, 70), held(7728, 1, 0, 80), held(3020, 2, 0, 60), held(2290, 3), held(11407, 4), held(6948, 5), held(5, 6), held(901, 7, 80, 80) } end

inc, memory, bags, money = {}, {}, rags(), 321
errands = include("errands") errands.see(obs(1))
-- 50 x 36 and 70 x 45 points at 0.398 copper.
expect(errands.repair_estimate(obs(2)) == 1971, "all worn is broken: the repair due", errands.repair_estimate(obs(2)))
expect(errands.needs(obs(3), {}).sell == "strong", "broken, 3 silver, things to sell: to a trader", tostring(errands.needs(obs(3), {}).sell))
local got = visit(321, rags())
expect(string.find(got, "Grey", 1, true) and string.find(got, "Enduring Cap", 1, true), "the grey and the broken spare go", got)
got = visit(100, { worn(7691, 0, 0, 50), worn(2231, 4, 0, 70), held(7728, 1, 0, 80), held(2290, 3), held(11407, 4), held(901, 7, 80, 80) })
expect(got == "Scroll of Intellect II, Torn Bear Pelt, Beguiler Robes", "scroll and spare quest item first, the blue one last, and what we grow into stays", got)
got = visit(321, { worn(7691, 0, 0, 50), worn(2231, 4, 0, 70), held(7728, 1, 0, 80), held(3020, 2, 0, 60), held(2290, 3) })
expect(got == "Enduring Cap, Scroll of Intellect II" or got == "Enduring Cap", "enough for the smith: the blue one is kept", got)
got = visit(321, { worn(7691, 0, 50, 50), worn(2231, 4, 70, 70), held(7728, 1, 80, 80), held(2290, 3), held(11407, 4) })
expect(got == "", "all whole: neither blue, scroll nor quest item", got)
got = visit(100, { worn(7691, 0, 0, 50), worn(2231, 4, 0, 70), held(900, 1, 80, 80) })
expect(got == "", "a blue one better than ours is worn, not sold", got)
got = visit(9000, { worn(7691, 0, 0, 50), worn(2231, 4, 0, 70), held(7728, 1, 0, 80), held(2290, 3) })
expect(got == "", "money for the smith: nothing out of the ordinary goes", got)

got = visit(100, { worn(7691, 0, 50, 50), worn(2231, 4, 0, 70), held(900, 1, 0, 80), held(7728, 2, 0, 80) })
expect(got == "Beguiler Robes", "a broken one that is better once mended stays (Elntok's bow, Muradin)", got)

-- One full repair, broken to whole, whatever is worn down now.
bags = { worn(7691, 0, 50, 50), worn(2231, 4, 70, 70) }
expect(errands.full_repair(obs(900)) == 1971, "gear all whole: a full repair is counted all the same", errands.full_repair(obs(900)))
bags[1].entry = 4711
expect(errands.full_repair(obs(901)) == nil, "an item not known yet: no number, the bills serve", tostring(errands.full_repair(obs(901))))
if bad > 0 then error(bad .. " wrong") end
