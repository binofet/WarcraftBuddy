-- A prize made to order (Malfurion, 28 Dec): the maker learns up to it, orders what it takes of many at once, makes it when
-- the cameras have had a minute, and neither wears, sells nor uses it.
local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local WOOL, CLOTH, SILK, WEB, BOLT, CLOAK, CAPE = 2592, 2589, 4306, 3182, 4305, 45626, 4310
local ITEMS = { [WOOL] = { class = 7, subclass = 5, sell_price = 30, buy_price = 135 }, [CLOTH] = { class = 7, subclass = 5, sell_price = 13, buy_price = 55 },
  [SILK] = { class = 7, subclass = 5, sell_price = 100, buy_price = 400 }, [WEB] = { class = 7, sell_price = 80, buy_price = 320 }, [BOLT] = { class = 7, sell_price = 400, buy_price = 1600 },
  [CLOAK] = { class = 4, sell_price = 900, quality = 3, inventory_type = 16 }, [CAPE] = { class = 4, sell_price = 90, quality = 2 } }
local DRAPE = { spell = 63742, name = "Spidersilk Drape", skill = 197, colour = "orange", makes = CLOAK, reagents = { { item = BOLT, count = 3 }, { item = WEB, count = 6 } } }
local ROLL = { spell = 3839, name = "Bolt of Silk Cloth", skill = 197, colour = "yellow", makes = BOLT, reagents = { { item = SILK, count = 4 } } }
local CAPES = { spell = 3844, name = "Cape", skill = 197, colour = "orange", makes = CAPE, reagents = { { item = WOOL, count = 6 } } }
local HOOD = { spell = 8760, name = "Hood", skill = 197, colour = "orange", makes = 7048, reagents = { { item = SILK, count = 6 } } }
ITEMS[7048] = { class = 4, sell_price = 300, quality = 2 }
local inc, logs, kept, held, casts, shown, notes, told, boards, recipes, value = {}, {}, {}, {}, {}, {}, {}, {}, {}, {}, 80
local function start()
  inc = {}
  function include(n)
    if inc[n] == nil then inc[n] = (loadfile(BRAINS .. "/world/" .. n .. ".lua") or assert(loadfile(BRAINS .. "/" .. n .. ".lua")))() end
    return inc[n]
  end
  include("artisan_work").in_form = function() return false end
