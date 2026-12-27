-- honor.lua: a resident goes to the nearest seller with something for it, buys what gains most
-- for a point of honor, wears it, saves for what it cannot pay, believes the counter over the
-- table, never asks twice for a purchase whose end it does not know, and keeps from
-- ground that is shut.
-- The sellers are a table of our own here: wb.vendor_stock, which honor.lua first asked, has none
-- who sells for honor, and a stand-in that had one hid it. The generated table is looked at last.
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

-- Pieces: score, place worn, level. 1 is worn at the start.
local ITEMS = { [1] = { w = 10, inv = 1 }, [2] = { w = 30, inv = 1 }, [3] = { w = 60, inv = 5 }, [4] = { w = 500, inv = 7, lvl = 60 },
                [5] = { w = 90, inv = 8 }, [6] = { w = 80, inv = 10 }, [7] = { w = 99, inv = 19 }, [8] = { inv = 6, ilvl = 90 } }
for _, f in pairs(ITEMS) do f.class, f.subclass, f.inventory_type, f.quality, f.required_level = 4, f.inv, f.inv, 3, f.lvl or 1 end
local COST = { [2] = { honor = 100 }, [3] = { honor = 600 }, [4] = { honor = 10 }, [5] = { honor = 5000 },
               [6] = { honor = 50, tokens = { { item = 9, count = 3 } } }, [7] = { honor = 1 }, [8] = { honor = 1 } }
local TABLE = { sellers = { [12781] = { map = 1, x = 100, y = 0, z = 0, asks = { [100] = { 2 }, [600] = { 3 }, [10] = { 4 }, [5000] = { 5 }, [50] = { 6 }, [1] = { 7, 8 } } },
  [99] = { map = 1, x = 1, y = 0, z = 0, side = "alliance", asks = { [1] = { 3 } } }, [98] = { map = 0, x = 1, y = 0, z = 0, asks = { [1] = { 3 } } } } }
local STOCK = { [12781] = { 2, 3, 4, 5, 6, 7, 8 } }
local SLOTS = { [1] = { 0 }, [5] = { 4 }, [7] = { 6 }, [8] = { 7 }, [10] = { 9 }, [6] = { 5 }, [19] = { 18 } }

