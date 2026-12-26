-- A resident who is an alchemist two half hours of three (24 Dec: Gildan and Gorfay). It is not asked while its own
-- cast runs, about twelve ticks: the plant and the potion under way are counted all the same. And its herbs and
-- vials do not go to a trader in the free half hour, unless the bags are all but full.
local inc = {}
inc.combat = { fight = function() end }
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua") or loadfile(BRAINS .. "/world/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local bag, casts, said, used, kept = {}, {}, {}, {}, {}
local FACTS = { [2447] = { class = 7, subclass = 9 }, [765] = { class = 7, subclass = 9 }, [2449] = { class = 7, subclass = 9 }, [3371] = { class = 7, subclass = 0 },
                [118] = { class = 0, subclass = 1 }, [2589] = { class = 7, subclass = 5 } }
local none = function() end
wb = setmetatable({ name = "Brewer", log = function(t) said[#said + 1] = t end, items = function() return bag end, item = function(i) return FACTS[i] end,
  item_name = function(i) return "Item" .. i end, skills = function() return { { id = 182, value = 1, max = 75 }, { id = 171, value = 1, max = 75 } } end,
  recipes = function() return { { spell = 2330, makes = 118, reagents = { { item = 2447, count = 1 }, { item = 765, count = 1 }, { item = 3371, count = 1 } } } } end,
  cast = function(id) casts[#casts + 1] = id return true end, use_object = function(g) used[#used + 1] = g return true, 7 end,
  kept = function() return kept end, keep = function(k) kept = k return true end, ground_levels = function() return 1, 5 end, xp = function() return 0, 1000 end,
  services = function() return {} end, sellers = function() return {} end }, { __index = function() return none end })
memory = {}
local artisan = include("artisan")
local tick = 100
local function step(skip, extra)
  tick = tick + (skip or 1)
  local o = { tick = tick, time = 1000 + tick / 4, guid = "1", race = 1, level = 40, map = 0, x = 0, y = 0, z = 0, free_slots = 30, money = 9000,
              objects = {}, units = {}, party = {}, items = {}, errands = {}, presses = {} }
  for k, v in pairs(extra or {}) do o[k] = v end
  artisan.step(o)
  return o
end
artisan.input("artisan on")

-- A plant: opened, twelve ticks unasked, then its loot.
step()
step(1, { objects = { { guid = "n", name = "Peacebloom", ready = true, distance = 2, x = 1, y = 0, z = 0 } } })
expect(#used == 1, "a plant in reach is opened", #used)
step(13, { loot = { stage = "done", taken = 1, left = 0 } })
expect(memory.artisan.stat.picked == 1, "and counted after the cast", memory.artisan.stat.picked)

-- A potion: pressed, twelve ticks unasked, then one more in the bags.
bag = { { guid = "a", entry = 2447, count = 1 }, { guid = "b", entry = 765, count = 1 }, { guid = "c", entry = 3371, count = 1 } }
for _ = 1, 4 do step() end
expect(#casts == 1 and casts[1] == 2330, "with herbs and a vial it brews", #casts)
bag = { { guid = "d", entry = 118, count = 1 } }
step(13)
expect(memory.artisan.made[118] == 1, "and the potion is its own make", memory.artisan.made[118])

-- A long silence is still an end of the work.
memory.artisan.brew = { spell = 2330, makes = 118, had = 1, tick = tick, run = 1 }
bag = { { guid = "d", entry = 118, count = 2 } }
step(41)
expect(memory.artisan.made[118] == 1, "after ten seconds unasked a potion found is not ours", memory.artisan.made[118])

-- What no trader gets.
bag = { { guid = "e", entry = 2449, count = 9 }, { guid = "f", entry = 3371, count = 7 }, { guid = "g", entry = 2589, count = 3 } }
artisan.keeps({ tick = tick + 1, items = bag, level = 40 })
local k = memory.artisan.keep or {}
expect(k[2449] and k[3371] and k[765] and not k[2589], "herbs and the parts of known potions are kept, cloth is not", "")
artisan.input("artisan off")
artisan.keeps({ tick = tick + 2, items = bag, level = 40 })
expect(memory.artisan.keep == nil, "switched off: nothing is", "kept")

-- Potions brewed before anyone counted: a level 40's Minor Healing is its own to sell; a level 5's is its own to drink.
bag = { { guid = "h", entry = 118, count = 34 } }
memory.artisan.brew = nil
artisan.input("artisan on")
local function owned(level)
  memory.artisan.made = {}
  artisan.keeps({ tick = tick + 3, items = bag, level = level })
  return memory.artisan.made[118] or 0
end
expect(owned(40) == 34, "potions of ours from before are counted", owned(40))
expect(owned(5) == 0, "those it still drinks itself are not", owned(5))

-- The floor does not hold back what pays: vials at 4c for a potion at 60c, with 271c under a floor of 1500.
FACTS[3371] = { class = 7, subclass = 0, sell_price = 1, buy_price = 4 }
FACTS[2447], FACTS[765], FACTS[118] = { class = 7, subclass = 9, sell_price = 10 }, { class = 7, subclass = 9, sell_price = 10 }, { class = 0, subclass = 1, sell_price = 5 }
local work = include("artisan_work")
expect(work.pays(memory.artisan, 3371, 4), "a vial pays", "no")
expect(not work.pays(memory.artisan, 3371, 400), "one at four silver does not", "yes")
expect(not work.pays(memory.artisan, 2589, 1), "nor what goes into nothing we make", "yes")
do
  local recipes, sellers = wb.recipes, wb.sellers
  local supply = include("supply")
  local real = supply.price
  supply.price = function() return 60 end
  FACTS[4] = { sell_price = 1, buy_price = 40 }
  wb.recipes = function() return { { spell = 2330, makes = 118, reagents = { { item = 3371, count = 1 }, { item = 4, count = 1 } } } } end
  wb.sellers = function() return { { entry = 12, x = 2, y = 0, z = 0 } } end
  expect(work.pays(memory.artisan, 3371, 15) and not work.pays(memory.artisan, 3371, 25), "two bought parts are added up: 15 and 40 for 60 pays, 25 and 40 does not", "")
  supply.price, wb.recipes, wb.sellers = real, recipes, sellers
end
local bought = {}
wb.sellers = function(i) return i == 3371 and { { entry = 12, x = 2, y = 0, z = 0, map = 0 } } or {} end
wb.vendor = function() return true end
wb.vendor_items = function() return { npc = "v", items = { { entry = 3371, price = 20, stack = 5, available = 0 } } } end
wb.buy = function(e, n) bought[#bought + 1] = { e, n } return true end
artisan.input("artisan purse 1500")
local function buys(money)
  bought, bag = {}, { { guid = "a", entry = 2447, count = 10 }, { guid = "b", entry = 765, count = 10 } }
  memory.artisan.made, memory.artisan.job, memory.artisan.later, memory.artisan.brew = {}, nil, {}, nil
  for _ = 1, 60 do step(1, { money = money, units = { { guid = "v", entry = 12, distance = 3, x = 2, y = 0, z = 0 } } }) end
  return bought[1] and bought[1][2] or 0
end
expect(buys(271) == 4, "twenty vials with 271c", buys(271))
expect(buys(60) == 1, "with 60c five, the postage kept", buys(60))
if bad > 0 then error(bad .. " wrong") end
