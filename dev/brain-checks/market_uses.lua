-- The auction house's customer buys what it has a use for (uses.lua): what quests ask for, what recipes need, food, bags;
-- never above what it is worth to it, and one lot an hour.
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local ITEMS = {
  [100] = { name = "Burning Charm", class = 0, sell_price = 175, buy_price = 700 },
  [200] = { name = "Copper Ore", class = 7, sell_price = 5, buy_price = 20 },
  [201] = { name = "Copper Bar", class = 7, sell_price = 40, buy_price = 160 },
  [300] = { name = "Silk Cloth", class = 7, sell_price = 150, buy_price = 600 },
  [400] = { name = "Roast", class = 0, subclass = 5, sell_price = 20, buy_price = 400, use_spell = 900, item_level = 25, required_level = 20 },
  [500] = { name = "Small Silk Pack", class = 1, subclass = 0, sell_price = 2000, buy_price = 8000 },
  [13446] = { name = "Major Healing Potion", class = 0, sell_price = 250, buy_price = 1000 },
}
local clock, id, house, asked, said, errands_list, bids = 1000, 0, {}, {}, {}, {}, {}
local function errand(stage) id = id + 1 errands_list[#errands_list + 1] = { id = id, stage = stage or "done", code = 0, arg = 0 } return true, id end
local page, recipes, kept = {}, {}, {}
wb = setmetatable({
  name = "Buyer", log = function(t) said[#said + 1] = t end, items = function() return {} end,
  item = function(i) return ITEMS[i] end, item_name = function(i) return ITEMS[i] and ITEMS[i].name end,
  sellers = function() return {} end, recipes = function() return recipes end,
  spell = function(i) return i == 900 and { auras = { 84, 0, 0 }, points = { 40, 0, 0 } } or nil end,
  kept = function() return kept end, keep = function(k) kept = k end, services = function() return {} end,
  auction_search = function(_, q)
    asked[#asked + 1] = q.name or ("class " .. tostring(q.class))
    page = {}
    for _, l in ipairs(house) do
      local f = ITEMS[l.entry]
      if (not q.name or string.find(f.name, q.name, 1, true)) and (not q.class or f.class == q.class) then page[#page + 1] = l end
    end
    for _, l in ipairs(page) do l.total = #page end
    return errand()
  end,
  auctions = function() return page end,
  auction_bid = function(_, which, copper) bids[#bids + 1] = { id = which, copper = copper } return errand() end,
}, { __index = function() return none end })
local loaded = {}
local function fresh()
  loaded, memory, asked, said, bids, errands_list, kept = {}, {}, {}, {}, {}, {}, {}
  include = function(n)
    if loaded[n] == nil then loaded[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua") or loadfile(BRAINS .. "/world/" .. n .. ".lua"))() end
    return loaded[n]
  end
end
local quests = {}
local function obs()
  return { guid = "me", tick = clock * 4, time = clock, race = 1, class = 1, level = 30, map = 0, x = 0, y = 0, z = 0, money = 20000, power_type = 1,
           free_slots = 10, quests = quests, errands = errands_list, objects = {}, items = {},
           units = { { guid = "keeper", npc_flags = 0x200000, distance = 3, hostile = false } } }
end
local function visit(n, extra)
  for _ = 1, n do
    clock = clock + 1
    local o = obs()
    include("market").buy(o, { mana = 0, heal = 0, share = 0.2, keep = 0, uses = function() return include("uses").list(o, extra) end }, function() return "going" end)
  end
end
local function lot(i, entry, count, buyout) return { id = i, entry = entry, count = count, buyout = buyout, owner = "x", bid = 0, start_bid = 1 } end

fresh()
house = { lot(1, 300, 5, 100), lot(2, 100, 1, 740) }
visit(30)
expect(#bids == 0 and #asked == 0, "nothing we have a use for: nothing asked, nothing bought", #asked)

quests = { { id = 1, complete = false, objectives = { { kind = "item", id = 100, have = 0, need = 3 }, { kind = "creature", id = 300, have = 0, need = 3 } } } }
fresh()
visit(30)
expect(#bids == 1 and bids[1].id == 2 and bids[1].copper == 740, "what a quest asks for is bought", #bids)
expect(#asked == 1, "one search, and a creature's number is not taken for a thing", #asked)
visit(1500)
expect(#bids == 1, "one lot an hour, and none while it is on its way", #bids)
expect(memory.supply.bought[1].kind == "quest 100" and memory.supply.bought[1].entry == 100, "and it is waited for by its use", memory.supply.bought[1].kind)

fresh()
house = { lot(2, 100, 1, 4001) }
visit(30)
expect(#bids == 0 and string.find(table.concat(said, "\n"), "nearest 1 Burning Charm for 4001c, worth 4000c", 1, true), "never more than a fifth of the purse, and the log says how near it was", said[#said])

quests[1].complete = true
fresh()
visit(30)
expect(#asked == 0, "nothing for a quest that is done", #asked)
quests = {}

recipes = { { spell = 2657, makes = 201, reagents = { { item = 200, count = 1 } } } }
fresh()
house = { lot(3, 200, 10, 410), lot(4, 200, 10, 390), lot(5, 300, 10, 10) }
visit(30)
expect(#bids == 1 and bids[1].id == 4, "ore for whoever can smelt it, up to what the bars bring", bids[1] and bids[1].id)
fresh()
memory.supply = { asks = { ["201"] = { p = 100 } }, orders = {}, jobs = {}, asked = {}, refused = {} }        -- an old store, without the fields added since
house = { lot(3, 200, 10, 940) }
visit(30)
expect(#bids == 1, "bars that sold for more make the ore worth more", said[#said])
recipes = {}

-- An alchemist at work: the one plant its stock still lacks, for what the potion brings less the rest.
do
  ITEMS[118] = { name = "Minor Healing Potion", class = 0, sell_price = 5, buy_price = 20 }
  ITEMS[2447] = { name = "Peacebloom", class = 7, sell_price = 10, buy_price = 40 }
  recipes = { { spell = 2330, makes = 118, reagents = { { item = 2447, count = 2 } } } }
  fresh()
  memory.artisan = { on = true, made = {} }
  house = { lot(6, 2447, 20, 700), lot(7, 2447, 20, 200) }
  visit(30)
  expect(#bids == 1 and bids[1].id == 7, "a plant the stock lacks, up to what the potion brings", bids[1] and bids[1].id or said[#said])
  fresh()
  memory.artisan = { on = true, made = { [118] = 10 } }
  wb.items = function() return { { guid = "p", entry = 118, count = 10 } } end
  visit(30)
  expect(#bids == 0, "none once the stock is full", #bids)
  wb.items, recipes = function() return {} end, {}
end

-- What a reload takes away is only the visit under way.
quests = { { id = 1, objectives = { { kind = "item", id = 100, have = 0, need = 1 } } } }
fresh()
house = { lot(2, 100, 1, 740) }
visit(1)
expect(memory.supply.purchase and memory.supply.purchase.kind == "use", "a visit under way", memory.supply.purchase and memory.supply.purchase.kind)
local function plain(t, seen) for _, v in pairs(t) do if type(v) == "function" or type(v) == "table" and not plain(v) then return false end end return true end
expect(plain(memory.supply), "no function is left in memory")
loaded = {}
visit(100)
expect(#bids == 1, "cut in two by a reload, it starts anew", #bids)
quests = {}

-- Food, drink, ammunition, bags: errands' own needs, at the rate of the vendors we have met.
do
  fresh()
  wb.spell_count, wb.spellbook = function() return 0 end, function() return {} end
  wb.played = none
  local errands = include("world/errands")
  local function key(list, k) for _, u in ipairs(list) do if u.key == k then return u end end end
  local o = obs()
  o.items = {}
  expect(key(errands.uses(o), "food") == nil, "food: no vendor's price seen, no measure")
  memory.errands = memory.errands or {}
  local st = memory.errands
  st.npcs = st.npcs or {}
  st.npcs[7] = { met = true, tiers = { food = { { entry = 400, price = 400, stack = 5 } } } }
  local u = key(errands.uses(o), "food")
  local each, n = 0, 0
  if u then each, n = u.worth(400) end
  expect(u and math.abs(each - 80) < 0.01 and n == 6, "food: worth what the vendor asks for as much, six of it", tostring(each) .. " " .. tostring(n))
  local b = key(errands.uses(o), "bag")
  local price, one = 0, 0
  if b then price, one = b.worth(4245) end
  ITEMS[4245] = ITEMS[500]
  if b then price, one = b.worth(4245) end
  expect(b and price == 8000 and one == 1 and b.worth(300) == nil, "a bag while a place for one is free", price)
  st.npcs[8] = { met = true }
  st.npcs[9] = { met = true, tiers = {}, stock = {} }
  expect(pcall(errands.uses, o), "an old note of a vendor, with nothing of its wares, is passed over")
end

if bad > 0 then error(bad .. " wrong") end
