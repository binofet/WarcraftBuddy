-- stock_up.lua: a caster's potions at a stop before a dungeon run: a parcel, an order to ours, a vendor, the
-- auction house, in that turn; never farther than told, never longer than told, and not a tick with nothing to do.
local inc = {}
function include(n) if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua"))() end return inc[n] end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local SELLS = { [2455] = 10, [3385] = 30, [3827] = 120, [6149] = 300, [13443] = 400, [13444] = 1500, [22832] = 5000 }
local w                                                     -- the world of one case
local function world(o)
  w = { tick = 1000, x = 0, y = 0, map = 1, level = 32, money = 50000, bag = {}, said = {}, told = {}, sellers = {}, shops = {}, lots = {}, inbox = {}, errands = {}, steps = 0, far = 0 }
  for k, v in pairs(o or {}) do w[k] = v end
  memory = w.memory or {}
  local id = 0
  local function errand(stage) id = id + 1 w.errands[#w.errands + 1] = { id = id, stage = stage or "done", code = 0 } return true, id end
  wb = setmetatable({
    name = "Healer", log = function(t) w.said[#w.said + 1] = t end, tell = function(to, t) w.told[#w.told + 1] = to .. " " .. t return true end,
    items = function() return w.bag end, item = function(e) return SELLS[e] and { sell_price = SELLS[e], buy_price = SELLS[e] * 4 } end,
    item_name = function(e) return "item " .. e end,
    posters = function() local l = {} for n in pairs(w.sellers) do l[#l + 1] = n end return l end, posted = function(_, n) return w.sellers[n] end,
    sellers = function(e) local l = {} for _, s in ipairs(w.shops) do if s.item == e then l[#l + 1] = { entry = s.entry, x = s.x, y = 0, z = 0, distance = math.abs(s.x - w.x) } end end return l end,
    services = function() return w.house and { { x = w.house, y = 0, z = 0, distance = math.abs(w.house - w.x) } } or {} end,
    vendor = function(g) w.open = g end,
    vendor_items = function() if not w.open or w.mute then return nil end for _, s in ipairs(w.shops) do if s.guid == w.open then return { npc = s.guid, items = { { entry = s.item, price = SELLS[s.item] * 4, stack = 1, available = s.stock or -1 } } } end end end,
    buy = function(e, n) w.bag[#w.bag + 1] = { guid = "b" .. #w.bag, entry = e, count = n } w.money = w.money - n * SELLS[e] * 4 w.bought = (w.bought or 0) + n end,
    auction_search = function(_, q) w.search = q.name return errand() end,
    auctions = function() local l = {} for _, x in ipairs(w.lots) do if "item " .. x.entry == w.search then l[#l + 1] = x end end return l end,
    auction_bid = function(_, i, c) w.money = w.money - c w.bid = i return errand() end,
    mail_waiting = function() return #w.inbox > 0 end, mail_list = function() return errand() end, mail = function() return w.inbox end,
    mail_take = function(_, i) local m = table.remove(w.inbox, 1) w.money = w.money - m.cod for _, it in ipairs(m.items) do w.bag[#w.bag + 1] = it end return errand() end,
    object_spawns = function(e) return e == 32349 and w.box and { { x = w.box, y = 0, z = 0, distance = math.abs(w.box - w.x) } } or {} end,
    approach = function(g) w.x = w.x + ((w.at[g] or w.x) > w.x and 2 or -2) end,
  }, { __index = function() return none end })
end
local obs
function obs()
  local units, objects = {}, {}
  w.at = {}
  local function put(g, x, extra) w.at[g] = x local u = { guid = g, x = x, y = 0, z = 0, distance = math.abs(x - w.x), hostile = false } for k, v in pairs(extra) do u[k] = v end return u end
  for i, s in ipairs(w.shops) do s.guid = "shop" .. i if not s.gone and math.abs(s.x - w.x) < 60 then units[#units + 1] = put(s.guid, s.x, { entry = s.entry, vendor = true }) end end
  if w.house and math.abs(w.house - w.x) < 60 then units[#units + 1] = put("house", w.house, { entry = 9, npc_flags = 0x200000 }) end
  if w.box and math.abs(w.box - w.x) < 60 then objects[1] = put("box", w.box, { type = 19 }) end
  return { tick = w.tick, time = w.tick / 4, map = w.map, x = w.x, y = w.y, z = 0, race = 2, class = 5, level = w.level, power_type = w.power or 0, money = w.money, free_slots = w.slots or 10,
           guid = "00000000000000aa", units = units, objects = objects, errands = w.errands, in_combat = w.fight or false, moving = false }
end
local function go(_, p, within) if math.abs(p.x - w.x) <= within then return "there" end if w.wall then return "stuck" end w.x = w.x + (p.x > w.x and 2 or -2) return "going" end
local WANTS = { mana = 5, keep = 3000, share = 0.25, near = 150, limit = 720 }
-- Ticks as a party gives them; answers how many it was busy for.
local function run(n, wants)
  local busy = 0
  for _ = 1, n do
    w.tick = w.tick + 1
    if include("supply").stock_up(obs(), wants or WANTS, go) then busy = busy + 1 end
    w.far = math.max(w.far, math.abs(w.x))
  end
  return busy
end
local function held(e) local n = 0 for _, i in ipairs(w.bag) do if i.entry == e then n = n + i.count end end return n end
local function said(what) for _, t in ipairs(w.said) do if string.find(t, what, 1, true) then return true end end return false end
local function shop(price, entry) return { side = "horde", at = 250, goods = { { entry = entry, price = price, stock = 10, lot = 1 } } } end

world()
expect(run(100) == 0, "nothing to be had: not one tick used", "busy")

-- A vendor near by: five of the best we can drink and pay for.
world({ shops = { { entry = 1, item = 3827, x = 80 } } })
run(300)
expect(held(3827) == 5 and w.bought == 5, "a vendor 80 yd off: five Mana Potions, bought once", held(3827) .. " " .. table.concat(w.said, "; "))
expect(run(100) == 0, "and then it is done", "busy")
world({ shops = { { entry = 1, item = 3827, x = 200 } } })
expect(run(300) == 0 and w.far == 0, "200 yd is too far: not a step", w.far)
world({ shops = { { entry = 1, item = 3827, x = 80 } }, money = 5000 })
run(300)
expect(held(3827) == 2 and w.money >= 3000, "a small purse: what a quarter of it buys, the repair money stays", held(3827) .. " " .. w.money)
world({ shops = { { entry = 1, item = 3827, x = 80, stock = 3 } } })
run(300)
expect(held(3827) == 3, "three left on the shelf: three", held(3827))
world({ shops = { { entry = 1, item = 2455, x = 10 } } })
expect(run(100) == 0 and held(2455) == 0, "Minor Mana at 32: not worth the money", held(2455))
world({ shops = { { entry = 1, item = 3827, x = 80, gone = true }, { entry = 2, item = 3827, x = 40 } } })
run(400)
expect(held(3827) == 5, "a vendor who is not there: the next one", table.concat(w.said, "; "))
world({ shops = { { entry = 1, item = 3827, x = 80 } }, mute = true })
run(400)
expect(run(100) == 0, "a vendor who shows nothing: given up", "busy")

-- Ours before a vendor.
world({ shops = { { entry = 1, item = 3827, x = 20 } }, sellers = { brewer = shop(300, 3827) } })
local busy = run(200)
expect(busy == 0 and #w.told == 1 and string.find(w.told[1], "supply:order 3827 5", 1, true), "one of ours sells them: ordered there, no vendor", busy .. " " .. tostring(w.told[1]))
world({ shops = { { entry = 1, item = 3827, x = 20 } }, sellers = { brewer = shop(70, 2455) } })
run(200)
expect(#w.told == 0 and held(3827) == 5, "ours sell only Minor Mana: none ordered at 32, the vendor's bought", #w.told .. " " .. held(3827))
world({ shops = { { entry = 1, item = 3827, x = 20 } }, memory = { supply = { orders = { { kind = "mana", entry = 2455, count = 3, price = 70, seller = "brewer", from = "b", at = 200, stage = "sent" } } } } })
run(200)
expect(held(3827) == 5, "a parcel of Minor Mana on its way holds nothing up", held(3827))
-- Outland: by post there too.
world({ map = 530, level = 61, sellers = { brewer = shop(2000, 13444) }, shops = { { entry = 1, item = 13444, x = 30 } }, money = 700000 })
run(300)
expect(#w.told == 1 and string.find(w.told[1], "supply:order 13444 5", 1, true) and w.bought == nil, "in Outland: ordered of ours, as anywhere", #w.told .. " " .. held(13444))
world({ map = 530, level = 61, sellers = { brewer = shop(610, 6149) }, shops = { { entry = 1, item = 6149, x = 30 } }, money = 700000 })
run(300)
expect(#w.told == 1 and string.find(w.told[1], "supply:order 6149 5", 1, true) and w.bought == nil, "ours sell only Greater Mana: ordered at 61, once, and none bought besides", #w.told .. " " .. held(6149))
world({ map = 530, level = 61, sellers = { brewer = shop(610, 6149) }, shops = { { entry = 1, item = 13443, x = 30 } }, money = 700000 })
run(300)
expect(#w.told == 0 and held(13443) == 5, "a better one at a vendor goes before ours of the third kind", #w.told .. " " .. held(13443))
world({ map = 530, level = 61, sellers = { brewer = shop(300, 3827) }, money = 700000 })
expect(run(200) == 0 and #w.told == 0, "Mana Potions, too weak at 61, are not ordered", #w.told)

-- The parcel is fetched there, from a box of our own side or nobody's.
local function outland(race, entry)
  world({ map = 530, level = 61, money = 700000, box = 50, memory = { supply = { orders = { { kind = "mana", entry = 6149, count = 5, price = 610, seller = "brewer", from = "00000000000000bb", at = 200, stage = "sent" } } } },
          inbox = { { id = 3, type = 0, sender = "00000000000000bb", cod = 3050, money = 0, subject = "x", items = { { guid = "p", entry = 6149, count = 5 } } } } })
  wb.object_spawns = function(e) return e == entry and { { x = 50, y = 0, z = 0, distance = math.abs(50 - w.x) } } or {} end
  local real = obs
  obs = function() local o = real() o.race, o.objects = race, math.abs(50 - w.x) < 20 and o.objects or {} return o end
  run(300)
  obs = real
  return held(6149)
end
expect(outland(2, 181381) == 5, "Thrallmar's box: a parcel for the Horde", "")
expect(outland(2, 181380) == 0 and w.far == 0, "Honor Hold's is no box of the Horde's", w.far)
expect(outland(1, 181380) == 5, "but it is the Alliance's", "")
expect(outland(1, 185477) == 5, "Evergrove's is everybody's", "")

world({ map = 530, level = 61, shops = { { entry = 1, item = 6149, x = 30 } }, money = 700000 })
run(300)
expect(held(6149) == 5, "at 61 and nothing better near: five Greater Mana", held(6149))
w.tick = w.tick + 400
expect(run(100) == 0 and held(6149) == 5, "and no more of them at the next stop", held(6149))
world({ map = 530, level = 61, shops = { { entry = 1, item = 6149, x = 20 }, { entry = 2, item = 13443, x = 60 } }, money = 700000 })
run(300)
expect(held(13443) == 5 and held(6149) == 0, "a better one farther off goes first", held(13443) .. " " .. held(6149))

-- Super Mana, from 55.
world({ map = 530, level = 63, shops = { { entry = 1, item = 6149, x = 20 }, { entry = 2, item = 22832, x = 60 } }, money = 1330000 })
run(300)
expect(held(22832) == 5 and held(6149) == 0, "at 63: Super Mana before Greater", held(22832) .. " " .. held(6149))
world({ map = 530, level = 54, shops = { { entry = 1, item = 22832, x = 20 } }, money = 1330000 })
run(300)
expect(held(22832) == 0, "at 54 it cannot be drunk, and is not bought", held(22832))
world({ house = 60, level = 63, money = 1330000, lots = { { id = 7, entry = 22832, count = 5, buyout = 100000, owner = "x" } } })
run(300)
expect(w.bid == 7, "and from the auction house at a fair price", table.concat(w.said, "; "))

-- The auction house: a fair price only, and the parcel fetched.
world({ house = 60, lots = { { id = 7, entry = 6149, count = 5, buyout = 9000, owner = "x" } } })
run(300)
expect(w.bid == 7, "the auction house: five Greater Mana at a fair price", table.concat(w.said, "; "))
world({ house = 60, lots = { { id = 7, entry = 6149, count = 2, buyout = 9000, owner = "x" } } })
run(400)
expect(w.bid == nil, "fifteen times a vendor's price is not fair", w.bid)
world({ house = 190, lots = { { id = 7, entry = 6149, count = 5, buyout = 9000, owner = "x" } } })
expect(run(200) == 0 and w.far == 0, "an auctioneer beyond the leash: not a step", w.far)

-- Parcels: at a dungeon's door only those, and only near.
local function parcel(o)
  o.memory = { supply = { orders = { { kind = "mana", entry = 3827, count = 5, price = 300, seller = "brewer", from = "00000000000000bb", at = 200, stage = "sent" } } } }
  o.inbox = { { id = 3, type = 0, sender = "00000000000000bb", cod = 1500, money = 0, subject = "x", items = { { guid = "p", entry = 3827, count = 5 } } } }
  world(o)
end
local DOOR = { mana = 5, keep = 3000, share = 0.25, near = 60, limit = 720, parcels = true }
parcel({ box = 50, shops = { { entry = 1, item = 3827, x = 20 } } })
run(300, DOOR)
expect(held(3827) == 5 and w.bought == nil, "at the door: the parcel 50 yd off, nothing else", held(3827))
parcel({ box = 100, shops = { { entry = 1, item = 3827, x = 20 } } })
expect(run(300, DOOR) == 0 and w.far == 0, "a box 100 yd off is left alone there", w.far)

-- The time at a stop is an end, and the next stop a new beginning.
world({ shops = { { entry = 1, item = 3827, x = 80 } } })
local short = { mana = 5, keep = 3000, share = 0.25, near = 150, limit = 20 }
run(25, short)
expect(run(200, short) == 0 and held(3827) == 0 and said("the time at this stop is over; busy with a vendor 5 s"), "the time over: false from then on", "busy")
w.tick = w.tick + 400
expect(run(10, short) == 10, "at the next stop it begins anew", "idle")
world()
run(200, short)
expect(not said("the time"), "a long stop with nothing to do: nothing said of it", table.concat(w.said, "; "))
-- A fight, a warrior, an old store.
world({ shops = { { entry = 1, item = 3827, x = 80 } }, fight = true })
expect(run(20) == 0, "in a fight: nothing", "busy")
world({ shops = { { entry = 1, item = 3827, x = 80 } }, power = 1 })
expect(run(20) == 0, "who has no mana: nothing", "busy")
world({ shops = { { entry = 1, item = 3827, x = 80 } }, memory = { stock_up = { at = 5 } } })
run(300)
expect(held(3827) == 5, "a store from another version: works", held(3827))
-- Nobody has any: our alchemists are told, on a board of its own, and it is taken down once it is had.
do
  local client = assert(loadfile(BRAINS .. "/../../dev/brain-checks/client/strict.lua"))()
  local board
  local function posts() wb.post = function(b, e) board[b] = client.board(b, e) return true end end
  board = {} world({ level = 65 }) posts()
  run(100)
  local p = board.wishes
  expect(p and p.side == "horde" and p.n == 5 and p.ranks[1] == 22832 and p.ranks[4] == 6149, "nobody has any: five wished for, the best rank first", p and p.n)
  w.bag = { { guid = "g", entry = 6149, count = 3 } }
  run(100)
  expect(board.wishes and board.wishes.n == 2, "three of the fourth rank held: two", board.wishes and board.wishes.n)
  w.bag[1].count = 5
  run(100)
  expect(not said("6 wished"), "no more than that", "")
  w.sellers = { Brewer = shop(300, 6149) } w.bag = {} w.tick = w.tick + 400
  run(200)
  expect(#w.told > 0 and board.wishes == nil, "ordered: the wish is taken down", #w.told)
  board = {} world({ level = 65, power = 1 }) posts()
  run(100)
  expect(board.wishes == nil, "one without mana wishes for none", "")
  -- What the alchemist makes of it.
  board = {} world({ level = 40 })
  local sup = include("supply")
  local notes = { A = { side = "horde", at = 250, kind = "mana", n = 5, ranks = { 22832, 13444, 13443, 6149 } }, B = { side = "horde", at = 250, kind = "mana", n = 4, ranks = { 6149, 3827 } },
                  C = { side = "alliance", at = 250, kind = "mana", n = 7, ranks = { 6149 } }, D = { side = "horde", at = -20000, kind = "mana", n = 9, ranks = { 6149 } }, E = { side = "horde" } }
  wb.posters = function(b) return b == "wishes" and { "A", "B", "C", "D", "E" } or {} end
  wb.posted = function(_, n) return notes[n] end
  local got = sup.wished(obs(), { [6149] = true, [3827] = true })
  expect(got[6149] == 9 and got[3827] == 4, "its own side's, not too old, each for every rank it can make", got[6149])
  board = {} world({ level = 40 }) posts()
  run(100)
  expect(board.wishes and #board.wishes.ranks == 3, "only ranks it would order: three below level 55", board.wishes and #board.wishes.ranks)
end

if bad > 0 then error(bad .. " wrong") end
