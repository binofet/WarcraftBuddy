-- honor.lua: a character goes to the nearest seller with something for it, buys what gains
-- most for a point of honor, wears it, saves for what it cannot pay, believes the counter
-- over the table, never asks twice for a purchase whose end it does not know, and waits
-- its turn when too few would be left for a match.
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

-- Pieces: score, place worn, level. 1 is worn at the start.
local ITEMS = { [1] = { w = 10, inv = 1 }, [2] = { w = 30, inv = 1 }, [3] = { w = 60, inv = 5 }, [4] = { w = 500, inv = 7, lvl = 60 },
                [5] = { w = 90, inv = 8 }, [6] = { w = 80, inv = 10 }, [7] = { w = 99, inv = 19 }, [8] = { inv = 6, ilvl = 90 } }
for _, f in pairs(ITEMS) do f.inventory_type, f.quality, f.required_level = f.inv, 3, f.lvl or 1 end
local COST = { [2] = { honor = 100 }, [3] = { honor = 600 }, [4] = { honor = 10 }, [5] = { honor = 5000 },
               [6] = { honor = 50, tokens = { { item = 9, count = 3 } } }, [7] = { honor = 1 }, [8] = { honor = 1 } }
local TABLE = { takes = { [3] = 8 }, sellers = { [12781] = { map = 1, x = 100, y = 0, z = 0, asks = { [100] = { 2 }, [600] = { 3 }, [10] = { 4 }, [5000] = { 5 }, [50] = { 6 }, [1] = { 7, 8 } } },
  [99] = { map = 1, x = 1, y = 0, z = 0, side = "alliance", asks = { [1] = { 3 } } }, [98] = { map = 0, x = 1, y = 0, z = 0, asks = { [1] = { 3 } } } } }
local STOCK = { [12781] = { 2, 3, 4, 5, 6, 7, 8 } }
local SLOTS = { [1] = { 0 }, [5] = { 4 }, [7] = { 6 }, [8] = { 7 }, [10] = { 9 }, [6] = { 5 }, [19] = { 18 } }

