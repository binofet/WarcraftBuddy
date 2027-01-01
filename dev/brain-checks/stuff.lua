-- Materials by post (Malfurion, 27 Dec): a jeweler without copper orders bars of a miner who holds some, a scribe without
-- pigment the plants an artisan has too many of. Orders, parcels and payment are supply.lua's.
local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local BAR, WIRE, RING, INK, PIGMENT, LEAF, HIGH = 2840, 20816, 25438, 37101, 39151, 765, 3818
local ITEMS = { [BAR] = { class = 7, subclass = 7, sell_price = 10, buy_price = 40 }, [WIRE] = { class = 7, sell_price = 25, buy_price = 100 }, [RING] = { class = 4, sell_price = 60 },
  [INK] = { class = 7, sell_price = 30 }, [PIGMENT] = { class = 7, sell_price = 20, buy_price = 80 }, [LEAF] = { class = 7, subclass = 9, sell_price = 10, buy_price = 40, item_level = 5 },
  [HIGH] = { class = 7, subclass = 9, sell_price = 90, buy_price = 360, item_level = 40 } }
local boards, told, logs = {}, {}, {}
-- One character: its own brain, memory and bags; the boards and the whispers are everybody's.
local function character(name, own)
  local c = { name = name, memory = {}, inc = {}, kept = {}, held = own.held or {}, out = {} }
  c.wb = setmetatable({ name = name, log = function(t) logs[#logs + 1] = name .. ": " .. t end, item = function(e) return ITEMS[e] end, item_name = function(e) return "item " .. e end,
    items = function() return c.held end, skills = function() return own.skills or {} end, recipes = function() return own.recipes or {} end, spell_count = function() return 3 end,
    spellbook = function() return own.breaks and { { id = own.breaks } } or {} end, spell = function(id) return { effects = { id == 51005 and 158 or 24 } } end,
    sellers = function() return {} end, kept = function() return c.kept end, keep = function(k) c.kept = k end, split = function() end,
    post = function(b, t) boards[b] = boards[b] or {} boards[b][name] = t return true end,
    posters = function(b) local l = {} for n in pairs(boards[b] or {}) do l[#l + 1] = n end return l end, posted = function(b, n) return boards[b] and boards[b][n] end,
    tell = function(to, text) told[#told + 1] = { to = to, from = name, text = text } end }, { __index = function() return function() end end })
  function c.run(f)
    wb, memory = c.wb, c.memory
    include = function(n)
      if c.inc[n] == nil then c.inc[n] = (loadfile(BRAINS .. "/world/" .. n .. ".lua") or assert(loadfile(BRAINS .. "/" .. n .. ".lua")))() end
      return c.inc[n]
    end
    local r = f() c.memory = memory return r
  end
  function c.step(t, o)
    return c.run(function()
      return include("stuff").step({ tick = t * 4, time = t, race = 11, level = 23, money = 9000, free_slots = 9, guid = own.guid, map = 530, x = 0, y = 0, z = 0,
        units = {}, party = {}, objects = {}, quests = {} }, function() return "going" end, o or {})
    end)
  end
  return c
end
local function pass(all) for _, w in ipairs(told) do for _, c in ipairs(all) do if string.lower(c.name) == w.to then c.run(function() include("supply").heard(w.from, w.text) end) end end end end
local function item(e, n) return { guid = "g" .. e .. n, entry = e, count = n, quality = 1 } end
local WIRES = { spell = 25255, name = "Wire", skill = 755, colour = "orange", makes = WIRE, reagents = { { item = BAR, count = 2 } } }
local RINGS = { spell = 25493, name = "Ring", skill = 755, colour = "orange", makes = RING, reagents = { { item = WIRE, count = 2 } } }

local miner = character("Digger", { guid = "0a", held = { item(BAR, 7), item(BAR, 6) } })
local jeweler = character("Jelsyn", { guid = "0b", skills = { { id = 755, value = 1, max = 75 } }, recipes = { WIRES, RINGS } })
miner.step(1000, { stock = { [BAR] = true } })
local up = boards.stuff2840alliance and boards.stuff2840alliance.Digger
expect(up and up.stock == 13 and up.price == 25 and up.lot == 3, "13 bars on their own board, half way between the vendor's two prices, three at least", up and up.price)
local cost = 0
jeweler.step(1010, { money = 260, spent = function(c) cost = cost + c end })
expect(told[1] and told[1].to == "digger" and told[1].text == "supply:order 2840 8 25 0b" and cost == 0, "the jeweler orders for whole rings what the money bears: eight bars", told[1] and told[1].text)
pass({ miner }) local yes = told[2]
expect(yes and yes.to == "jelsyn" and yes.text == "supply:yes 2840 8 0a", "taken", yes and yes.text)
told = { yes } pass({ jeweler })
expect(jeweler.memory.supply.orders[1].stage == "agreed" and miner.memory.supply.jobs[1].count == 8, "agreed on both sides", "")
expect(jeweler.run(function() return include("supply").ours({ cod = 200, sender = "0a", items = { { entry = BAR, count = 8 } } }) end) ~= nil, "and the parcel is known as ours", "")
expect(boards.stuff2840alliance.Digger.stock == 5, "and the board says at once what is left", boards.stuff2840alliance.Digger.stock)
jeweler.run(function() include("supply").taken({ time = 1200 }, { cod = 200, sender = "0a", items = { { entry = BAR, count = 8 } } }) end)
jeweler.step(1250, { money = 0, spent = function(c) cost = cost + c end })
expect(cost == 200 and #jeweler.memory.supply.orders == 0, "paid for when the parcel is taken", cost)
jeweler.memory.supply.orders[1] = { kind = "stuff", entry = BAR, count = 8, price = 25, seller = "digger", at = 1250, stage = "agreed" }
told = {} jeweler.step(1300, { money = 260 })
expect(#told == 0, "no second order for the same thing", told[1] and told[1].text)
miner.step(1320, { stock = { [BAR] = true } })
expect(boards.stuff2840alliance.Digger.stock == 5, "five bars left on the board", boards.stuff2840alliance.Digger.stock)
miner.step(2000, { stock = {} })
expect(boards.stuff2840alliance.Digger == nil, "nothing to part with: taken down", "")

-- Six miners as cheap: twelve buyers do not all go to one.
boards, told = { stuff2840alliance = {} }, {}
for i = 1, 6 do boards.stuff2840alliance["M" .. i] = { at = 2400, price = 25, stock = 20, lot = 3 } end
for i = 1, 12 do
  character("B" .. i, { guid = "1" .. i, skills = { { id = 755, value = 1, max = 75 } }, recipes = { WIRES, RINGS } }).step(2500, { money = 260 })
end
local to, kinds = {}, 0
for _, w in ipairs(told) do if not to[w.to] then to[w.to], kinds = true, kinds + 1 end end
expect(#told == 12 and kinds >= 3, "spread over several sellers", kinds)

told, boards = {}, {}
boards.sellers = { Gildan = { side = "alliance", at = 3000, goods = { { entry = HIGH, price = 200, stock = 40, lot = 1 }, { entry = LEAF, price = 25, stock = 30, lot = 3 } } } }
ITEMS[2452] = { class = 7, subclass = 9, sell_price = 15, buy_price = 60, item_level = 15 }
boards.sellers.Gildan.goods[3] = { entry = 2452, price = 10, stock = 30, lot = 1 }
local scribe = character("Quill", { guid = "0c", skills = { { id = 773, value = 1, max = 75 } }, breaks = 51005,
  recipes = { { spell = 52738, name = "Ink", skill = 773, colour = "orange", makes = INK, reagents = { { item = PIGMENT, count = 1 } } } } })
scribe.step(3010, { money = 420 })
expect(told[1] and told[1].text == "supply:order 765 15 25 0c", "a scribe: the plant it has the skill for, in fives", told[1] and told[1].text)
told = {} scribe.memory = { supply = { orders = {}, jobs = {}, refused = { gildan765 = 9000 } } }
scribe.step(3200, { money = 0 })
expect(#told == 0, "no money: no order; an old store filled in", told[1] and told[1].text)
scribe.step(3400, { money = 420 })
expect(#told == 0, "one who said no is not asked again; the high plant is too dear", told[1] and told[1].text)
-- Plants of one of us who gathers them: no artisan's shop names them, the board of plants does.
boards, told = {}, {}
local picker = character("Fern", { guid = "0e", held = { item(LEAF, 12), item(BAR, 9) } })
picker.step(4000, { stock = { [LEAF] = true, [BAR] = true } })
local herbs = boards.stuffherbsalliance and boards.stuffherbsalliance.Fern
expect(herbs and #herbs.kinds == 1 and herbs.kinds[1] == LEAF, "the plants to be had stand on one board, the bars do not", herbs and #herbs.kinds)
local scribe2 = character("Nib", { guid = "0f", skills = { { id = 773, value = 1, max = 75 } }, breaks = 51005,
  recipes = { { spell = 52738, name = "Ink", skill = 773, colour = "orange", makes = INK, reagents = { { item = PIGMENT, count = 1 } } } } })
scribe2.step(4010, { money = 420 })
expect(told[1] and told[1].to == "fern" and told[1].text == "supply:order 765 10 25 0f", "and a scribe orders them in fives", told[1] and told[1].text)
picker.step(4700, { stock = { [BAR] = true } })
expect(boards.stuffherbsalliance.Fern == nil, "none left: taken down", "")
-- What an alchemist keeps of a plant its recipes ask for: a stack of the brew; the rest is offered.
local brewer = character("Gilfay", { guid = "0d", held = { item(LEAF, 20), item(LEAF, 15), item(LEAF, 16) },
  recipes = { { spell = 1, name = "Brew", skill = 171, colour = "grey", reagents = { { item = LEAF, count = 2 } } } } })
boards = {}
brewer.run(function()
  include("artisan_work").WANTED = {}
  include("supply").shop({ time = 5000, race = 11, guid = "0d" }, { made = {}, grows = {} })
end)
local shop = boards.sellers and boards.sellers.Gilfay
expect(shop and #shop.goods == 1 and shop.goods[1].stock == 11, "51 of a plant, 40 kept: eleven offered", shop and shop.goods[1] and shop.goods[1].stock)
if bad > 0 then error("failed: " .. bad) end
