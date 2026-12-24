-- Food and water emptied the residents' purses (Thrall, 23 Dec): the best
-- tier costs several times the cheapest per point. The highest tier within
-- twice the cheapest's price per point, the cheapest when the purse is under
-- level^2 x 5; never fewer drinks than before for a caster (Joel's rule).
local inc = {}
function include(n)
  if inc[n] == nil then
    local f = loadfile(BRAINS .. "/world/" .. n .. ".lua") or assert(loadfile(BRAINS .. "/" .. n .. ".lua"))
    inc[n] = f()
  end
  return inc[n]
end
memory = {}
-- Drinks: Refreshing Spring Water (5), Ice Cold Milk (15), Sweet Nectar (25).
local ITEMS = {
  [159] = { name = "Refreshing Spring Water", class = 0, item_level = 5, required_level = 5, sell_price = 1, use_spell = 430 },
  [1179] = { name = "Ice Cold Milk", class = 0, item_level = 15, required_level = 15, sell_price = 5, use_spell = 431 },
  [1708] = { name = "Sweet Nectar", class = 0, item_level = 25, required_level = 25, sell_price = 50, use_spell = 432 },
  [117] = { name = "Tough Jerky", class = 0, item_level = 5, required_level = 1, sell_price = 1, use_spell = 433 },
}
local SPELLS = { [430] = { auras = { 85 }, points = { 25 } }, [431] = { auras = { 85 }, points = { 70 } },
                 [432] = { auras = { 85 }, points = { 140 } }, [433] = { auras = { 84 }, points = { 10 } } }
local used = {}
wb = setmetatable({ log = function() end, name = "Elnbel",
  item = function(e) return ITEMS[e] end, spell = function(id) return SPELLS[id] end,
  use_item = function(g) used[#used + 1] = g return true end, home = function() end },
  { __index = function() return function() end end })
local errands = include("errands")
include("class").rest = function() return false end
local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local function obs(money, hp, mana, items)
  return { map = 0, x = 0, y = 0, z = 0, tick = 100, level = 30, class = 5, money = money, health = hp, max_health = 100,
           power = mana, max_power = 100, power_type = 0, units = {}, objects = {}, auras = {}, quests = {}, errands = {},
           items = items or {}, free_slots = 30 }
end
local npc = { entry = 1 }
errands.take_stock(obs(2100, 100, 100), npc, { items = {
  { entry = 159, price = 25 }, { entry = 1179, price = 100 }, { entry = 1708, price = 950 } } })
local function pick(money) local it = errands.offer(obs(money, 100, 100), npc, "drink") return it and it.name end
-- Per point: Spring Water 25 c / 25 = 1, Ice Cold Milk 100 / 70 = 1.4, Sweet Nectar 950 / 140 = 6.8.
expect(pick(9000) == "Ice Cold Milk", "90 silver: the best within twice the cheapest per point, not Sweet Nectar", pick(9000))
expect(pick(3000) == "Refreshing Spring Water", "30 silver, under 45 (level^2 x 5): the cheapest per point", pick(3000))
expect(pick(100) == "Refreshing Spring Water", "a single silver: what it can pay", pick(100))

-- Joel's rule: never fewer drinks than the old choice (the best tier the
-- share allows) would have bought, whatever the purse.
local fewer = {}
local PRICE = { ["Refreshing Spring Water"] = { 159, 25 }, ["Ice Cold Milk"] = { 1179, 100 }, ["Sweet Nectar"] = { 1708, 950 } }
for money = 100, 30000, 100 do
  local o = obs(money, 100, 100)
  local new = errands.offer(o, npc, "drink")
  local old
  for _, e in ipairs({ 1708, 1179, 159 }) do
    local price = e == 1708 and 950 or e == 1179 and 100 or 25
    if not old and price <= money * 0.34 then old = { entry = e, price = price, stack = 1 } end
  end
  local n_new = new and errands.drink_count(o, new, 15) or 0
  local n_old = old and errands.drink_count(o, old, 15) or 0
  if n_new < n_old then fewer[#fewer + 1] = money end
end
expect(#fewer == 0, "no purse from 1 to 300 silver buys fewer drinks than before", table.concat(fewer, " "))

-- Thrall: a level-30 priest with 21 silver and no water ends a visit with
-- 20 drinks; a dear middle tier is stepped down from until 20 can be paid.
local function visit(money, items)
  local o = obs(money, 100, 100, items or {})
  local it = errands.offer(o, npc, "drink")
  return it and it.name, it and errands.drink_count(o, it, 20) * (it.stack or 1) or 0
end
local name, n = visit(2100)
expect(n >= 20, "a priest of 30 with 21 silver and no water: 20 drinks (" .. tostring(name) .. ")", n)
errands.take_stock(obs(2100, 100, 100), npc, { items = {
  { entry = 159, price = 25 }, { entry = 1179, price = 300 }, { entry = 1708, price = 950 } } })
SPELLS[431].points = { 250 }                      -- a middle tier as good per point as water, but dear
name, n = visit(5000)
expect(n >= 20 and name == "Refreshing Spring Water", "50 silver, the middle tier 3 s: stepped down to 20 waters", tostring(name) .. " x" .. n)
SPELLS[431].points = { 70 }
errands.take_stock(obs(2100, 100, 100), npc, { items = {
  { entry = 159, price = 25 }, { entry = 1179, price = 100 }, { entry = 1708, price = 950 } } })

-- 3.3.5 drinks: 0 on the mana aura, the amount on a periodic dummy (226).
-- Read from that effect, so a level-32 with 16 silver still takes water
-- (Tirion, 23 Dec: Ice Cold Milk and Melon Juice bought by thin purses).
for id, s in pairs(SPELLS) do
  if s.auras[1] == 85 then s.auras, s.points = { 85, 226 }, { 0, s.points[1] } end
end
-- 40 silver at 30, under level^2 x 5 (45), 15 waters held: the shortfall's
-- worth of milk is affordable, so the step-down to 20 does not decide it.
local o = obs(4000, 100, 100, { { entry = 159, count = 15 } })
local it = errands.offer(o, npc, "drink")
expect(it and it.name == "Refreshing Spring Water", "drink points on the dummy effect, 40 silver at 30: water", it and it.name)
-- No facts at all, a thin purse: the cheapest, not the best.
for id, s in pairs(SPELLS) do if s.auras[1] == 85 then s.points = { 0, 0 } end end
it = errands.offer(o, npc, "drink")
expect(it and it.name == "Refreshing Spring Water", "no drink facts, a thin purse: the cheapest", it and it.name)

-- Asking a mage for water: no drink bought meanwhile; food still is.
local water = include("water")
local asking = water.asking
water.asking = function() return true end
expect(errands.offer(obs(9000, 100, 100), npc, "drink") == nil, "water asked of a mage: no drink bought meanwhile", "bought")
water.asking = function() return false end
expect(errands.offer(obs(9000, 100, 100), npc, "drink") ~= nil, "the ask over: a drink bought again", "none")
water.asking = asking

if bad > 0 then error("failed: " .. bad) end