local calls, logs, purse, bag, errands, next_id, list, tick, mode, kept, inc, at
local combat = { SLOTS = SLOTS, pet_errand = function() return false end, upkeep = function() return false end, fight = function() calls[#calls + 1] = "fight" end,
  fits = function(o, f) return f.required_level <= o.level end, worth = function(_, e) return ITEMS[e].w end,
  upgrade = function(o, i)
    for _, x in ipairs(o.items) do if x.worn and x.slot == SLOTS[i.inventory_type][1] then return (ITEMS[i.entry].w or 0) > (ITEMS[x.entry].w or 0) end end
    return true
  end }
local class = { item = function(e) return ITEMS[e] end, gain = function(_, e) return ITEMS[e].ilvl or 1 end }
local opts, strayed
local function options()
  return { walk = function() calls[#calls + 1] = "walk" if mode == "stuck" then return "stuck" end if mode ~= "far" then at = true end return "going" end,
    free = function() return mode ~= "busy" end, shut = function() return mode == "shut" end,
    near = function() return mode ~= "abroad" and not strayed end }
end
function include(n)
  if n == "combat" then return combat elseif n == "honor_sellers" then return TABLE elseif n == "class" then return class end
  if not inc[n] then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function send(kind) next_id = next_id + 1 errands[1] = { id = next_id, stage = "sent", kind = kind } return true, next_id end
wb = { honor = function() return { honor = purse, arena = 0, kills = 0 } end, log = function(s) logs[#logs + 1] = s end,
  name = "Me",
  items = function() return bag end, item_name = function(e) return "piece " .. e end, stop = function() end, approach = function() end,
  release = function() calls[#calls + 1] = "release" end, reclaim = function() calls[#calls + 1] = "reclaim" end, move_to = function() end,
  kept = function() return kept end, keep = function(k) kept = k end, vendor_items = function() return list end,
  vendor = function() calls[#calls + 1] = "vendor" return send("vendor") end,
  buy = function(e) calls[#calls + 1] = "buy " .. e return send("buy " .. e) end,
  equip = function(g, s) calls[#calls + 1] = "equip " .. g .. " " .. tostring(s) return send("equip " .. g) end }

local honor
local function fresh(points, keep)
  calls, logs, purse, bag, errands, next_id, list, tick, mode, at, inc = {}, {}, points, { { entry = 1, guid = "g1", worn = true, slot = 0 } }, {}, 0, nil, 0, nil, nil, {}
  if not keep then kept = {} end
  memory = { stats = { deaths = 0 } } honor = include("honor") opts = options()
end
local over, tock
-- The realm's side: answers what was asked at the last tick, unless told to be silent.
local function answer()
  local e = errands[1]
  if not e or e.stage ~= "sent" then return end
  local item = tonumber(e.kind:match("^buy (%d+)"))
  if item and mode == "silent" then return elseif item and mode == "lost" then e.stage = "unknown" return
  elseif item and mode == "refuse" then e.stage, e.code = "failed", 2 return end
  e.stage = "done"
  if item then purse = purse - COST[item].honor bag[#bag + 1] = { entry = item, guid = "g" .. item }
  elseif e.kind == "vendor" then
    list = { npc = "npc", items = {} }
    for _, i in ipairs(STOCK[12781]) do list.items[#list.items + 1] = { entry = i, price = 0, special = 1, honor = COST[i].honor, arena = 0, rating = 0, tokens = COST[i].tokens or {} } end
  else
    if mode == "unfit" and e.kind == "equip g2" then e.stage, e.code = "failed", 8 return end
    if mode == "stunned" and e.kind == "equip g2" then e.stage, e.code = "failed", 37 return end
    local g = e.kind:match("^equip (.*)")
    for _, x in ipairs(bag) do if x.guid == g then local s = SLOTS[ITEMS[x.entry].inv][1] for _, y in ipairs(bag) do if y.slot == s then y.worn, y.slot = nil, nil end end x.worn, x.slot = true, s end end
  end
end
function tock(more)
  answer() tick = tick + 8
  local o = { tick = tick, time = tick / 4, guid = "me", level = 55, class = 1, race = 2, map = 1, x = 0, y = 0, z = 0, items = bag, free_slots = 9, money = 0,
    battlefields = {}, errands = errands, units = at and { { entry = 12781, guid = "npc", distance = 3, x = 3, y = 0, z = 0 } } or {} }
  for k, v in pairs(more or {}) do o[k] = v end
  return honor.step(o, opts)
end
local function run(n, more) for _ = 1, n * 2 do over = tock(more) end return table.concat(calls, ",") end
local function said() return table.concat(logs, " | ") end

fresh(750)
local got = run(200)
expect(got == "walk,vendor,buy 2,equip g2 0,buy 3,equip g3 4", "best gain for a point first, each bought once and worn; no level 60, no marks, no tabard", got)
expect(purse == 50 or purse == 49, "what it cost is gone", purse)
expect(said():find("honor: bought piece 2 (item 2) for 100, in place of piece 1 (item 1), 750 before, 650 left", 1, true), "said as asked", said())
expect(said():find("for 600, in place of nothing, 650 before", 1, true), "and an empty place", said())
expect(over == false and honor.away() == false, "then back to the day", over)

expect(kept.honor.told[12781].items[6] == false, "the counter wants marks for one: kept", "not kept")
fresh(750, true)
got = run(200)
expect(said():find("for piece 2", 1, true), "after a reload it is not gone for again", said())

fresh(90, true)
got = run(200)
expect(got == "" and over == false, "not enough for the best: plays on, saving", got)

fresh(750) mode = "silent" got = run(200)
expect(got == "walk,vendor,buy 2", "no answer yet: waits, buys nothing again", got)
-- Not allowed to wear its kind: bought once, and no other of that kind.
ITEMS[9] = { w = 40, inv = 7, inventory_type = 7, class = 4, subclass = 1, quality = 3, required_level = 1 } COST[9] = { honor = 500 }
TABLE.sellers[12781].asks[500] = { 9 } table.insert(STOCK[12781], 9)
fresh(1300) got = run(200)
expect(got:find("buy 9,equip g9 6", 1, true), "allowed: bought too", got)
fresh(1300) mode = "unfit" got = run(200)
expect(got == "walk,vendor,buy 2,equip g2 0,buy 3,equip g3 4" and said():find("piece 2 is not worn: failed 8", 1, true), "refused as not our kind: no other of that kind is bought", got)
TABLE.sellers[12781].asks[500], COST[9] = nil, nil table.remove(STOCK[12781])
-- Not put on for another reason: no second piece for that place, though it would still be a gain.
ITEMS[9] = { w = 20, inv = 1, inventory_type = 1, class = 4, subclass = 2, quality = 3, required_level = 1 } COST[9] = { honor = 130 }
TABLE.sellers[12781].asks[130] = { 9 } table.insert(STOCK[12781], 9)
fresh(1300) mode = "stunned" got = run(400)
expect(got:find("buy 2,equip g2 0", 1, true) and not got:find("buy 9", 1, true) and got:find("buy 3", 1, true), "not on for another reason: no second for that place, the others go on", got)
TABLE.sellers[12781].asks[130], COST[9] = nil, nil table.remove(STOCK[12781])
fresh(750) mode = "lost" got = run(200)
expect(got == "walk,vendor,buy 2", "an uncertain purchase is not repeated", got)
fresh(750) mode = "refuse" got = run(200)
expect(got == "walk,vendor,buy 2" and over == false, "refused: left alone, back to playing", got)
fresh(750) mode = "stuck" got = run(200)
expect(got == "walk" and over == false, "no way there: said and left out", got)

fresh(750) mode = "busy" got = run(200)
expect(got == "" and over == false, "not free for a walk of our own: no errand", got)
local asked, described = 0, 0
opts.shut = function() asked = asked + 1 return false end
run(200)
expect(asked == 0, "nor is the ground looked at while it is not free", asked)
fresh(0) local item = class.item
class.item = function(e) described = described + 1 return item(e) end
run(200)
expect(described == 0, "no honor: no look at what the sellers have", described)
class.item, purse = item, 750 got = run(200)
expect(got:find("buy 2", 1, true), "as soon as there is honor: looks, and goes", got)
fresh(750) mode = "abroad" got = run(200)
expect(got == "" and over == false, "too far from where we live: not gone to", got)
fresh(750) mode = "shut" got = run(200)
expect(got == "" and over == false, "the seller stands in ground that is shut: not gone to", got)
mode = nil got = run(200)
expect(got:find("buy 2", 1, true), "open again: goes", got)
fresh(750) got = run(200, { free_slots = 0 })
expect(got == "" and over == false, "no room in the bags: no errand", got)
-- Dropped: at once, and the tick is the errands' (life.lua asks away() before them).
local function dropped(what, more, set)
  fresh(750) mode = "far" run(20, { x = 60 })
  local was = honor.away()
  if set then set() end
  local took = tock(more or { x = 60 })
  expect(was and not took and not honor.away(), what .. ": the walk is dropped and the tick left to the errands", tostring(was) .. tostring(took) .. tostring(honor.away()))
end
dropped("another map", { map = 0 })
dropped("ground closed, or a leave", nil, function() mode = "shut" end)
dropped("died on the way", nil, function() memory.stats.deaths = 1 end)
dropped("the flight there is refused", nil, function() strayed, tick = true, 312 end)
strayed = nil
fresh(750) mode = "far" run(20, { x = 60 })
opts.flying = function() return true end run(1, { x = 60 }) opts.flying, strayed = function() return false end, true
run(20, { x = 60 })
expect(honor.away(), "one who has flown for it goes on", honor.away())
strayed = nil
dropped("no way there", nil, function() mode = "stuck" end)
fresh(750) mode = "far" run(20, { x = 60 }) mode = nil got = run(200, { free_slots = 0 })
expect(not got:find("buy", 1, true) and not honor.away() and over == false, "bags full at the counter: the trip ends, and none begins", got)
got = run(200)
expect(got:find("buy 2", 1, true), "room again: goes", got)
fresh(750) mode = "far" got = run(20, { x = 60 })
expect(got:find("walk", 1, true) and over == true, "on the way", got)
expect(honor.away() == true, "and says so", honor.away())
expect(tock({ x = 60, in_combat = true }) == false and tock({ x = 60, dead = true }) == false, "a fight or a death on the way is the day's own", "took the tick")
memory.stats.deaths = 1 calls = {} got = run(100, { x = 60 })
expect(got == "" and said():find("died on the way", 1, true), "died on the way: not again at this level", got)
got = run(100, { x = 60, level = 56 })
expect(got:find("walk", 1, true), "at the next level: again", got)
-- A level 56 piece for the head, better than piece 2: at 55 the head waits for it, at 54 it does not.
ITEMS[10] = { w = 70, inv = 1, inventory_type = 1, quality = 3, class = 4, subclass = 10, required_level = 56 } COST[10] = { honor = 200 } table.insert(STOCK[12781], 10)
fresh(750) got = run(200)
expect(got == "walk,vendor,buy 3,equip g3 4", "a better one waits at the next level: that place is left", got)
fresh(750) got = run(200, { level = 54 })
expect(got == "walk,vendor,buy 2,equip g2 0,buy 3,equip g3 4", "two levels off: bought now", got)
fresh(750) got = run(200, { level = 56 })
expect(got == "walk,vendor,buy 10,equip g10 0", "at that level: the better one, and saving for the next", got)
ITEMS[10].w = 20
fresh(750) got = run(200)
expect(got == "walk,vendor,buy 2,equip g2 0,buy 3,equip g3 4", "what waits is no better: bought now", got)
ITEMS[10].required_level = 80
-- Our own dressing was quicker than we.
fresh(100) local buy = wb.buy
wb.buy = function(e) local ok, id = buy(e) errands[1].worn = true return ok, id end
local plain = answer
answer = function() local e = errands[1] local w = e and e.worn and e.stage == "sent" plain() if w then bag[1].worn, bag[1].slot = nil, nil bag[#bag].worn, bag[#bag].slot = true, 0 end end
COST[3].honor, TABLE.sellers[12781].asks[600] = 90000, { 3 } got = run(200)
expect(got == "walk,vendor,buy 2" and said():find("bought piece 2", 1, true), "already worn when we look: said, not worn twice", got)
COST[3].honor, wb.buy, answer = 600, buy, plain
-- A seller the table does not have, met at its counter.
local own = TABLE.sellers[12781]
fresh(750) TABLE.sellers[12781] = nil list = { npc = "npc", items = { { entry = 3, price = 0, special = 1, honor = 40, tokens = {} } } } at = true
got = run(200)
expect(said():find("a seller not in the table: 12781", 1, true) and said():find("to seller 12781, 3 yards, for piece 3", 1, true), "a seller met by the way is learned", said())
TABLE.sellers[12781] = own
-- The table itself.
local real, n = assert(loadfile(BRAINS .. "/honor_sellers.lua"))(), 0
for e, v in pairs(real.sellers) do n = n + 1 expect(type(v.map) == "number" and next(v.asks) and (v.side == nil or v.side == "horde" or v.side == "alliance"), "seller " .. e, "no place or price") end
expect(n > 0 and real.sellers[12793].side == "horde" and real.sellers[12781].side == "alliance", "the generated table is whole", n)
-- A better one for the same place at the same counter: that one, not the cheap step before it.
ITEMS[10] = { w = 70, inv = 1, inventory_type = 1, quality = 3, class = 4, subclass = 10, required_level = 50 } own.asks[200] = { 10 }
fresh(750) got = run(200)
expect(got == "walk,vendor,buy 10,equip g10 0", "the best for the place, not the cheap step before it", got)
fresh(750) bag[1].quality = 7 got = run(200)
expect(got == "walk,vendor,buy 3,equip g3 4", "an heirloom keeps its place", got)
own.asks[200], ITEMS[10].required_level = nil, 80
-- Not described yet: the day goes on, and it goes once they are.
fresh(750) local kept3 = ITEMS[3] ITEMS[3] = nil got = run(60)
expect(got == "" and over == false, "a piece not described yet: no errand", got)
ITEMS[3] = kept3 got = run(200)
expect(got:find("buy 3", 1, true), "described: goes", got)
fresh(750) ITEMS[3] = nil run(60) got = run(200, { level = 56 }) ITEMS[3] = kept3
expect(got:find("buy 2", 1, true), "still not at the next level: goes without it", got)
wb.honor = nil
fresh(750) got = run(50)
expect(got == "" and over == false, "an older client: nothing", got)
if bad > 0 then error(bad .. " wrong") end
