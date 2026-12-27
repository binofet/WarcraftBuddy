-- The auction house: an artisan's lots (potions, bags, spare gear), and a customer's purchase of potions and gear.
-- Orders, stock and mail are supply.lua's; nothing here runs unless called.
--
--   local market = include("market")
--   market.buy(obs, { mana = 10, heal = 5, keep = 3000, share = 0.25 }, go)   -- the customer, in a city: true while it
--                             -- walks to the auctioneer and buys; what it bought comes by post (supply.collect).
--                             -- gear = function(entry): how good a piece is that we would wear, or nil: the best one it can
--                             -- pay for, one an hour, none while another is ordered or on its way
--                             -- uses = function(): whatever else we have a use for (uses.lua), one lot an hour, never above its worth
--   market.stall(obs, s, go)  -- the artisan (artisan.lua): true while it puts up what it has beyond its reserve
--   market.stand(obs, o, go)  -- anybody: true while it puts up what it has no use for, at an auctioneer near by. o: junk(item)
--                             -- (what it would sell to a vendor), better(entry) (it would wear it), food(entry), keep (copper)
--   market.news(obs)          -- now and then: tells in the log what became of our lots
--
-- A customer pays the buyout of one lot, never bids, and never more than DEAR
-- times what a vendor would give for the potion, whoever the seller is.
local M = {}

local supply = include("supply")
local protect = include("keep")
local own = supply.own

local AUCTIONEER = 0x200000
local LOT = 5                       -- potions in a lot
local UP = 4                        -- lots of a kind up at once
local RESERVE = 5                   -- of a kind kept back for a sale by hand
local WORTH = 2                     -- lots that are worth a walk
local HOURS = 12                    -- how long a lot stands: the shortest there is, so the price finds its place sooner and the fee is halved
local EVERY = 1800                  -- seconds between visits
local DEAR = 8
local REACH = 400                   -- yards a customer goes for it
local OLD_WORLD = { [0] = true, [1] = true }

local function is_keeper(u) return math.floor((u.npc_flags or 0) / AUCTIONEER) % 2 == 1 end

-- The auctioneer's guid once beside one, true on the way, nil when there is none.
-- A counter may keep us further off than we would stand (26 Dec: seven stood for ten minutes 4.5 yd from one, asking to
-- come nearer on every tick). Where the client can bring us no nearer we ask from there (v.here) and the server decides;
-- one that gives no answer is left alone by every kind of visit (s.deaf).
local function to_keeper(obs, s, v, within, go)
  local near, deaf
  local d = type(s.deaf) == "table" and obs.time >= s.deaf.at and obs.time - s.deaf.at < EVERY and s.deaf.guid
  for _, u in ipairs(obs.units or {}) do
    if is_keeper(u) and not u.dead and u.hostile ~= true and u.distance < 25 then
      if u.guid == d then deaf = true
      elseif not near or u.distance < near.distance then near = u end
    end
  end
  if near then
    local here = v.here and v.here.guid == near.guid and near.distance < v.here.d + 0.5
    if near.distance > 4 and not here then
      v.here = nil
      if obs.moving then return true end
      local ok, why = wb.approach(near.guid, 3)
      why = not ok and tostring(why) or ""
      if string.find(why, "cannot get closer", 1, true) or string.find(why, "no path", 1, true) then
        v.here = { guid = near.guid, d = near.distance }
      end
      return true
    end
    if obs.moving then wb.stop() return true end
    return near.guid
  end
  if deaf then return nil end
  if not v.place then
    local p = (wb.services and wb.services(AUCTIONEER, 0, 1) or {})[1]
    if not p or (p.distance or 0) > within then return nil end
    v.place = { x = p.x, y = p.y, z = p.z, map = obs.map }
  end
  if go(obs, v.place, 5) == "going" then return true end
  return nil
end

-- True when the first answer of a visit never came, to one who asked from further off than it would stand.
local function unheard(obs, s, v, p, stage)
  if p and (stage == "done" or stage == "failed") then v.heard = true end
  if p and v.here and not v.heard then
    s.deaf = { guid = v.here.guid, at = obs.time }
    wb.log(string.format("market: no answer from the auctioneer %.1f yd off", v.here.d))
    return true
  end
end

