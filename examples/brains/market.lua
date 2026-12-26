-- The auction house: an artisan's lots (potions, bags, spare gear), and a customer's purchase of potions.
-- Orders, stock and mail are supply.lua's; nothing here runs unless called.
--
--   local market = include("market")
--   market.buy(obs, { mana = 10, heal = 5, keep = 3000, share = 0.25 }, go)   -- the customer, in a city: true while it
--                             -- walks to the auctioneer and buys; what it bought comes by post (supply.collect)
--   market.stall(obs, s, go)  -- the artisan (artisan.lua): true while it puts up what it has beyond its reserve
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
local HOURS = 24
local EVERY = 1800                  -- seconds between visits
local DEAR = 8
local REACH = 400                   -- yards a customer goes for it
local OLD_WORLD = { [0] = true, [1] = true }

local function is_keeper(u) return math.floor((u.npc_flags or 0) / AUCTIONEER) % 2 == 1 end

-- The auctioneer's guid once beside one, true on the way, nil when there is none.
local function to_keeper(obs, v, within, go)
  local near
  for _, u in ipairs(obs.units or {}) do
    if is_keeper(u) and not u.dead and u.hostile ~= true and u.distance < 25 and (not near or u.distance < near.distance) then near = u end
  end
  if near then
    if near.distance > 4 then
      if not obs.moving then wb.approach(near.guid, 3) end
      return true
    end
    if obs.moving then wb.stop() return true end
    return near.guid
  end
  if not v.place then
    local p = (wb.services and wb.services(AUCTIONEER, 0, 1) or {})[1]
    if not p or (p.distance or 0) > within then return nil end
    v.place = { x = p.x, y = p.y, z = p.z, map = obs.map }
  end
  if go(obs, v.place, 5) == "going" then return true end
  return nil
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

-- What to put up now, one entry a lot: potions beyond the reserve, bags and the
-- like of our own make, and good pieces of gear in the bags. A piece bound to us the
-- house refuses, and it is not offered again (s.unsold); it is never sold to a vendor.
local function lots(obs, s, a, up)
  local list = {}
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
    if times and (i.sell_price or 0) > 0 and not (s.unsold and s.unsold[i.guid]) and not (a.made[i.entry] and a.made[i.entry] > 0) and
       (up[i.entry] or 0) < 1 then
      add(i.entry, 1, i.sell_price * times, { guid = i.guid })
    end
  end
  return list
end

