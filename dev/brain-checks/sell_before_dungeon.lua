-- errands.sell: room for a dungeon (company.lua). What sells goes to the trader
-- near by; no lesson, no trip and no other errand is begun meanwhile.
local inc = {}
function include(n)
  if inc[n] == nil then
    local f = loadfile(BRAINS .. "/world/" .. n .. ".lua") or assert(loadfile(BRAINS .. "/" .. n .. ".lua"))
    inc[n] = f()
  end
  return inc[n]
end
memory = {}
local G = "F130000000000099"
local said, sold = {}, {}
local bags = {}
wb = setmetatable({ log = function(l) said[#said + 1] = l end, name = "Danhil",
  item = function(e) return { class = 15, subclass = 0, sell_price = 5, buy_price = 20, quality = 0, inventory_type = 0, required_level = 0, name = "Grey " .. e } end,
  vendor = function() return true end,
  vendor_items = function() return { npc = G, items = {} } end,
  sell = function(guid) sold[#sold + 1] = guid for i, b in ipairs(bags) do if b.guid == guid then table.remove(bags, i) break end end return true end,
  creature_name = function() return "Gina MacGregor" end },
  { __index = function() return function() end end })
local errands = include("errands")
local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local function obs(t)
  return { map = 0, x = -10653, y = 1167, z = 35, tick = t, time = t / 4, level = 22, class = 1, race = 1, money = 5000, objects = {}, items = bags, auras = {}, bar = {},
           units = { { guid = G, entry = 843, distance = 2, x = -10653, y = 1167, z = 35, npc_flags = 128, health = 100 } },
           quests = {}, errands = {}, free_slots = 16 - #bags, health = 100, max_health = 100, power = 100, max_power = 100, in_combat = false, moving = false }
end
local function fill(n) bags = {} for i = 1, n do bags[i] = { entry = 700 + i, guid = "g" .. i, count = 1, sell_price = 5, quality = 0, slot = 22 + i, bag = 255, inventory_type = 0 } end end
local function fresh(n)
  fill(n) said, sold = {}, {}
  memory = {}
  errands.see(obs(1))
  local m = memory.errands
  m.npcs[843] = { entry = 843, map = 0, x = -10653, y = 1167, z = 35, sells = true, met = true, stock = {} }
  return m
end

-- Three greys and ten places free: no errand of its own accord, but one before a dungeon.
fresh(3)
for t = 4, 200 do errands.step(obs(t), {}, 100) end
expect(#sold == 0, "three greys with room left: not worth a stop by itself", #sold)
fresh(3)
local busy = 0
for t = 4, 200 do if errands.sell(obs(t), {}, 150) then busy = busy + 1 end end
expect(#sold == 3 and #bags == 0, "before a dungeon they go", #sold)
expect(busy < 150 and not memory.errands.job, "and it ends", busy)

-- An errand under way is left, and a lesson overdue is no reason to go.
local m = fresh(2)
m.job = { entry = 5, name = "A Trainer", wanted = { train = "trip" }, since = 1, trip = { at = 1, level = 10 } }
m.npcs[5] = { entry = 5, map = 0, x = -10700, y = 1300, z = 35, teaches = true, met = true }
for t = 4, 200 do errands.sell(obs(t), {}, 150) end
expect(#sold == 2 and not memory.errands.job and not string.find(table.concat(said, "|"), "training trip set out", 1, true), "a trip under way is left, none is begun", table.concat(said, " | "))

-- Spare quest items (two of 14 places free, 14 stacks): six places as before, or as many as are asked for.
do
  local plain = wb.item
  wb.item = function(e) return { class = 12, subclass = 0, sell_price = 92, buy_price = 370, quality = 1, inventory_type = 0, required_level = 0, name = "Paw" } end
  local function left(places)
    fresh(14)
    for t = 4, 400 do errands.sell(obs(t), {}, 150, places) end
    return 16 - #bags
  end
  expect(left(nil) == 6, "spare quest items: until six are free", left(nil))
  expect(left(9) == 9, "nine asked for: until nine are", left(9))
  expect(left(3) == 6, "fewer asked for: six all the same", left(3))
  wb.item = plain
end

-- And a while later all is as before.
m = fresh(1)
errands.sell(obs(4), {}, 150)
m.job = nil
expect(errands.needs(obs(40), {}).sell == nil, "ten seconds on: the usual marks again", tostring(errands.needs(obs(40), {}).sell))
m.room = "x"
expect(pcall(errands.needs, obs(44), {}), "a memory of another shape: no error")
if bad > 0 then error(bad .. " wrong") end
