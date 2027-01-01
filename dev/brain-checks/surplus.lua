-- What the smith is offered beside arms and cloth: scrolls, and food two ranks below our
-- best (Ragmir, 37, 2026-12-27 02:50: no free slot, the bags full of both).
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
-- entry = { name, class, subclass, level it asks for, price, use, aura }: from the bags of that night
local KIND = {
  [4604] = { "Forest Mushroom Cap", 0, 5, 1, 1, 433, 84 }, [4605] = { "Red-speckled Mushroom", 0, 5, 5, 6, 434, 84 },
  [4606] = { "Spongy Morel", 0, 5, 15, 25, 435, 84 }, [1707] = { "Stormwind Brie", 0, 5, 25, 62, 1127, 84 }, [4607] = { "Delicious Cave Mold", 0, 5, 25, 50, 1127, 84 },
  [159] = { "Refreshing Spring Water", 0, 5, 1, 1, 430, 85 }, [1645] = { "Moonberry Juice", 0, 5, 35, 100, 1135, 85 }, [3772] = { "Conjured Spring Water", 0, 5, 25, 0, 1133, 85 },
  [2289] = { "Scroll of Strength II", 0, 4, 25, 87, 8118 }, [1712] = { "Scroll of Spirit II", 0, 4, 15, 62, 8113 }, [4419] = { "Scroll of Intellect III", 0, 4, 50, 112, 8098 },
  [8591] = { "Whistle of the Turquoise Raptor", 15, 5, 20, 2500, 10796, 78 },
  [929] = { "Healing Potion", 0, 1, 12, 75, 441 }, [2592] = { "Wool Cloth", 7, 5, 0, 33 }, [818] = { "Tigerseye", 3, 7, 0, 100 }, [6948] = { "Hearthstone", 15, 0, 0, 0, 8690 },
}
local ORDER = { 4604, 4605, 4606, 1707, 4607, 159, 1645, 3772, 2289, 1712, 4419, 929, 2592, 818, 6948 }
local function run(o)
  o = o or {}
  for k in pairs(inc) do inc[k] = nil end
  local bag, sold = {}, {}
  for i, e in ipairs(o.only or ORDER) do
    local k = KIND[e]
    bag[i] = { guid = "g" .. e, entry = e, name = k[1], count = 1, bag = 19, slot = i, sell_price = k[5], required_level = k[4], use_spell = k[6], inventory_type = 0, quality = 1, worn = false }
  end
  wb = setmetatable({ name = "Ragmir", log = none, items = function() return bag end, spellbook = function() return {} end,
    item = function(e) local k = KIND[e] return k and { class = k[2], subclass = k[3] } end, item_name = function(e) return KIND[e] and KIND[e][1] end,
    spell = function(id) for _, k in pairs(KIND) do if k[6] == id then return { auras = { k[7] or 0, 0, 0 }, effects = { 6 } } end end end,
    services = function() return { { entry = 77, x = 1, y = 1, z = 0, distance = 1 } } end, vendor_items = function() return { npc = "smith" } end,
    sell = function(g) sold[#sold + 1] = g for i, it in ipairs(bag) do if it.guid == g then table.remove(bag, i) break end end end,
  }, { __index = function() return none end })
  memory = {}
  local camp = include("camp")
  camp.keep_all = o.keep_all
  for t = 1, 60 do
    camp.trade({ tick = 5000 + t, time = 1250 + t / 4, map = 1, x = 0, y = 0, z = 0, level = o.level or 37, class = o.class or 5, health = 100, max_health = 100, free_slots = 0, money = 100,
      items = bag, units = { { guid = "smith", entry = 77, name = "Jawn", hostile = false, dead = false, distance = 2, npc_flags = 4224 } }, party = {}, errands = {}, in_combat = false, moving = false })
  end
  table.sort(sold)
  local s = {}
  for _, g in ipairs(sold) do s[#s + 1] = KIND[tonumber(g:sub(2))][1] end
  return table.concat(s, ", "), #sold
end
local function has(s, t) return string.find(s, t, 1, true) ~= nil end

local s = run()
expect(has(s, "Forest Mushroom Cap") and has(s, "Red-speckled Mushroom"), "food for levels 1 and 5, with 25 and 15 carried: sold", s)
expect(not has(s, "Brie") and not has(s, "Mold") and not has(s, "Morel"), "the best rank and the next: kept", s)
expect(has(s, "Strength II") and has(s, "Spirit II"), "scrolls: sold", s)
expect(not has(s, "Intellect III"), "one for a higher level: kept, as with all else", s)
expect(not has(s, "Water") and not has(s, "Juice") and not has(s, "Potion"), "water and potions: kept", s)
expect(has(s, "Wool Cloth") and not has(s, "Tigerseye") and not has(s, "Hearthstone"), "cloth sold as before, stones and the hearthstone not", s)
s = run({ class = 3 })
expect(not has(s, "Mushroom") and has(s, "Strength II"), "a hunter: the pet's food stays, the scrolls go", s)
s = run({ keep_all = true })
expect(s == "", "a raider: nothing", s)
s = run({ only = { 4604, 4605 } })
expect(s == "", "poor food only: that is our best, kept", s)
-- Undressed soon: drink over a run's worth goes too, till each piece worn has its slot
-- (Ragmir at Grom'gol, 2026-12-27: no slot free, nine stacks of juice, five pieces left on).
local function bags(soon, worn, juice)
  for k in pairs(inc) do inc[k] = nil end
  local bag, sold, free = { { guid = "conj", entry = 3772, name = "Conjured Spring Water", count = 20, bag = 19, slot = 0, sell_price = 0, required_level = 25, use_spell = 1133, inventory_type = 0, quality = 1, worn = false } }, 0, 0
  for i = 1, juice do bag[#bag + 1] = { guid = "j" .. i, entry = 1645, name = "Moonberry Juice", count = 20, bag = 19, slot = i, sell_price = 100, required_level = 35, use_spell = 1135, inventory_type = 0, quality = 1, worn = false } end
  for i = 1, worn do bag[#bag + 1] = { guid = "w" .. i, entry = 9, name = "Gear", count = 1, bag = 255, slot = i - 1, sell_price = 900, required_level = 1, inventory_type = i, quality = 2, worn = true, durability = 50, max_durability = 50 } end
  wb = setmetatable({ name = "Ragmir", log = none, items = function() return bag end, spellbook = function() return {} end,
    item = function(e) local k = KIND[e] return k and { class = k[2], subclass = k[3] } or { class = 4, subclass = 1 } end,
    spell = function(id) for _, k in pairs(KIND) do if k[6] == id then return { auras = { k[7] or 0, 0, 0 }, effects = { 6 } } end end end,
    services = function() return { { entry = 77, x = 1, y = 1, z = 0, distance = 1 } } end, vendor_items = function() return { npc = "smith" } end,
    sell = function(g) for i, it in ipairs(bag) do if it.guid == g then sold, free = sold + 1, free + 1 table.remove(bag, i) break end end end,
  }, { __index = function() return none end })
  memory = { traded = 4990 }   -- mended a moment ago: no visit due but for the room
  local camp = include("camp")
  camp.run_drinks, camp.bare_soon = 70, soon
  for t = 1, 60 do
    camp.trade({ tick = 5000 + t, time = 1250 + t / 4, map = 1, x = 0, y = 0, z = 0, level = 37, class = 5, health = 100, max_health = 100, free_slots = free, money = 100,
      items = bag, units = { { guid = "smith", entry = 77, name = "Jawn", hostile = false, dead = false, distance = 2, npc_flags = 4224 } }, party = {}, errands = {}, in_combat = false, moving = false })
  end
  return sold
end
expect(bags(true, 5, 9) == 5, "undressed soon, five pieces on and no slot: five stacks go, no more", bags(true, 5, 9))
expect(bags(true, 9, 6) == 3, "a run's worth stays, though pieces are left over", bags(true, 9, 6))
expect(bags(nil, 5, 9) == 0, "not on such a march: none", bags(nil, 5, 9))

-- Before a run: places for its bosses. Drink over the run's worth first, then loose gems, the cheapest stack first; no more than is needed.
local function before(places, free, juice, gems, asked, met)
  for k in pairs(inc) do inc[k] = nil end
  local bag, sold = {}, {}
  for i = 1, juice do bag[#bag + 1] = { guid = "j" .. i, entry = 1645, name = "Moonberry Juice", count = 20, bag = 19, slot = i, sell_price = 100, required_level = 35, use_spell = 1135, inventory_type = 0, quality = 1, worn = false } end
  for i, g in ipairs(gems) do bag[#bag + 1] = { guid = "g" .. i, entry = g[1], name = "Gem", count = g[3], bag = 20, slot = i, sell_price = g[2], required_level = 0, inventory_type = 0, quality = g[4] or 2, worn = false } end
  wb = setmetatable({ name = "Ragmir", log = none, items = function() return bag end, spellbook = function() return {} end,
    item = function(e) local k = KIND[e] return k and { class = k[2], subclass = k[3] } or { class = 3, subclass = 7, quality = e == 7 and 3 or 2 } end,
    spell = function(id) for _, k in pairs(KIND) do if k[6] == id then return { auras = { k[7] or 0, 0, 0 }, effects = { 6 } } end end end,
    services = function() return { { entry = 77, x = 1, y = 1, z = 0, distance = 1 } } end, vendor_items = function() return { npc = "smith" } end,
    sell = function(g) for i, it in ipairs(bag) do if it.guid == g then sold[#sold + 1], free = g, free + 1 table.remove(bag, i) break end end end,
  }, { __index = function() return none end })
  memory = {}
  local camp = include("camp")
  camp.run_drinks, camp.places, camp.gems_stay = 40, places, met
  for t = 1, 60 do
    camp.trade({ tick = 5000 + t, time = 1250 + t / 4, map = 0, x = 0, y = 0, z = 0, level = 51, class = 5, health = 100, max_health = 100, free_slots = free, money = 100, items = bag,
      quests = asked and { { objectives = { { kind = "item", id = asked } } } } or {},
      units = { { guid = "smith", entry = 77, name = "Jawn", hostile = false, dead = false, distance = 2, npc_flags = 4224 } }, party = {}, errands = {}, in_combat = false, moving = false })
  end
  return table.concat(sold, " ")
end
local GEMS = { { 3864, 800, 13 }, { 1210, 250, 8 }, { 7910, 5000, 1 }, { 7, 100, 1, 3 } }   -- Citrine, Shadowgem, Star Ruby, and a blue one
expect(before(6, 2, 4, GEMS) == "j1 j2 g2 g3", "two free for six bosses: two stacks of drink over, then the two cheapest gems", before(6, 2, 4, GEMS))
expect(before(14, 2, 4, GEMS) == "j1 j2 g2 g3 g1", "not enough all the same: what may go goes, the run's drink and the blue gem stay", before(14, 2, 4, GEMS))
expect(before(6, 2, 2, GEMS, 1210) == "g3 g1", "a gem a quest asks for stays", before(6, 2, 2, GEMS, 1210))
expect(before(6, 6, 9, GEMS) == "", "places enough: nothing goes", before(6, 6, 9, GEMS))
expect(before(nil, 2, 9, GEMS) == "", "not before a run: nothing goes", before(nil, 2, 9, GEMS))
expect(before(6, 2, 4, GEMS, nil, true) == "j1 j2", "residents met for one run: their gems stay", before(6, 2, 4, GEMS, nil, true))
local P, I = include("places"), include("instances").instances
expect(P.drinks(I.st) == 160 and P.drinks(I.mara) == 100 and P.drinks(I.smarm) == 30, "a run's drink by its bosses, not its stops", P.drinks(I.st) .. " " .. P.drinks(I.mara) .. " " .. P.drinks(I.smarm))
-- Bought a moment ago and not learned yet (Ragmir in Sen'jin Village, 1 Jan 2027, 13:15:20).
local mount = run({ only = { 8591, 2592 }, level = 51 })
expect(has(mount, "Wool") and not has(mount, "Raptor"), "a mount in the bags is not sold", mount)
if bad > 0 then error("failed: " .. bad) end
