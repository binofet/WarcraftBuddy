-- One owner per purchase of drink (Tirion, 24 Dec: Gorfay, back from Warsong
-- Gulch, spent 1,026 c of 1,308 in 50 s at Undercity). An errand that came
-- for drink buys it; water.lua stands aside meanwhile, and the errand stands
-- aside while water.lua's own purchase is under way. Between buys of a kind
-- the errand waits two seconds for the bags to show the last (three buys of
-- the same water in one second).
local inc = {}
function include(n)
  if inc[n] == nil then
    local f = loadfile(BRAINS .. "/world/" .. n .. ".lua") or assert(loadfile(BRAINS .. "/" .. n .. ".lua"))
    inc[n] = f()
  end
  return inc[n]
end
memory = {}
local ITEMS = {
  [159] = { name = "Refreshing Spring Water", class = 0, item_level = 5, required_level = 1, sell_price = 1, use_spell = 430 },
}
local SPELLS = { [430] = { auras = { 85 }, points = { 25 } } }
local held, buys, listed = 4, {}, false
local function bags() return { { entry = 159, count = held, guid = "w", worn = false } } end
wb = setmetatable({ log = function() end, name = "Gorfay",
  item = function(e) return ITEMS[e] end, spell = function(id) return SPELLS[id] end, items = bags,
  buy = function(e, n) buys[#buys + 1] = { tick = TICK, n = n } return true end,
  vendor = function() listed = true return true end,
  vendor_items = function() return listed and { npc = "shop", items = { { entry = 159, price = 25, stack = 1, available = -1 } } } or nil end,
  vendor_stock = function() return { 159 } end,
  path = function() return { points = {}, length = 3, partial = false } end },
  { __index = function() return function() end end })
local errands = include("errands")
local water = include("water")
local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local function obs(t, money)
  TICK = t
  return { guid = "me", map = 0, x = 0, y = 0, z = 0, tick = t, level = 30, class = 5, money = money or 100000, health = 100, max_health = 100,
           power = 100, max_power = 100, power_type = 0, units = { { guid = "shop", entry = 1, vendor = true, hostile = false, is_player = false,
           dead = false, distance = 3, x = 3, y = 0, z = 0, name = "Ronald Burch" } }, objects = {}, auras = {}, quests = {}, errands = {},
           items = bags(), free_slots = 30, party = {}, presses = {}, in_combat = false, moving = false }
end
local npc = { entry = 1 }
errands.take_stock(obs(1), npc, { items = { { entry = 159, price = 25 } } })

-- The errand at the counter, a purse for 5 at a time (half of 250 c at 25);
-- the bags show a buy only 6 ticks later.
local job = { entry = 1, wanted = { drink = "strong" } }
memory.errands = memory.errands or {}
memory.errands.job = job
local shown = {}
for t = 100, 140 do
  for _, b in ipairs(buys) do if not b.shown and t - b.tick >= 6 then b.shown, held = true, held + b.n end end
  errands.buy_goods(obs(t, 250), job, npc)
end
expect(#buys == 3, "the errand buys drink, three times a visit", #buys)
local close = false
for i = 2, #buys do if buys[i].tick - buys[i - 1].tick < 8 then close = true end end
expect(not close, "two seconds at least between its buys", #buys > 1 and (buys[2].tick - buys[1].tick) or "")
expect(held == 19, "each buy seen before the next: 4 and 3 x 5", held)

-- water.lua beside the same vendor, the errand there for drink: water.lua buys nothing.
held, buys, listed = 4, {}, false
for t = 200, 230 do water.keep(obs(t)) end
expect(#buys == 0, "water.lua stands aside while an errand for drink is on", #buys)
-- No errand: water.lua buys as before.
memory.errands.job, listed = nil, false
for t = 300, 330 do water.keep(obs(t)) end
expect(#buys > 0, "no errand: water.lua buys as before", #buys)
-- water.lua's purchase under way: the errand buys no drink.
held, buys = 4, {}
memory.water_shop = { guid = "shop", at = 400, bought = 1, buying = true, done_with = {} }
local job2 = { entry = 1, wanted = { drink = "strong" } }
memory.errands.job = job2
for t = 400, 420 do errands.buy_goods(obs(t), job2, npc) end
expect(#buys == 0, "water.lua buying: the errand buys no drink", #buys)
if bad > 0 then error(bad .. " wrong", 0) end