end
wb = setmetatable({ name = "Dolzin", log = function(s) logs[#logs + 1] = s end, kept = function() return kept end, keep = function(k) kept = k end, items = function() return held end,
  skills = function() return { { id = 197, value = value, max = 150 } } end, spell_count = function() return #recipes end, spellbook = function() return {} end,
  recipes = function() return recipes end, recipe = function(s) for _, r in ipairs({ DRAPE, ROLL, CAPES, HOOD }) do if r.spell == s then return r end end end,
  spell = function() return { effects = { 24 } } end, item = function(e) return ITEMS[e] end, item_name = function(e) return "item " .. e end, sellers = function() return {} end,
  map_kind = function() return "world" end, cast = function(s) casts[#casts + 1] = s end, show = function(k, n) shown[#shown + 1] = { k, n } end,
  post = function(b, t) if b == "prizes" then notes[#notes + 1] = t or "down" end return true end,
  posters = function(b) local l = {} for n in pairs(boards[b] or {}) do l[#l + 1] = n end table.sort(l) return l end, posted = function(b, n) return boards[b] and boards[b][n] end,
  tell = function(to, text) told[#told + 1] = { to = to, text = text } end }, { __index = function() return function() end end })
local function look(t, o)
  local r = { tick = t, time = t / 4, level = 26, race = 7, class = 8, guid = "0a", money = 140000, free_slots = 20, items = held, units = {}, auras = {}, party = {}, objects = {},
              quests = {}, presses = {}, errands = {}, map = 0, x = 0, y = 0, z = 0 }
  for k, v in pairs(o or {}) do r[k] = v end
  return r
end
local function item(e, n) return { guid = "g" .. e, entry = e, count = n, quality = ITEMS[e].quality or 1, bag = 0, slot = e % 20, inventory_type = ITEMS[e].inventory_type, sell_price = ITEMS[e].sell_price } end
local function said(t) for _, l in ipairs(logs) do if l:find(t, 1, true) then return true end end return false end

-- Without an order nothing is different; the memory of an earlier version starts it.
memory = { workshop = { made = { ["197"] = true } }, supply = { orders = {}, jobs = {} } }
start()
local trades, workshop, prize, stuff, keep = include("trades"), include("workshop"), include("prize"), include("stuff"), include("keep")
expect(prize.order() == nil and not keep.keep(look(1), item(CLOAK, 1)), "no order: a blue cloak is not kept for any", "")
expect(trades.input("prize 99999") and prize.order() == nil and said("no such recipe"), "an unknown recipe is refused", "")
expect(trades.input("prize 63742 4306:12 3182:6") and prize.order().item == CLOAK and prize.order().line == 197, "the order is taken", "")
start()
trades, workshop, prize, stuff, keep = include("trades"), include("workshop"), include("prize"), include("stuff"), include("keep")
expect(prize.order() and prize.order().also[SILK] == 12, "and outlasts a restart", "")

-- Not learnt yet: it learns by what teaches it, and lays by the silk.
recipes = { CAPES }
held = { item(SILK, 5) }
local want = {}
for _, m in ipairs(workshop.missing(look(10))) do want[m.item or "herb"] = m.count end
expect(want[WOOL] and want[WOOL] > 100, "wool to learn by, as much as it takes to the next rank", want[WOOL])
expect(want[SILK] == 7, "and the silk that is still lacking", want[SILK])
recipes = { CAPES, ROLL }
for t = 200, 230 do workshop.step(look(t)) end
expect(#casts == 0, "the silk laid by is not woven for practice", casts[1])

-- Of many at once.
boards.stuff2592alliance = {}
for i = 1, 5 do boards.stuff2592alliance["W" .. i] = { at = 1000, price = 82, stock = 8, lot = 1 } end
for i = 0, 9 do stuff.step(look(4000 + 44 * i), function() return "going" end, { money = trades.allowance(look(4000)) }) end
local of = {}
for _, w in ipairs(told) do of[w.to] = (of[w.to] or 0) + 1 end
local n = 0 for _, c in pairs(of) do n = n + 1 if c > 1 then n = 99 end end
expect(n == 5, "wool ordered of all five that have some, once each", n)
expect(trades.allowance(look(4000)) > 100000, "with all its own money, not a fifth", trades.allowance(look(4000)))

-- Learnt: its share is not used up by anything else; then the parts, then a minute for the cameras, then the piece.
value, recipes, casts = 125, { CAPES, ROLL, DRAPE, HOOD }, {}
memory.workshop.looked = nil
held = { item(SILK, 12) }
for t = 20000, 20130 do workshop.step(look(t)) if #casts > 0 then break end end
expect(#casts == 0, "twelve silk, no webs yet: no hood of it", casts[1])
held = { item(SILK, 12), item(WEB, 6) }
memory.workshop.looked = nil
workshop.step(look(20300))
expect(casts[1] == 3839, "all there: the bolts first", casts[1])
held, casts, shown, memory.workshop.at, memory.workshop.looked = { item(BOLT, 3), item(WEB, 6) }, {}, {}, nil, nil
workshop.step(look(20400))
expect(#casts == 0 and shown[1] and shown[1][1] == "crafting" and said("all is ready"), "the cameras are told before the last stitch", casts[1])
for t = 20401, 20639 do workshop.step(look(t)) end
expect(#casts == 0, "a minute it waits for them", casts[1])
workshop.step(look(20640))
expect(casts[1] == 63742, "then it is made", casts[1])
held = { item(CLOAK, 1) }
workshop.step(look(20655))
expect(said("Dolzin has made it: Spidersilk Drape") and notes[#notes].done == true, "made, and on the board", "")
casts = {}
for t = 20656, 21200 do workshop.step(look(t)) end
expect(#casts == 0, "one is enough", casts[1])

-- Kept: by the one list, from the dungeon's vendor, and from its own back.
expect(keep.keep(look(21300), held[1]), "neither sold, posted nor broken up", "")
inc.class = nil
local combat, on = include("combat"), {}
combat.upgrade = function() return true, 14 end
wb.equip = function(g) on[#on + 1] = g end
combat.gear_up(look(21300))
expect(#on == 0, "nor worn, however much better it is", on[1])

-- What is still lacking is hunted: cloth only, only where we may go; not in company, not aboard; and nothing once it is made.
local hunt, open = include("prize_hunt"), true
local went
local function out(t, o) went, o = nil, o or {} o.health, o.max_health, o.power, o.max_power, o.power_type = 100, 100, 100, 100, 0 return hunt.step(look(t, o), function(_, p) went = p return "going" end, function() return open end) end
wb.item_sources = function(i) return i == WOOL and { { kind = "creature", entry = 5 } } or i == SILK and { { kind = "creature", entry = 6 } } or {} end
wb.spawns = function(e) return e == 5 and { { x = 900, y = 0, z = 0 } } or { { x = 100, y = 0, z = 0 } } end
wb.creature = function() return { type = 7, rank = 0 } end
wb.ground_levels = function(_, x) return 1, x == 900 and 15 or 24 end
held, recipes, value, memory.prize_hunt = { item(CLOAK, 1) }, { CAPES }, 80, nil
expect(not out(22000) and #memory.prize_hunt.want == 0, "made: no hunt", "")
held, memory.prize_hunt = {}, { looked = "x", want = 3 }
expect(out(22100) and went and went.x == 900, "wool wanted: to those that carry it, not to the silk that gives experience", went and went.x)
open, memory.prize_hunt = false, nil
expect(not out(22200), "where we may not walk: not", went and went.x)
open, memory.prize_hunt, memory.life = true, nil, { ride = {} }
expect(not out(22300), "a ship is waited for: not", "")
memory.life = nil
-- Its maker goes about alone until it is made: no group by chance, no dungeon, and out of the one it is in.
do
  local band, company, left, took, no, asked = include("band"), include("company"), 0, 0, 0, 0
  wb.leave_party, wb.accept_invite, wb.decline_invite = function() left = left + 1 end, function() took = took + 1 end, function() no = no + 1 end
  wb.invite, wb.player_name = function() asked = asked + 1 end, function() return "Mate" end
  memory.band = { asked = {}, ours = { mate = true } }                             -- (as an earlier version left it)
  local mate = { guid = "0f", is_player = true, distance = 10, level = 26 }
  local with = { { guid = "0f", level = 26, online = true, in_view = true, distance = 10 } }
  held = {}
  band.step(look(22304, { units = { mate } }))
  no = 0
  band.invited("Mate")
  band.step(look(22312, { units = { mate }, party = with, is_leader = true }))
  expect(prize.busy() and asked == 0 and took == 0 and no == 1 and left == 1, "a prize to make: asks nobody, joins nobody, leaves the chance group", asked .. took .. no .. left)
  memory.mount = { trip = {} }
  band.step(look(22320, { units = { mate }, party = with }))
  memory.mount = nil
  wb.map_kind = function() return "dungeon" end
  band.step(look(22328, { units = { mate }, party = with }))
  wb.map_kind = function() return "world" end
  expect(left == 1, "not on a trip together, nor inside a dungeon", left)
  held = { item(CLOAK, 1) }
  band.step(look(22336, { units = { mate } }))
  band.invited("Mate")
  expect(not prize.busy() and asked == 1 and took == 1, "made: company again", asked .. took)
end

-- Two bars for the piece and two for its wire: four in all; and where two are lacking and nobody posts fewer than three, three.
do
  local BAR, WIRE, GEM, NECK = 2840, 20816, 818, 21934
  ITEMS[BAR], ITEMS[WIRE] = { class = 7, sell_price = 10, buy_price = 40 }, { class = 7, sell_price = 25 }
  ITEMS[GEM], ITEMS[NECK] = { class = 3, sell_price = 100, buy_price = 400 }, { class = 4, sell_price = 300, quality = 2 }
  local necklace = { spell = 26928, name = "Necklace", skill = 197, colour = "yellow", makes = NECK, reagents = { { item = GEM, count = 2 }, { item = BAR, count = 2 }, { item = WIRE, count = 1 } } }
  local wire = { spell = 25255, name = "Wire", skill = 197, colour = "green", makes = WIRE, reagents = { { item = BAR, count = 2 } } }
  local old = wb.recipe
  wb.recipe = function(s) return s == 26928 and necklace or old(s) end
  recipes, held = { necklace, wire }, { item(GEM, 5) }
  trades.input("prize 26928 818:2 @30")
  local lack = workshop.missing(look(23000))
  expect(#lack == 1 and lack[1].item == BAR and lack[1].count == 4, "four bars are lacking, its wire's among them", lack[1] and lack[1].count)
  held = { item(GEM, 5), item(BAR, 2) }
  boards.stuff2840alliance = { Digger = { at = 5760, price = 25, stock = 9, lot = 3 } }
  memory.supply, told = { orders = {}, jobs = {} }, {}
  inc.supply, inc.stuff = nil, nil
  include("stuff").step(look(23040), function() return "going" end, { money = 5000 })
  expect(told[1] and told[1].text:find("supply:order 2840 3 25", 1, true), "two lacking, three the least: three are ordered", told[1] and told[1].text)
  -- Its last things are left to it by those who only practise; and no longer once they are on the way, nor by an old word.
  local up = {}
  local post = wb.post
  wb.post = function(b, t) up[b] = t or "down" return post(b, t) end
  held, memory.supply = { item(GEM, 5) }, { orders = {}, jobs = {} }
  boards.stuff2840alliance = {}
  include("stuff").step(look(23200), function() return "going" end, { money = 5000 })
  local word = up.prizewantalliance
  expect(type(word) == "table" and word.want[BAR] == 4 and not word.want[GEM], "the four bars are asked for before all", type(word))
  boards.stuff2840alliance = { Digger = { at = 5800, price = 25, stock = 9, lot = 3 } }
  told = {}
  include("stuff").step(look(23280), function() return "going" end, { money = 5000 })
  include("stuff").step(look(23360), function() return "going" end, { money = 5000 })
  expect(told[1] and told[1].text:find("supply:order 2840 4 25", 1, true) and up.prizewantalliance == "down", "ordered: the word is taken back", tostring(up.prizewantalliance))
  trades.input("prize none")
  boards.prizewantalliance = { Other = { at = 5850, want = { [BAR] = 4 } } }
  local function practise(t)
    memory.supply, told = { orders = {}, jobs = {} }, {}
    inc.supply, inc.stuff = nil, nil
    include("stuff").step(look(t), function() return "going" end, { money = 5000 })
    return told[1] ~= nil
  end
  recipes = { { spell = 25255, name = "Wire", skill = 197, colour = "orange", makes = WIRE, reagents = { { item = BAR, count = 2 } } } }
  expect(not practise(23440), "one who practises leaves the bars to the maker", told[1] and told[1].text)
  boards.prizewantalliance = { Other = { at = 1000, want = { [BAR] = 4 } } }
  expect(practise(23480), "an old word binds nobody", "")
  boards.prizewantalliance, wb.post = nil, post
  wb.recipe = old
end
trades.input("prize 63742 4306:12 3182:6")
expect(trades.input("prize none") and prize.order() == nil and not out(22400) and not keep.keep(look(21400), item(CLOAK, 1)), "the order withdrawn: a cloak like any other", "")
held = { item(CLOAK, 1) }
combat.gear_up(look(21400))
expect(#on == 1, "and worn as such", #on)
if bad > 0 then error("failed: " .. bad) end
