-- The auction house (market.lua): an artisan's lots, a customer's purchase, and
-- the house's mail, both sides through one pretended house and post.
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local clock, house, last_id = 1000, {}, 40
local LMP = 3385
local function stack(g, n) return { guid = g, entry = LMP, count = n } end

local function person(name, bag, money)
  local p = { name = name, guid = name .. "-guid", bag = bag, money = money, said = {}, memory = {}, errands = {}, inbox = {}, shown = {}, kept = {}, inc = {}, free = 20 }
  local id = 0
  local function errand(stage, arg) id = id + 1 p.errands[#p.errands + 1] = { id = id, stage = stage or "done", code = 0, arg = arg or 0 } return true, id end
  local function count() local n = 0 for _, i in ipairs(p.bag) do if i.entry == LMP then n = n + i.count end end return n end
  p.count = count
  p.wb = setmetatable({
    name = name, log = function(t) p.said[#p.said + 1] = t end, items = function() return p.bag end,
    item_name = function(i) return i == LMP and "Lesser Mana Potion" or "Other" .. i end,
    item = function(i) return { sell_price = i == LMP and 30 or 20, buy_price = 0 } end, sellers = function() return {} end,
    recipes = function() return name == "Brewer" and { { spell = 3173, makes = LMP, reagents = { { item = 785, count = 6 } } } } or {} end,
    kept = function() return p.kept end, keep = function(k) p.kept = k end, kept_shared = function() return {} end, keep_shared = none, kept_list = function() return {} end,
    services = function(f) return f == 0x200000 and { { entry = 8670, x = 100, y = 0, z = 0, distance = 100 } } or {} end,
    mail_waiting = function() return #p.inbox > 0 end,
    mail_list = function() p.shown = {} for i, m in ipairs(p.inbox) do p.shown[i] = m end return errand() end,
    mail = function() return p.shown end,
    mail_take = function(_, mid)
      p.took = (p.took or 0) + 1
      for i, m in ipairs(p.inbox) do
        if m.id == mid then
          table.remove(p.inbox, i)
          p.money = p.money + m.money
          for _, it in ipairs(m.items) do p.bag[#p.bag + 1] = it end
        end
      end
      return errand()
    end,
    split = function(g, n) for _, i in ipairs(p.bag) do if i.guid == g then i.count = i.count - n last_id = last_id + 1 p.bag[#p.bag + 1] = stack("cut" .. last_id, n) return true end end end,
    auction_mine = function() return errand() end,
    auction_search = function(_, q) p.query = q.name return errand() end,
    auctions = function(which)
      local l = {}
      for _, a in ipairs(house) do if which == "mine" and a.owner == p.guid or which ~= "mine" and p.query == "Lesser Mana Potion" and a.entry == LMP then l[#l + 1] = a end end
      return l
    end,
    auction_sell = function(_, g, n, bid, buyout)
      for k, i in ipairs(p.bag) do
        if i.guid == g then
          if i.count ~= n then return errand("failed") end
          table.remove(p.bag, k)
          last_id = last_id + 1
          house[#house + 1] = { id = last_id, entry = LMP, count = n, owner = p.guid, start_bid = bid, bid = 0, buyout = buyout, seller = p }
          return errand("done", last_id)
        end
      end
    end,
    auction_bid = function(_, aid, copper)
      if p.no_sale then return errand("failed") end
      for k, a in ipairs(house) do
        if a.id == aid and copper >= a.buyout then
          table.remove(house, k)
          p.money = p.money - a.buyout
          p.inbox[#p.inbox + 1] = { id = 1000 + aid, type = 2, money = 0, cod = 0, subject = LMP .. ":0:1:" .. aid .. ":" .. a.count, items = { stack("won" .. aid, a.count) } }
          if a.seller then a.seller.inbox[#a.seller.inbox + 1] = { id = 2000 + aid, type = 2, money = a.buyout, cod = 0, subject = LMP .. ":0:2:" .. aid .. ":" .. a.count, items = {} } end
        end
      end
      return errand()
    end,
  }, { __index = function() return none end })
  return p
end
local function as(p, f)
  wb, memory = p.wb, p.memory
  include = function(n) if p.inc[n] == nil then p.inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua"))() end return p.inc[n] end
  return f(include("market"), include("supply"))
end
local walked = 0
local function go() walked = walked + 1 return "going" end
local function obs(p)
  return { guid = p.guid, tick = clock * 4, time = clock, race = 1, level = 28, map = 0, x = 0, y = 0, z = 0, money = p.money, power_type = 0, free_slots = p.free,
           errands = p.errands, objects = { { guid = "box", type = 19, distance = 3 } },
           units = p.away and {} or { { guid = "keeper", npc_flags = 0x200000, distance = p.far or 3, hostile = false } } }
end

local brewer = person("Brewer", { stack("a", 20) }, 250000)
local work = { made = { [LMP] = 20 }, stat = {} }
local function sell(n) for _ = 1, n do clock = clock + 1 as(brewer, function(m, s) local o = obs(brewer) s.shop(o, work) return s.deliver(o, work, go) or m.stall(o, work, go) end) end end

brewer.away = true
sell(3)
expect(walked > 0 and #house == 0, "with stock to spare, to the auctioneer", walked)
brewer.away = false
sell(60)
expect(#house == 3 and house[1].count == 5 and house[1].buyout == house[1].start_bid, "three lots of five put up, at the price of an order", #house)
expect(brewer.count() == 5 and work.made[LMP] == 5, "five kept back for a sale by hand", brewer.count())
local price = house[1].buyout
sell(4000)
expect(#house == 3, "and those five stay", #house)

-- The customer: the cheapest it may pay for, one lot, and none while that is on its way.
house[#house + 1] = { id = 7, entry = LMP, count = 5, owner = "x", start_bid = 1, bid = 0, buyout = 5 * 30 * 8 + 5 }
local buyer = person("Buyer", {}, 5000)
local wants = { mana = 10, heal = 0, share = 0.25 }
local function shop(n, w) for _ = 1, n do clock = clock + 1 as(buyer, function(m, s) local o = obs(buyer) return m.buy(o, w or wants, go) or s.collect(o) end) end end
buyer.inbox = { { id = 5, type = 0, money = 90000, cod = 0, subject = "Kept", items = {} },
                { id = 6, type = 2, money = 0, cod = 0, subject = LMP .. ":0:1:999:5", items = { stack("old", 5) } } }
shop(30)
expect(buyer.count() == 5 and buyer.money == 5000 - price, "one lot bought at its price, and fetched from the post", buyer.count() .. " " .. buyer.money)
expect(#buyer.inbox == 2 and buyer.took == 1, "its other mail left alone, an older purchase too", #buyer.inbox)
expect(string.find(table.concat(buyer.said, "\n"), "after buying it", 1, true), "the log says how long it took", buyer.said[#buyer.said])
clock = clock + 100
local before = #house
shop(30, { mana = 20, share = 0.02 })
expect(#house == before, "nothing a small share of the purse does not bear", #house)
clock = clock + 2000
house = { { id = 8, entry = LMP, count = 5, owner = "x", start_bid = 1, bid = 0, buyout = 5 * 30 * 8 + 5 } }
shop(30, { mana = 20, share = 0.9 })
expect(#house == 1, "nor a lot far above its worth", #house)
clock = clock + 2000
house, buyer.no_sale = { { id = 9, entry = LMP, count = 5, owner = "x", start_bid = 1, bid = 0, buyout = 500 } }, true
shop(30, { mana = 20, share = 0.9 })
expect(buyer.count() == 5 and #(buyer.memory.supply.bought) == 0, "a purchase refused is not waited for", #(buyer.memory.supply.bought))

-- A customer with a mail round of its own (resident.lua) tells supply.taken of every letter it took.
do
  local m = person("Resident", {}, 5000)
  as(m, function(_, sup)
    sup.stock(obs(m), "mana")
    sup.open("mana")
    m.memory.supply.now = clock                       -- as market.buy and supply.want set it first
    m.memory.supply.bought = { { id = 44, entry = LMP, count = 5, price = 850, kind = "mana", at = clock } }
    sup.taken(obs(m), { id = 1, type = 0, money = 500, cod = 0, subject = "Hello", items = {} })
    sup.taken(obs(m), { id = 2, type = 2, money = 0, cod = 0, subject = LMP .. ":0:1:45:5", items = { stack("other", 5) } })
    expect(sup.open("mana"), "other letters: the lot is still on its way")
    sup.taken(obs(m), { id = 3, type = 2, money = 0, cod = 0, subject = LMP .. ":0:1:44:5", items = { stack("lot", 5) } })
    expect(not sup.open("mana"), "the lot come: no longer waited for, so mana may be bought again")
  end)
end

-- A smith's spare gear and a bag it sewed: up they go, one by one; what is bound to it the house refuses, once.
do
  local hers, fell = house, clock
  house, clock = {}, clock + 100000
  local m = person("Sewer", { { guid = "g1", entry = 500, count = 1, quality = 2, sell_price = 2500, inventory_type = 7 },
    { guid = "g2", entry = 501, count = 1, quality = 3, sell_price = 9000, inventory_type = 17 }, { guid = "g3", entry = 502, count = 1, quality = 2, sell_price = 900, inventory_type = 5, worn = true },
    { guid = "g4", entry = 503, count = 1, quality = 4, sell_price = 90000, inventory_type = 5 }, { guid = "g5", entry = 504, count = 1, quality = 1, sell_price = 90, inventory_type = 5 },
    { guid = "b1", entry = 4240, count = 1, quality = 1, sell_price = 300, inventory_type = 18 }, { guid = "b2", entry = 4240, count = 1, quality = 1, sell_price = 300, inventory_type = 18 } }, 1000)
  local asked = {}
  m.wb.recipes = function() return { { spell = 3757, makes = 4240, reagents = { { item = 2997, count = 3 } } } } end
  m.wb.auction_sell = function(_, g, n, bid, buyout)
    asked[g] = (asked[g] or 0) + 1
    if g == "g2" then m.errands[#m.errands + 1] = { id = 9000 + clock, stage = "failed", code = 1 } return true, 9000 + clock end
    for k, i in ipairs(m.bag) do
      if i.guid == g then
        table.remove(m.bag, k)
        house[#house + 1] = { id = clock, entry = i.entry, count = 1, owner = m.guid, start_bid = bid, bid = 0, buyout = buyout }
        m.errands[#m.errands + 1] = { id = 9000 + clock, stage = "done", arg = clock }
        return true, 9000 + clock
      end
    end
  end
  m.wb.auctions = function() local l = {} for _, x in ipairs(house) do l[#l + 1] = x end return l end
  local w = { made = { [4240] = 1 }, stat = {} }
  local function sew(n) for _ = 1, n do clock = clock + 1 as(m, function(k, s) local o = obs(m) s.shop(o, w) return k.stall(o, w, go) end) end end
  sew(100)
  local prices = {}
  for _, x in ipairs(house) do prices[x.entry] = x.buyout end
  expect(#house == 2 and prices[500] == 10000, "a green piece at four times a vendor's price", prices[500])
  expect(prices[4240] and w.made[4240] == 0 and #m.bag == 5, "and the one bag of its own make, not the other", prices[4240])
  expect(asked.g2 == 1 and not asked.g3 and not asked.g4 and not asked.g5, "nothing worn, nothing purple, nothing white", asked.g2)
  m.bag[#m.bag + 1] = { guid = "g6", entry = 505, count = 1, quality = 2, sell_price = 100, inventory_type = 8 }
  m.bag[#m.bag + 1] = { guid = "g7", entry = 506, count = 1, quality = 2, sell_price = 100, inventory_type = 9 }
  sew(4000)
  expect(asked.g2 == 1 and asked.g6 == 1 and asked.g7 == 1, "what the house refused is not brought again", asked.g2)
  -- A bag that nobody bought comes back, and is ours to sell again.
  local lot
  for _, l in ipairs(m.memory.supply.lots) do if l.entry == 4240 then lot = l end end
  m.inbox = { { id = 77, type = 2, money = 0, cod = 0, subject = "4240:0:3:" .. lot.id .. ":1", items = { { guid = "b9", entry = 4240, count = 1 } } } }
  clock = clock + 4000
  for _ = 1, 40 do clock = clock + 1 as(m, function(_, s) return s.deliver(obs(m), w, go) end) end
  expect(#m.inbox == 0 and w.made[4240] == 1, "a bag nobody bought is back in stock", w.made[4240])
  house = hers
end

-- Anybody (market.stand): what it has no use for, by its own rules, where an auctioneer is near.
do
  local hers, fell = house, clock
  house, clock = {}, clock + 200000
  local FACTS = {
    [4306] = { class = 7, sell_price = 150, buy_price = 600 }, [2289] = { class = 0, sell_price = 87, buy_price = 350 },
    [1180] = { class = 0, sell_price = 1, buy_price = 6 }, [414] = { class = 0, sell_price = 25, buy_price = 100 },
    [3827] = { class = 0, sell_price = 120, buy_price = 480 }, [3385] = { class = 0, sell_price = 30, buy_price = 120 }, [2455] = { class = 0, sell_price = 10, buy_price = 40 },
    [600] = { class = 4, sell_price = 3000, buy_price = 15000, required_level = 20 }, [601] = { class = 4, sell_price = 3000, buy_price = 15000, required_level = 20 },
    [602] = { class = 4, sell_price = 3000, buy_price = 15000, required_level = 30 }, [603] = { class = 4, sell_price = 500, buy_price = 2500 },
    [604] = { class = 2, sell_price = 90, buy_price = 400 }, [605] = { class = 12, sell_price = 90, buy_price = 400 }, [606] = { class = 7, sell_price = 90, buy_price = 400 } }
  local function thing(g, e, n, q, t) return { guid = g, entry = e, count = n, quality = q or 1, inventory_type = t or 0, sell_price = FACTS[e].sell_price, bag = 19, slot = 1 } end
  local function full() return { thing("silk", 4306, 5), thing("scroll", 2289, 2), thing("cheap", 1180, 1), thing("bread", 414, 20), thing("mp1", 3827, 5), thing("mp2", 3827, 5),
    thing("lmp", 3385, 5), thing("blue", 600, 1, 3, 5), thing("wanted", 601, 1, 3, 5), thing("soon", 602, 1, 3, 5), thing("green", 603, 1, 2, 5), thing("white", 604, 1, 1, 17),
    thing("quest", 605, 1), thing("ours", 606, 1) } end
  local m = person("Resident", full(), 20000)
  m.wb.item = function(e) return FACTS[e] end
  m.wb.recipes = function() return {} end
  m.wb.auctions = function(which) local l = {} for _, x in ipairs(house) do if which ~= "mine" or x.owner == m.guid then l[#l + 1] = x end end if l[1] then l[1].total = #l end return l end
  m.wb.auction_sell = function(_, g, n, bid, buyout)
    for k, i in ipairs(m.bag) do
      if i.guid == g then
        table.remove(m.bag, k)
        last_id = last_id + 1
        house[#house + 1] = { id = last_id, entry = i.entry, count = n, owner = m.guid, start_bid = bid, bid = 0, buyout = buyout, guid = g }
        m.errands[#m.errands + 1] = { id = 90000 + last_id, stage = "done", arg = last_id }
        return true, 90000 + last_id
      end
    end
  end
  local far, power, keep = false, 0, 0
  m.wb.services = function() return { { entry = 8670, x = 100, y = 0, z = 0, distance = far and 900 or 100 } } end
  local function stand(n)
    for _ = 1, n do
      clock = clock + 1
      as(m, function(k)
        local o = obs(m)
        o.power_type = power
        k.news(o)
        return k.stand(o, { keep = keep, food = function(e) return e == 414 end, better = function(e) return e == 601 end,
                            junk = function(i) return i.entry == 4306 or i.entry == 603 end }, go)
      end)
    end
  end
  local function up() local l = {} for _, x in ipairs(house) do l[x.guid] = x.buyout end return l end
  far = true
  stand(200)
  expect(#house == 0, "stand: no auctioneer near, nobody travels for it", #house)
  far = false
  stand(200)
  local l = up()
  expect(l.silk == 3000 and l.scroll == 700, "cloth and scrolls at what a vendor would ask for them", tostring(l.silk) .. " " .. tostring(l.scroll))
  expect(l.blue == 18000 and l.green == 2000, "pieces it does not wear at six and four times a vendor's price", tostring(l.blue) .. " " .. tostring(l.green))
  expect(not l.wanted and not l.soon, "what it would wear, or will in two levels, stays", "")
  expect(not l.bread and not l.white and not l.quest and not l.ours, "food, white pieces, quest things and what its rules keep stay", "")
  expect(not l.cheap, "nothing whose keep at the house costs more than it brings", l.cheap)
  expect((l.mp1 and 1 or 0) + (l.mp2 and 1 or 0) == 1 and l.lmp == 600, "five of its best mana potions stay, the rest go", tostring(l.mp1) .. tostring(l.mp2) .. tostring(l.lmp))
  expect(string.find(table.concat(m.said, "\n"), "lots at the alliance house", 1, true), "how many lots stand there is told", table.concat(m.said, "; "))
  local n = #house
  stand(4000)
  expect(#house == n, "and nothing twice", #house - n)
  -- Sold, and come back.
  local silk, scroll
  for _, x in ipairs(house) do if x.guid == "silk" then silk = x.id elseif x.guid == "scroll" then scroll = x.id end end
  m.wb.auction_notices = function() return { { auction = silk, item = 4306, ours = true, bid = 3000 }, { auction = scroll, item = 2289, ours = true, bid = 0 }, { auction = 1, item = 9, ours = false, bid = 5 } } end
  m.bag = { thing("scroll", 2289, 2), thing("green2", 603, 1, 2, 5) }
  house = {}
  stand(4000)
  local said = table.concat(m.said, "\n")
  expect(string.find(said, "market: sold 5 Other4306 for 3000c", 1, true) and select(2, string.gsub(said, "market: sold", "")) == 1, "what was sold is told, once", said)
  expect(up().scroll == 494, "what nobody bought is put up again for less", up().scroll)
  -- A piece that came back is offered for less, each time half way down to where a vendor pays as much, then no more.
  local asks = {}
  m.bag, m.wb.auction_notices = { thing("coat", 600, 1, 3, 5), thing("rag", 2289, 2) }, function() return {} end
  for round = 1, 9 do
    house = {}
    clock = clock + 13 * 3600
    m.memory.supply.unsold = nil
    if round == 6 then                                     -- the world was restarted meanwhile: only what is kept remains
      local k = m.kept.supply
      m.memory = { supply = nil }
      m.kept = { supply = k }
    end
    stand(200)
    asks[#asks + 1] = up().coat
    if up().coat then m.bag[#m.bag + 1] = thing("coat", 600, 1, 3, 5) end
    for i = 1, 2 do m.bag[#m.bag + 1] = thing("silk" .. round .. i, 4306, 5) end      -- always something else worth the walk
  end
  local falls = true
  for i = 2, #asks do falls = falls and asks[i] < asks[i - 1] end
  expect(asks[1] == 18000 and asks[2] == 10815 and falls and #asks < 9 and asks[#asks] > 3000 * 1.2, "a coat nobody buys: cheaper each time, never near what a vendor gives", table.concat(asks, " "))
  print("ok   ", "(its prices: " .. table.concat(asks, " ") .. ")")
  -- One that sold is asked for at what it brought.
  m.memory.supply.asks["600"] = { p = 7000 }
  house, clock, m.bag = {}, clock + 13 * 3600, { thing("coat2", 600, 1, 3, 5), thing("silkz", 4306, 5) }
  stand(200)
  expect(up().coat2 == 7000, "what sold is asked for again", up().coat2)
  -- A purse that must keep what it has, and one who has no mana. A store from before: no lots, no visits known.
  m = person("Resident", full(), 20000)
  local w2 = m.wb
  house = {}
  w2.item, w2.recipes = function(e) return FACTS[e] end, function() return {} end
  w2.auctions = function() return {} end
  local sold = {}
  w2.auction_sell = function(_, g) sold[g] = true for k, i in ipairs(m.bag) do if i.guid == g then table.remove(m.bag, k) break end end m.errands[#m.errands + 1] = { id = 70000 + clock, stage = "done", arg = clock } return true, 70000 + clock end
  m.memory.supply = { orders = {}, jobs = {} }
  keep = 20000
  stand(200)
  expect(next(sold) == nil, "what the purse must keep is not spent on lots", next(sold))
  keep, power = 0, 1
  clock = clock + 4000
  stand(200)
  expect(sold.mp1 and sold.mp2 and sold.lmp, "who has no mana keeps no mana potions; an older store serves", "")
  house, clock = hers, clock
end

-- A piece to wear (market.buy, gear): the best it can pay for, over several pages, one an hour.
do
  local hers = house
  clock = clock + 300000
  local rows, asked, bids, told = {}, {}, {}, 0
  local function lot(id, entry, buyout, class, owner) rows[#rows + 1] = { id = id, entry = entry, count = 1, owner = owner or "x", buyout = buyout, bid = 0, class = class } end
  local GOOD = { [700] = 20, [701] = 30, [702] = 40, [703] = 30, [705] = 50, [706] = 60 }
  lot(1, 700, 1000, 4) lot(2, 703, 1500, 4) lot(3, 701, 1800, 4) lot(4, 704, 1900, 4) lot(5, 706, 1950, 4, "Wearer-guid") lot(6, 702, 9000, 4) lot(7, 705, 1999, 2)
  local m = person("Wearer", {}, 10000)
  m.wb.item = function(e) told = told + 1 if told < 4 then return nil end return { sell_price = e == 705 and 100 or 500, class = 4 } end
  m.wb.auction_search = function(_, q) asked[#asked + 1] = q return true, (function() m.errands[#m.errands + 1] = { id = 5000 + #asked, stage = "done", code = 0 } return 5000 + #asked end)() end
  m.wb.auctions = function()
    local q, l, n = asked[#asked], {}, 0
    for _, r in ipairs(rows) do if r.class == q.class then n = n + 1 if n > q.start and #l < 2 then l[#l + 1] = r end end end
    for _, r in ipairs(l) do r.total = n end
    return l
  end
  m.wb.auction_bid = function(_, id, c) bids[#bids + 1] = id .. ":" .. c m.errands[#m.errands + 1] = { id = 6000 + #bids, stage = "done", code = 0 } return true, 6000 + #bids end
  local w3 = { mana = 0, heal = 0, share = 0.2, gear = function(e) return GOOD[e] end }
  m.memory.supply = { orders = {}, jobs = {}, purchase_rest = clock + 1700 }      -- a store from before, just back from an empty shelf of potions
  local function shop2(n, w) for _ = 1, n do clock = clock + 1 as(m, function(k) return k.buy(obs(m), w or w3, go) end) end end
  shop2(60)
  expect(#bids == 1 and bids[1] == "2:1500", "gear: the best it can pay for, of two as good the cheaper; never its own, nor one far above its worth", table.concat(bids, " "))
  expect(asked[1] and asked[1].usable == true and asked[1].quality == 2 and asked[1].class == 4, "only what we can use is asked for", "")
  local most, weapons = 0, false
  for _, q in ipairs(asked) do most = math.max(most, q.start) weapons = weapons or q.class == 2 end
  expect(most == 4 and weapons, "page after page until they cost too much, then the weapons", most)
  expect(m.memory.supply.bought[1] and m.memory.supply.bought[1].kind == "gear", "and it is waited for at the post", "")
  shop2(3000)
  expect(#bids == 1, "no second one within the hour", #bids)
  clock = clock + 3600
  shop2(60)
  expect(#bids == 1, "nor while the first is on its way", #bids)
  m.memory.supply.bought = {}
  GOOD = {}
  shop2(60)
  expect(#bids == 1 and string.find(table.concat(m.said, "\n"), "nothing to wear for up to 2000c", 1, true), "nothing it would wear: nothing bought, and said", m.said[#m.said])
  local n = #asked
  shop2(1000)
  expect(#asked == n, "and not asked again for half an hour", #asked - n)
  clock = clock + 4000
  GOOD = { [700] = 20 }
  shop2(60, { mana = 0, heal = 0, share = 0.2, keep = 9500, gear = w3.gear })
  expect(#bids == 1, "what the purse must keep is not spent on a coat", #bids)
  house = hers
end

-- What its lots brought; the letter says which, and nothing else is opened.
local purse = brewer.money
brewer.inbox[#brewer.inbox + 1] = { id = 1, type = 0, money = 1212778, cod = 0, subject = "Sold bag clutter", items = {} }
brewer.inbox[#brewer.inbox + 1] = { id = 2, type = 2, money = 5000, cod = 0, subject = LMP .. ":0:2:998:5", items = {} }
clock = clock + 4000
sell(60)
expect(brewer.money == purse + price and work.stat.earned == price, "the artisan fetches what its lot brought, only that", brewer.money - purse)
expect(#brewer.inbox == 2, "gold kept there and a sale it does not know stay", #brewer.inbox)

-- A visit broken off (switched off half way) does not keep the parcels waiting for ever.
brewer.memory.supply.stall = { at = clock, tried = {} }
local out = 0
brewer.wb.mail_send = function() out = out + 1 return true, 0 end
brewer.memory.supply.jobs = { { to = "somebody", entry = LMP, count = 5, price = 150, at = clock } }
for _ = 1, 1300 do clock = clock + 1 as(brewer, function(m, s) return s.deliver(obs(brewer), work, go) end) end
expect(out > 0, "a visit broken off does not hold up the parcels", out)

-- Behind a counter: no nearer than four and a half yards (seven stood there for ten minutes, 26 Dec).
do
  local c = person("Counter", {}, 5000)
  c.far = 4.5
  local asked = 0
  c.wb.approach = function() asked = asked + 1 if asked < 3 then return nil, "planning: the approach is being worked out" end return nil, "cannot get closer: the closest reachable point is 4.5 yd from it" end
  house = { { id = 11, entry = LMP, count = 5, owner = "x", start_bid = 1, bid = 0, buyout = 500 } }
  local function round(n) for _ = 1, n do clock = clock + 1 as(c, function(m, s) local o = obs(c) return m.buy(o, wants, go) or s.collect(o) end) end end
  round(30)
  expect(c.count() == 5 and asked == 3, "no nearer to be had: asked from there, and bought", c.count() .. " " .. asked)
  -- And one the server does not hear from there: left alone, by the other kinds of visit as well.
  local q = person("Unheard", {}, 5000)
  q.far, asked = 4.5, 5
  q.wb.approach = c.wb.approach
  local searches, busy = 0, 0
  q.wb.auction_search = function() searches = searches + 1 return true, 9000 + searches end
  local both = { mana = 10, heal = 0, share = 0.25, gear = function() end }
  for _ = 1, 600 do clock = clock + 1 if as(q, function(m) return m.buy(obs(q), both, go) end) then busy = busy + 1 end end
  expect(searches == 1 and busy < 30, "no answer from there: over in seconds, for potions and gear alike", searches .. " " .. busy)
  expect(string.find(table.concat(q.said, "\n"), "no answer from the auctioneer 4.5 yd off", 1, true), "and told", q.said[#q.said])
end

if bad > 0 then error(bad .. " wrong") end
