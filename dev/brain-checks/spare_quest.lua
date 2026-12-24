-- Quest items no quest in the log asks for are sold when the bags are full (Dunfay,
-- priest 23, 23 Dec: 40 Small Furry Paws and 90 Blood Shards, 17 of 24 slots,
-- and a walk to a trader every minute or two that sold one new grey). One a
-- quest asks for stays, as do quest items no trader buys. Facts are the
-- server's own (item_template).
local inc = {}
function include(n)
  if inc[n] == nil then
    local f = loadfile(BRAINS .. "/world/" .. n .. ".lua") or assert(loadfile(BRAINS .. "/" .. n .. ".lua"))
    inc[n] = f()
  end
  return inc[n]
end
memory = {}
local F = {
  [5134] = { class = 12, quality = 1, sell_price = 92 },   -- Small Furry Paw
  [5075] = { class = 12, quality = 1, sell_price = 25 },   -- Blood Shard
  [5125] = { class = 15, quality = 0, sell_price = 155 },  -- Charged Scale
  [5470] = { class = 7, quality = 1, sell_price = 28 },    -- Thunder Lizard Tail
  [5099] = { class = 12, quality = 1, sell_price = 0 },    -- Hoof of Lakota'mani
  [6265] = { class = 12, quality = 1, sell_price = 0 },    -- Soul Shard
  [5107] = { class = 4, quality = 1, sell_price = 139, inventory_type = 4 },  -- Deckhand's Shirt
  [2447] = { class = 7, subclass = 9, quality = 1, sell_price = 10 },          -- Peacebloom
  [1205] = { class = 0, quality = 1, sell_price = 25, use_spell = 432 },      -- Melon Juice
}
local VG = "F130000ABC000001"
local items, sold, said = {}, {}, {}
wb = setmetatable({ log = function(t) said[#said + 1] = t end, name = "Dunfay",
  item = function(e) return F[e] end, vendor_items = function() return { npc = VG, items = {} } end,
  vendor = function() return true end, creature_name = function() return "Gahroot" end,
  sell = function(g)
    sold[g] = true
    for i, it in ipairs(items) do if it.guid == g then table.remove(items, i) break end end
    return true
  end,
  spell = function(id) if id == 432 then return { auras = { 85 } } end end },
  { __index = function() return function() end end })
local errands = include("errands")

local bad = 0
local function expect(ok, what) print(ok and "ok" or "WRONG", what) if not ok then bad = bad + 1 end end
local function it(g, e, n, bag, slot)
  local f = F[e]
  return { guid = g, entry = e, count = n, bag = bag, slot = slot, worn = false, quality = f.quality,
           sell_price = f.sell_price, inventory_type = f.inventory_type }
end
local free0 = 0
local function obs(t, quests)
  local n = 0
  for _ in pairs(sold) do n = n + 1 end
  return { map = 1, x = -2400, y = -1900, z = 93, tick = t, level = 23, class = 5, objects = {}, items = items,
           units = { { guid = VG, entry = 3076, distance = 2, x = -2401, y = -1900, z = 93, npc_flags = 128 } },
           quests = quests or {}, errands = {}, money = 2000, free_slots = free0 + n,
           health = 100, max_health = 100, power = 100, max_power = 100 }
end
-- What life.lua passes: every quest item in the bags, and every objective.
local function keep(o)
  local k = {}
  for _, item in ipairs(o.items) do if F[item.entry].class == 12 then k[item.entry] = true end end
  return k
end
local function visit(quests, free)
  sold, free0 = {}, free or 0
  errands.see(obs(1, quests))
  local m = memory.errands
  m.npcs[3076] = { entry = 3076, map = 1, x = -2401, y = -1900, z = 93, sells = true, met = true }
  m.cool = {}
  m.job = { entry = 3076, name = "Gahroot", wanted = { sell = "urgent" }, since = 1 }
  for t = 2, 400 do
    local o = obs(t, quests)
    errands.step(o, keep(o), 900)
    if not m.job then return end
  end
end

-- Full bags: the grey and the meat, then the cheapest spare quest stacks
-- until six slots are free; the dearest stay.
items = { it("shard1", 5075, 10, 20, 2), it("scale", 5125, 1, 20, 4), it("tail", 5470, 1, 21, 1),
          it("paw1", 5134, 5, 19, 3), it("hoof", 5099, 1, 22, 4), it("soul", 6265, 1, 22, 5),
          it("shirt", 5107, 1, 19, 2), it("juice", 1205, 19, 255, 28), it("paw2", 5134, 2, 255, 30),
          it("shard2", 5075, 4, 255, 33), it("shard3", 5075, 6, 255, 34), it("paw3", 5134, 4, 255, 35) }
visit(nil, 0)
expect(sold.scale and sold.tail, "the grey and the meat: sold, as before")
-- Worth: shard2 100, shard3 150, paw2 184, shard1 250, paw3 368, paw1 460.
expect(sold.shard2 and sold.shard3 and sold.paw2 and sold.shard1, "bags full: the four cheapest quest stacks sold")
expect(not sold.paw3 and not sold.paw1, "six slots free: the dearest quest stacks kept")
expect(not sold.hoof and not sold.soul, "quest items no trader buys: kept")
expect(not sold.shirt and not sold.juice, "the shirt and the drink: kept")
local told = 0
for _, t in ipairs(said) do if t:find("selling quest item", 1, true) then told = told + 1 end end
expect(told == 4, "each quest stack sold is said in the log")

-- Room in the bags: quest items stay, the grey goes.
items = { it("paw4", 5134, 5, 19, 3), it("shard4", 5075, 10, 20, 2), it("scale2", 5125, 1, 20, 4) }
visit(nil, 3)
expect(sold.scale2 and not sold.paw4 and not sold.shard4, "three slots free: the grey sold, quest items kept")

items = { it("paw5", 5134, 5, 19, 3), it("shard5", 5075, 10, 20, 2) }
visit({ { id = 1, objectives = { { kind = "item", id = 5134, have = 5, need = 8, done = false } } } }, 0)
expect(not sold.paw5, "paws a quest in the log asks for: kept")
expect(sold.shard5, "beside them, the shards: sold")
-- An artisan's herbs stay (memory.artisan.keep, from artisan.keeps), until the bags are all but full.
local function herbs(free, on)
  items = { it("h", 2447, 20, 0, 25), it("t", 5470, 2, 0, 26) }
  memory.artisan = { on = on, keep = { [2447] = true } }
  visit({}, free)
  return sold.h, sold.t
end
local h, t = herbs(12, true)
expect(not h and t, "an artisan's herbs are not sold, other goods are")
h = herbs(0, true)
expect(h, "with the bags full they go")
h = herbs(12, nil)
expect(h, "and from one switched off")
memory.artisan = nil

if bad > 0 then error("failed: " .. bad) end
