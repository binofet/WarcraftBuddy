-- What the weapon we live by may cost (errands.lua). Dunsyn's purse, savings and daggers as on 26 December: 121 silver, 36
-- saved for Sinister Strike, 45 for level 24, a Kris for 67.6 at the smith who mended its gear three times.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local function dagger(dps, level, needs, price) return { class = 2, subclass = 15, inventory_type = 13, dps = dps, item_level = level, required_level = needs, quality = 1, sell_price = math.floor(price / 5), buy_price = price, name = "dagger" } end
local JAMBIYA, PONIARD, KRIS = 2207, 2208, 2209
local FACTS = { [JAMBIYA] = dagger(7.1, 16, 11, 2391), [PONIARD] = dagger(8.5, 19, 14, 3651), [KRIS] = dagger(10.9, 24, 19, 7116) }
local none = function() end
wb = setmetatable({ name = "Dunsyn", log = none, item = function(i) return FACTS[i] end, item_name = function(i) return "Item" .. i end, spell_count = function() return 2 end,
  spellbook = function() return { { name = "Daggers" }, { name = "Dual Wield" } } end, kept = function() return {} end, keep = function() return true end }, { __index = function() return none end })
wb.items = false
memory = {}
local errands = include("errands")
local tick = 1000
local SHOP = { arms = { { entry = PONIARD, price = 3468 }, { entry = KRIS, price = 6760 } } }
local function buys(money, saved, durability)
  tick = tick + 1
  local m = { trained = 23, npcs = {}, cool = {}, bad = {} }
  for k, v in pairs(saved or {}) do m[k] = v end
  memory.errands = m
  local o = { tick = tick, time = tick, guid = "1", level = 24, class = 4, money = money, map = 0, x = 0, y = 0, z = 0, power_type = 3, free_slots = 9,
              items = { { guid = "g1", entry = JAMBIYA, worn = true, bag = 255, slot = 15, count = 1, inventory_type = 13, quality = 1, sell_price = 478, required_level = 11, durability = durability or 35, max_durability = 35 } },
              units = {}, objects = {}, party = {}, errands = {}, presses = {}, auras = {}, quests = {} }
  local a = errands.better_arm(o, m, SHOP)
  return a and a.entry
end
local SAVED = { owed = 3600, next_level = 24, next_cost = 4500 }
expect(buys(12077, SAVED) == KRIS, "Dunsyn's purse: the Kris", tostring(buys(12077, SAVED)))
expect(buys(11739, SAVED) == KRIS, "and at the visit before", tostring(buys(11739, SAVED)))
expect(buys(3600 + 6760 + 576, SAVED) == KRIS, "to the copper: lesson, Kris and what a lesson leaves", tostring(buys(10936, SAVED)))
expect(buys(3600 + 6760 + 575, SAVED) == nil, "a copper less: the lesson is not touched", tostring(buys(10935, SAVED)))
expect(buys(12077, { owed = 9000 }) == nil, "a dear lesson saved for comes first", tostring(buys(12077, { owed = 9000 })))
expect(buys(12077, { owed = 3600, unpaid = 3000 }) == nil, "so do repairs we could not pay", tostring(buys(12077, { owed = 3600, unpaid = 3000 })))
expect(buys(12077, { owed = 3600, next_level = 24, next_cost = 4500, mending_paid = { paid = 100, points = 1 } }, 1) == nil, "and the mending at hand", "bought")
errands.put_by = function() return 5000 end
expect(buys(12077, SAVED) == nil, "and riding", tostring(buys(12077, SAVED)))
errands.put_by = function() return 1200 end
expect(buys(12077, SAVED) == nil, "riding too when the savings outrun the purse", tostring(buys(12077, SAVED)))
errands.put_by = nil
expect(buys(12077, {}) == KRIS, "nothing saved for: as before", tostring(buys(12077, {})))
expect(buys(2000, SAVED) == nil, "a thin purse: nothing", tostring(buys(2000, SAVED)))
if bad > 0 then error(bad .. " wrong") end
