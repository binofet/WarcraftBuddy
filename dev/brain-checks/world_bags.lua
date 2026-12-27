-- With four bags on, a bigger one is kept, hung up in the place of the smallest and bought where we
-- trade anyway; and traders beside one whose way is too long are not tried one after the other
-- (world/errands.lua; hw, 26 Dec: pouches of six at 24 to 37, 58 selling trips in an hour).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = (loadfile(BRAINS .. "/world/" .. n .. ".lua") or assert(loadfile(BRAINS .. "/" .. n .. ".lua")))() end
  return inc[n]
end
memory = {}
local POUCH, SATCHEL, HEAVY, HUGE, ODD = 4496, 4498, 4497, 4499, 99
local PRICE = { [POUCH] = 500, [SATCHEL] = 2500, [HEAVY] = 20000, [HUGE] = 100000, [ODD] = 10 }      -- (published)
local said, put, bought, sold, items, wares = {}, {}, {}, {}, {}, {}
local G = "F130000000000099"
local route
wb = setmetatable({ log = function(t) said[#said + 1] = t end, name = "Dungor", items = function() return items end,
  item = function(e) if PRICE[e] then return { class = 1, subclass = 0, inventory_type = 18, name = "bag " .. e, sell_price = PRICE[e] / 4, buy_price = PRICE[e], required_level = 0, item_level = 5 } end end,
  equip = function(g, slot) put[#put + 1] = g .. ":" .. tostring(slot) return true end,
  vendor = function() return true end, vendor_items = function() return { npc = G, items = wares } end, buy = function(e) bought[#bought + 1] = e return true end,
  sell = function(g) sold[#sold + 1] = g return true end, path = function() return route end, move_to = function() return true end },
  { __index = function() return function() end end })
local errands = include("errands")
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local function bag(e, where, slot, g) return { guid = g, entry = e, name = g, inventory_type = 18, bag = where, slot = slot, count = 1, sell_price = PRICE[e] / 4, quality = 1, worn = false } end
local function on(a, b, c, d)
  items = {}
  for i, e in ipairs({ a, b, c, d }) do if e then items[#items + 1] = bag(e, 255, 18 + i, "w" .. 18 + i) end end
end
local function obs(t, money, more)
  local o = { map = 1, x = 0, y = 0, z = 10, tick = t, time = t / 4, level = 32, class = 1, race = 2, money = money or 30000, objects = {}, items = items, units = {}, quests = {}, errands = {},
              party = {}, auras = {}, free_slots = 5, health = 100, max_health = 100, power = 0, max_power = 100, power_type = 1 }
  for k, v in pairs(more or {}) do o[k] = v end
  return o
end
local function junk() return errands.junk(obs(1), items[#items], {}) end

on(POUCH, POUCH, SATCHEL, POUCH)
items[5] = bag(SATCHEL, 255, 23, "loose")
expect(junk() == false, "a bag bigger than one that is on: not sold", junk())
items[5] = bag(POUCH, 255, 23, "loose")
expect(junk() == true, "no bigger than any: sold", junk())
items[5] = bag(ODD, 255, 23, "loose")
expect(junk() == true, "of a size we do not know: sold as before", junk())

-- Hung up in the place of the smallest.
local function wear(t) put, said = {}, {} errands.step(obs(t), {}, 100) return table.concat(put, " ") end
memory = {}
on(SATCHEL, POUCH, SATCHEL, SATCHEL)
items[5] = bag(HEAVY, 255, 23, "heavy")
errands.see(obs(1))
expect(wear(2) == "heavy:20", "the bigger one in the place of the pouch", table.concat(put, " "))
expect(wear(12) == "", "asked once", table.concat(put, " "))
memory.rebagged = 7
expect(wear(20) == "heavy:20", "memory of another shape: no error", table.concat(put, " "))
on(SATCHEL, POUCH, SATCHEL)
items[4] = bag(HEAVY, 255, 23, "heavy")
memory = {}
errands.see(obs(1))
expect(wear(2) == "heavy:nil", "a place free: there, as before", table.concat(put, " "))

-- What is bought.
local function shop(money, list)
  memory = {}
  errands.see(obs(1))
  local npc = { entry = 7, map = 1, x = 1, y = 0, z = 10, sells = true, met = true }
  wares = {}
  for _, e in ipairs(list) do wares[#wares + 1] = { entry = e, price = PRICE[e] } end
  errands.take_stock(obs(2, money), npc, { items = wares })
  local it = errands.offer(obs(2, money), npc, "bag")
  return it and it.entry, npc
end
on(POUCH, POUCH, POUCH, POUCH)
expect(shop(32361, { POUCH, SATCHEL, HEAVY, HUGE }) == HEAVY, "the biggest the purse can pay", shop(32361, { POUCH, SATCHEL, HEAVY, HUGE }))
expect(shop(9000, { POUCH, SATCHEL, HEAVY }) == SATCHEL, "with 90 silver the satchel", shop(9000, { POUCH, SATCHEL, HEAVY }))
expect(shop(32361, { POUCH }) == nil, "none that is bigger: nothing", shop(32361, { POUCH }))
on(POUCH, POUCH, POUCH)
expect(shop(32361, { POUCH, SATCHEL }) == POUCH, "a place still free: the cheapest, as before", shop(32361, { POUCH, SATCHEL }))

-- Two traders side by side on a mesa, 700 yards off and 2,300 on foot; a third at its foot.
on(POUCH, POUCH, POUCH, POUCH)
memory, said, route = {}, {}, { length = 2300, points = { { 0, 0, 10 }, { 700, 0, 100 } } }
errands.see(obs(1))
local m = memory.errands
local function trader(e, x, z, more)
  local n = { entry = e, map = 1, x = x, y = 0, z = z, sells = true, met = true, stock = {}, shelf = 32 }
  for k, v in pairs(more or {}) do n[k] = v end
  m.npcs[e] = n
end
m.npcs, m.cool = {}, {}
trader(1, 700, 100) trader(2, 740, 101) trader(3, 760, 10) trader(4, 745, 100, { teaches = true })
m.job = { entry = 1, name = "Starn", wanted = { sell = "strong" }, since = 1 }
errands.step(obs(2), {}, 100)
expect(said[1] and said[1]:find("dropped: 2300 yards on foot", 1, true), "too far on foot: dropped", said[1])
expect(m.cool[2] and m.cool[2] > 1000, "the trader beside it is not tried after it", m.cool[2])
expect(not m.cool[3], "one at the foot of the mesa is judged for itself", m.cool[3])
expect(not m.cool[4], "a teacher is worth a longer way: judged for itself", m.cool[4])
if bad > 0 then error(bad .. " wrong") end
