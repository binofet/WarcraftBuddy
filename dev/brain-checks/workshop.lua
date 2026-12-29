-- Any craft by one code (Malfurion, 27 Dec; the owner: "the entire profession set covered"): who has a place free takes up
-- the one that fits and that few have, learns what its teacher has, and makes what teaches it something of what it holds.
local inc = {}
function include(n)
  if inc[n] == nil then
    local f = loadfile(BRAINS .. "/world/" .. n .. ".lua") or assert(loadfile(BRAINS .. "/" .. n .. ".lua"))
    inc[n] = f()
  end
  return inc[n]
end
memory = {}
local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local logs, kept, skills, recipes, held, boards, casts, bought, learnt, looted, presses = {}, {}, {}, {}, {}, {}, {}, {}, {}, {}, {}
local LINEN, BOLT, SHIRT, THREAD, COPPER, DAGGER, HERB = 2589, 2996, 4344, 2320, 2840, 7166, 765
local ITEMS = { [LINEN] = { class = 7, subclass = 5, sell_price = 13, buy_price = 55 }, [BOLT] = { class = 7, subclass = 5, sell_price = 40, buy_price = 160 },
  [SHIRT] = { class = 4, sell_price = 30 }, [THREAD] = { class = 7, subclass = 0, sell_price = 2, buy_price = 10 }, [COPPER] = { class = 7, subclass = 7, sell_price = 10, buy_price = 40 },
  [DAGGER] = { class = 2, sell_price = 60 }, [HERB] = { class = 7, subclass = 9, sell_price = 10 }, [5956] = { class = 2, buy_price = 18 }, [20815] = { buy_price = 800 }, [39505] = { buy_price = 1000 } }
