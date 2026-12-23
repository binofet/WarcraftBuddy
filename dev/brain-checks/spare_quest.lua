-- Quest items no quest in the log asks for are sold with the junk (Dunfay,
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
local function obs(t, quests)
  return { map = 1, x = -2400, y = -1900, z = 93, tick = t, level = 23, class = 5, objects = {}, items = items,
           units = { { guid = VG, entry = 3076, distance = 2, x = -2401, y = -1900, z = 93, npc_flags = 128 } },
           quests = quests or {}, errands = {}, money = 2000, free_slots = 0,
           health = 100, max_health = 100, power = 100, max_power = 100 }
end
-- What life.lua passes: every quest item in the bags, and every objective.
local function keep(o)
  local k = {}
  for _, item in ipairs(o.items) do if F[item.entry].class == 12 then k[item.entry] = true end end
  return k
end
local function visit(quests)
  sold = {}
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

items = { it("paw1", 5134, 5, 19, 3), it("shard1", 5075, 10, 20, 2), it("scale", 5125, 1, 20, 4),
          it("tail", 5470, 1, 21, 1), it("hoof", 5099, 1, 22, 4), it("soul", 6265, 1, 22, 5),
          it("shirt", 5107, 1, 19, 2), it("juice", 1205, 19, 255, 28), it("paw2", 5134, 5, 255, 30),
          it("shard2", 5075, 10, 255, 33) }
visit()
expect(sold.paw1 and sold.paw2, "Small Furry Paws no quest asks for: sold")
expect(sold.shard1 and sold.shard2, "Blood Shards no quest asks for: sold")
expect(sold.scale and sold.tail, "the grey and the meat: sold, as before")
expect(not sold.hoof and not sold.soul, "quest items no trader buys: kept")
expect(not sold.shirt and not sold.juice, "the shirt and the drink: kept")
local told = 0
for _, t in ipairs(said) do if t:find("selling quest item", 1, true) and t:find("item 5134", 1, true) then told = told + 1 end end
expect(told == 2, "each paw stack sold is said in the log")

items = { it("paw3", 5134, 5, 19, 3), it("shard3", 5075, 10, 20, 2) }
visit({ { id = 1, objectives = { { kind = "item", id = 5134, have = 5, need = 8, done = false } } } })
expect(not sold.paw3, "paws a quest in the log asks for: kept")
expect(sold.shard3, "beside them, the shards: sold")
if bad > 0 then error("failed: " .. bad) end