local ours, board = 15, {}
local calls, logs, purse, bag, errands, next_id, list, tick, mode, kept, inc, at
local combat = { SLOTS = SLOTS, pet_errand = function() return false end, upkeep = function() return false end, fight = function() calls[#calls + 1] = "fight" end,
  fits = function(o, f) return f.required_level <= o.level end, worth = function(_, e) return ITEMS[e].w end,
  upgrade = function(o, i)
    for _, x in ipairs(o.items) do if x.worn and x.slot == SLOTS[i.inventory_type][1] then return (ITEMS[i.entry].w or 0) > (ITEMS[x.entry].w or 0) end end
    return true
  end }
local class = { item = function(e) return ITEMS[e] end, gain = function(_, e) return ITEMS[e].ilvl or 1 end }
local travel = { to = function() calls[#calls + 1] = "walk" if mode == "stuck" then return "stuck" end at = true return "going" end }
function include(n)
  if n == "combat" then return combat elseif n == "honor_sellers" then return TABLE elseif n == "class" then return class elseif n == "world/travel" then return travel end
  if not inc[n] then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function send(kind) next_id = next_id + 1 errands[1] = { id = next_id, stage = "sent", kind = kind } return true, next_id end
wb = { honor = function() return { honor = purse, arena = 0, kills = 0 } end, log = function(s) logs[#logs + 1] = s end,
  name = "Me", match_ended = function() return "horde" end, roster = function() local m = {} for i = 1, ours - 1 do m[i] = {} end return { members = m } end,
  post = function(_, e) board.me = e end, posters = function() local l = {} for n in pairs(board) do l[#l + 1] = n end return l end, posted = function(_, n) return board[n] or {} end,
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
  memory, board = {}, {} honor = include("honor")
  if wb.honor then honor.step({ level = 55, race = 2, battlefields = { { status = "in_progress", type = 3 } } }) end   -- a match decided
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
    local g = e.kind:match("^equip (.*)")
    for _, x in ipairs(bag) do if x.guid == g then local s = SLOTS[ITEMS[x.entry].inv][1] for _, y in ipairs(bag) do if y.slot == s then y.worn, y.slot = nil, nil end end x.worn, x.slot = true, s end end
  end
end
function tock(more)
  answer() tick = tick + 12
  local o = { tick = tick, time = tick / 4, guid = "me", level = 55, class = 1, race = 2, map = 1, x = 0, y = 0, z = 0, items = bag, free_slots = 9, money = 0,
    battlefields = {}, errands = errands, units = at and { { entry = 12781, guid = "npc", distance = 3, x = 3, y = 0, z = 0 } } or {} }
  for k, v in pairs(more or {}) do o[k] = v end
  return honor.step(o)
end
local function run(n, more) for _ = 1, n do over = tock(more) end return table.concat(calls, ",") end
local function said() return table.concat(logs, " | ") end

fresh(750)
local got = run(200)
expect(got == "walk,vendor,buy 2,equip g2 0,buy 3,equip g3 4", "best gain for a point first, each bought once and worn; no level 60, no marks, no tabard", got)
expect(purse == 50 or purse == 49, "what it cost is gone", purse)
expect(said():find("honor: bought piece 2 (item 2) for 100, 750 before, 650 left", 1, true), "said as asked", said())
expect(over == false, "then back to the queue", over)

expect(kept.honor.told[12781].items[6] == false, "the counter wants marks for one: kept", "not kept")
fresh(750, true)
got = run(200)
expect(said():find("for piece 2", 1, true), "after a reload it is not gone for again", said())

fresh(90, true)
got = run(200)
expect(got == "" and over == false, "not enough for the best: plays on, saving", got)

fresh(750) mode = "silent" got = run(200)
expect(got == "walk,vendor,buy 2", "no answer yet: waits, buys nothing again", got)
fresh(750) mode = "lost" got = run(200)
expect(got == "walk,vendor,buy 2", "an uncertain purchase is not repeated", got)
fresh(750) mode = "refuse" got = run(200)
expect(got == "walk,vendor,buy 2" and over == false, "refused: left alone, back to playing", got)
fresh(750) mode = "stuck" got = run(200)
expect(got == "walk" and over == false, "no way there: said and left out", got)

fresh(750) got = run(200, { battlefields = { { status = "queued", type = 3, map = 529, time = 1 } } })
expect(got == "" and over == false, "waiting in a queue: no errand", got)
fresh(750) got = run(200, { battlefields = { { status = "in_progress", type = 3, map = 529, time = 1 } } })
expect(got == "" and over == false, "in a match: no errand", got)
fresh(750) got = run(200, { free_slots = 0 })
expect(got == "" and over == false, "no room in the bags: no errand", got)
fresh(750) memory.honor.trip = { entry = 12781, map = 1, x = 100, y = 0, z = 0 }
got = run(1, { units = { { entry = 5, guid = "wolf", distance = 5, targeting_me = true, hostile = true } } })
expect(got == "fight", "set upon on the way: fights", got)
got = run(1, { dead = true })
expect(got == "fight,release", "dead on the way: lets go", got)
got = run(1, { ghost = true, corpse = { distance = 5, wait = 0, same_map = true, x = 0, y = 0, z = 0 } })
expect(got == "fight,release,reclaim", "and gets up at the body", got)
-- A level 56 piece for the head, better than piece 2: at 55 the head waits for it, at 54 it does not.
ITEMS[10] = { w = 70, inv = 1, inventory_type = 1, quality = 3, required_level = 56 } COST[10] = { honor = 200 } table.insert(STOCK[12781], 10)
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
-- Turns: fifteen of us, a match takes eight: seven may be away.
local function others(n, away, honor) for i = 1, n do board["m" .. i] = { type = 3, side = "horde", tens = 5, away = away, honor = honor } end end
fresh(750) others(6, true, 10) got = run(200)
expect(got:find("buy 2", 1, true) and board.me == nil, "six away: the seventh goes, and is off the board after", got)
fresh(750) others(7, true, 10) got = run(200)
expect(got == "" and over == false and board.me == nil, "seven away: plays on", got)
fresh(750) others(7, false, 900) got = run(200)
expect(got == "", "seven richer ask at the same time: they first", got)
fresh(750) others(7, false, 100) got = run(200)
expect(got ~= "", "seven poorer ask: we first", got)
fresh(750) others(9, true, 10) for _, e in pairs(board) do e.side = "alliance" end got = run(200)
expect(got ~= "", "the other side's do not count", got)
ours = 5 fresh(750) others(9, true, 10) got = run(200)
expect(got ~= "", "fewer than a match takes: nobody waits", got)
ours = 15
fresh(750) others(9, true, 10) memory.honor.ours, memory.honor.type = nil, nil got = run(200)
expect(got == "", "no match seen yet: we do not know how many we are, no errand", got)
fresh(750) others(9, true, 10) memory.honor.ours, memory.honor.type = nil, nil got = run(200, { auras = { { spell = 26013 } } })
expect(got ~= "", "a deserter, whom no queue takes: goes at once", got)
-- A seller the table does not have, met at its counter.
local own = TABLE.sellers[12781]
fresh(750) TABLE.sellers[12781] = nil list = { npc = "npc", items = { { entry = 3, price = 0, special = 1, honor = 40, tokens = {} } } } at = true
got = run(200)
expect(said():find("a seller not in the table: 12781", 1, true) and said():find("to seller 12781, 3 yards, for piece 3", 1, true), "a seller met by the way is learned", said())
TABLE.sellers[12781] = own
-- The table itself.
local real, n = assert(loadfile(BRAINS .. "/honor_sellers.lua"))(), 0
for e, v in pairs(real.sellers) do n = n + 1 expect(type(v.map) == "number" and next(v.asks) and (v.side == nil or v.side == "horde" or v.side == "alliance"), "seller " .. e, "no place or price") end
expect(n > 0 and real.takes[3] == 8 and real.takes[7] == 8 and real.sellers[12793].side == "horde" and real.sellers[12781].side == "alliance", "the generated table is whole", n)
-- A better one for the same place at the same counter: that one, not the cheap step before it.
ITEMS[10] = { w = 70, inv = 1, inventory_type = 1, quality = 3, required_level = 50 } own.asks[200] = { 10 }
fresh(750) got = run(200)
expect(got == "walk,vendor,buy 10,equip g10 0", "the best for the place, not the cheap step before it", got)
fresh(750) bag[1].quality = 7 got = run(200)
expect(got == "walk,vendor,buy 3,equip g3 4", "an heirloom keeps its place", got)
own.asks[200], ITEMS[10].required_level = nil, 80
-- Not described yet: the queue is joined meanwhile, and it goes once they are.
fresh(750) local kept3 = ITEMS[3] ITEMS[3] = nil got = run(30)
expect(got == "" and board.me == nil, "a piece not described yet: no errand, not on the board", got)
local held_up = 0 for _ = 1, 20 do if tock() then held_up = held_up + 1 end end
expect(held_up < 20, "and the queue gets its ticks", held_up)
ITEMS[3] = kept3 got = run(200)
expect(got:find("buy 3", 1, true), "described: goes", got)
fresh(750) ITEMS[3] = nil run(30) honor.step({ level = 55, race = 2, battlefields = { { status = "in_progress", type = 3 } } })
got = run(60) ITEMS[3] = kept3
expect(got:find("buy 2", 1, true), "still not after a whole match: goes without it", got)
wb.honor = nil
fresh(750) got = run(50)
expect(got == "" and over == false, "an older client: nothing", got)
if bad > 0 then error(bad .. " wrong") end