-- One visit, ended by `over`: no other for `rest` seconds.
local function visit(obs, s, key, most)
  local v = s[key]
  if not v then v = { at = obs.time, tried = {} } s[key] = v end
  local late = obs.time < v.at or obs.time - v.at > most
  return v, function(rest) s[key], s[key .. "_rest"] = nil, obs.time + rest return false end, late
end
local function resting(obs, s, key)
  local r = s[key .. "_rest"]
  return r and obs.time < r and r - obs.time <= 2 * EVERY
end

-- ---------------------------------------------------------------- the artisan

-- Worn pieces by inventory type; not shirts, bags, tabards, ammunition or quivers.
local PIECE = { [1] = true, [2] = true, [3] = true, [5] = true, [6] = true, [7] = true, [8] = true, [9] = true, [10] = true, [11] = true,
  [12] = true, [13] = true, [14] = true, [15] = true, [16] = true, [17] = true, [20] = true, [21] = true, [22] = true, [23] = true, [26] = true }
local TIMES = { [2] = 4, [3] = 6 }   -- a piece's price by quality: so many times what a vendor gives

-- What the server keeps for a lot of HOURS until it is sold, for good if it is not: 15 in 100 of a vendor's price for
-- each twelve hours, a silver at least. Of what a lot brings it takes 5 in 100.
local function fee(f, count) return math.max(100, math.floor(0.15 * HOURS / 12 * (f.sell_price or 0) * count)) end
-- Worth it even when it has to be put up twice: more than the vendor gives, after both.
local function pays(f, count, price) return price * 0.95 - fee(f, count) > (f.sell_price or 0) * count end

-- What to ask for a lot, `first` when its kind was never offered. One that sold: the same again. One that came back: half
-- way down to where the vendor pays as much (26 Dec: gear stood at 187 silver at the median, and of 15 who looked for some
-- nine could give 30 or less). nil: what is left to gain is less than the fee of one more try, so no more tries.
local function ask_for(s, entry, f, count, first)
  local was = type(s.asks) == "table" and s.asks[tostring(entry)]
  if type(was) ~= "table" or type(was.p) ~= "number" or not first then return first end
  local last = was.p * count
  if not was.back then return last end
  local least = ((f.sell_price or 0) * count + fee(f, count)) / 0.95
  local price = least + (last - least) / 2
  return price - least >= fee(f, count) and price or nil
end
-- A lot of ours that lies in the bags again was not sold, though nobody told us (a restart in between).
local function returned(s, items)
  local by = {}
  for _, i in ipairs(items) do by[i.guid] = true end
  for _, l in ipairs(s.lots) do
    if l.guid and not l.told and by[l.guid] then l.told = true own.fared(s, l, true) end
  end
end

-- What our own artisans ask for one, or what a vendor would ask: the measure for what no recipe of ours tells.
local function asking(obs, entry, f)
  local ours = supply.GOODS[entry] and supply.going(obs, entry)
  return ours or (f.buy_price or 0) > 0 and f.buy_price or nil
end

