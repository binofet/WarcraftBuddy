-- The dungeon party's shopping on the way: a hunter buys arrows (or shot for a
-- gun) when short of a run's worth, up to a full stock; casters buy water.
-- dungeon/camp.lua against a stand-in for the harness. Every check names what it holds.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

-- Items: a bow, a gun, two arrows, two shots, a level-15 drink.
local ITEMS = {
  [10] = { class = 2, subclass = 2 }, [11] = { class = 2, subclass = 3 },
  [2512] = { class = 6, subclass = 2 }, [2515] = { class = 6, subclass = 2 },
  [2516] = { class = 6, subclass = 3 }, [2519] = { class = 6, subclass = 3 },
  [1205] = { class = 0, subclass = 5 },
}
local SELLERS = { [2515] = { { entry = 500, x = 10, y = 0, z = 0 } }, [2519] = { { entry = 501, x = 10, y = 0, z = 0 } },
                  [1205] = { { entry = 502, x = 10, y = 0, z = 0 } } }
local bought, vendor_open
local none = function() end
wb = setmetatable({
  item = function(e) return ITEMS[e] end,
  spell = function(i) return i == 430 and { auras = { 0, 85, 0 } } or nil end,
  sellers = function(e) return SELLERS[e] or {} end,
  vendor_items = function() return vendor_open end,
  vendor = function(g) vendor_open = { npc = g, items = {} } end,
  buy = function(e, n) bought[#bought + 1] = e end,
  spell_count = function() return 0 end, spellbook = function() return {} end,
}, { __index = function() return none end })
local camp = include("camp")

local function hunter(arrows, weapon, money)
  local items = { { guid = "bow", entry = weapon or 10, worn = true, slot = 17, count = 1 } }
  if arrows > 0 then items[2] = { guid = "q", entry = weapon == 11 and 2519 or 2515, worn = false, count = arrows } end
  return { tick = 1000, class = 3, level = 19, power_type = 3, power = 100, max_power = 100, money = money or 5000,
           items = items, units = {}, errands = {}, free_slots = 10, x = 0, y = 0, z = 0, in_combat = false, moving = false }
end
local function kinds(o) memory = {} return camp.short_kinds(o) end

expect(kinds(hunter(999)) == "a", "a hunter with 999 arrows is short of them", kinds(hunter(999)))
expect(kinds(hunter(1000)) == "a", "with 1000, under a run's worth (about 1700): short", kinds(hunter(1000)))
expect(kinds(hunter(2000)) == "-", "with 2000, a run's worth and more, not short", kinds(hunter(2000)))
expect(kinds(hunter(0)) == "a", "with none at all, short", kinds(hunter(0)))
expect(kinds(hunter(100, 10, 200)) == "-", "without the money, does not go for them", kinds(hunter(100, 10, 200)))

-- At the seller: buys arrows for a bow, one stack at a time, until 2000.
memory, bought, vendor_open = {}, {}, nil
local o = hunter(900)
o.units = { { guid = "npc", entry = 500, distance = 2, dead = false } }
for t = 1, 40 do
  o.tick = 1000 + t
  if not camp.draw(o) then break end
  if #bought > 0 then o.items[2].count = o.items[2].count + 200 bought = {} end
end
expect(o.items[2].count >= 3400 and o.items[2].count < 3600, "buys until 3400, two runs of it, and then stops, once short", o.items[2].count)

-- A gun takes shot, never arrows.
memory, bought, vendor_open = {}, {}, nil
o = hunter(10, 11)
o.units = { { guid = "npc", entry = 501, distance = 2, dead = false } }
for t = 1, 6 do o.tick = 1000 + t camp.draw(o) end
expect(bought[1] == 2519, "a gun's owner buys shot", bought[1])

-- A caster short of water and an empty quiver are both noticed, water first.
memory = {}
local mage = { tick = 1000, class = 8, level = 19, power_type = 0, power = 100, max_power = 100, money = 5000,
               items = { { guid = "w", entry = 1205, count = 5, use_spell = 430, required_level = 15 } }, units = {}, errands = {} }
expect(camp.short_kinds(mage) == "d", "a caster with 5 drinks is short of water", camp.short_kinds(mage))
mage.items[1].count = 35
memory = {}
expect(camp.short_kinds(mage) == "d", "with 35, still short: a healer drinks 40 in a run", camp.short_kinds(mage))
mage.items[1].count = 45
memory = {}
expect(camp.short_kinds(mage) == "-", "with 45, not short", camp.short_kinds(mage))
-- A caster with no water at all is not waited for before a big pull.
expect(not camp.dry(mage), "a caster with 45 drinks is not dry", camp.dry(mage))
mage.items = {}
expect(camp.dry(mage), "a caster with none at all is dry", camp.dry(mage))
expect(not camp.dry(hunter(0)), "one without mana is never dry", camp.dry(hunter(0)))

-- How many a pull may bring: the pack, all within assist distance of it, and
-- the most that fought us at that spot before.
local field = include("field")
local function foe(g, x, y) return { guid = g, x = x, y = y, z = 0, hostile = true, health = 100, max_health = 100 } end
local obs = { map = 43, x = 0, y = 0, z = 0 }
memory = {}
local pack = { foe("a", 30, 0), foe("b", 34, 0) }
local others = { foe("c", 44, 0), foe("d", 46, 4), foe("e", 47, -3), foe("f", 80, 0) }
local n, own, near = field.expect(obs, pack, others)
expect(n == 5 and own == 2 and near == 3, "a pack of 2 with 3 more within 15 yards is a pull of 5", n)
memory.spots = { [field.spot(43, pack[1])] = 6 }
n = field.expect(obs, pack, {})
expect(n == 6, "where 6 fought us before, a pull of 2 is a pull of 6", n)
n = field.expect({ map = 36, x = 0, y = 0, z = 0 }, pack, {})
expect(n == 2, "the same spot on another map is not that spot", n)

-- A level 61 leader in a town whose sellers keep only the level 55 arrows
-- and shot: the stop for a hunter's arrows is found there (dg5a, Honor Hold,
-- 2026-12-25 12:13: the list ended at level 25 and the hunter got none); at
-- 50 those are not yet ours and the level 40 kind is looked for.
do
  local old = SELLERS
  SELLERS = { [28053] = { { entry = 600, x = 30, y = 0, z = 0 } }, [28060] = { { entry = 601, x = 40, y = 0, z = 0 } },
              [11285] = { { entry = 602, x = 50, y = 0, z = 0 } }, [3030] = { { entry = 603, x = 900, y = 0, z = 0 } } }
  wb.sellers = function(e) return SELLERS[e] or {} end
  local at = { x = 0, y = 0, z = 0 }
  local p, item = camp.shop_for({ level = 61 }, at, 300, "a")
  expect(p and p.entry == 600 and item == 28053, "at 61 the arrow stop is the seller of the level 55 arrows", p and p.entry)
  p, item = camp.shop_for_shot({ level = 61 }, at, 300)
  expect(p and p.entry == 601 and item == 28060, "and the shot stop the seller of the level 55 shot", p and p.entry)
  p, item = camp.shop_for({ level = 50 }, at, 300, "a")
  expect(p and p.entry == 602 and item == 11285, "at 50 the level 40 arrows", p and p.entry)
  p = camp.shop_for({ level = 30 }, at, 300, "a")
  expect(p == nil, "at 30 none of these within 300 yards is ours to use", p and p.entry)
  SELLERS = old
end

if bad > 0 then error("failed: " .. bad) end
