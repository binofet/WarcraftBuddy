-- Potions by order (supply.lua), both sides against each other: the price list,
-- an order, the parcel with its charge, the payment; and what is refused.
local inc = {}
function include(n) if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua"))() end return inc[n] end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local NAMES = { [3385] = "Lesser Mana Potion", [785] = "Mageroyal", [3820] = "Stranglekelp", [3371] = "Empty Vial" }
local COST = { [3385] = { 30, 0 }, [785] = { 20, 0 }, [3820] = { 100, 0 }, [3371] = { 1, 4 } }
local clock, post, shared, kept, wires = 1000, {}, {}, {}, {}
local people, boards, reads = {}, {}, 0

-- Two characters, each with its own memory, bags and mailbox at its feet.
local function person(name, race, bag, money)
  local p = { name = name, guid = string.format("%016x", #name), bag = bag, money = money, said = {}, memory = {}, errands = {}, race = race, inbox = {} }
  local id = 0
  local function errand(stage, code) id = id + 1 p.errands[#p.errands + 1] = { id = id, stage = stage or "done", code = code or 0 } return true, id end
  p.wb = setmetatable({
    name = name, log = function(t) p.said[#p.said + 1] = t end, items = function() return p.bag end,
    item_name = function(i) return NAMES[i] end, item = function(i) return COST[i] and { sell_price = COST[i][1], buy_price = COST[i][2] } end,
    sellers = function(i) return i == 3371 and { {} } or {} end,
    recipes = function() return name == "Brewer" and { { spell = 3173, makes = 3385, reagents = { { item = 785, count = 1 }, { item = 3820, count = 1 }, { item = 3371, count = 1 } } } } or {} end,
    kept = function() return kept[name] or {} end, keep = function(k) kept[name] = k end,
    post = function(b, t) boards[b] = boards[b] or {} boards[b][string.lower(name)] = t return true end,
    posters = function(b) local l = {} for n in pairs(boards[b] or {}) do l[#l + 1] = n end return l end,
    posted = function(b, n) reads = reads + 1 return (boards[b] or {})[n] or {} end,
    kept_list = function() error("no reading of everybody's files") end,
    kept_shared = function(n) return shared[string.lower(n or name)] or {} end, keep_shared = function(k) shared[string.lower(name)] = k end,
    tell = function(to, text) wires[#wires + 1] = { from = string.lower(name), to = to, text = text } return true end,
    object_spawns = function() return {} end, mail_waiting = function() return #p.inbox > 0 end,
    mail_list = function() p.shown = {} for i, m in ipairs(p.inbox) do p.shown[i] = m end return errand() end,
    mail = function() return p.shown end,
    mail_send = function(_, to, subject, _, copper, guids, cod)
      if p.no_post then return errand("failed", 4) end
      local items = {}
      for _, g in ipairs(guids) do for i, it in ipairs(p.bag) do if it.guid == g then items[#items + 1] = it table.remove(p.bag, i) break end end end
      post[#post + 1] = { to = to, mail = { id = #post + 1, type = 0, sender = p.guid, money = copper, cod = cod, subject = subject, items = items }, from = p }
      return errand(p.silent and "unknown")
    end,
    mail_take = function(_, mid)
      for i, m in ipairs(p.inbox) do
        if m.id == mid then
          table.remove(p.inbox, i)
          p.money = p.money + m.money - m.cod
          for _, it in ipairs(m.items) do p.bag[#p.bag + 1] = it end
          if m.cod > 0 then local s = m.from s.inbox[#s.inbox + 1] = { id = 500 + mid, type = 0, money = m.cod, cod = 0, subject = m.subject, sender = p.guid, items = {} } end
        end
      end
      return errand(p.mute and "unknown")
    end,
  }, { __index = function() return none end })
  p.supply = nil
  people[string.lower(name)] = p
  return p
end
local function as(p, f, ...)
  wb, memory = p.wb, p.memory
  if not p.supply then p.supply = assert(loadfile(BRAINS .. "/supply.lua"))() end
  return f(p.supply, ...)
end
local function obs(p)
  return { guid = p.guid, tick = clock * 4, time = clock, race = p.race, level = 28, map = 0, x = 0, y = 0, z = 0, money = p.money, power_type = 0, free_slots = 10,
           errands = p.errands, objects = { { guid = "box", type = 19, distance = 3 } }, units = {} }
end
local function talk()
  while #wires > 0 do
    local w = table.remove(wires, 1)
    if people[w.to] then as(people[w.to], function(s) return s.heard(w.from, w.text) end) end
  end
end
local function carry() for _, m in ipairs(post) do local to = people[string.lower(m.to)] m.mail.from = m.from to.inbox[#to.inbox + 1] = m.mail end post = {} end
local function potions(p) local n = 0 for _, i in ipairs(p.bag) do if i.entry == 3385 then n = n + i.count end end return n end
local function stack(g, n) return { guid = g, entry = 3385, count = n } end

local seller = person("Brewer", 1, { stack("a", 5), stack("b", 5), stack("c", 5), stack("d", 4) }, 250000)
local buyer = person("Buyer", 3, {}, 12000)
local work = { made = { [3385] = 19 }, stat = {} }
local function sell() as(seller, function(s) s.shop(obs(seller), work) s.deliver(obs(seller), work, none) end) end
local function buy() as(buyer, function(s) s.want(obs(buyer), { mana = 10, heal = 5 }) return s.collect(obs(buyer)) end) end
local function run(seconds) for _ = 1, seconds do clock = clock + 1 sell() buy() talk() end end

sell()
local good = boards.sellers.brewer.goods[1]
expect(good and good.price == 150 and good.stock == 19 and good.lot == 4, "the price list: cost, a seventh and postage", good and good.price)
run(20)
expect(#post == 1 and post[1].to == "Buyer" and post[1].mail.cod == 1500, "ten ordered, posted with 15 silver to pay", post[1] and post[1].mail.cod)
expect(work.made[3385] == 9 and work.stat.delivered == 10, "and off the stock", work.made[3385])
expect(potions(buyer) == 0 and #buyer.memory.supply.orders == 1, "one order open while it is on the road", #buyer.memory.supply.orders)
run(100)
expect(#post == 1, "no second order meanwhile", #post)

-- A stranger's parcel, and one dearer than agreed, are not paid for.
buyer.inbox[1] = { id = 900, type = 0, money = 0, cod = 9000, items = { stack("x", 5) } }
buyer.inbox[3] = { id = 902, type = 0, sender = "00000000000000ff", money = 0, cod = 700, items = { stack("z", 5) } }
buyer.inbox[2] = { id = 901, type = 0, money = 0, cod = 10, items = { { guid = "y", entry = 785, count = 1 } } }
clock = clock + 400
run(20)
expect(buyer.money == 12000 and #buyer.inbox == 3, "a parcel that is dearer, not ours or from somebody else is left in the box", buyer.money)
clock = clock + 3600
carry()
run(20)
expect(potions(buyer) == 10 and buyer.money == 10500, "ours is taken and paid", potions(buyer))
expect(#buyer.memory.supply.orders == 0, "the order is closed, and with ten in the bags no other begins", #buyer.memory.supply.orders)
clock = clock + 1900
run(20)
expect(work.stat.earned == 1500, "the artisan fetches the payment", work.stat.earned)

-- The answer to taking a parcel is lost: the order closes by the money, on whichever side sees it first.
do
  local stock, made, orders = seller.bag, work.made[3385], buyer.bag
  local function fresh()
    buyer.bag, buyer.memory.supply.orders = {}, {}
    buyer.memory.supply.look_again, buyer.memory.supply.asked = nil, {}
    buyer.money, work.made[3385] = 12000, 10
    seller.bag = { stack("n1" .. clock, 5), stack("n2" .. clock, 5) }
  end
  fresh()
  clock = clock + 4000
  run(30)
  expect(#buyer.memory.supply.orders == 1 and buyer.memory.supply.orders[1].stage == "sent", "another ten on the road", #buyer.memory.supply.orders)
  clock = clock + 3600
  carry()
  buyer.mute = true
  run(25)
  expect(potions(buyer) == 10 and #buyer.memory.supply.orders == 0, "no answer, but the purse is lighter: closed", #buyer.memory.supply.orders)
  buyer.mute = nil
  -- A mail round of its own never tells supply.lua: the artisan's word does, but not about an order made since.
  local at = clock
  buyer.memory.supply.orders = { { kind = "mana", entry = 3385, count = 10, price = 150, seller = "brewer", at = at - 100, stage = "sent" } }
  as(buyer, function(m) m.stock(obs(buyer), "mana") buyer.memory.supply.now = clock m.heard("Brewer", "supply:paid 3385 10 500") end)
  expect(#buyer.memory.supply.orders == 1, "money for an older parcel closes no newer order", #buyer.memory.supply.orders)
  as(buyer, function(m) m.heard("Brewer", "supply:paid 3385 10 60") end)
  expect(#buyer.memory.supply.orders == 0, "money for this one does", #buyer.memory.supply.orders)
  clock = clock + 1900
  local told = #wires
  run(20)
  expect(string.find(table.concat(buyer.said, "\n") .. table.concat(seller.said, "\n"), "paid 1500c", 1, true), "the artisan has the second payment", told)
  seller.bag, work.made[3385], work.stat.earned, buyer.bag = stock, made, 1500, orders
end

-- Its own mail besides is left alone: gold and things kept there are not payments.
seller.inbox = { { id = 700, type = 0, money = 1212778, cod = 0, subject = "Sold bag clutter", items = {} },
                 { id = 701, type = 0, money = 0, cod = 0, subject = "Alchemy supplies", items = { stack("kept", 20) } },
                 { id = 702, type = 0, money = 1500, cod = 0, subject = "Lesser Mana Potion", items = {} } }
local purse = seller.money
clock = clock + 1900
run(20)
expect(#seller.inbox == 3 and seller.money == purse, "gold, supplies and a price already paid once stay in the box", #seller.inbox)
-- A parcel nobody took comes back, and is stock again.
seller.memory.supply.sent = { { to = "buyer", entry = 3385, count = 5, cod = 750, subject = "Lesser Mana Potion" } }
seller.inbox = { { id = 703, type = 0, money = 0, cod = 0, subject = "Lesser Mana Potion", items = { stack("back", 5) } } }
local before = work.made[3385]
clock = clock + 1900
run(20)
expect(#seller.inbox == 0 and work.made[3385] == before + 5, "a parcel come back is stock again", work.made[3385])
work.made[3385] = before
for i = #seller.bag, 1, -1 do if seller.bag[i].guid == "back" then table.remove(seller.bag, i) end end

-- The post says nothing, but the bags show it gone: counted as sent, never sent twice.
buyer.bag, buyer.inbox, seller.silent = {}, {}, true
clock = clock + 1900
run(60)
expect(#post == 1 and work.made[3385] == 0 + 9 - post[1].mail.items[1].count - (post[1].mail.items[2] and post[1].mail.items[2].count or 0), "no answer: the bags decide, one parcel only", #post)
seller.silent = nil

-- Refused outright: the customer is told, the stock stays, another try only later.
post, buyer.memory, kept.Buyer, seller.no_post = {}, {}, nil, true
seller.bag, work.made[3385], seller.memory.supply.jobs = { stack("e", 5) }, 5, {}
clock = clock + 3600
run(70)
expect(work.made[3385] == 5 and #post == 0 and #buyer.memory.supply.orders == 0, "a parcel refused: still ours, the order dropped", work.made[3385])
seller.no_post = nil

-- Nobody of the other side is a customer; a poor one orders only what a fifth of its purse buys.
local other = person("Orc", 2, {}, 50000)
for _ = 1, 10 do clock = clock + 1 as(other, function(s) s.want(obs(other), { mana = 10 }) end) end
expect(#wires == 0, "no order across the sides", #wires)
local poor = person("Poor", 1, {}, 500)
for _ = 1, 10 do clock = clock + 1 sell() as(poor, function(s) s.want(obs(poor), { mana = 10 }) end) end
expect(#wires == 0, "nor one that a fifth of the purse does not bear", #wires)

-- Asked only every ten seconds (a resident).
do
  local far = person("Far", 1, {}, 50000)
  reads = 0
  local asked
  for i = 1, 30 do
    clock = clock + 10
    sell()
    as(far, function(s) s.want(obs(far), { mana = 10 }) end)
    if #wires > 0 then asked = asked or i end
  end
  expect(asked and asked <= 2, "the seller on the board: found at once", asked)
  expect(reads <= 6, "and only the board's entries read, once a minute", reads)
  local posters = far.wb.posters
  far.wb.posters, far.memory, kept.Far, wires = false, {}, nil, {}
  for _ = 1, 5 do clock = clock + 61 as(far, function(s) s.want(obs(far), { mana = 10 }) end) end
  expect(#wires == 0, "a client without the board finds nobody", #wires)
  far.wb.posters = posters
  wires = {}
end

buyer.memory.supply.orders, buyer.bag, buyer.memory.supply.refused = {}, {}, {}
clock = clock + 1
as(buyer, function(s) for _ = 1, 10 do s.want(obs(buyer), { mana = 10, keep = buyer.money - 100 }) end end)
expect(#wires == 0, "nor one that would eat into money kept for repairs", #wires)

-- ---------------- by hand: the two in sight of each other
local win                                            -- the one trade window: who asked, what each side put in
local last = {}
local function side_of(p) return win and (win.a == p and 1 or win.b == p and 2) or nil end
local function close(how) last[win.a.name], last[win.b.name] = how, how win = nil end
local function trader(p)
  p.wb.trade_ask = function(g) for _, q in pairs(people) do if q.guid == g and not win then win = { a = p, b = q, items = { {}, {} }, gold = { 0, 0 }, ok = {} } end end return true end
  p.wb.trade_last = function() return last[p.name] end
  p.wb.trade_cancel = function() if win then close("cancelled") end return true end
  p.wb.trade_agree = function() win.open = true return true end
  p.wb.trade_gold = function(c) win.gold[side_of(p)] = c win.ok = {} return true end
  p.wb.trade_put = function(g)
    for _, i in ipairs(p.bag) do if i.guid == g then table.insert(win.items[side_of(p)], i) win.ok = {} return true end end
    return false
  end
  p.wb.trade_accept = function()
    win.ok[side_of(p)] = true
    if win.ok[1] and win.ok[2] then
      local w = win
      for me, who in ipairs({ w.a, w.b }) do
        local to = me == 1 and w.b or w.a
        for _, i in ipairs(w.items[me]) do for k, x in ipairs(who.bag) do if x == i then table.remove(who.bag, k) break end end to.bag[#to.bag + 1] = i end
        who.money, to.money = who.money - w.gold[me], to.money + w.gold[me]
      end
      close("complete")
    end
    return true
  end
  p.wb.trade = function()
    local me = side_of(p)
    if not me then return nil end
    local you = 3 - me
    if not win.open then return { with = (me == 1 and win.b or win.a).guid, stage = me == 1 and "asking" or "asked" } end
    return { with = (me == 1 and win.b or win.a).guid, stage = "open", we_accepted = win.ok[me], they_accepted = win.ok[you],
             our_gold = 0, their_gold = win.gold[you], our_items = {}, their_items = win.items[you] }   -- as the client has it: our own side is not shown
  end
end
trader(seller) trader(buyer)
local gap, fighting, walked, unseen = 20, false, nil, false
seller.wb.approach = function() gap = 4 end
local function look(p, q)
  local o = obs(p)
  o.units = unseen and {} or { { guid = q.guid, is_player = true, hostile = false, distance = gap } }
  o.in_combat = p == buyer and fighting
  return o
end
local place                                         -- where the customer says it stays
local function walk(_, p) walked = p gap = 20 return "going" end
local function beside(seconds, ask)
  for _ = 1, seconds * 2 do
    clock = clock + 0.5
    local so, bo = look(seller, buyer), look(buyer, seller)
    as(seller, function(s) s.shop(so, work) return s.hand(so, work) or s.meet(so, work, walk) or s.deliver(so, work, none) end)
    as(buyer, function(s) if s.hand(bo) then return end if ask then s.want(bo, { mana = 10, meet = place }) end end)
    talk()
  end
end
local function fresh(count)
  post, buyer.bag, buyer.memory, buyer.money, seller.memory, seller.money, kept, win, gap = {}, {}, {}, 12000, {}, 250000, {}, nil, 20
  seller.bag, work.made[3385], work.stat = { stack("p", count), stack("q", count) }, 2 * count, {}
  clock = clock + 4000
end

fresh(5)
beside(20, true)
expect(potions(buyer) == 10 and buyer.money == 10500 and seller.money == 251500, "near each other: ten sold by hand for 15 silver", potions(buyer) .. " " .. buyer.money)
expect(#post == 0 and work.made[3385] == 0 and work.stat.delivered == 10 and work.stat.earned == 1500, "nothing by post, off the stock, counted", #post)
expect(#buyer.memory.supply.orders == 0 and #seller.memory.supply.jobs == 0, "and closed on both sides", #seller.memory.supply.jobs)

-- A buyer who puts in less than the price gets nothing, and after three tries it goes by post.
fresh(5)
local pay = buyer.wb.trade_gold
buyer.wb.trade_gold = function(c) return pay(c - 1) end
beside(400, true)
expect(potions(buyer) == 0 and seller.money == 250000, "a copper short: not accepted", seller.money)
expect(#post == 1 and post[1].mail.cod == 1500, "after three tries, by post with the charge", #post)
buyer.wb.trade_gold = pay

-- A seller who puts in something else is not paid.
fresh(5)
local put = seller.wb.trade_put
seller.wb.trade_put = function() table.insert(win.items[1], { guid = "junk", entry = 785, count = 5 }) return true end
beside(30, true)
expect(buyer.money == 12000, "another thing in the window: no money for it", buyer.money)
seller.wb.trade_put = put

-- Out of sight, but staying at a place it named: the artisan goes there.
fresh(5)
gap, place = 500, { map = 0, x = -80.5, y = 60, z = 9.25 }
as(seller, function(s) s.shop(look(seller, buyer), work) end)
clock = clock + 1
as(buyer, function(s) for _ = 1, 8 do s.want(look(buyer, seller), { mana = 10, meet = place }) end end)
expect(as(buyer, function(s) return s.waiting(look(buyer, seller)) end), "the customer waits at its place")
beside(20, true)
expect(walked and walked.x == -80.5 and math.abs(walked.z - 9.25) < 0.1, "the artisan goes there", walked and walked.z)
expect(potions(buyer) == 10 and #post == 0, "and sells by hand", potions(buyer))
expect(not as(buyer, function(s) return s.waiting(look(buyer, seller)) end), "after which nobody waits")
fresh(5)
gap, place = 500, { map = 1, x = 0, y = 0, z = 0 }
beside(20, true)
expect(#post == 1, "a place on another map: by post", #post)
place = nil

-- Never in a fight, and a trade that is not about an order is left alone.
fresh(5)
fighting = true
beside(30, true)
expect(potions(buyer) == 0 and buyer.money == 12000, "no trade in a fight", buyer.money)
fighting = false
fresh(5)
win = { a = other, b = buyer, items = { {}, {} }, gold = { 0, 0 }, ok = {} }
expect(as(buyer, function(s) return s.hand(look(buyer, seller)) end) == false and win and not win.open, "a trade with no order behind it is somebody else's to answer", win)

-- Not the whole order in the window: no money for it either.
fresh(5)
seller.wb.trade_put = function(g) if g == "q" then return true end return put(g) end
beside(30, true)
expect(buyer.money == 12000 and potions(buyer) == 0, "half of what was ordered: refused", buyer.money)
seller.wb.trade_put = put

-- One stack of twenty, ten ordered: it is cut, and exactly ten are sold.
fresh(5)
seller.bag, work.made[3385] = { stack("big", 20) }, 20
local cuts = 0
seller.wb.split = function(g, n)
  for _, i in ipairs(seller.bag) do if i.guid == g then i.count = i.count - n cuts = cuts + 1 seller.bag[#seller.bag + 1] = stack("cut" .. cuts, n) return true end end
end
beside(30, true)
expect(cuts == 1 and potions(buyer) == 10 and potions(seller) == 10 and buyer.money == 10500, "a stack is cut to what was ordered", cuts .. " " .. potions(buyer))

-- Order after order of the same size from one stack: each is cut for. A cut that never comes is given up after three
-- tries, and tried afresh for an order a minute later.
do
  fresh(5)
  seller.bag = { stack("big", 40) }
  local s, sold, cut = { }, 0, seller.wb.split
  local function order()
    local guids, n
    for _ = 1, 40 do
      clock = clock + 0.5
      guids, n = as(seller, function(m) return m.own.exact(obs(seller), s, 3385, 5) end)
      if guids then break end
    end
    return guids, n
  end
  for _ = 1, 6 do
    local guids, n = order()
    if n == 5 then
      sold = sold + 1
      for i, it in ipairs(seller.bag) do if it.guid == guids[1] then table.remove(seller.bag, i) break end end
    end
  end
  expect(sold == 6, "six orders of five from one stack: six cuts", sold)
  local tries = 0
  s = {}
  seller.wb.split = function() tries = tries + 1 return true end
  local _, n = order()
  expect(n == 0 and tries == 3, "a cut that never comes: three tries, then no", tostring(n) .. " " .. tries)
  clock = clock + 61
  order()
  expect(tries == 6, "and tried afresh a minute later", tries)
  seller.wb.split = cut
end

-- Three left, a lot of three on the board, two asked for: sold where a stack can be cut, refused where it cannot.
local function asks_two(cut)
  fresh(5)
  seller.bag, work.made[3385] = { stack("few", 3) }, 3
  seller.wb.split = cut
  as(seller, function(s) s.shop(obs(seller), work) end)
  wires = {}
  as(seller, function(s) s.heard("buyer", "supply:order 3385 2 99999 " .. buyer.guid) end)
  local answer = wires[1] and wires[1].text or ""
  wires = {}
  return string.match(answer, "^supply:(%a+)")
end
expect(asks_two(seller.wb.split) == "yes", "fewer than the lot on the board are sold where a stack can be cut", "no")
expect(asks_two(false) == "no", "and refused where it cannot", "yes")
do
  fresh(5)
  seller.bag, work.made[3385] = { stack("last", 5) }, 5
  as(seller, function(s) s.shop(obs(seller), work) end)
  wires = {}
  as(seller, function(s) s.heard("first", "supply:order 3385 5 99999 " .. buyer.guid) s.heard("second", "supply:order 3385 5 99999 " .. buyer.guid) end)
  wires = {}
  local told = false
  for _, t in ipairs(seller.said) do if string.find(t, "second asked for 5 .*: no, sold out") then told = true end end
  expect(told, "the last of it gone to another a moment ago: refused as sold out", seller.said[#seller.said])
  local up
  for name, list in pairs(boards.sellers or {}) do
    if name == "brewer" then for _, g in ipairs(list.goods or {}) do if g.entry == 3385 then up = g.stock end end end
  end
  expect(up == nil, "and it is off the price list at once, without our working on", up)
end
seller.wb.split = nil

-- A crowd: the customer stands where it said, but obs.units has no room for it.
fresh(5)
unseen, place = true, { map = 0, x = 1, y = 0, z = 0 }
local riding = true
seller.wb.mounted, seller.wb.dismount = function() return riding end, function() riding = false end
for _ = 1, 60 do
  clock = clock + 0.5
  local so, bo = look(seller, buyer), look(buyer, seller)
  as(seller, function(s) s.shop(so, work) return s.hand(so, work) or s.meet(so, work, function() return "there" end) end)
  as(buyer, function(s) if s.hand(bo) then return end s.want(bo, { mana = 10, meet = place }) end)
  talk()
end
expect(potions(buyer) == 10 and buyer.money == 10500 and not riding, "in a crowd, unseen at its place: asked by its guid, off the mount, and sold to", potions(buyer))
seller.wb.mounted, seller.wb.dismount, unseen, place = nil, nil, false, nil
fresh(5)
-- A place named only after the order was taken: the artisan is told, and the parcel does not go.
do
  fresh(5)
  local was = { map = 0, x = -80.5, y = 60, z = 9.25 }
  seller.no_post, gap, place = nil, 500, nil
  local function step(n)
    for _ = 1, n do
      clock = clock + 0.5
      local so, bo = look(seller, buyer), look(buyer, seller)
      as(seller, function(s) s.shop(so, work) end)
      as(buyer, function(s) s.want(bo, { mana = 10, meet = place }) end)
      talk()
    end
  end
  step(4)
  local job = seller.memory.supply.jobs[1]
  expect(job and not job.place, "an order without a place", job and job.place)
  clock = clock + 1000
  place = was
  step(4)
  expect(job and job.place and job.place.x == was.x, "a place named later reaches the artisan", job and job.place)
  expect(as(buyer, function(s) return s.waiting(look(buyer, seller)) end), "and the customer waits there, from that moment", nil)
  local n = #buyer.said
  step(10)
  expect(#buyer.said == n, "told once", buyer.said[#buyer.said])
  local a = {}
  local on = as(seller, function(s) return s.meet(look(seller, buyer), { made = {}, stat = {} }, function() a.walked = true return "going" end) end)
  expect(on and a.walked and not job.post, "who rides there, long after the order itself", job.post)
  fresh(5)
  place = nil
end

-- Once an hour the log says what was looked for, ordered or not.
do
  local poor = person("Poor", 1, {}, 90)
  local function look(n) for _ = 1, n do clock = clock + 10 as(poor, function(s) s.want(obs(poor), { mana = 5, heal = 5, share = 0.2 }) end) end end
  as(seller, function(s) s.shop(obs(seller), work) end)
  look(300)
  expect(#poor.said == 1 and poor.said[1] == "supply: board 1 sellers; short heal 5 mana 5; most 18", "one who cannot pay says so, once an hour", poor.said[1])
  look(100)
  expect(#poor.said == 2, "and again the next hour", #poor.said)
end
fresh(5)

-- A parcel on its way: not a step to the post before the server says mail lies there.
do
  fresh(5)
  buyer.inbox = {}
  as(seller, function(s) s.shop(obs(seller), work) end)
  local lists, checks, list = 0, 0, buyer.wb.mail_list
  buyer.wb.mail_list = function(b) lists = lists + 1 return list(b) end
  buyer.wb.mail_check = function() checks = checks + 1 end
  clock = clock + 1
  as(buyer, function(s) s.want(obs(buyer), { mana = 10 }) end)
  talk()
  for _ = 1, 600 do clock = clock + 1 sell() talk() as(buyer, function(s) return s.collect(obs(buyer)) end) end
  expect(#post == 1 and lists == 0 and checks >= 4 and checks <= 6, "the parcel on its way: asked for, the box left alone", lists .. " " .. checks)
  carry()
  for _ = 1, 20 do clock = clock + 1 as(buyer, function(s) return s.collect(obs(buyer)) end) end
  expect(potions(buyer) == 10 and lists > 0, "there: fetched and paid", potions(buyer))
  buyer.wb.mail_list, buyer.wb.mail_check = list, nil
  fresh(5)
end

-- Each round begins at the nearest box from where it stands, not at the one used before.
do
  fresh(5)
  local at, went = 0, nil
  local spawns = seller.wb.object_spawns
  seller.wb.object_spawns = function(entry)
    if entry ~= 32349 then return {} end
    return { { x = 0, y = 0, z = 0, distance = math.abs(at) }, { x = 2000, y = 0, z = 0, distance = math.abs(2000 - at) } }
  end
  local function round(x)
    at = x
    seller.memory.supply = nil
    kept.Brewer = { supply = { jobs = { { to = "buyer", entry = 3385, count = 5, price = 150, at = clock } } } }
  end
  local function ride(n)
    for _ = 1, n do
      clock = clock + 1
      as(seller, function(s) local o = obs(seller) o.objects = {} return s.deliver(o, work, function(_, p) went = p.x return "going" end) end)
    end
  end
  round(100) ride(3)
  expect(went == 0, "to the nearest box", went)
  at = 1500
  ride(3)
  expect(went == 0, "and on to it, though another comes nearer", went)
  clock = clock + 400
  ride(3)
  expect(went == 2000, "after other business, the nearest from there", went)
  seller.wb.object_spawns = spawns
  fresh(5)
end

-- A capital's own boxes: for its own side. Undercity's for who is down there, and only those; for nobody above.
do
  local spawns = seller.wb.object_spawns
  local WHERE = { [195626] = { 1547, 277, -62 }, [143990] = { 2237, 254, 34 }, [195603] = { -8815, 653, 95 }, [143985] = { -9456, 46, 57 } }
  local function box_for(race, x, y, z)
    fresh(5)
    local went
    seller.wb.object_spawns = function(entry)
      local w = WHERE[entry]
      return w and { { x = w[1], y = w[2], z = w[3], distance = math.sqrt((w[1] - x) ^ 2 + (w[2] - y) ^ 2) } } or {}
    end
    kept.Brewer = { supply = { jobs = { { to = "one", entry = 3385, count = 5, price = 150, at = clock - 1000 } } } }
    clock = clock + 1
    as(seller, function(m)
      local o = obs(seller)
      o.objects, o.race, o.map, o.x, o.y, o.z = {}, race, 0, x, y, z
      return m.deliver(o, work, function(_, b) went = b.x return "going" end)
    end)
    return went
  end
  local got = box_for(2, 1567, 266, -43)
  expect(got == 1547, "in Undercity: the box down there", got)
  got = box_for(2, 1600, 240, 60)
  expect(got == 2237, "above it: Brill's, not the one below that only the lift reaches", got)
  got = box_for(1, -8800, 640, 95)
  expect(got == -8815, "in Stormwind, one of ours: the city's box", got)
  got = box_for(2, -8800, 640, 95)
  expect(got == -9456, "one of the other side: never a box inside our city", got)
  seller.wb.object_spawns = spawns
  fresh(5)
end

-- One ride for several parcels: not for each order, unless it is close by or has waited.
do
  local away, went, spawns = nil, 0, seller.wb.object_spawns
  seller.wb.object_spawns = function(entry) return entry == 32349 and { { x = away, y = 0, z = 0, distance = away } } or {} end
  local function rides(far, orders, age)
    fresh(5)
    away, went = far, 0
    local jobs = {}
    for i = 1, orders do jobs[i] = { to = "one" .. i, entry = 3385, count = 5, price = 150, at = clock - age } end
    kept.Brewer = { supply = { jobs = jobs } }
    for _ = 1, 3 do
      clock = clock + 1
      as(seller, function(s) local o = obs(seller) o.objects = {} return s.deliver(o, work, function() went = went + 1 return "going" end) end)
    end
    return went > 0
  end
  expect(not rides(1500, 1, 60), "one fresh order, the box far off: it waits for more", went)
  expect(rides(1500, 5, 60), "five: a ride", went)
  expect(rides(1500, 1, 1000), "or one that has waited a quarter of an hour", went)
  expect(rides(100, 1, 60), "or a box close by", went)
  seller.wb.object_spawns = spawns
  fresh(5)
end

-- A piece to wear: listed by whoever made it, ordered only by one it betters, one at a time, and sent like the rest.
do
  local BRACERS, CLOAK = 7277, 7276
  local m, c = person("Tanner", 1, { { guid = "b1", entry = BRACERS, count = 1 }, { guid = "b2", entry = BRACERS, count = 1 }, { guid = "c1", entry = CLOAK, count = 1 } }, 1000), person("Wearer", 1, {}, 4000)
  for _, p in ipairs({ m, c }) do
    local item = p.wb.item
    p.wb.item = function(i)
      if i == BRACERS or i == CLOAK then return { class = 4, subclass = i == CLOAK and 1 or 2, inventory_type = i == CLOAK and 16 or 9, sell_price = 9, buy_price = 45 } end
      return item(i)
    end
  end
  m.wb.recipes = function() return { { spell = 9059, makes = BRACERS, reagents = { { item = 785, count = 2 } } }, { spell = 9058, makes = CLOAK, reagents = { { item = 785, count = 2 } } } } end
  local w = { made = { [BRACERS] = 2, [CLOAK] = 1 }, stat = {} }
  clock = clock + 100
  as(m, function(s) s.shop(obs(m), w) end)
  expect(#(boards.sellers.tanner or { goods = {} }).goods == 2, "both pieces on the list", boards.sellers.tanner)
  local function wish(f) clock = clock + 61 as(c, function(s) s.want(obs(c), { gear = f, share = 0.5 }) end) return c.memory.supply.orders end
  expect(#wish(function() return nil end) == 0, "none is better than what it wears: no order", #c.memory.supply.orders)
  local o = wish(function(e) return e == BRACERS and 5 or 2 end)
  expect(#o == 1 and o[1].entry == BRACERS and o[1].count == 1 and o[1].kind == "gear", "the one that betters it most, one of it", o[1] and o[1].entry)
  expect(#wish(function() return 5 end) == 1, "and no second while that is on its way", #c.memory.supply.orders)
end

-- The list comes down when there is nothing to sell, or no more selling.
do
  local m = person("Brewer", 1, { stack("q", 12) }, 1000)
  local w = { made = { [3385] = 12 }, stat = {} }
  local function shop() clock = clock + 61 as(m, function(s) s.shop(obs(m), w) end) return boards.sellers.brewer end
  local shown = shop()
  expect(shown and shown.goods[1].stock == 12, "all it made is for sale", shown and shown.goods[1].stock)
  w.made[3385] = 0
  expect(shop() == nil, "nothing left to sell: off the board", boards.sellers.brewer)
  w.made[3385] = 12
  expect(shop() ~= nil, "back on it with stock", nil)
  as(m, function(s) s.close() end)
  expect(boards.sellers.brewer == nil, "and off it when it stops", nil)
end

-- A herb a vendor sells as well is still picked: priced at what it would fetch, not at the vendor's price.
do
  local m = person("Brewer", 1, {}, 0)
  local item, sellers = m.wb.item, m.wb.sellers
  m.wb.item = function(i) local f = item(i) if i == 785 then f.buy_price = 80 end return f end
  m.wb.sellers = function(i) return (i == 785 or i == 3371) and { {} } or {} end
  as(m, function(s)
    local r = m.wb.recipes()[1]
    expect(s.price(3385, r, { Mageroyal = true }) == 150, "picked herbs are priced as picked", s.price(3385, r, { Mageroyal = true }))
    expect(s.price(3385, r) == 220, "bought ones as bought", s.price(3385, r))
  end)
end

-- A parcel that waits and a purse that cannot pay it: the box is not gone to; with the money it is.
do
  fresh(5)
  local function asks()
    buyer.shown = nil
    buyer.inbox = { { id = 9, sender = seller.guid, subject = "x", cod = 1500, money = 0, items = {}, type = 0 } }
    as(buyer, function(s) s.own.store().orders = { { seller = "brewer", entry = 3385, count = 5, price = 300, stage = "sent", at = clock } } return s.collect(obs(buyer)) end)
    return buyer.shown ~= nil
  end
  buyer.money = 196
  local poor = asks()
  buyer.money = 12000
  expect(poor == false and asks() == true, "a parcel the purse cannot pay is not walked for; with the money it is", tostring(poor))
  buyer.inbox = {}
end

-- What counts as stock, and what an old parcel stands in the way of (three healers of the dungeon parties, 25 Dec).
do
  local function asks(level, bag, orders, goods)
    clock = clock + 4000
    local p = person("Healer" .. clock, 1, bag, 100000)
    boards = { sellers = {} }
    local board
    p.wb.posters = function() return { "brewer" } end
    p.wb.posted = function() return { side = "alliance", at = clock, goods = goods } end
    wires = {}
    return as(p, function(s)
      local o = obs(p)
      o.level, o.time = level, clock
      s.want(o, { mana = 5 })                          -- a store of its own
      memory.supply.orders, memory.supply.sellers, memory.supply.refused = {}, nil, {}
      for _, x in ipairs(orders) do x.kind, x.count, x.price, x.seller, x.at = "mana", 1, 70, "other", clock - x.age memory.supply.orders[#memory.supply.orders + 1] = x end
      local before = #memory.supply.orders
      s.want(o, { mana = 5 })
      local last = #memory.supply.orders > before and memory.supply.orders[#memory.supply.orders]
      return last and last.entry or nil, last and last.count
    end)
  end
  local MINOR, LESSER, GREATER = { entry = 2455, price = 70, stock = 10, lot = 1 }, { entry = 3385, price = 170, stock = 10, lot = 1 }, { entry = 6149, price = 610, stock = 20, lot = 1 }
  local function held(entry, n) return { { guid = "m", entry = entry, count = n } } end
  local e, n = asks(34, held(2455, 18), {}, { MINOR, GREATER })
  expect(e == 6149 and n == 5, "18 minor potions at 34: five Greater Mana ordered all the same", tostring(e) .. " " .. tostring(n))
  expect(asks(34, held(2455, 18), {}, { MINOR }) == nil, "but no more minor ones", "ordered")
  expect(asks(34, held(6149, 4), {}, { MINOR, GREATER }) == nil, "four Greater Mana held: enough", "ordered")
  expect(asks(34, held(3827, 4), {}, { MINOR, GREATER }) == nil, "four of the rank below: enough", "ordered")
  expect(asks(24, {}, { { entry = 2455, stage = "sent", age = 20000 } }, { MINOR, LESSER }) == 3385, "an old parcel of minor potions does not hold up a better one", "held up")
  expect(asks(24, {}, { { entry = 2455, stage = "sent", age = 20000 } }, { MINOR }) == nil, "it does hold up more of the same", "ordered")
  expect(asks(24, {}, { { entry = 2455, stage = "sent", age = 600 } }, { LESSER }) == nil, "a parcel of ten minutes ago is waited for", "ordered")
  expect(asks(24, {}, { { entry = 2455, stage = "agreed", age = 5000 } }, { LESSER }) == nil, "so is an order not yet posted", "ordered")
end
-- A healer who fills up to nine: the only one on the board, and then the next as soon as the first is posted (Ourmir, 27 Dec).
do
  local p = person("Healer", 1, {}, 800000)
  local goods = {}
  p.wb.posters = function(b) return b == "sellers" and { "brewer" } or {} end
  p.wb.posted = function() return { side = "alliance", at = clock, goods = goods } end
  wires = {}
  local function look(want)
    clock = clock + 61
    as(p, function(s) local o = obs(p) o.level = 65 s.want(o, want or { mana = 9, keep = 3000, share = 0.25, full = true, fit = 4 }) end)
    -- as the party's healer does it after each look
    as(p, function(s) local o = obs(p) o.level = 65 assert(loadfile(BRAINS .. "/dungeon/potion_wish.lua"))().step(o, s, 9, 200000) end)
    return p.memory.supply.orders
  end
  local function says(text) as(p, function(s) s.heard("brewer", text) end) end
  local function wished() return (boards.wishes or {}).healer end
  goods = { { entry = 6149, price = 610, stock = 1, lot = 1 } }
  local o = look()
  expect(#o == 1 and o[1].count == 1 and wished() and wished().n == 8, "one on the board: ordered, and eight wished for", wished() and wished().n)
  goods = { { entry = 6149, price = 610, stock = 2, lot = 1 } }
  expect(#look() == 1, "not posted yet: no second order", #o)
  says("supply:yes 6149 1 ab") says("supply:sent 6149 1")
  o = look()
  expect(#o == 2 and o[2].count == 2 and o[2].stage == "asked", "posted: the next two are ordered", #o)
  says("supply:yes 6149 2 ab")
  expect(o[1].stage == "sent" and o[2].stage == "agreed", "the yes is to the second", o[2] and o[2].stage)
  says("supply:sent 6149 2")
  goods = {}
  look()
  expect(wished() and wished().n == 6, "three on their way: six wished for", wished() and wished().n)
  as(p, function(s)
    local x, n = s.ours({ cod = 1220, sender = "ab", items = { { entry = 6149, count = 2 } } })
    expect(x == p.memory.supply.orders[2] and n == 2, "the parcel of two is the order of two", x and x.count)
    x = s.ours({ cod = 610, sender = "ab", items = { { entry = 6149, count = 1 } } })
    expect(x == p.memory.supply.orders[1], "that of one the order of one", x and x.count)
  end)
  goods = { { entry = 6149, price = 610, stock = 20, lot = 1 } }
  o = look()
  expect(#o == 3 and o[3].count == 6, "twenty on the board: six more, not nine", o[3] and o[3].count)
  says("supply:yes 6149 6 ab") says("supply:sent 6149 6")
  expect(#look() == 3 and wished() == nil, "nine on their way: no more, and nothing wished for", #o)
end
if bad > 0 then error(bad .. " wrong") end