-- What to put up now, one entry a lot: potions beyond the reserve, bags and the
-- like of our own make, and good pieces of gear in the bags. A piece bound to us the
-- house refuses, and it is not offered again (s.unsold); it is never sold to a vendor.
local function lots(obs, s, a, up)
  local list, n_of = {}, {}
  local function add(entry, count, price, more)
    more = more or {}
    more.entry, more.count, more.price = entry, count, math.floor(price)
    list[#list + 1] = more
  end
  for _, g in ipairs(s.goods or {}) do
    for i = 1, math.min(UP - (up[g.entry] or 0), math.floor((g.stock - RESERVE) / LOT)) do add(g.entry, LOT, g.price * LOT, { made = true }) end
  end
  for _, r in ipairs(wb.recipes and wb.recipes() or {}) do
    local n = r.makes and not supply.GOODS[r.makes] and not protect.keep(obs, { entry = r.makes }) and math.min(a.made[r.makes] or 0, own.count_of(obs, r.makes)) or 0
    if n > 0 and supply.piece(r.makes) then                -- a piece to wear: one stays for whoever orders it
      n = -1
      for _, g in ipairs(s.goods or {}) do if g.entry == r.makes then n = g.stock - 1 end end
    end
    local price = n > 0 and supply.price(r.makes, r, a.grows)
    if price then for i = 1, math.min(UP - (up[r.makes] or 0), n) do add(r.makes, 1, price, { made = true }) end end
  end
  for _, i in ipairs(own.holdings(obs)) do
    local times = not i.worn and not protect.keep(obs, i) and PIECE[i.inventory_type or 0] and TIMES[i.quality or 0]
    local price = times and ask_for(s, i.entry, i, 1, (i.sell_price or 0) * times)
    if price and (i.sell_price or 0) > 0 and not (s.unsold and s.unsold[i.guid]) and not (a.made[i.entry] and a.made[i.entry] > 0) and
       (up[i.entry] or 0) < 1 then
      add(i.entry, 1, price, { guid = i.guid })
    end
  end
  -- What it picked and no recipe asks for that it has or is to learn (26 Dec: 13 of them held 3,158 herbs).
  local uses = {}
  for _, w in ipairs(include("artisan_work").WANTED or {}) do
    local r = wb.recipe and wb.recipe(w.spell)
    for _, g in ipairs(type(r) == "table" and r.reagents or {}) do uses[g.item] = true end
  end
  for _, r in ipairs(wb.recipes and wb.recipes() or {}) do for _, g in ipairs(r.reagents or {}) do uses[g.item] = true end end
  for _, i in ipairs(next(uses) and own.holdings(obs) or {}) do
    local f = not i.worn and not uses[i.entry] and not (a.made[i.entry] and a.made[i.entry] > 0) and not (s.unsold and s.unsold[i.guid]) and
              not protect.keep(obs, i) and wb.item(i.entry)
    local price = f and f.class == 7 and (f.sell_price or 0) > 0 and asking(obs, i.entry, f)
    price = price and ask_for(s, i.entry, f, i.count, price * i.count)
    if price and pays(f, i.count, price) and (up[i.entry] or 0) + (n_of[i.entry] or 0) < UP then
      n_of[i.entry] = (n_of[i.entry] or 0) + 1
      add(i.entry, i.count, price, { guid = i.guid })
    end
  end
  return list
end

local AMMO, QUIVER, QUEST, KEY = 6, 11, 12, 13
-- Of one who makes no trade of it: materials, recipes, stones, potions and scrolls beyond its own need, and pieces it
-- does not wear. By its own rules (o); whole stacks as they lie, the dearest first.
local function spare(obs, s, o, up)
  local list, left = {}, (obs.money or 0) - (o.keep or 0)
  local potions = { heal = {}, mana = {} }
  local function add(i, f, price)
    local count = i.count or 1
    price = price and ask_for(s, i.entry, f, count, price * count)
    price = price and math.floor(price)
    if not price or not pays(f, count, price) then return end
    list[#list + 1] = { entry = i.entry, count = count, price = price, guid = i.guid, fee = fee(f, count) }
  end
  for _, i in ipairs(own.holdings(obs)) do
    local f = not i.worn and not (i.bag == 255 and (i.slot or 0) < 23) and not (s.unsold and s.unsold[i.guid]) and not protect.keep(obs, i) and wb.item(i.entry)
    if f and (f.sell_price or 0) > 0 and (i.quality or 0) >= 1 and f.class ~= AMMO and f.class ~= QUIVER and f.class ~= QUEST and f.class ~= KEY then
      local good = supply.GOODS[i.entry]
      if good then local l = potions[good[1]] l[#l + 1] = { i = i, f = f, level = good[2] }
      elseif f.class == 2 or f.class == 4 then
        local times = PIECE[i.inventory_type or 0] and TIMES[i.quality or 0]
        -- A blue piece no vendor gets (errands.lua): ours to judge. One we grow into within two levels stays.
        local level = f.required_level or 0
        local ripens = level > (obs.level or 1) and level <= (obs.level or 1) + 2
        if times and (i.quality == 3 and not ripens and not o.better(i.entry) or i.quality ~= 3 and o.junk(i)) then add(i, f, f.sell_price * times) end
      elseif f.class == 0 then
        if not o.food(i.entry) then add(i, f, asking(obs, i.entry, f)) end
      elseif o.junk(i) then add(i, f, asking(obs, i.entry, f)) end
    end
  end
  -- Five of a kind stay, the strongest we can drink; mana for who has any.
  for kind, l in pairs(potions) do
    table.sort(l, function(x, y) if x.level ~= y.level then return x.level > y.level end return (x.i.count or 1) > (y.i.count or 1) end)
    local kept = (kind ~= "mana" or obs.power_type == 0) and 0 or RESERVE
    for _, p in ipairs(l) do
      if kept < RESERVE and p.level <= (obs.level or 1) then kept = kept + (p.i.count or 1) else add(p.i, p.f, asking(obs, p.i.entry, p.f)) end
    end
  end
  table.sort(list, function(x, y) if x.price ~= y.price then return x.price > y.price end return x.guid < y.guid end)
  local out, n = {}, {}
  for _, l in ipairs(list) do
    n[l.entry] = n[l.entry] or up[l.entry] or 0
    if n[l.entry] < UP and l.fee <= left then
      n[l.entry], left = n[l.entry] + 1, left - l.fee
      out[#out + 1] = l
    end
  end
  return out
end

-- What the server said of our lots since: sold, or come back. What came back is offered for less (ask_for).
function M.news(obs)
  local s = own.store()
  if #s.lots == 0 or not wb.auction_notices then return end
  for _, note in ipairs(wb.auction_notices() or {}) do
    for _, l in ipairs(note.ours and s.lots or {}) do
      if l.id == note.auction and l.id ~= 0 and not l.told then
        l.told = true
        own.fared(s, l, note.bid == 0)
        if note.bid > 0 then wb.log(string.format("market: sold %d %s for %dc after %.0f minutes", l.count, own.name_of(l.entry), note.bid, (obs.time - l.at) / 60))
        else
          wb.log(string.format("market: nobody bought %d %s for %dc", l.count, own.name_of(l.entry), l.price))
        end
        own.keep(s)
      end
    end
  end
end

-- a: the artisan (stall); o: anybody else (stand).
local function trade(obs, a, o, go)
  local s = own.store()
  local lots = o and function(ob, st, _, up) return spare(ob, st, o, up) end or lots
  if obs.in_combat or obs.dead or obs.ghost or not OLD_WORLD[obs.map] or not wb.auction_sell or not s.stall and (#s.jobs > 0 or s.pending) or
     resting(obs, s, "stall") then return false end
  if not s.stall then
    if s.counted and obs.time >= s.counted and obs.time - s.counted < 60 then return false end
    s.counted = obs.time
    returned(s, own.holdings(obs))
    local up = {}
    for _, l in ipairs(s.lots) do if not l.told and obs.time >= l.at and obs.time - l.at < HOURS * 3600 then up[l.entry] = (up[l.entry] or 0) + 1 end end
    if #lots(obs, s, a, up) < WORTH then return false end
  end
  local v, over, late = visit(obs, s, "stall", 1200)
  if late then return over(EVERY) end
  a.doing = "the auction house"
  local npc = to_keeper(obs, s, v, o and REACH or 5000, go)
  if npc == true then return true end
  if not npc then return over(EVERY) end
  if wb.mounted and wb.mounted() then wb.dismount() return true end
  local stage, p, e = own.answered(obs, s)
  if not stage then return true end
  if unheard(obs, s, v, p, stage) then return over(600) end
  if p and p.what == "lot" then
    local l = p.lot
    if stage == "done" or stage == "unknown" and p.had - own.count_of(obs, l.entry) >= l.count then
      s.lots[#s.lots + 1] = { id = stage == "done" and e and e.arg or 0, entry = l.entry, count = l.count, price = l.price, at = obs.time, made = l.made, guid = l.guid }
      if #s.lots > 60 then table.remove(s.lots, 1) end
      v.up[l.entry] = (v.up[l.entry] or 0) + 1
      if l.made then a.made[l.entry], a.dirty = math.max((a.made[l.entry] or 0) - l.count, 0), true end
      s.listed = nil
      own.keep(s)
      wb.log(string.format("market: put up %d %s for %dc%s", l.count, own.name_of(l.entry), l.price, l.fee and string.format(", %dc kept until it is sold", l.fee) or ""))
      return true
    end
    if l.guid then s.unsold = s.unsold or {} s.unsold[l.guid] = true else v.tried[l.entry] = true end
    wb.log(string.format("market: %s not taken: %s%s", own.name_of(l.entry), stage, e and e.code and e.code ~= 0 and " code " .. e.code or ""))
  elseif p and p.what == "mine" then
    if stage ~= "done" then return over(600) end
    v.up = {}
    for _, l in ipairs(wb.auctions("mine") or {}) do v.up[l.entry] = (v.up[l.entry] or 0) + 1 end
    v.mine = #(wb.auctions("mine") or {})
  elseif p and p.what == "all" and stage == "done" then      -- how much stands at the house: for the hourly table
    local page = wb.auctions() or {}
    wb.log(string.format("market: %d lots at the %s house, %d of them ours", page[1] and page[1].total or #page, supply.side(obs), v.mine or 0))
  end
  if not v.up then
    local ok, id = wb.auction_mine(npc)
    if not own.ask(obs, s, "mine", ok, id) then return over(600) end
    return true
  end
  if not v.all and wb.auction_search then
    v.all = true
    local ok, id = wb.auction_search(npc, {})
    if ok and own.ask(obs, s, "all", ok, id) then return true end
  end
  if not o then supply.shop(obs, a) end                    -- what is ours to sell, as of now
  for _, l in ipairs(lots(obs, s, a, v.up)) do
    if not v.tried[l.entry] then
      local guid = l.guid
      if not guid then
        local guids, n = own.exact(obs, s, l.entry, l.count, 1)
        if not guids then return true end                  -- a stack is being cut
        guid = n == l.count and guids[1] or nil
      end
      if guid then
        local ok, id = wb.auction_sell(npc, guid, l.count, l.price, l.price, HOURS)
        if not own.ask(obs, s, "lot", ok, id, { lot = l, had = own.count_of(obs, l.entry) }) then return over(600) end
        return true
      end
      v.tried[l.entry] = true
    end
  end
  return over(EVERY)
end
function M.stall(obs, a, go) return trade(obs, a, nil, go) end
function M.stand(obs, o, go)
  local s = own.store()
  s.now = obs.time
  if not s.stall then                                      -- only where an auctioneer is near: nobody travels for it
    if s.near and obs.time >= s.near and obs.time - s.near < 60 then return false end
    s.near = obs.time
    local p = (wb.services and wb.services(AUCTIONEER, 0, 1) or {})[1]
    if not p or (p.distance or 0) > REACH then return false end
  end
  return trade(obs, { made = {} }, o, go)
end

-- ---------------------------------------------------------------- the customer

-- What we may drink of a kind, the strongest first.
local function drinkable(obs, kind)
  local list = {}
  for entry, g in pairs(supply.GOODS) do if g[1] == kind and g[2] <= obs.level then list[#list + 1] = { entry = entry, level = g[2] } end end
  table.sort(list, function(x, y) return x.level > y.level end)
  return list
end

-- A piece to wear, from the pages of what we can use at all (the server's own rule), the cheapest first: armour, then
-- weapons. The best we can pay for, of two as good the cheaper.
local WEAR = { 4, 2 }
local function outfit(obs, s, v, wants, npc, most, over, stage, p)
  if p and p.what == "search" then
    if stage ~= "done" then return over(600) end
    v.page = obs.time
  end
  if v.page then
    local rows, untold = wb.auctions() or {}, false
    for _, l in ipairs(rows) do if not wb.item(l.entry) then untold = true end end
    if untold and obs.time >= v.page and obs.time - v.page < 5 then return true end      -- the server is still telling what they are
    for _, l in ipairs(rows) do
      local f = l.buyout > 0 and l.buyout <= most and l.count == 1 and l.owner ~= obs.guid and wb.item(l.entry)
      local good = f and (f.sell_price or 0) > 0 and l.buyout <= f.sell_price * DEAR and wants.gear(l.entry)
      if good and (not v.best or good > v.best.good or good == v.best.good and l.buyout < v.best.buyout) then
        v.best = { id = l.id, entry = l.entry, count = 1, buyout = l.buyout, good = good }
      end
    end
    v.page, v.seen = nil, (v.seen or 0) + #rows
    local last = rows[#rows]
    if last and v.start + #rows < (last.total or 0) and last.buyout <= most then v.start = v.start + #rows
    else v.i, v.start = v.i + 1, 0 end
  end
  if WEAR[v.i] and most >= 1 then
    local ok, id = wb.auction_search(npc, { class = WEAR[v.i], quality = 2, usable = true, sort = 2, start = v.start })
    if not own.ask(obs, s, "search", ok, id) then return over(600) end
    return true
  end
  if not v.best then
    wb.log(string.format("market: nothing to wear for up to %dc, %d pieces looked at", math.max(most, 0), v.seen or 0))
    return over(EVERY)
  end
  local ok, id = wb.auction_bid(npc, v.best.id, v.best.buyout)
  if not own.ask(obs, s, "bid", ok, id, { lot = v.best }) then return over(600) end
  return true
end

-- Whatever else we have a use for (uses.lua): one search for each use, then the lot that is worth the most more than it
-- costs. A lot bigger than we can use may be bought all the same, if what we use of it is worth the whole price.
-- The uses hold functions, which memory does not keep over a reload: they stay here, and a visit cut in two starts anew.
local looked_for
local function useful(obs, s, v, npc, most, over, stage, p)
  local uses = looked_for and looked_for.at == v.at and looked_for.list
  if not uses then return over(60) end
  if p and p.what == "search" then
    if stage ~= "done" then return over(600) end
    v.page = obs.time
  end
  local u = uses[v.i]
  if v.page then
    local rows, untold = wb.auctions() or {}, false
    for _, l in ipairs(rows) do local f = wb.item(l.entry) if not f or not f.sell_price then untold = true end end
    if untold and obs.time >= v.page and obs.time - v.page < 5 then return true end      -- the server is still telling what they are
    for _, l in ipairs(rows) do
      local each, n = nil, 0
      if l.buyout > 0 and l.count >= 1 and l.owner ~= obs.guid then each, n = u.worth(l.entry) end
      if each then
        v.seen = (v.seen or 0) + 1
        local worth = math.min(each * math.min(l.count, n), most)
        if l.buyout > worth then
          if not v.near or l.buyout / worth < v.near.times then v.near = { times = l.buyout / worth, entry = l.entry, buyout = l.buyout, worth = worth, count = l.count } end
        elseif not v.best or worth / l.buyout > v.best.good then
          v.best = { id = l.id, entry = l.entry, count = l.count, buyout = l.buyout, good = worth / l.buyout, key = u.key }
        end
      end
    end
    v.page = nil
    local last = rows[#rows]
    if last and v.start + #rows < (last.total or 0) and last.buyout <= most then v.start = v.start + #rows
    else v.i, v.start = v.i + 1, 0 end
    u = uses[v.i]
  end
  if u and most >= 1 then
    local ok, id = wb.auction_search(npc, { name = u.name, class = u.class, subclass = u.subclass, usable = u.usable, sort = 2, start = v.start })
    if not own.ask(obs, s, "search", ok, id) then return over(600) end
    return true
  end
  if not v.best then
    local n = v.near
    wb.log(string.format("market: nothing of use for up to %dc: %d uses, %d lots of them%s", math.max(most, 0), #uses, v.seen or 0,
      n and string.format("; nearest %d %s for %dc, worth %.0fc to us", n.count, own.name_of(n.entry), n.buyout, n.worth) or ""))
    return over(EVERY)
  end
  local ok, id = wb.auction_bid(npc, v.best.id, v.best.buyout)
  if not own.ask(obs, s, "bid", ok, id, { lot = v.best }) then return over(600) end
  return true
end

function M.buy(obs, wants, go)
  local s = own.store()
  s.now = obs.time
  if obs.in_combat or obs.dead or obs.ghost or not OLD_WORLD[obs.map] or not wb.auction_search or s.pending and not s.purchase then return false end
  if not s.purchase then
    local kind
    -- Potions and gear rest apart: who is short of potions that nobody sells would never look at a coat.
    for _, k in ipairs(resting(obs, s, "purchase") and {} or { "mana", "heal" }) do
      local want = wants[k] or 0
      if k == "mana" and obs.power_type ~= 0 then want = 0 end
      if not kind and want > 0 then
        if wants.fit then                                  -- only the two best ranks count, and are bought (stock_up.lua)
          if supply.counted(obs, k, math.huge) < want and not supply.awaited(obs, k) then kind = k end
        elseif supply.stock(obs, k) < want / 2 and not supply.open(k) then kind = k end
      end
    end
    if not kind and wants.gear and not resting(obs, s, "gear") and not supply.open("gear") then kind = "gear" end
    local list
    if not kind and wants.uses and not resting(obs, s, "use") and not (s.use_looked and obs.time >= s.use_looked and obs.time - s.use_looked < 60) then
      s.use_looked, list = obs.time, {}
      for _, u in ipairs(wants.uses() or {}) do if not supply.open(u.key) then list[#list + 1] = u end end
      if #list > 0 then kind = "use" end
    end
    if not kind then return false end
    visit(obs, s, "purchase", 300)
    s.purchase.kind, s.purchase.i, s.purchase.start = kind, 1, 0
    if list then looked_for = { at = s.purchase.at, list = list } end
    s.purchase.list = not list and kind ~= "gear" and (wants.fit and supply.ranks(obs, kind) or drinkable(obs, kind)) or {}
  end
  local v, over, late = visit(obs, s, "purchase", 300)
  if v.kind == "gear" then
    if not wants.gear then s.purchase = nil return false end
    over = function(rest) s.purchase, s.gear_rest = nil, obs.time + rest return false end
  elseif v.kind == "use" then
    if not wants.uses then s.purchase = nil return false end
    over = function(rest) s.purchase, s.use_rest = nil, obs.time + rest return false end
  end
  if late then return over(600) end
  local npc = to_keeper(obs, s, v, wants.reach or REACH, go)
  if npc == true then return true end
  if not npc then return over(600) end
  local stage, p, e = own.answered(obs, s)
  if not stage then return true end
  if unheard(obs, s, v, p, stage) then return over(600) end
  local most = math.floor(math.min((obs.money or 0) * (wants.share or 0.2), (obs.money or 0) - (wants.keep or 0)))
  if p and p.what == "bid" then
    if stage == "done" then
      s.bought[#s.bought + 1] = { id = p.lot.id, entry = p.lot.entry, count = p.lot.count, price = p.lot.buyout, kind = p.lot.key or v.kind, at = obs.time }
      s.look_again, s.checked = nil, nil                                   -- to the mailbox at once: how long it takes is worth knowing
      own.keep(s)
      wb.log(string.format("market: bought %d %s for %dc", p.lot.count, own.name_of(p.lot.entry), p.lot.buyout))
      return over((v.kind == "gear" or v.kind == "use") and 3600 or 60)
    end
    wb.log(string.format("market: lot %d: %s%s", p.lot.id, stage, e and e.code and e.code ~= 0 and " code " .. e.code or ""))
    return over(600)                                       -- not known to be ours: never paid for twice
  elseif v.kind == "gear" then return outfit(obs, s, v, wants, npc, most, over, stage, p)
  elseif v.kind == "use" then return useful(obs, s, v, npc, most, over, stage, p)
  elseif p and p.what == "search" and stage == "done" then
    local best
    for _, l in ipairs(wb.auctions() or {}) do
      local f = wb.item(l.entry)
      if l.entry == v.list[v.i].entry and l.buyout > 0 and l.buyout <= most and l.count >= 1 and l.count <= 20 and l.owner ~= obs.guid and
         f and f.sell_price and l.buyout / l.count <= f.sell_price * DEAR and
         (not best or l.buyout / l.count < best.buyout / best.count) then best = l end
    end
    if best then
      local ok, id = wb.auction_bid(npc, best.id, best.buyout)
      if not own.ask(obs, s, "bid", ok, id, { lot = best }) then return over(600) end
      return true
    end
    v.i = v.i + 1
  elseif p then
    v.i = v.i + 1
  end
  local next_up = v.list[v.i]
  if not next_up or most < 1 then return over(EVERY) end
  local name = wb.item_name and wb.item_name(next_up.entry)
  if not name then v.i = v.i + 1 return true end           -- a name the server has not told yet: the next one
  local ok, id = wb.auction_search(npc, { name = name, sort = 2 })
  if not own.ask(obs, s, "search", ok, id) then return over(600) end
  return true
end

return M