function M.stall(obs, a, go)
  local s = own.store()
  if obs.in_combat or obs.dead or obs.ghost or not OLD_WORLD[obs.map] or not wb.auction_sell or not s.stall and (#s.jobs > 0 or s.pending) or
     resting(obs, s, "stall") then return false end
  if not s.stall then
    if s.counted and obs.time >= s.counted and obs.time - s.counted < 60 then return false end
    s.counted = obs.time
    local up = {}
    for _, l in ipairs(s.lots) do if obs.time >= l.at and obs.time - l.at < HOURS * 3600 then up[l.entry] = (up[l.entry] or 0) + 1 end end
    if #lots(obs, s, a, up) < WORTH then return false end
  end
  local v, over, late = visit(obs, s, "stall", 1200)
  if late then return over(EVERY) end
  a.doing = "the auction house"
  local npc = to_keeper(obs, v, 5000, go)
  if npc == true then return true end
  if not npc then return over(EVERY) end
  if wb.mounted and wb.mounted() then wb.dismount() return true end
  local stage, p, e = own.answered(obs, s)
  if not stage then return true end
  if p and p.what == "lot" then
    local l = p.lot
    if stage == "done" or stage == "unknown" and p.had - own.count_of(obs, l.entry) >= l.count then
      s.lots[#s.lots + 1] = { id = stage == "done" and e and e.arg or 0, entry = l.entry, count = l.count, price = l.price, at = obs.time, made = l.made }
      if #s.lots > 60 then table.remove(s.lots, 1) end
      v.up[l.entry] = (v.up[l.entry] or 0) + 1
      if l.made then a.made[l.entry], a.dirty = math.max((a.made[l.entry] or 0) - l.count, 0), true end
      s.listed = nil
      own.keep(s)
      wb.log(string.format("market: put up %d %s for %dc", l.count, own.name_of(l.entry), l.price))
      return true
    end
    if l.guid then s.unsold = s.unsold or {} s.unsold[l.guid] = true else v.tried[l.entry] = true end
    wb.log(string.format("market: %s not taken: %s%s", own.name_of(l.entry), stage, e and e.code and e.code ~= 0 and " code " .. e.code or ""))
  elseif p and p.what == "mine" then
    if stage ~= "done" then return over(600) end
    v.up = {}
    for _, l in ipairs(wb.auctions("mine") or {}) do v.up[l.entry] = (v.up[l.entry] or 0) + 1 end
  end
  if not v.up then
    local ok, id = wb.auction_mine(npc)
    if not own.ask(obs, s, "mine", ok, id) then return over(600) end
    return true
  end
  supply.shop(obs, a)                                      -- what is ours to sell, as of now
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

-- ---------------------------------------------------------------- the customer

-- What we may drink of a kind, the strongest first.
local function drinkable(obs, kind)
  local list = {}
  for entry, g in pairs(supply.GOODS) do if g[1] == kind and g[2] <= obs.level then list[#list + 1] = { entry = entry, level = g[2] } end end
  table.sort(list, function(x, y) return x.level > y.level end)
  return list
end

function M.buy(obs, wants, go)
  local s = own.store()
  s.now = obs.time
  if obs.in_combat or obs.dead or obs.ghost or not OLD_WORLD[obs.map] or not wb.auction_search or s.pending and not s.purchase or
     resting(obs, s, "purchase") then return false end
  if not s.purchase then
    local kind
    for _, k in ipairs({ "mana", "heal" }) do
      local want = wants[k] or 0
      if k == "mana" and obs.power_type ~= 0 then want = 0 end
      if not kind and want > 0 then
        if wants.fit then                                  -- only the two best ranks count, and are bought (stock_up.lua)
          if supply.counted(obs, k, math.huge) < want and not supply.awaited(obs, k) then kind = k end
        elseif supply.stock(obs, k) < want / 2 and not supply.open(k) then kind = k end
      end
    end
    if not kind then return false end
    visit(obs, s, "purchase", 300)
    s.purchase.kind, s.purchase.list, s.purchase.i = kind, wants.fit and supply.ranks(obs, kind) or drinkable(obs, kind), 1
  end
  local v, over, late = visit(obs, s, "purchase", 300)
  if late then return over(600) end
  local npc = to_keeper(obs, v, wants.reach or REACH, go)
  if npc == true then return true end
  if not npc then return over(600) end
  local stage, p, e = own.answered(obs, s)
  if not stage then return true end
  local most = math.floor(math.min((obs.money or 0) * (wants.share or 0.2), (obs.money or 0) - (wants.keep or 0)))
  if p and p.what == "bid" then
    if stage == "done" then
      s.bought[#s.bought + 1] = { id = p.lot.id, entry = p.lot.entry, count = p.lot.count, price = p.lot.buyout, kind = v.kind, at = obs.time }
      s.look_again, s.checked = nil, nil                                   -- to the mailbox at once: how long it takes is worth knowing
      own.keep(s)
      wb.log(string.format("market: bought %d %s for %dc", p.lot.count, own.name_of(p.lot.entry), p.lot.buyout))
      return over(60)
    end
    wb.log(string.format("market: lot %d: %s%s", p.lot.id, stage, e and e.code and e.code ~= 0 and " code " .. e.code or ""))
    return over(600)                                       -- not known to be ours: never paid for twice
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
