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
           units = p.away and {} or { { guid = "keeper", npc_flags = 0x200000, distance = 3, hostile = false } } }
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

if bad > 0 then error(bad .. " wrong") end