local EFFECTS = { [2963] = { 24 }, [3915] = { 24 }, [8880] = { 24 }, [7418] = { 53 }, [51005] = { 158 }, [2020] = { 36, 44 }, [3911] = { 36, 44 } }
local WHERE = { { "Blacksmithing", 1 }, { "Tailoring", 2 }, { "Leatherworking", 3 }, { "Enchanting", 4 }, { "Engineering", 5 }, { "Alchemy", 6 }, { "Inscription", 7 } }
local TEACHERS, by = {}, {}
for _, w in ipairs(WHERE) do
  local t = { entry = w[2], x = -3000 - w[2], y = 0, z = 0, name = w[1] .. " Teacher", subname = w[1] .. " Trainer" }
  TEACHERS[#TEACHERS + 1], by[t.entry] = t, t
end
TEACHERS[#TEACHERS + 1] = { entry = 9, x = -50, y = 0, z = 0, name = "Master", subname = "Master Blacksmithing Trainer" } by[9] = TEACHERS[#TEACHERS]
local trainer, sellers = nil, {}
wb = setmetatable({ log = function(s) logs[#logs + 1] = s end, spell_count = function() return 5 end, spellbook = function() return { { id = 51005, name = "Milling" } } end,
  skills = function() return skills end, kept = function() return kept end, keep = function(k) kept = k end, items = function() return held end,
  recipes = function() return recipes end, spell = function(id) return { effects = EFFECTS[id] or {} } end,
  item = function(e) local f = ITEMS[e] return f end, item_name = function(e) return "item " .. e end,
  services = function() return TEACHERS end, sellers = function(e) return sellers[e] or {} end,
  creature = function(e) return by[e] and { subname = by[e].subname } end, creature_name = function(e) return by[e] and by[e].name end,
  post = function(b, t) boards[b] = (boards[b] or 0) + 1 return true end, posters = function(b) local l = {} for i = 1, boards[b] or 0 do l[i] = "x" .. i end return l end,
  cast = function(s, g) casts[#casts + 1] = { s, g } end, loot = function(g) looted[#looted + 1] = g end, map_kind = function() return "world" end,
  trainer_spells = function() return trainer end, learn = function(s) learnt[#learnt + 1] = s end },
  { __index = function() return function() end end })
local travel, trades, workshop = include("travel"), include("trades"), include("workshop")
inc.artisan_work = { in_form = function() return false end }
local how = "going"
travel.to = function() return how end
trades.picks, trades.free, trades.open = true, function() return true end, function() return true end
local function look(t, o)
  local r = { tick = t, time = t / 4, level = 37, race = 1, class = 5, money = 20000, free_slots = 28, items = held, units = {}, auras = {}, party = {}, objects = {},
              quests = {}, presses = presses, map = 0, x = 0, y = 0, z = 0 }
  for k, v in pairs(o or {}) do r[k] = v end
  return r
end
local function said(t) local n = 0 for _, l in ipairs(logs) do if l:find(t, 1, true) then n = n + 1 end end return n end
local function item(e, n, more) local i = { guid = "g" .. e, entry = e, count = n, quality = 1, bag = 0, slot = e } for k, v in pairs(more or {}) do i[k] = v end return i end

-- Taking one up.
skills = { { id = 393, value = 50, max = 75 }, { id = 129, value = 1, max = 75 } }
held = { item(7005, 1) }
boards.trade197alliance = 1
trades.step(look(40), 900)
local j = memory.trades.job
expect(j and j.entry == 3 and j.lesson == "*" and kept.trades.craft == 165, "a skinner with a place free: leatherworking, three thousand yards off, and kept", j and j.craft)
expect(boards.trade165alliance == 1, "it stands on the board of its side", boards.trade165alliance)
local crafts = {}
for _, w in ipairs({ 164, 165, 171, 197, 202, 333, 773 }) do crafts[#crafts + 1] = { line = w } end
local function pick(knows) local c = workshop.choose(look(1), crafts, function(_, far) return far and 3000 or nil end, knows, 6000) return c and c.line end
boards.trade197alliance = 0
expect(pick(function() return false end) == 197, "one has it: a priest sews", pick(function() return false end))
boards.trade197alliance = 3
local c = pick(function() return false end)
expect(c ~= 197 and c ~= 165, "three sew, and one works leather: one nobody has", c)
expect(pick(function(n) return n == "Mail" end) == 164, "who wears mail: a smith", "")

-- The teacher.
how = "there"
local me = { guid = "T", entry = 3, x = 0, y = 0, z = 0, distance = 2 }
trainer = { npc = "T", spells = { { spell = 100, cost = 50, state = "available", name = "A recipe" }, { spell = 2020, cost = 10, state = "available", name = "Apprentice" },
  { spell = 101, cost = 90000, state = "available" }, { spell = 102, cost = 5, state = "unavailable" } } }
for t = 41, 160 do trades.step(look(t, { units = { me } }), 900) if not memory.trades.job then break end end
expect(table.concat(learnt, " ") == "2020 100", "the rank first, then what the purse bears, once each", table.concat(learnt, " "))
expect(not memory.trades.job and said("2 lessons of Leatherworking for 60c") == 1, "and done", logs[#logs])

-- Back to him (Muradin's cases): at the cap with the next rank too high or too dear, once that has changed.
local function visits(what, spells, now, later)
  memory, learnt = { trades = { want = {}, keep = {}, later = {} } }, {}
  skills = { { id = 165, value = 75, max = 75 }, { id = 129, value = 1, max = 75 } }
  trainer.spells = spells
  local function go(from, o)
    local n, was = 0, nil
    o.units = { me }
    for t = from, from + 20000 do
      trades.step(look(t, o), 900)
      local j = memory.trades.job and memory.trades.job.line == 165 and memory.trades.job or nil
      if j and j ~= was then n = n + 1 end
      was = j
    end
    return n
  end
  local a, b = go(20000, now), 0
  if later.level then spells[1].state = "available" end
  b = go(60000, later)
  expect(a == 1 and b >= 1 and learnt[1] == 200, what, a .. " then " .. b .. ", " .. tostring(learnt[1]))
end
visits("the next rank asks for level 10: once now, again at 10", { { spell = 200, cost = 500, state = "unavailable", level = 10 } }, { level = 8 }, { level = 10 })
visits("too dear: once now, again with the money", { { spell = 200, cost = 5000, state = "available" } }, { money = 1000 }, {})
local asked, open = 0, false
wb.trainer = function() asked = asked + 1 trainer.spells = asked == 1 and { { spell = 2020, cost = 10, state = "available" }, { spell = 100, cost = 50, state = "unavailable" } } or
  { { spell = 2020, cost = 10, state = "known" }, { spell = 100, cost = 50, state = "available" } } end
memory, learnt = {}, {} skills = { { id = 393, value = 1, max = 75 } }
memory.trades = { want = {}, keep = {}, later = {}, job = { craft = "Leatherworking", lesson = "*", need = "learn", line = 165, entry = 3, at = { x = 0, y = 0, z = 0, map = 0 }, since = 90000 } }
for t = 90001, 90100 do trades.step(look(t, { units = { me } }), 900) end
expect(learnt[1] == 2020 and learnt[2] == 100, "what the rank opens is learnt in the same visit", table.concat(learnt, " "))
wb.trainer = nil

-- Making: a part first, then the piece; what teaches nothing is not made.
memory, casts, logs, how = {}, {}, {}, "going"
skills = { { id = 197, value = 1, max = 75 } }
recipes = { { spell = 2963, name = "Bolt", skill = 197, colour = "grey", makes = BOLT, reagents = { { item = LINEN, count = 2 } } },
            { spell = 3915, name = "Shirt", skill = 197, colour = "orange", makes = SHIRT, reagents = { { item = BOLT, count = 1 }, { item = THREAD, count = 1 } } } }
held = { item(LINEN, 4), item(THREAD, 1) }
expect(workshop.step(look(1000)) and casts[1][1] == 2963, "a shirt teaches us: the bolt for it first", casts[1] and casts[1][1])
expect(workshop.step(look(1004)) and #casts == 1, "one at a time", #casts)
held = { item(LINEN, 2), item(THREAD, 1), item(BOLT, 1) }
expect(workshop.step(look(1010)) and casts[2][1] == 3915, "then the shirt", casts[2] and casts[2][1])
held = { item(LINEN, 2), item(SHIRT, 1) }
expect(not workshop.step(look(1020)) and #casts == 2, "no thread: nothing more, and no bolts for their own sake", #casts)
expect(said("the first piece in Tailoring: Bolt") == 1 and said("craft: made 1 Shirt, Tailoring 1 of 75") == 1, "said", table.concat(logs, "; "))
expect(not workshop.lacks(look(1021), 5000), "thread nobody sells is not looked for", "")
sellers[THREAD] = { {} } held = { item(BOLT, 5) }
local l = workshop.lacks(look(1022), 5000)
expect(l and l.item == THREAD and l.count == 5, "thread a vendor has: for the five bolts we hold", l and l.count)
held = { item(THREAD, 1) } sellers[BOLT] = {}
local ROD = 6218
recipes[#recipes + 1] = { spell = 3915, name = "Runed Rod", skill = 197, colour = "orange", makes = ROD, reagents = { { item = COPPER, count = 1 } } }
held = { item(COPPER, 3), item(ROD, 1) } memory = {}
expect(not workshop.step(look(1050)), "a rod in the bags: no second one", casts[#casts][1])
recipes[#recipes] = nil held = {}
-- All of it from vendors: whole pieces for the money there is, and a tool before what waits for it.
sellers[LINEN], sellers[THREAD] = { {} }, { {} }
recipes = { { spell = 3915, name = "Wand", skill = 197, colour = "orange", makes = SHIRT, reagents = { { item = THREAD, count = 1 }, { item = LINEN, count = 1 } } } }
held, memory = {}, {}
l = workshop.lacks(look(1200), 200)
expect(l and l.item == THREAD and l.count == 3, "200 copper, 65 a piece: for three, not 74 of the first part", l and l.count)
expect(not workshop.lacks(look(1200), 60), "not enough for one: nothing", "")
sellers[COPPER] = { {} }
recipes[2] = { spell = 3916, name = "Runed Rod", skill = 197, colour = "yellow", makes = ROD, reagents = { { item = COPPER, count = 1 } } } EFFECTS[3916] = { 24 }
l = workshop.lacks(look(1400), 200)
expect(l and l.item == COPPER and l.count == 1, "the rod first, one", l and l.item)
-- At the vendor: a fifth of the purse, once an hour.
local paid, vendor = 0, { npc = "T", items = { { entry = COPPER, price = 40, stack = 1, name = "copper" }, { entry = THREAD, price = 10, stack = 1, name = "thread" }, { entry = LINEN, price = 55, stack = 1, name = "linen" } } }
wb.vendor_items = function() return vendor end
wb.buy = function(e, n) for _, i in ipairs(vendor.items) do if i.entry == e then paid = paid + i.price * n held[#held + 1] = item(e, n) end end end
by[3].x = 0 sellers[COPPER], sellers[THREAD], sellers[LINEN] = { by[3] }, { by[3] }, { by[3] }
wb.cast = function(s, g) held = {} end how = "there"
for t = 100000, 114300 do trades.step(look(t, { money = 2000, units = { me } }), 900) end
expect(paid > 200 and paid <= 388, "in an hour no more than a fifth of 1,940", paid)
wb.cast = function(s, g) casts[#casts + 1] = { s, g } end wb.vendor_items, wb.buy, how = nil, nil, "going"
sellers[COPPER], sellers[LINEN], by[3].x = nil, nil, -3003
memory, recipes = {}, { { spell = 2963, name = "Bolt", skill = 197, colour = "grey", makes = BOLT, reagents = { { item = LINEN, count = 2 } } },
            { spell = 3915, name = "Shirt", skill = 197, colour = "orange", makes = SHIRT, reagents = { { item = BOLT, count = 1 }, { item = THREAD, count = 1 } } } }
held = {}
local m = workshop.materials(look(1523))
expect(m[LINEN] and m[BOLT] and m[THREAD] and not m[COPPER], "the linen for the bolts is a material too", "")
held = { item(BOLT, 1), item(THREAD, 1) } memory = {}
expect(not workshop.step(look(1600, { in_combat = true })) and not workshop.step(look(1750, { units = { { hostile = true, distance = 9 } } })), "not in a fight, nor beside an enemy", "")
held = { item(BOLT, 1), item(THREAD, 1) }
expect(not workshop.step(look(1900, { quests = { { objectives = { { kind = "item", id = BOLT } } } } })), "a quest wants it: left", "")

-- An anvil: a smith's piece waits for one, and goes there.
memory, casts = {}, {}
skills = { { id = 164, value = 1, max = 75 } }
recipes = { { spell = 8880, name = "Dagger", skill = 164, colour = "orange", makes = DAGGER, reagents = { { item = COPPER, count = 1 } } } }
held = { item(COPPER, 6) }
expect(not workshop.step(look(3000)) and #casts == 0, "no anvil known: nothing begun", #casts)
how = "going"
wb.object = function() return { type = 8 } end              -- an older client: no word of the place
expect(workshop.step(look(3200, { objects = { { type = 8, entry = 5, name = "Anvil", x = 40, y = 0, z = 0 } } })) and #casts == 0, "one in sight: there first", #casts)
expect(workshop.step(look(3204, { x = 38 })) and casts[1][1] == 8880, "beside it: struck", #casts)
presses = { { id = 7, spell = 8880, stage = "failed", reason = 102 } }
workshop.step(look(3206, { x = 38 }))
expect(not workshop.step(look(3330, { x = 38 })) and #casts == 1, "\"no anvil here\": not tried there again for an hour", #casts)
presses = {}

-- A client that says what a recipe needs: the place by its number, whatever it is called, and the tool by its kind.
local FORGE = 3
local objects = { [77] = { type = 8, place = FORGE, reach = 10 }, [78] = { type = 8 } }
wb.object = function(e) return objects[e] end
recipes = { { spell = 8880, name = "Bar", skill = 164, colour = "orange", makes = DAGGER, reagents = { { item = COPPER, count = 1 } }, place = { id = FORGE, name = "Forge" }, tools = { { kind = 162, name = "Hammer" } } } }
memory, casts = {}, {} held = { item(COPPER, 6) }
local there = { x = 58, objects = { { type = 8, entry = 78, name = "Anvil", x = 58, y = 0, z = 0 }, { type = 8, entry = 77, name = "Hearth", x = 60, y = 0, z = 0 } } }
expect(not workshop.step(look(4000, there)) and #casts == 0, "no hammer: not begun", #casts)
held = { item(COPPER, 6), item(5956, 1) } ITEMS[5956].tool_for = { [162] = true }
expect(workshop.step(look(4200, there)) and #casts == 1 and #memory.workshop.places == 1 and memory.workshop.places[1].id == FORGE, "a hammer, and the forge by its number: struck", #casts)
wb.object = nil

-- Five of a plant for a scribe; the bits are waited for.
memory, casts, recipes = {}, {}, {}
skills = { { id = 773, value = 1, max = 75 } }
held = { item(HERB, 4) }
expect(not workshop.step(look(5000)), "four of a plant: too few", #casts)
held = { item(HERB, 6) }
expect(workshop.step(look(5200)) and casts[1][1] == 51005 and casts[1][2] == "gHERB" or casts[1] and casts[1][2] == "g765", "six: milled", casts[1] and casts[1][2])
expect(looted[1] == "g765" and #looted == 1, "the pigment waited for in the same tick: nobody asks us while we cast", looted[1])
-- The bags nearly full: pigment and plants stay all the same; a scribe's plants are not for sale.
local PIGMENT = 39151
ITEMS[PIGMENT] = { class = 7, subclass = 12, sell_price = 25, buy_price = 100 } ITEMS[HERB].item_level = 5 ITEMS[HERB].buy_price = 40
recipes = { { spell = 8880, name = "Ink", skill = 773, colour = "orange", makes = 37101, reagents = { { item = PIGMENT, count = 9 } } } }
held = { item(HERB, 1), item(PIGMENT, 3) }
memory.trades = nil trades.markets = true
workshop.step(look(5212, { loot = { stage = "done" } }))
expect(memory.workshop.bits["39151"] and #looted == 1, "what came of it is known", "")
trades.step(look(5360, { free_slots = 2 }), 900)
expect(memory.trades.keep[PIGMENT], "two slots free: the pigment is kept from vendors", "")
trades.step(look(5400), 900)
expect(memory.trades.keep[HERB] and not memory.trades.stock[HERB], "the plants are kept, and not put up", "")
trades.spend(look(5401), 250, { ["765"] = true })
trades.step(look(5440, { free_slots = 2 }), 900)
expect(memory.trades.keep[HERB], "plants that came by post stay with the bags nearly full", "")
trades.markets = nil

-- An enchanter: a rod for every enchantment, also where the client does not say so; disenchanted what its skill allows.
local DUST, WRISTS, GREEN = 10940, 900, 901
local errands = include("errands")
local junk, book_of = errands.junk, wb.spellbook
errands.junk = function() return true end
wb.spellbook = function() return { { id = 13262, name = "Disenchant" } } end EFFECTS[13262] = { 99 }
ITEMS[WRISTS] = { class = 4 } ITEMS[DUST] = { class = 7 } ITEMS[GREEN] = { class = 4, item_level = 23 }
recipes = { { spell = 7418, name = "Enchant Bracer - Minor Health", skill = 333, colour = "orange", reagents = { { item = DUST, count = 1 } } } }
memory, casts, looted, skills = {}, {}, {}, { { id = 333, value = 1, max = 75 } }
local wrists = item(WRISTS, 1, { worn = true, inventory_type = 9 })
held = { wrists, item(DUST, 3) }
expect(not workshop.step(look(6000)) and #casts == 0, "no rod: not tried", casts[1] and casts[1][1])
held = { wrists, item(DUST, 3), item(6218, 1) }
expect(workshop.step(look(6200)) and casts[1] and casts[1][1] == 7418, "with a rod: enchanted", casts[1] and casts[1][1])
memory, casts, held = {}, {}, { item(GREEN, 1, { quality = 2 }) }
expect(not workshop.step(look(6400)) and #casts == 0, "a piece of level 23 asks for 25: left at skill 1", casts[1] and casts[1][1])
skills = { { id = 333, value = 25, max = 75 } }
expect(workshop.step(look(6600)) and casts[1] and casts[1][1] == 13262 and looted[1] == "g901", "with 25: broken up, and its dust waited for", casts[1] and casts[1][1])
errands.junk, wb.spellbook = junk, book_of

-- One who saves: 5 gold in hand, 60 to save for riding, a lesson of 399 silver owed (Wyndan, 27 Dec). It chooses, learns and
-- has its tool, a dear one too; further lessons and goods wait. A second copy of trades.lua: the first remembers its craft.
for _, price in ipairs({ 18, 800 }) do
  local was, mine = inc.trades, { memory, skills, kept, held, how, trainer, ITEMS[5956].buy_price, wb.vendor_items, wb.buy, wb.learn }
  inc.trades, boards.trade164alliance = nil, nil
  local saver, repair, bag = include("trades"), 500, {}
  saver.picks, saver.free, saver.open = true, trades.free, trades.open
  saver.spare, saver.mending = function() return 0 end, function() return repair end
  memory, kept, how, skills = { errands = { owed = 39900 } }, {}, "there", { { id = 393, value = 50, max = 75 }, { id = 129, value = 1, max = 75 } }
  held, ITEMS[5956].buy_price, sellers[5956] = { item(7005, 1) }, price, { { entry = 1, x = 0, y = 0, z = 0 } }
  trainer = { npc = "T", spells = { { spell = 2020, cost = 10, state = "available", name = "Apprentice" }, { spell = 100, cost = 500, state = "available", name = "A recipe" } } }
  wb.learn = function(s) bag[#bag + 1] = "lesson " .. s if s == 2020 then skills[3] = { id = 164, value = 1, max = 75 } trainer.spells[1].state = "known" end end
  wb.vendor_items = function() return { npc = "T", items = { { entry = 5956, price = price }, { entry = THREAD, price = 10, stack = 1 } } } end
  wb.buy = function(e) bag[#bag + 1] = "item " .. e held[#held + 1] = item(e, 1) end
  local function go(from, money)
    for t = from, from + 3000 do saver.step(look(t, { class = 1, level = 37, money = money, units = { { guid = "T", entry = 1, x = 0, y = 0, z = 0, distance = 2 } } }), 900) end
    return table.concat(bag, ", ")
  end
  local got = go(200000, 560)
  expect(got == "" and not (kept.trades or {}).craft, "a saver whose repair takes the purse: chooses nothing", got)
  got = go(210000, 51099)
  expect(kept.trades and kept.trades.craft == 164, "a saver with 5 gold: a craft is chosen", got)
  expect(got == "lesson 2020, item 5956" or got == "item 5956, lesson 2020", "learnt, and the tool for " .. price .. " bought; no recipe and no goods", got)
  memory, skills, kept, held, how, trainer = mine[1], mine[2], mine[3], mine[4], mine[5], mine[6]
  ITEMS[5956].buy_price, wb.vendor_items, wb.buy, wb.learn, inc.trades, sellers[5956] = mine[7], mine[8], mine[9], mine[10], was, nil
end

-- An old memory: trades of before this change, and a workshop of another shape.
memory = { trades = { want = {}, keep = {}, later = {} }, workshop = { no = 5, places = "x" } }
skills = { { id = 197, value = 1, max = 75 } }
trades.step(look(8000), 900)
memory.trades.taught = { ["197"] = 1 }
memory.trades.job = { craft = "Skinning", entry = 1, at = { x = 0, y = 0, map = 0 }, since = 7990 }
trades.step(look(8040), 900)
expect(type(memory.workshop.no) == "table" and type(memory.workshop.places) == "table", "old shapes filled in", "")

-- Kept from the vendor: with room all our recipes go through, without it only what we paid for; and for who goes to the
-- auction house any other material too.
memory = { trades = { want = {}, keep = {}, later = {}, mats = { [LINEN] = true } } }
recipes = { { spell = 3915, name = "Shirt", skill = 197, colour = "orange", makes = SHIRT, reagents = { { item = LINEN, count = 9 }, { item = THREAD, count = 1 } } } }
ITEMS[HERB].buy_price = 40 held = { item(HERB, 3) }
trades.markets = true
trades.step(look(12000), 900)
local k = memory.trades.keep
expect(k[LINEN] and k[THREAD] and k[HERB], "room: all of it kept, the herb for the auction house", "")
memory.trades.paid = { [THREAD] = true }
trades.step(look(12200, { free_slots = 3 }), 900)
expect(not k[LINEN] and k[THREAD] and not k[HERB], "little room: only the thread we paid for", "")
trades.markets = false
trades.step(look(12400), 900)
expect(k[LINEN] and not k[HERB], "who does not go there sells the herb as before", "")

-- Herbalism, taken up like a craft: everybody works leather, sews and brews, and none picks a plant.
do
  TEACHERS[#TEACHERS + 1] = { entry = 12, x = 0, y = 0, z = 0, name = "Gatherer", subname = "Herbalism Trainer" } by[12] = TEACHERS[#TEACHERS]
  local learn, was, before = wb.learn, inc.trades, boards
  boards = {} for line in pairs(workshop.CRAFTS) do boards["trade" .. line .. "alliance"] = 80 end
  local function fresh() inc.trades = nil local t = include("trades") t.picks, t.free, t.open = true, trades.free, trades.open return t end
  local one = fresh()
  memory, kept, how, learnt = {}, {}, "there", {}
  skills, held = { { id = 393, value = 50, max = 75 }, { id = 129, value = 1, max = 75 } }, { item(7005, 1) }
  trainer = { npc = "H", spells = { { spell = 2372, cost = 10, state = "available", name = "Apprentice Herbalist" }, { spell = 2373, cost = 500, state = "unavailable", level = 10 } } }
  wb.learn = function(sp) learnt[#learnt + 1] = sp if sp == 2372 then skills[3] = { id = 182, value = 1, max = 75 } trainer.spells[1].state = "known" end
    if sp == 2373 then skills[3].max = 150 trainer.spells[2].state = "known" end end
  local function go(from, to) for t = from, to do one.step(look(t, { units = { { guid = "H", entry = 12, x = 0, y = 0, z = 0, distance = 2 } } }), 900) end end
  go(300000, 301000)
  expect(kept.trades and kept.trades.craft == 182 and table.concat(learnt, " ") == "2372" and boards.trade182alliance, "eighty of each craft and no herbalist: Herbalism, one lesson", table.concat(learnt, " "))
  expect(memory.trades.want[182] and memory.trades.want[393], "and plants are wanted beside the hides", "")
  skills[3].value, trainer.spells[2].state = 40, "available"
  go(320000, 321000)
  expect(#learnt == 1, "below the cap: not back to the teacher", table.concat(learnt, " "))
  skills[3].value = 75
  go(340000, 341000)
  expect(learnt[2] == 2373 and #learnt == 2, "at the cap: the next rank, once", table.concat(learnt, " "))
  -- The trip to where its first plants grow.
  local how_was, spawns = how, { { x = 3000, y = 0, z = 0 } }
  local far_trip = function() return memory.trades.job and memory.trades.job.need == "field" and memory.trades.job end
  wb.object_spawns = function(e) return e == 1618 and spawns or (e == 1619 or e == 3726) and { { x = 900, y = 0, z = 0 } } or {} end
  local told
  wb.lock = function(e) return told and { ways = { { lock_type = 2, skill = (e == 1619 or e == 3726) and 15 or 1 } } } or nil end
  skills[3], how = { id = 182, value = 4, max = 75 }, "going"
  memory.trades.job, memory.trades.later, memory.trades.far_later = nil, {}, nil
  go(349900, 349990)
  expect(not far_trip() and not memory.trades.later.field, "what the plants ask not told yet: it waits", "")
  told = true
  go(350000, 350045)
  expect(far_trip() and far_trip().at.x == 3000 and far_trip().far, "a beginner sets out for them, three thousand yards", logs[#logs])
  for t = 350046, 350049 do one.step(look(t, { units = { { guid = "P", entry = 0, x = 0, y = 0, z = 0, distance = 2 } } }), 900) end
  expect(far_trip() and not far_trip().opens, "a player beside us is not what it looks for", "")
  memory.trades.job.at.x = 150
  go(350050, 350054)
  expect(not memory.trades.job and said("where the first plants grow, 0 min on the way") == 1, "and is there within sight of them", logs[#logs])
  go(350051, 350400)
  expect(not memory.trades.job, "not again within the hour", "")
  memory.trades.later, spawns[1].x = {}, 90
  go(350401, 350500)
  expect(not memory.trades.job, "none where they grow around us", "")
  spawns[1].x, skills[3].value = 3000, 75
  trainer.spells[2].state, memory.trades.later = "known", {}
  go(350501, 350600)
  expect(not far_trip(), "none with the first rank full", "")
  skills[3].value, memory.trades.job, memory.trades.later, one.free = 4, nil, {}, function() return false end
  go(350601, 350700)
  expect(not far_trip(), "nor while something else holds us", "")
  how, wb.object_spawns, wb.lock = how_was, nil, nil
  skills[3] = { id = 182, value = 75, max = 150 } memory.trades.job = nil
  one = fresh()
  go(360000, 360100)
  expect(memory.trades.want[182] and #learnt == 2, "after a reload too", table.concat(learnt, " "))
  memory.artisan = { on = true }
  go(361000, 361100)
  expect(not memory.trades.want[182], "an artisan's Herbalism is left to artisan.lua", "")
  memory, kept, skills = {}, {}, { { id = 393, value = 50, max = 75 }, { id = 171, value = 1, max = 75 } }
  one = fresh() go(370000, 370400)
  expect(not (kept.trades or {}).craft and not memory.trades.want[182], "both places taken: no Herbalism", "")
  wb.learn, inc.trades, boards, TEACHERS[#TEACHERS] = learn, was, before, nil
end

-- The next rank for a skinner; a craft's teacher again ten points on, once nothing we know is orange.
do
  TEACHERS[#TEACHERS + 1] = { entry = 13, x = 0, y = 0, z = 0, name = "Flayer", subname = "Skinning Trainer" } by[13] = TEACHERS[#TEACHERS]
  local learn, was = wb.learn, inc.trades
  local one, got = nil, nil
  local function start(o)
    inc.trades = nil one = include("trades")
    one.picks, one.free, one.open = o.picks ~= false, trades.free, trades.open
    memory, kept, how, got = { trades = o.trades }, {}, "there", {}
    skills, held = o.skills, { item(7005, 1) }
    recipes = o.recipes or {}
    trainer = { npc = "K", spells = { { spell = 8619, cost = 500, state = "available", name = "Journeyman" } } }
    wb.learn = function(sp) got[#got + 1] = sp trainer.spells[1].state = "known" if o.learnt then o.learnt() end end
    local base = o.tick or 400000
    for t = base, base + 1200 do one.step(look(t, { units = { { guid = "K", entry = o.teacher or 13, x = 0, y = 0, z = 0, distance = 2 } } }), 900) end
    return table.concat(got, " ")
  end
  local skin = { id = 393, value = 75, max = 75 }
  local two = { skin, { id = 197, value = 1, max = 75 }, { id = 129, value = 1, max = 75 } }
  local g = start({ skills = two, learnt = function() skin.max = 150 end })
  expect(g == "8619" and memory.trades.want[393], "a skinner at 75 of 75: the next rank, once", g)
  skin.value, skin.max = 74, 75
  g = start({ skills = two, tick = 410000 })
  expect(g == "", "one short of it: nothing", g)
  skin.value = 75
  g = start({ skills = two, picks = false, tick = 420000 })
  expect(g == "", "and none for whom the policy has not opened the crafts", g)
  g = start({ skills = two, tick = 430000, trades = { want = {}, keep = {}, later = {}, taught = { ["393"] = { value = 75 } } } })
  expect(g == "", "nor again where he had nothing for it", g)
  -- A tailor of 12 taught at 1: with an orange pattern left it sews on, with yellow ones alone it goes.
  local function sewer(colour, value)
    return start({ teacher = 2, tick = 440000, skills = { { id = 393, value = 5, max = 75 }, { id = 197, value = value, max = 75 }, { id = 129, value = 1, max = 75 } },
      trades = { want = {}, keep = {}, later = {}, taught = { ["197"] = { value = 1 }, ["129"] = { value = 1 } } },
      recipes = { { spell = 3915, name = "Shirt", skill = 197, colour = colour, makes = SHIRT, reagents = { { item = LINEN, count = 90 } } } } })
  end
  g = sewer("yellow", 12)
  expect(g == "8619", "ten points on and nothing orange: to the teacher", g)
  g = sewer("orange", 12)
  expect(g == "", "something orange left: not yet", g)
  g = sewer("yellow", 8)
  expect(g == "", "seven points on: not yet", g)
  wb.learn, inc.trades, TEACHERS[#TEACHERS], recipes = learn, was, nil, {}
end

-- Not for whom the policy has not opened it.
trades.picks = false memory, skills, kept = {}, {}, {}
trades.step(look(13000), 900)
expect(not memory.workshop and not (memory.trades.job and memory.trades.job.lesson == "*"), "M.picks off: skinning alone, as before", "")

-- Bandages: with a second stack begun no more are wound, and the cloth is offered; one who has none to offer to keeps it (29 Dec).
local BANDAGE, GEM = 1251, 818
ITEMS[BANDAGE], ITEMS[GEM] = { class = 0, subclass = 7, sell_price = 10 }, { class = 3, subclass = 7, sell_price = 100, buy_price = 400 }
EFFECTS[3275] = { 24 }
skills = { { id = 129, value = 30, max = 75 } }
recipes = { { spell = 3275, name = "Linen Bandage", skill = 129, colour = "orange", makes = BANDAGE, reagents = { { item = LINEN, count = 1 } } } }
local function two() local b = item(BANDAGE, 1) b.guid = "second" return b end
local function parts_with(tick)
  memory = {}
  for t = tick, tick + 80 do trades.step(look(t), 0) end
  return type(memory.trades) == "table" and memory.trades.stock or {}
end
trades.picks, trades.markets = true, true
for _, c in ipairs({ { { item(BANDAGE, 20), item(LINEN, 9) }, true, "one stack" }, { { item(BANDAGE, 20), two(), item(LINEN, 9) }, false, "two stacks" } }) do
  held, casts, presses, memory = c[1], {}, {}, {}
  workshop.step(look(20000 + (c[2] and 0 or 1000)))
  expect((#casts > 0) == c[2], c[3] .. " of bandages: " .. (c[2] and "wound" or "none wound"), #casts)
end
local stock = parts_with(22000)
expect(stock[LINEN], "two stacks: the cloth is offered", "")
expect(workshop.materials(look(22100))[LINEN], "without a market it stays ours, not the vendor's", "")
held = { item(BANDAGE, 20), item(LINEN, 9) }
expect(workshop.materials(look(22200), true)[LINEN], "one stack: the cloth is ours", "")
held = { item(GEM, 3) }
stock = parts_with(23000)
expect(stock[GEM], "a gem no recipe of ours wants is offered", "")

-- A prize not learnt yet: what was laid by for it is not offered.
local prize = include("prize")
local order = prize.order
prize.order = function() return { spell = 3292, item = 3487, line = 164, also = { [GEM] = 2 } } end
stock = parts_with(24000)
expect(not stock[GEM], "laid by for the prize: not offered", "")
prize.order = order
if bad > 0 then error("failed: " .. bad) end
