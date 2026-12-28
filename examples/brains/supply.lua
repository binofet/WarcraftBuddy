-- Potions from an artisan to whoever needs them: the price list, the order,
-- the parcel (cash on delivery) and the payment. Both sides are in this file.
--
--   local supply = include("supply")
--   supply.heard(peer, text)      -- from on_message: true when the word was about an order
--
-- The customer:
--   supply.want(obs, { mana = 10, heal = 5, keep = 500 })   -- orders when under half of that, leaving `keep`
--                                 -- copper (repairs, a lesson) in the purse; never uses the tick.
--                                 -- gear = function(entry): how much better than what we wear a piece is, or nil;
--                                 -- then the best piece an artisan has is ordered too, one at a time (combat.gear_up puts it on)
--                                 -- meet = { map =, x =, y =, z = }: a place it stays at, to be sold to by hand
--   supply.waiting(obs)           -- true while an artisan is on the way to that place (15 minutes at most)
--   supply.collect(obs)           -- true while it walks to a mailbox and takes a parcel that is due
--   supply.ours(mail)             -- for a policy with a post round of its own: the order a mail with a
--   supply.taken(obs, mail)       --   charge answers, or nil; and, once taken, that it was
--   supply.hand(obs)              -- every tick, BEFORE any other answer to a trade (camp.hand, water.hand):
--                                 -- true while a sale by hand of ours is under way, false for any other trade
--
--   supply.stock_up(obs, wants, go)   -- before a dungeon run: parcels, an order, a vendor, the auction house (stock_up.lua)
--   supply.open(kind)             -- true while some of a kind is ordered, or bought at the auction house and on its way
--
-- The artisan (artisan.lua calls these):
--   supply.shop(obs, s)           -- keeps the price list up to date
--   supply.meet(obs, s)           -- true while it walks up to a customer in view and asks for a trade
--   supply.hand(obs, s)           -- as for the customer
--   supply.deliver(obs, s, go)    -- true while on the way to, or at, a mailbox with parcels or payments
--
-- The price list is a notice on a board others can read (wb.post); the order and
-- its answer are words between the two (wb.tell); goods and money go by the
-- game's own post. A parcel is paid for only when it matches an order of ours:
-- the sender, the thing, the count, and no more than the price agreed.
local M = {}
local protect = include("keep")          -- `keep` here is the store being saved

local TICKS = 4
local HOUR = 3600
local OPEN = 3 * HOUR               -- seconds an order stays open: residents see their mailbox about once an hour or more
local POSTED = 24 * HOUR            -- the same once its parcel is on the way: two saw no mailbox for over three hours, 24 Dec
local ANSWER = 120                  -- seconds to wait for a yes or a no
local FRESH = 900                   -- seconds: an older price list is of one who is not at work
local SHARE = 0.2                   -- of the purse, at most, for one order
local BOARD = "sellers"             -- the board the price lists hang on (wb.post)
local LOOK = 60                     -- seconds a look at it is good for
local MEETING = 900                 -- seconds a customer waits at the place it named, and an artisan tries for it
local FEW = 5                       -- the least of a potion sold at once
local BATCH, RIPE = 5, 900           -- orders, or seconds since the first of them, that are worth a ride to the post
local LEAST = 100                   -- copper: a purse under this orders nothing
local POSTAGE = 30                  -- copper the server takes for each thing sent
local HERB, STACK = 9, 20           -- a trade good's subclass; potions in a stack
local MAILBOX = 19                  -- a game object's type
local BY_POST = { [0] = true, [1] = true, [530] = true }

-- Mailboxes of the old world by entry (reference data): each stands in one place.
local BOXES = { 32349, 142075, 142089, 142093, 142094, 142095, 142102, 142103, 142109, 142110, 142111, 142117, 142119, 143981, 143982,
  143983, 143984, 143985, 143986, 143987, 143988, 143989, 143990, 144011, 144112, 144125, 144126, 144127, 144128, 144129, 144130, 144131,
  153578, 153716, 157637, 163313, 163645, 164618, 164840, 171556, 171699, 171752, 173047, 173221, 176319, 176324, 176404, 177044, 178864,
  179895, 179896, 188123, 195218, 195219, 180451, 181236, 181639, 186230, 186629, 187260 }
-- Those inside the capitals, for their own side only: whose ground a city is, wb.ground_levels does not say.
-- Without them Dragor, flown to Undercity, tried for twenty minutes to walk out to a box elsewhere (25 Dec).
local CITY = { alliance = { 195467, 195468, 195528, 195529, 195530, 195603, 195604, 195605, 195606, 195607, 195608, 195609, 195610, 195611,
                            195612, 195613, 195614, 195615, 195616, 195617, 195618, 195619, 195620 },
               horde = { 195554, 195555, 195556, 195557, 195558, 195559, 195560, 195561, 195562 } }
-- Undercity's, for who is down there: a lift is the only way in or out, and we do not ride it yet.
local DEEP_CITY = { 195624, 195625, 195626, 195627, 195628, 195629 }
local function down_there(obs) return obs.map == 0 and (obs.z or 0) < -30 and (obs.x - 1600) ^ 2 + (obs.y - 240) ^ 2 < 500 ^ 2 end

-- Map 530, Outland and the two isles: whose town each stands in, by its innkeeper and flight master in the reference data.
-- Left out: the Aldor's and the Scryers' own, who turn on the friends of the other.
local OUTLAND = {
  both = { 183039, 183047, 184085, 184135, 184136, 184137, 184138, 184139, 184140, 185477 },
  alliance = { 181380, 182939, 182948, 182949, 182950, 182955, 183038, 183040, 183042, 183856, 183857, 183858, 184147, 184652, 184944 },
  horde = { 181381, 181883, 181980, 182356, 182357, 182359, 182360, 182361, 182362, 182363, 182364, 182365, 182391, 182567, 182946, 183037,
            183167, 184148, 185472, 185473, 188132 } }

-- What we deal in: what it gives, and from what level it is drunk.
M.GOODS = {
  [118] = { "heal", 1 }, [858] = { "heal", 3 }, [929] = { "heal", 12 }, [1710] = { "heal", 21 }, [3928] = { "heal", 35 }, [13446] = { "heal", 45 },
  [22829] = { "heal", 55 }, [22832] = { "mana", 55 },                         -- Super: none of ours brews them yet, a vendor or the auction house may have them
  [2455] = { "mana", 5 }, [3385] = { "mana", 14 }, [3827] = { "mana", 22 }, [6149] = { "mana", 31 }, [13443] = { "mana", 41 }, [13444] = { "mana", 49 },
}

local ALLIANCE = { [1] = true, [3] = true, [4] = true, [7] = true, [11] = true }
local function side(obs) return ALLIANCE[obs.race] and "alliance" or "horde" end
-- Cloth and leather to wear, not shirts: what an artisan sells by the piece.
local function piece(entry)
  local f = wb.item(entry)
  return f ~= nil and f.class == 4 and (f.subclass == 1 or f.subclass == 2) and (f.inventory_type or 0) > 0
end
local function name_of(entry) return wb.item_name and wb.item_name(entry) or "item " .. entry end
local function capital(name) return string.upper(string.sub(name, 1, 1)) .. string.lower(string.sub(name, 2)) end

local held_obs, held_list
local function holdings(obs)
  if held_obs ~= obs then held_obs, held_list = obs, wb.items and wb.items() or obs.items or {} end
  return held_list
end
local function count_of(obs, entry)
  local n = 0
  for _, i in ipairs(holdings(obs)) do if i.entry == entry and not i.worn then n = n + (i.count or 1) end end
  return n
end

local function receipt(obs, id)
  for _, e in ipairs(obs.errands or {}) do if e.id == id then return e end end
end

-- State: memory.supply; the open orders of both sides outlast a restart.
local function store()
  local s = memory.supply
  if not s then
    local k = wb.kept and wb.kept()
    k = type(k) == "table" and type(k.supply) == "table" and k.supply or {}
    s = { orders = type(k.orders) == "table" and k.orders or {}, jobs = type(k.jobs) == "table" and k.jobs or {}, asked = {}, refused = {},
          sent = type(k.sent) == "table" and k.sent or {}, lots = type(k.lots) == "table" and k.lots or {},
          bought = type(k.bought) == "table" and k.bought or {}, asks = type(k.asks) == "table" and k.asks or {} }
    memory.supply = s
  end
  -- memory outlives a reload: a store made by an earlier version lacks what was added since (24 Dec, twice).
  for _, f in ipairs({ "orders", "jobs", "asked", "refused", "sent", "lots", "bought", "asks" }) do s[f] = s[f] or {} end
  -- The clock is the machine's uptime: after it was restarted, every time kept from before lies ahead, and an
  -- order would be given up with its parcel still on the road. Such a one counts from now. Looked at once, when the time is first known.
  if s.now and not s.clocked then
    s.clocked = true
    for _, f in ipairs({ "orders", "jobs", "sent", "lots", "bought" }) do
      for _, x in ipairs(s[f]) do
        for _, k in ipairs({ "at", "met_at", "placed" }) do if tonumber(x[k]) and x[k] > s.now + 5 then x[k] = s.now end end
      end
    end
  end
  return s
end
local function keep(s)
  local k = wb.kept and wb.kept()
  if type(k) ~= "table" then k = {} end
  k.supply = { orders = s.orders, jobs = s.jobs, sent = s.sent, lots = s.lots, bought = s.bought, asks = s.asks }
  if wb.keep then wb.keep(k) end
end
local function now(s) return s.now or 0 end

-- ---------------------------------------------------------------- a visit to the post, shared by both sides

-- The nearest mailbox on this map within `within` yards.
-- A box we may walk to: nothing there that attacks us and is above us (the other side's town: an Alliance
-- artisan went to the post at Kargath and died to a level-65 guard, 24 Dec), and no ground known as deadly.
local function fair_ground(obs, p)
  if M.deadly and M.deadly(obs, p) then return false end
  if not wb.ground_levels or not obs.race then return true end
  local _, highest = wb.ground_levels(obs.map, p.x, p.y, ALLIANCE[obs.race] and "alliance" or "horde")
  -- Two levels of grace: beasts at the edge of our own town are no reason to keep the parcels.
  return highest == nil or highest <= (obs.level or 0) + 2
end
local function nearest_box(obs, s, within)
  local best, least = nil, within
  s.shut = s.shut or {}
  local function look(entry)
    for _, p in ipairs(wb.object_spawns and wb.object_spawns(entry, 1) or {}) do
      local key = obs.map .. ":" .. entry
      if p.distance <= least and not (s.shut[key] and obs.time < s.shut[key]) and fair_ground(obs, p) then best, least = { x = p.x, y = p.y, z = p.z, map = obs.map, key = key }, p.distance end
    end
  end
  local ours = obs.race and (ALLIANCE[obs.race] and "alliance" or "horde")
  if ours == "horde" and down_there(obs) then
    for _, entry in ipairs(DEEP_CITY) do look(entry) end
    return best
  end
  if obs.map == 530 then
    for _, entry in ipairs(OUTLAND.both) do look(entry) end
    for _, entry in ipairs(ours and OUTLAND[ours] or {}) do look(entry) end
    return best
  end
  for _, entry in ipairs(BOXES) do look(entry) end
  for _, entry in ipairs(ours and CITY[ours] or {}) do look(entry) end
  return best
end

-- To a mailbox: its guid once beside it, true while going, nil when there is none.
local function to_box(obs, s, within, go)
  for _, o in ipairs(obs.objects or {}) do
    if o.type == MAILBOX and o.distance < 25 then
      if o.distance <= 4 then
        if obs.moving then wb.stop() return true end
        return o.guid
      end
      if not obs.moving then wb.approach(o.guid, 2) end
      return true
    end
  end
  -- The one we were on our way to, or the nearest from here: a walk broken off is not taken up again
  -- (from Stormwind an artisan rode 2000 yd back to the box it had used before, 24 Dec).
  if not s.box or s.box.map ~= obs.map or not s.box.used or obs.time < s.box.used or obs.time - s.box.used > 30 then s.box = nearest_box(obs, s, within) end
  if not s.box then return nil end
  s.box.used = obs.time
  local how = go(obs, s.box, 5)
  if how == "going" then return true end
  s.shut[s.box.key], s.box = obs.time + 1800, nil          -- nobody's box there, or no way: another
  return nil
end

-- A visit to the auction house (market.lua) under way: the answer awaited is its own.
local function visiting(obs, v, most) return v ~= nil and obs.time >= v.at and obs.time - v.at <= most end

-- One request to the post at a time. nil while its answer is awaited, else the stage.
local function answered(obs, s)
  local p = s.pending
  if not p then return "none" end
  local e = receipt(obs, p.id)
  local age = obs.time - p.at
  if (not e or e.stage == "sent") and age >= 0 and age < 12 then return nil end
  s.pending = nil
  return e and e.stage or "unknown", p, e
end
local function ask(obs, s, what, ok, id, extra)
  if not ok then wb.log("supply: the post would not take it: " .. tostring(id)) return false end
  s.pending = { id = id, at = obs.time, what = what }
  for k, v in pairs(extra or {}) do s.pending[k] = v end
  return true
end

-- ---------------------------------------------------------------- the customer

-- Artisans on our side with something for sale: they stand on the board
-- "sellers" (wb.post), so only their few entries are read. A client without
-- the board finds none.
local function look_round(obs, s)
  local d = s.sellers
  if not d or obs.time - d.at > LOOK or obs.time < d.at then
    d = { at = obs.time, list = {} }
    for _, name in ipairs(wb.posters and wb.posters(BOARD) or {}) do
      local shop = wb.posted(BOARD, name)
      if type(shop) == "table" and shop.side == side(obs) then d.list[#d.list + 1] = { name = name, shop = shop } end
    end
    s.sellers = d
  end
  return d.list
end

-- Whether anybody on our side, we too, has a kind ("heal", "mana") for sale now.
function M.offers(obs, kind)
  for _, one in ipairs(look_round(obs, store())) do
    if math.abs(obs.time - (one.shop.at or 0)) < FRESH then
      for _, g in ipairs(one.shop.goods or {}) do if M.GOODS[g.entry] and M.GOODS[g.entry][1] == kind and (g.stock or 0) > 0 then return true end end
    end
  end
  return false
end

-- What a customer looked for and nobody had, for our artisans to read: n more of a kind, the best rank it can drink
-- first. In 53 of 191 dungeon runs a healer wanted a mana potion and had none (26 Dec), and the alchemists who could
-- have brewed it knew nothing of that. nil: no longer.
local WISHES = "wishes"
function M.wish(obs, kind, n, deep)       -- deep: how many ranks down it would order
  local s = store()
  if not wb.post then return end
  if not kind then
    if s.wish ~= false then wb.post(WISHES, nil) s.wish = false end
    return
  end
  local ranks = {}
  for i, r in ipairs(M.ranks(obs, kind, deep or 4)) do ranks[i] = r.entry end
  local was = type(s.wish) == "table" and s.wish or {}
  s.wish = { side = side(obs), at = math.floor(obs.time / 300) * 300, kind = kind, n = n, ranks = ranks }
  wb.post(WISHES, s.wish)
  if was.kind ~= kind or was.n ~= n then wb.log(string.format("supply: nobody has a %s potion for us, %d wished for", kind == "mana" and "mana" or "healing", n)) end
end
-- The same for what is lacking of `want` when what we hold and what is on its way are counted; nothing lacking: no longer.
function M.wish_rest(obs, kind, want)
  local deep = (obs.level or 0) >= 55 and 4 or 3
  local ranks, s = M.ranks(obs, kind, deep), store()
  if #ranks == 0 then return end
  local lack = want - M.counted(obs, kind, ranks[#ranks].level) - M.coming(kind, ranks[#ranks].level)
  if lack > 0 then M.wish(obs, kind, lack, deep) elseif type(s.wish) ~= "table" or s.wish.kind == kind then M.wish(obs, nil) end
end
-- For the artisan: { [entry] = how many }, each wish on our side for every one of its ranks that we can make (can[entry]):
-- the best may want a plant we do not get at (Mana Potion the kelp under water), and the next one helps too.
function M.wished(obs, can)
  local s = store()
  local d = type(s.wishes) == "table" and s.wishes or nil
  if not d or obs.time - d.at > LOOK or obs.time < d.at then
    d = { at = obs.time, list = {} }
    for _, name in ipairs(wb.posters and wb.posters(WISHES) or {}) do
      local w = wb.posted(WISHES, name)
      if type(w) == "table" and w.side == side(obs) and type(w.n) == "number" and type(w.ranks) == "table" and type(w.at) == "number" and
         math.abs(obs.time - w.at) < OPEN then d.list[#d.list + 1] = { n = w.n, ranks = w.ranks } end
    end
    s.wishes = d
  end
  local out = {}
  for _, w in ipairs(d.list) do
    for _, entry in ipairs(w.ranks) do if can[entry] then out[entry] = (out[entry] or 0) + w.n end end
  end
  return out
end

-- The least any of our artisans asks for one now, or nil.
function M.going(obs, entry)
  local least
  for _, one in ipairs(look_round(obs, store())) do
    if math.abs(obs.time - (one.shop.at or 0)) < FRESH then
      for _, g in ipairs(one.shop.goods or {}) do if g.entry == entry and (not least or g.price < least) then least = g.price end end
    end
  end
  return least
end
-- The best thing of a kind we may drink that somebody has for sale.
local function offer(obs, s, kind, most, least)
  local best
  for _, one in ipairs(s.sellers and s.sellers.list or {}) do
    local name, shop = one.name, one.shop
    if math.abs(obs.time - (shop.at or 0)) < FRESH and string.lower(name) ~= string.lower(wb.name or "") then
      for _, g in ipairs(shop.goods or {}) do
        local what = M.GOODS[g.entry]
        if what and what[1] == kind and what[2] <= obs.level and what[2] >= (least or 0) and (g.lot or 1) * g.price <= most and
           not (s.refused[name .. g.entry] and obs.time < s.refused[name .. g.entry]) and
           (not best or what[2] > best.level or what[2] == best.level and g.price < best.price) then
          best = { seller = name, entry = g.entry, price = g.price, stock = g.stock, lot = g.lot or 1, level = what[2] }
        end
      end
    end
  end
  return best
end

function M.stock(obs, kind)
  local n = 0
  for _, i in ipairs(holdings(obs)) do
    local g = M.GOODS[i.entry]
    if g and g[1] == kind and g[2] <= obs.level then n = n + (i.count or 1) end
  end
  return n
end

-- What counts against an offer: what we hold of its rank or better, or of the two best ranks our level can drink.
-- Degmir, 34, held 18 Minor Mana (level 5) and so never ordered the Greater Mana on sale; the healer of the Horde's
-- party ran dry in a boss fight (25 Dec).
local function counted(obs, kind, rank)
  local top, second = 0, 0
  for _, g in pairs(M.GOODS) do
    if g[1] == kind and g[2] <= obs.level then
      if g[2] > top then top, second = g[2], top elseif g[2] > second and g[2] < top then second = g[2] end
    end
  end
  local least, n = math.min(rank, second > 0 and second or top), 0
  for _, i in ipairs(holdings(obs)) do
    local g = M.GOODS[i.entry]
    if g and g[1] == kind and g[2] <= obs.level and g[2] >= least then n = n + (i.count or 1) end
  end
  return n
end

-- Whether an order or a purchase of ours stands in the way of one more. One on its way for over an hour only stops
-- an order for the same potion (`entry`; nil: any): three healers of the parties had each a parcel of Minor Mana nobody fetched,
-- and ordered nothing for up to 24 hours (25 Dec).
local function awaited(s, kind, entry)
  for _, o in ipairs(s.orders) do
    if o.kind == kind and not (o.stage == "sent" and now(s) - o.at >= HOUR and o.entry ~= entry) then return true end
  end
  for _, b in ipairs(s.bought) do
    if b.kind == kind and now(s) >= b.at and now(s) - b.at < 24 * HOUR and not (now(s) - b.at >= HOUR and b.entry ~= entry) then return true end
  end
  return false
end

-- Ordered of a kind and not come yet, from `level` up. One posted over an hour ago lies where we do not get to it:
-- it counts for more of the same potion only (`entry`).
local function coming(s, kind, level, entry)
  local n = 0
  for _, o in ipairs(s.orders) do
    local g = M.GOODS[o.entry]
    if o.kind == kind and g and g[2] >= level and (o.stage ~= "sent" or now(s) - o.at < HOUR or o.entry == entry) then n = n + (o.count or 0) end
  end
  return n
end
-- Whether an order is not posted yet, or a lot bought is on its way: one at a time.
local function asking(s, kind)
  for _, o in ipairs(s.orders) do if o.kind == kind and o.stage ~= "sent" then return true end end
  for _, b in ipairs(s.bought) do if b.kind == kind and now(s) >= b.at and now(s) - b.at < HOUR then return true end end
  return false
end
function M.coming(kind, level) return coming(store(), kind, level) end

-- For stock_up.lua: the best ranks we can drink, best first, two of them or `n`; what we hold against a rank; whether one is on its way.
function M.ranks(obs, kind, n)
  local list = {}
  for entry, g in pairs(M.GOODS) do if g[1] == kind and g[2] <= obs.level then list[#list + 1] = { entry = entry, level = g[2] } end end
  table.sort(list, function(a, b) return a.level > b.level end)
  while #list > (n or 2) do table.remove(list) end
  return list
end
M.counted = counted
-- One of those two on its way: ordered, or posted within the hour. An older parcel lies where we do not get to it.
function M.awaited(obs, kind, n)
  local s, ranks = store(), M.ranks(obs, kind, n)
  local least = #ranks > 0 and ranks[#ranks].level or 0
  local function fits(x) local g = M.GOODS[x.entry] return x.kind == kind and g ~= nil and g[2] >= least end
  for _, o in ipairs(s.orders) do if fits(o) and (o.stage ~= "sent" or now(s) - o.at < HOUR) then return true end end
  for _, b in ipairs(s.bought) do if fits(b) and now(s) >= b.at and now(s) - b.at < HOUR then return true end end
  return false
end
-- A caster's potions before a dungeon run: see stock_up.lua.
function M.stock_up(obs, wants, go) return include("stock_up").step(obs, wants, go) end

local function place_text(p) return p and string.format(" %d %.1f %.1f %.1f", p.map, p.x, p.y, p.z) or "" end
function M.waiting(obs)
  for _, o in ipairs(store().orders) do
    local age = obs.time - (o.met_at or o.at)
    if o.meet and (o.stage == "asked" or o.stage == "agreed") and age >= 0 and age < MEETING then return true end
  end
  return false
end

function M.open(kind)
  local s = store()
  for _, o in ipairs(s.orders) do if o.kind == kind then return true end end
  for _, b in ipairs(s.bought) do if b.kind == kind and now(s) >= b.at and now(s) - b.at < 24 * HOUR then return true end end
  return false
end

-- The piece that betters us most among those we can pay for.
local function offer_piece(obs, s, better, most)
  local best
  for _, one in ipairs(s.sellers and s.sellers.list or {}) do
    local name, shop = one.name, one.shop
    if math.abs(obs.time - (shop.at or 0)) < FRESH and string.lower(name) ~= string.lower(wb.name or "") then
      for _, g in ipairs(shop.goods or {}) do
        if not M.GOODS[g.entry] and g.price <= most and count_of(obs, g.entry) == 0 and
           not (s.refused[name .. g.entry] and obs.time < s.refused[name .. g.entry]) then
          local gain = better(g.entry)
          if gain and gain > 0 and (not best or gain > best.gain) then best = { seller = name, entry = g.entry, price = g.price, gain = gain } end
        end
      end
    end
  end
  return best
end

function M.want(obs, wants)
  local s = store()
  s.now = obs.time
  store()                                            -- the time is known now: see there about a restart of the machine
  for i = #s.orders, 1, -1 do
    local o = s.orders[i]
    local age = obs.time - o.at
    if age < 0 or age > (o.stage == "sent" and POSTED or OPEN) then
      wb.log(string.format("supply: order of %d %s from %s never came", o.count, name_of(o.entry), o.seller))
      table.remove(s.orders, i) keep(s)
    elseif o.stage == "asked" and age > ANSWER then
      s.refused[o.seller .. o.entry] = obs.time + 1800
      table.remove(s.orders, i) keep(s)
    end
  end
  -- A place named after the order went out: the artisan is told, once, unless the parcel is on its way.
  if wants.meet then
    for _, o in ipairs(s.orders) do
      if not o.meet and (o.stage == "asked" or o.stage == "agreed") then
        o.meet, o.met_at = true, obs.time
        keep(s)
        wb.tell(o.seller, string.format("supply:place %d 0 0 %s%s", o.entry, obs.guid or "0", place_text(wants.meet)))
        wb.log(string.format("supply: told %s where we wait for the %s", o.seller, name_of(o.entry)))
      end
    end
  end
  if obs.dead or obs.ghost then return end
  -- Once an hour, what it looked for and found: one who finds no seller, or cannot pay, places no order to count.
  if not s.told or obs.time - s.told >= HOUR or obs.time < s.told then
    local heal = math.max((wants.heal or 0) - M.stock(obs, "heal"), 0)
    local mana = obs.power_type == 0 and math.max((wants.mana or 0) - M.stock(obs, "mana"), 0) or 0
    if heal + mana > 0 then
      s.told = obs.time
      wb.log(string.format("supply: board %d sellers; short heal %d mana %d; most %d", #look_round(obs, s), heal, mana,
        math.max(math.floor(math.min((obs.money or 0) * (wants.share or SHARE), (obs.money or 0) - (wants.keep or 0))), 0)))
    end
  end
  for _, kind in ipairs({ "mana", "heal" }) do
    local want = wants[kind] or 0
    if kind == "mana" and obs.power_type ~= 0 then want = 0 end
    local money = obs.money or 0
    if want > 0 and money < LEAST then return end
    local under = wants.full and want or want / 2           -- full: filled up to the number, not only when half is gone
    -- Who fills up orders the rest as soon as the first is posted: a healer who wanted nine got one potion, the only
    -- one on the board, and was to wait an hour for it before it could order the next two (Ourmir, 27 Dec).
    if want > 0 and counted(obs, kind, math.huge) < under and not (wants.full and asking(s, kind) or not wants.full and awaited(s, kind)) then
      if wants.full then for _, o in ipairs(s.orders) do money = money - (o.count or 0) * (o.price or 0) end end      -- to be paid at the mailbox
      look_round(obs, s)
      local most = math.floor(math.min(money * (wants.share or SHARE), money - (wants.keep or 0)))
      local ranks = wants.fit and M.ranks(obs, kind, tonumber(wants.fit))   -- fit: none below our two best, or as many as it says
      local g = offer(obs, s, kind, most, ranks and #ranks > 0 and ranks[#ranks].level or nil)
      local least = ranks and #ranks > 0 and ranks[#ranks].level or 0
      local have = g and counted(obs, kind, g.level) + (wants.full and coming(s, kind, least, g.entry) or 0) or 0
      if g and have < under and (wants.full or not awaited(s, kind, g.entry)) then
        local n = math.min(want - have, g.stock, math.floor(most / g.price))
        n = math.max(n, g.lot)
        s.orders[#s.orders + 1] = { kind = kind, entry = g.entry, count = n, price = g.price, seller = string.lower(g.seller), at = obs.time, stage = "asked", meet = wants.meet and true or nil }
        keep(s)
        wb.tell(string.lower(g.seller), string.format("supply:order %d %d %d %s%s", g.entry, n, g.price, obs.guid or "", place_text(wants.meet)))
        wb.log(string.format("supply: ordered %d %s of %s at %dc each", n, name_of(g.entry), g.seller, g.price))
        return
      end
    end
  end
  if wants.gear and not M.open("gear") and (obs.money or 0) >= LEAST then
    look_round(obs, s)
    local g = offer_piece(obs, s, wants.gear, math.floor(math.min(obs.money * (wants.share or SHARE), obs.money - (wants.keep or 0))))
    if g then
      local seller = string.lower(g.seller)
      s.orders[#s.orders + 1] = { kind = "gear", entry = g.entry, count = 1, price = g.price, seller = seller, at = obs.time, stage = "asked", meet = wants.meet and true or nil }
      keep(s)
      wb.tell(seller, string.format("supply:order %d 1 %d %s%s", g.entry, g.price, obs.guid or "", place_text(wants.meet)))
      wb.log(string.format("supply: ordered %s of %s at %dc, better than ours", name_of(g.entry), g.seller, g.price))
    end
  end
end

-- The order of ours a mail answers: from the one who said yes, the thing, no more of it than ordered, no dearer than agreed.
function M.ours(mail)
  if (mail.cod or 0) <= 0 then return nil end
  local entry, n = nil, 0
  for _, i in ipairs(mail.items or {}) do
    if entry and i.entry ~= entry then return nil end
    entry, n = i.entry, n + (i.count or 1)
  end
  -- Two orders of one thing with one seller: the parcel is the one of its count.
  local other
  for _, o in ipairs(store().orders) do
    if o.entry == entry and o.stage ~= "asked" and o.from and o.from == mail.sender and n >= 1 and n <= o.count and mail.cod <= n * o.price then
      if n == o.count then return o, n end
      other = other or o
    end
  end
  if other then return other, n end
end

-- The auction house writes "item:0:what happened:auction:count" over its mail
-- (AzerothCore): which of our own lots or purchases it is about, or nil.
local WON, SOLD, EXPIRED, CANCELLED = 1, 2, 3, 5
local function auction_of(list, m, ...)
  if m.type ~= 2 or (m.cod or 0) > 0 then return nil end
  local entry, what, id = string.match(m.subject or "", "^(%d+):%-?%d+:(%d+):(%d+)")
  entry, what, id = tonumber(entry), tonumber(what), tonumber(id)
  if not id then return nil end
  for _, w in ipairs({ ... }) do
    if w == what then
      for i, l in ipairs(list) do if l.entry == entry and (l.id == id or l.id == 0) then return i end end
    end
  end
end

-- A letter was taken: an order come, or a lot bought at the auction house. Any other is nothing to us, so a
-- customer with a mail round of its own may tell of every letter.
function M.taken(obs, mail)
  local s = store()
  local which = auction_of(s.bought, mail, WON)
  if which then
    local b = table.remove(s.bought, which)
    wb.log(string.format("market: got %d %s, %.0f s after buying it", b.count, name_of(b.entry), obs.time - b.at))
    keep(s)
    return
  end
  local lot = auction_of(s.lots, mail, SOLD, EXPIRED, CANCELLED)
  if lot then
    local l = table.remove(s.lots, lot)
    if l.price and not l.told then M.own.fared(s, l, (mail.money or 0) == 0) end
    wb.log(string.format("market: %d %s: %s", l.count or 1, name_of(l.entry), (mail.money or 0) > 0 and mail.money .. "c came for it" or "back in the bags"))
    keep(s)
    return
  end
  local o, n = M.ours(mail)
  if not o then return end
  wb.log(string.format("supply: got %d %s from %s for %dc, %.0f minutes after the order", n, name_of(o.entry), o.seller, mail.cod, (obs.time - o.at) / 60))
  wb.tell(o.seller, string.format("supply:got %d %d", o.entry, n))
  if o.kind == "stuff" then s.stuff_paid, s.stuff_got = (s.stuff_paid or 0) + mail.cod, type(s.stuff_got) == "table" and s.stuff_got or {} s.stuff_got[tostring(o.entry)] = true end
  for i, x in ipairs(s.orders) do if x == o then table.remove(s.orders, i) break end end
  keep(s)
end

local travel
local function walk(obs, place, within)
  travel = travel or include("world/travel")
  return travel.to(obs, place, within)
end

function M.collect(obs, within, go)
  local s = store()
  s.now = obs.time
  if obs.in_combat or obs.dead or obs.ghost or not BY_POST[obs.map] or visiting(obs, s.purchase, 300) then return false end   -- the answer awaited may be the auction house's
  if not s.pending then
    local due = false
    for _, o in ipairs(s.orders) do if o.stage == "sent" then due = true end end
    if #s.bought > 0 then due = true end
    -- A lot of our own that sold or came back (the artisans fetch theirs on their own round: deliver).
    local told = false
    for _, l in ipairs(not s.selling and s.lots or {}) do if l.told then due, told = true, true end end
    if not due or (s.look_again and obs.time < s.look_again and s.look_again - obs.time < HOUR) then return false end
    -- No walk for a parcel the purse cannot pay: a healer went 640 yd to a box with 196c for one she could
    -- not take, and again a quarter of an hour later (Bolvar, 25 Dec). What was won at auction is paid already.
    local payable = #s.bought > 0 or told
    for _, o in ipairs(s.orders) do
      if o.stage == "sent" and (o.count or 0) * (o.price or 0) <= (obs.money or 0) then payable = true end
    end
    if not payable then
      if not s.poor then s.poor = true wb.log(string.format("supply: %dc will not pay for the parcel that waits: not fetched yet", obs.money or 0)) end
      return false
    end
    s.poor = nil
    -- Not a step before the server says mail lies there: a parcel is an hour or so on its way (a healer
    -- left a meeting place for an empty box, 24 Dec). Asked every two minutes.
    if not (wb.mail_waiting and wb.mail_waiting()) then
      if wb.mail_check and not (s.checked and obs.time >= s.checked and obs.time - s.checked < 120) then
        s.checked = obs.time
        wb.mail_check()
      end
      return false
    end
  end
  local box = to_box(obs, s, within or 600, go or walk)
  if box == true then return true end
  if not box then s.look_again = obs.time + 120 return false end
  local stage, p, e = answered(obs, s)
  if not stage then return true end
  if stage == "none" then
    local ok, id = wb.mail_list(box)
    return ask(obs, s, "list", ok, id)
  end
  if p.what == "take" then
    -- No answer, but the purse is lighter by the charge: it was taken (Degmir's order stood open an hour and a half, 24 Dec).
    if stage == "unknown" and p.mail.cod > 0 and p.purse and p.purse - (obs.money or 0) >= p.mail.cod then stage = "done" end
    if stage == "done" then M.taken(obs, p.mail)
    else wb.log(string.format("supply: parcel %d: %s%s", p.mail.id, stage, e and e.code ~= 0 and " code " .. e.code or "")) end
    s.tries = stage == "done" and 0 or (s.tries or 0) + 1
    if s.tries >= 3 then s.tries, s.look_again = 0, obs.time + 900 return false end
    local ok, id = wb.mail_list(box)                        -- what the inbox still shows decides, never the same take again
    return ask(obs, s, "list", ok, id)
  end
  if stage == "done" then
    for _, m in ipairs(wb.mail() or {}) do
      if (M.ours(m) or auction_of(s.bought, m, WON) or not s.selling and auction_of(s.lots, m, SOLD, EXPIRED, CANCELLED)) and #(m.items or {}) <= obs.free_slots and m.cod <= (obs.money or 0) then
        local ok, id = wb.mail_take(box, m.id)
        return ask(obs, s, "take", ok, id, { mail = m, purse = obs.money or 0 })
      end
    end
  end
  s.look_again = obs.time + 900                            -- other mail, not ours: it goes on waiting there
  return false
end

-- ---------------------------------------------------------------- the artisan

-- What one costs: what its reagents cost at a vendor, or would have fetched
-- there, a seventh on top, and the postage. Never under what a vendor pays.
-- `grows` (by name): what is picked, not bought, whoever else sells it.
function M.price(entry, recipe, grows)
  local cost = 0
  for _, g in ipairs(recipe.reagents) do
    local f = wb.item(g.item)
    if not f or not f.sell_price then return nil end
    local sold = not (grows and grows[wb.item_name and wb.item_name(g.item) or ""]) and wb.sellers and #(wb.sellers(g.item, 1) or {}) > 0
    cost = cost + g.count * (sold and (f.buy_price or 0) or f.sell_price)
  end
  local f = wb.item(entry)
  if not f or not f.sell_price then return nil end
  return math.max(math.ceil((cost * 1.15 + POSTAGE / 5) / 10) * 10, f.sell_price + 10)
end

local function promised(s, entry)
  local n = 0
  for _, j in ipairs(s.jobs) do if j.entry == entry then n = n + j.count end end
  return n
end

-- Whole stacks that make up a count: the post takes stacks as they lie.
local function stacks(obs, entry, count, most)
  local list = {}
  for _, i in ipairs(holdings(obs)) do if i.entry == entry and not i.worn then list[#list + 1] = i end end
  table.sort(list, function(a, b) return a.count > b.count end)
  local guids, n = {}, 0
  for _, i in ipairs(list) do
    if n + i.count <= count and #guids < (most or 12) then guids[#guids + 1], n = i.guid, n + i.count end
  end
  return guids, n
end

-- The same, with a stack cut to make the count exact: nil while the cut is awaited. Three tries for one order, not
-- for good: they were counted across orders, cuts that worked too, so after three of one size every later order of
-- that size was refused with the stock in the bags (Sornus, nine orders in an hour, ten potions held, 25 Dec).
local function exact(obs, s, entry, count, most)
  local guids, n = stacks(obs, entry, count, most)
  local cut = s.cut
  if cut and (n == count or cut.entry ~= entry or cut.count ~= count or obs.time < cut.at or obs.time - cut.at > 60) then s.cut, cut = nil, nil end
  if n == count or not wb.split or (obs.free_slots or 0) < 1 or #guids >= (most or 12) or cut and cut.tries >= 3 then return guids, n end
  if cut and obs.time >= cut.at and obs.time - cut.at < 2 then return nil end
  local used = {}
  for _, g in ipairs(guids) do used[g] = true end
  for _, i in ipairs(holdings(obs)) do
    if i.entry == entry and not i.worn and not used[i.guid] and i.count > count - n then
      s.cut = { entry = entry, count = count, at = obs.time, tries = (cut and cut.tries or 0) + 1 }
      wb.split(i.guid, count - n)
      return nil
    end
  end
  return guids, n
end

-- The price list on the board, without what is sold out; nothing left to sell: taken down.
local function hang(s)
  if not wb.post or not s.side then return end          -- side: missing in a store from before 25 Dec, until the next list
  local goods = {}
  for _, g in ipairs(s.goods or {}) do if g.stock >= (wb.split and 1 or g.lot or 1) then if wb.split then g.lot = math.min(g.lot or 1, g.stock) end goods[#goods + 1] = g end end
  if #goods > 0 then wb.post(BOARD, { side = s.side, at = s.hung, goods = goods }) else wb.post(BOARD, nil) end
end

function M.shop(obs, a)
  local s = store()
  s.now, s.selling, s.me = obs.time, true, obs.guid
  if s.listed and obs.time >= s.listed and obs.time - s.listed < 60 then return end
  s.listed = obs.time
  local goods = {}
  for _, r in ipairs(wb.recipes and wb.recipes() or {}) do
    if r.makes and (a.made[r.makes] or 0) > 0 and (M.GOODS[r.makes] or piece(r.makes)) and not protect.keep(obs, { entry = r.makes }) then
      local free = math.min(a.made[r.makes], count_of(obs, r.makes)) - promised(s, r.makes)
      local price = free > 0 and M.price(r.makes, r, a.grows)
      if price then
        local lot = nil
        for _, i in ipairs(holdings(obs)) do if i.entry == r.makes and (not lot or i.count < lot) then lot = i.count end end
        if lot and wb.split then lot = math.min(lot, FEW, free) end     -- a stack can be cut
        -- The name is for readers of the board (the stats page).
        if lot and lot <= free then goods[#goods + 1] = { entry = r.makes, name = name_of(r.makes), price = price, stock = free, lot = lot } end
      end
    end
  end
  -- What it picked and no recipe asks for, for the scribes (stuff.lua); of plants its recipes do ask for, what is over a
  -- stack of the brew: 13 of them held 1,240 Earthroot, the one plant a scribe can begin with, and offered none (27 Dec).
  local needs, spare = M.needs(), {}
  for _, i in ipairs(next(needs) and wb.split and holdings(obs) or {}) do
    local f = not i.worn and not (a.made[i.entry] and a.made[i.entry] > 0) and not protect.keep(obs, i) and wb.item(i.entry)
    if f and f.class == 7 and (not needs[i.entry] or f.subclass == HERB) then spare[i.entry] = (spare[i.entry] or 0) + (i.count or 1) end
  end
  for entry, n in pairs(needs) do if spare[entry] then spare[entry] = spare[entry] - n * STACK end end
  for entry, n in pairs(spare) do
    local price, lot = include("world/stuff").price(entry)
    local free = n - promised(s, entry)
    if price and free >= lot then goods[#goods + 1] = { entry = entry, name = name_of(entry), price = price, stock = free, lot = lot } end
  end
  s.goods = goods
  -- The time in steps, so an unchanged list is written once in five minutes.
  s.side, s.hung = side(obs), math.floor(obs.time / 300) * 300
  hang(s)
end

-- What the recipes we have or are to learn go through: { [item] = the most that one piece takes }.
function M.needs()
  local uses = {}
  for _, w in ipairs(include("artisan_work").WANTED or {}) do
    local r = wb.recipe and wb.recipe(w.spell)
    for _, g in ipairs(type(r) == "table" and r.reagents or {}) do uses[g.item] = math.max(uses[g.item] or 0, g.count or 1) end
  end
  for _, r in ipairs(wb.recipes and wb.recipes() or {}) do for _, g in ipairs(r.reagents or {}) do uses[g.item] = math.max(uses[g.item] or 0, g.count or 1) end end
  return uses
end
function M.sellers(obs) return look_round(obs, store()) end

-- No longer selling: the list is taken down and orders are refused.
function M.close()
  local s = store()
  s.selling, s.goods, s.listed = nil, nil, nil
  if wb.post then wb.post(BOARD, nil) end
end

-- An order heard: yes with a count and a price, or no.
local function take_order(s, peer, entry, count, most, guid, place)
  local function no(why) wb.tell(peer, "supply:no " .. entry) wb.log(string.format("supply: %s asked for %d %s: no, %s", peer, count, name_of(entry), why)) end
  for _, j in ipairs(s.jobs) do if j.to == peer and j.entry == entry then return no("one of theirs is open") end end
  local good
  for _, g in ipairs(s.goods or {}) do if g.entry == entry then good = g end end
  local n = good and math.min(count, good.stock) or 0
  if not good then return no("none in stock") end
  -- Where a stack can be cut, what is left is sold, however little: 14 of 73 orders in an hour were refused for
  -- the lot on the board, while stock stood there (24 Dec).
  -- The last of it went to another a moment ago: said as it is (23 of 25 refusals in an hour read "fewer than a stack", 24 Dec).
  if good.stock < 1 then return no("sold out") end
  if n < (wb.split and 1 or good.lot) then return no("fewer than a stack") end
  if good.price > most then return no("the price has risen") end
  s.jobs[#s.jobs + 1] = { to = peer, entry = entry, count = n, price = good.price, at = now(s), guid = guid, place = place }
  good.stock, s.listed = good.stock - n, nil
  -- At once, not when we next work: Muggor's list kept two potions up after its hour, and nine more ordered them (25 Dec).
  hang(s)
  if s.stuff and not s.selling then include("world/stuff").hang(s, good) end
  keep(s)
  wb.tell(peer, string.format("supply:yes %d %d %s", entry, n, s.me or ""))
  wb.log(string.format("supply: order from %s: %d %s at %dc each", peer, n, name_of(entry), good.price))
end

-- After the count and the price: the customer's guid, and the place it stays at.
local function who_where(rest)
  local guid, more = string.match(rest, "^%d+ %d+ %d+ (%x+) ?(.*)$")
  local map, x, y, z = string.match(more or "", "^(%d+) (%-?[%d.]+) (%-?[%d.]+) (%-?[%d.]+)$")
  if not (tonumber(x) and tonumber(y) and tonumber(z)) then return guid end
  return guid, { map = tonumber(map), x = tonumber(x), y = tonumber(y), z = tonumber(z) }
end

function M.heard(peer, text)
  local word, rest = string.match(text or "", "^supply:(%a+) ?(.*)$")
  if not word then return false end
  peer = string.lower(peer)
  local s = store()
  local a, b, c = string.match(rest, "^(%d+) ?(%d*) ?(%x*)")
  local entry, count, price = tonumber(a), tonumber(b), tonumber(c)
  if not entry then return true end
  if word == "order" then
    if (s.selling or s.stuff) and count and price and count > 0 then take_order(s, peer, entry, count, price, who_where(rest)) else wb.tell(peer, "supply:no " .. entry) end
    return true
  end
  if word == "place" then                            -- where one whose order we took waits for it
    local guid, place = who_where(rest)
    for _, j in ipairs(s.jobs) do
      if j.to == peer and j.entry == entry and place and not (s.pending and s.pending.job == j) then
        j.place, j.placed, j.guid, j.post, j.going, j.stuck = place, now(s), guid, nil, nil, nil
        keep(s)
        wb.log(string.format("supply: %s waits for the %s at a place of its own", peer, name_of(entry)))
      end
    end
    return true
  end
  if word == "got" then
    wb.log(string.format("supply: %s has the %s", peer, name_of(entry)))
    return true
  end
  if word == "paid" then                             -- count, and the seconds since the parcel was posted: an order made since is another one
    local age = price
    for i, o in ipairs(s.orders) do
      if o.seller == peer and o.entry == entry and o.stage ~= "asked" and age and now(s) - o.at >= age then
        table.remove(s.orders, i)
        keep(s)
        wb.log(string.format("supply: %s has our money for %d %s: the order is closed", peer, count or 0, name_of(entry)))
        break
      end
    end
    return true
  end
  for i, o in ipairs(s.orders) do
    -- One posted and one just asked for may stand side by side: the answer is to the one that waits for it.
    if o.seller == peer and o.entry == entry and (word ~= "yes" or o.stage == "asked") and (word == "yes" or o.stage ~= "sent") then
      if word == "no" and o.stage ~= "sent" then
        s.refused[o.seller .. o.entry] = now(s) + 1800
        table.remove(s.orders, i)
      elseif word == "yes" and o.stage == "asked" then
        o.stage, o.count, o.from = "agreed", math.min(count or o.count, o.count), c
      elseif word == "sent" and o.stage ~= "asked" then
        o.stage = "sent"
        wb.log(string.format("supply: %s has posted %d %s", peer, count or 0, name_of(entry)))
      end
      keep(s)
      break
    end
  end
  return true
end

-- What became of a lot at the auction house, for the next price of its kind (market.lua): p, what one was offered for,
-- and back, whether nobody gave it. Told of a lot as often as one likes.
local function fared(s, lot, back)
  local key, p = tostring(lot.entry), lot.price / math.max(lot.count or 1, 1)
  local was = s.asks[key]
  if back and was and was.back then p = math.min(p, was.p) end        -- of several come back, the cheapest counts
  s.asks[key] = { p = p, back = back or nil }
end

-- The parcel of ours a mail answers: its price come back, or the parcel itself,
-- untaken. Any other mail is not ours to open: our owner's companions keep gold
-- and spare supplies in theirs (all four boxes were emptied, 24 Dec).
local function parcel_of(s, m)
  local lot = auction_of(s.lots, m, SOLD, EXPIRED, CANCELLED)
  if lot then return lot, s.lots end
  if m.type ~= 0 or (m.cod or 0) > 0 then return nil end
  local n, entry = 0, nil
  for _, i in ipairs(m.items or {}) do
    if entry and i.entry ~= entry then return nil end
    entry, n = i.entry, n + i.count
  end
  local first
  for i, p in ipairs(s.sent) do
    if m.subject == p.subject and (entry == nil and m.money == p.cod or entry == p.entry and n == p.count and (m.money or 0) == 0) then
      if p.guid and p.guid == m.sender then return i, s.sent end          -- two may owe the same sum: whose money it is, says the letter
      first = first or i
    end
  end
  if first then return first, s.sent end
end

-- ---------------------------------------------------------------- by hand, when the two are near

local NEAR, REACH = 60, 6           -- yards: how far off a customer is walked up to; and near enough to trade
local AFOOT = 3000                  -- yards: a customer who named a place farther off is served by post
local TRIES = 3                     -- trades that came to nothing before the order goes by post
local PATIENCE = 40                 -- seconds a trade, or the walk to it, may take

local function job_of(s, guid)
  for _, j in ipairs(s.jobs) do if j.guid and j.guid == guid then return j end end
end
local function order_of(s, guid)
  for _, o in ipairs(s.orders) do if o.from and o.from == guid and o.stage == "agreed" then return o end end
end
local function missed(s, j, why)
  j.missed = (j.missed or 0) + 1
  if j.missed >= TRIES then j.post = true end
  s.met = nil
  keep(s)
  wb.log(string.format("supply: no trade with %s: %s%s", j.to, why, j.post and "; by post then" or ""))
end

-- Up to a customer in view, and ask; or to the place it said it stays at.
-- Beside the customer: on foot, standing, the count cut, and the trade asked for.
local function ask_trade(obs, s, j, guid)
  if wb.mounted and wb.mounted() then wb.dismount() return end
  if obs.moving then wb.stop() return end
  if s.asked_at and obs.time >= s.asked_at and obs.time - s.asked_at < 5 then return end
  if not exact(obs, s, j.entry, j.count, 6) then return end
  s.asked_at = obs.time
  wb.trade_ask(guid)
end

function M.meet(obs, a, go)
  local s = store()
  s.now = obs.time
  if obs.in_combat or obs.dead or obs.ghost or s.pending or not wb.trade_ask or wb.trade() then return false end
  for _, u in ipairs(obs.units or {}) do
    local j = u.is_player and not u.dead and u.hostile == false and u.distance <= NEAR and job_of(s, u.guid)
    if j and not j.post and not (j.wait and obs.time < j.wait and j.wait - obs.time < HOUR) then
      if not s.met or s.met.guid ~= u.guid then s.met = { guid = u.guid, at = obs.time } end
      a.doing = "to a customer"
      if obs.time - s.met.at > PATIENCE then j.wait = obs.time + 60 missed(s, j, "not reached") return false end
      if wb.mounted and wb.mounted() then wb.dismount() return true end
      if u.distance > REACH then
        if not obs.moving then wb.approach(u.guid, 4) end
        return true
      end
      ask_trade(obs, s, j, u.guid)
      return true
    end
  end
  s.met = nil
  for _, j in ipairs(s.jobs) do
    local p = j.place
    if p and not j.post then
      local age = obs.time - (j.placed or j.at)
      local dx, dy = p.x - obs.x, p.y - obs.y
      if age < 0 or age > MEETING or p.map ~= obs.map or dx * dx + dy * dy > AFOOT * AFOOT then
        j.post = true keep(s)
        wb.log(string.format("supply: no meeting with %s; by post then", j.to))
      else
        a.doing = "to meet a customer"
        if not j.going then j.going = true wb.log(string.format("supply: off to meet %s, %.0f yd", j.to, math.sqrt(dx * dx + dy * dy))) end
        local how = go(obs, p, 5)
        if how == "stuck" then j.stuck = (j.stuck or 0) + 1 if j.stuck > 5 then j.post = true keep(s) end
        -- There, and nobody seen: in a crowd obs.units (24) leaves strangers out, so the customer is asked by its guid.
        elseif how == "there" and j.guid and not (j.wait and obs.time < j.wait and j.wait - obs.time < HOUR) then ask_trade(obs, s, j, j.guid) end
        return true
      end
    end
  end
  return false
end

-- What the other side's window holds of a thing; nil when anything else lies there.
local function shown(items, entry)
  local n = 0
  for _, i in ipairs(items or {}) do
    if i.entry ~= entry then return nil end
    n = n + i.count
  end
  return n
end

-- A trade of ours, answered every tick. Each side accepts only what it sees:
-- the artisan the whole price, the customer the thing it ordered. The server
-- shows each the other's side only (seen live, 24 Dec: our_gold stayed 0), so
-- what we put in ourselves is known by having put it in; if it did not go in,
-- the other side does not see it and does not accept.
function M.hand(obs, a)
  if not wb.trade then return false end
  local s = store()
  s.now = obs.time
  local t = wb.trade()
  local h = s.hand
  if not t then
    if not h then return false end
    s.hand, s.met = nil, nil
    -- The server's word decides; after a no of ours, or before a price was settled, an older word is not read.
    local done = not h.why and h.due and wb.trade_last and wb.trade_last() == "complete"
    if h.job then
      local j = h.job
      if not done then j.wait = obs.time + 15 missed(s, j, h.why or wb.trade_last and tostring(wb.trade_last()) or "ended") return false end
      a.made[j.entry] = math.max((a.made[j.entry] or 0) - h.count, 0)
      a.stat.delivered, a.stat.earned, a.dirty = (a.stat.delivered or 0) + h.count, (a.stat.earned or 0) + h.due, true
      wb.log(string.format("supply: sold %d %s to %s by hand for %dc, %.0f minutes after the order", h.count, name_of(j.entry), j.to, h.due, (obs.time - j.at) / 60))
      for i, x in ipairs(s.jobs) do if x == j then table.remove(s.jobs, i) break end end
      s.listed = nil
    elseif done then
      local o = h.order
      wb.log(string.format("supply: got %d %s from %s by hand for %dc, %.0f minutes after the order", h.count, name_of(o.entry), o.seller, h.due, (obs.time - o.at) / 60))
      for i, x in ipairs(s.orders) do if x == o then table.remove(s.orders, i) break end end
    end
    keep(s)
    return false
  end
  if not h or h.with ~= t.with then
    local job, order = a and job_of(s, t.with), order_of(s, t.with)
    if t.stage == "asked" then job = nil else order = nil end      -- the artisan asks, the customer is asked
    if h then s.hand = nil end
    if not job and not order then return false end
    h = { with = t.with, at = obs.time, job = job, order = order }
    s.hand = h
  end
  local function no(why)
    h.why = why
    wb.trade_cancel()
    return false
  end
  if obs.in_combat then return no("in a fight") end
  if obs.dead or obs.ghost then return no("dead") end
  if obs.time < h.at or obs.time - h.at > PATIENCE then return no("open too long") end
  if obs.moving then wb.stop() end
  if t.stage == "asked" then wb.trade_agree() return true end
  if t.stage ~= "open" then return true end
  if not t.their_gold then return no("the client does not show the other side") end
  local function accept()
    if not t.we_accepted and not (h.said and obs.time - h.said < 2) then h.said = obs.time wb.trade_accept() end
    return true
  end
  if h.job then
    if not h.guids then
      h.guids, h.count = stacks(obs, h.job.entry, h.job.count, 6)
      h.put, h.due = 0, h.count * h.job.price
      if h.count < 1 then return no("no whole stack") end
    end
    if h.put < #h.guids then
      if not wb.trade_put(h.guids[h.put + 1]) then return no("a stack would not go in") end
      h.put, h.put_at = h.put + 1, obs.time
      return true
    end
    if t.their_gold == h.due and obs.time - h.put_at >= 1 then return accept() end
    if t.their_gold > h.due or t.they_accepted and t.their_gold ~= h.due then return no("not the price: " .. t.their_gold .. "c for " .. h.due) end
    return true
  end
  local o, n = h.order, shown(t.their_items, h.order.entry)
  if not n or n > o.count then return no("not what was ordered") end
  if n == 0 then return true end
  if n ~= h.count then h.count, h.since = n, obs.time return true end   -- still being put in
  if obs.time - h.since < 1.5 then return true end
  if n ~= o.count then return no(string.format("%d where %d were ordered", n, o.count)) end
  h.due = n * o.price
  if h.due > (obs.money or 0) then return no("too dear for the purse") end
  if h.paid ~= h.due then
    if wb.trade_gold(h.due) == false then return no("the money would not go in") end
    h.paid, h.paid_at = h.due, obs.time
    return true
  end
  if obs.time - h.paid_at < 1 then return true end
  return accept()
end

-- One ride for several parcels: five of them, or one ordered a quarter of an
-- hour ago, or a mailbox close by. An hour with a ride for each order left
-- twenty minutes less for gathering (Arlen, 24 Dec); the post takes far longer than the wait.
local function worth_a_walk(obs, s)
  if #s.jobs >= BATCH then return true end
  for _, j in ipairs(s.jobs) do if obs.time - j.at >= RIPE or obs.time < j.at then return true end end
  for _, o in ipairs(obs.objects or {}) do if o.type == MAILBOX and o.distance < 25 then return true end end
  if s.boxed and obs.time >= s.boxed and obs.time - s.boxed < 10 then return false end
  s.boxed = obs.time
  return nearest_box(obs, s, 200) ~= nil
end

-- Parcels out, payments in. `go(obs, place, within)` walks.
function M.deliver(obs, a, go)
  local s = store()
  s.now = obs.time
  if obs.in_combat or not BY_POST[obs.map] or visiting(obs, s.stall, 1200) then return false end
  if wb.mail_check and not (s.checked and obs.time >= s.checked and obs.time - s.checked < 600) then
    s.checked = obs.time
    wb.mail_check()
  end
  -- Parcels are worth a walk from anywhere; a payment is fetched with the next
  -- parcel, or on its own once in half an hour.
  if not s.pending and not s.round then
    if s.rest and obs.time < s.rest and s.rest - obs.time < HOUR then return false end
    local paid = wb.mail_waiting and wb.mail_waiting() and not (s.fetched and obs.time >= s.fetched and obs.time - s.fetched < 1800)
    if #s.jobs == 0 and not (paid and #s.sent + #s.lots > 0) then return false end
    if #s.jobs > 0 and not worth_a_walk(obs, s) then return false end
    s.round = { at = obs.time, skip = {} }
    wb.log(string.format("supply: to the post with %d parcels", #s.jobs))
  end
  local round = s.round or { at = obs.time, skip = {} }
  s.round = round
  local function over(rest) s.round, s.rest = nil, rest and obs.time + rest or nil return false end
  a.doing = "the post"
  if obs.time - round.at > 1200 or obs.time < round.at then return over(600) end
  local box = to_box(obs, s, a.within or 5000, go)
  if box == true then return true end
  if not box then round.none = (round.none or 0) + 1 if round.none > 5 then return over(600) end return true end
  if wb.mounted and wb.mounted() then wb.dismount() return true end
  local stage, p, e = answered(obs, s)
  if not stage then return true end
  if stage ~= "none" then
    if p.what == "send" then
      local j = p.job
      local gone = p.had - count_of(obs, j.entry)
      -- No answer is not a no: what the bags say decides, and it is never sent twice.
      if stage == "done" or stage == "unknown" and gone >= p.count then
        a.made[j.entry] = math.max((a.made[j.entry] or 0) - p.count, 0)
        s.sent[#s.sent + 1] = { to = j.to, entry = j.entry, count = p.count, cod = p.cod, subject = p.subject, guid = j.guid, at = obs.time }
        if #s.sent > 40 then table.remove(s.sent, 1) end
        a.stat.delivered, a.dirty = (a.stat.delivered or 0) + p.count, true
        wb.tell(j.to, string.format("supply:sent %d %d", j.entry, p.count))
        wb.log(string.format("supply: posted %d %s to %s for %dc, %.0f minutes after the order", p.count, name_of(j.entry), j.to, p.cod, (obs.time - j.at) / 60))
      else
        wb.tell(j.to, "supply:no " .. j.entry)
        wb.log(string.format("supply: parcel to %s: %s%s", j.to, stage, e and e.code ~= 0 and " code " .. e.code or ""))
      end
      for i, x in ipairs(s.jobs) do if x == j or x.to == j.to and x.entry == j.entry then table.remove(s.jobs, i) break end end
      keep(s)
    elseif p.what == "take" then
      if stage == "done" then
        local which, list = parcel_of(s, p.mail)
        local was = which and table.remove(list, which)
        if was and list == s.lots and was.price and not was.told then fared(s, was, p.mail.money == 0) end
        if was then keep(s) end
        if p.mail.money > 0 then
          a.stat.earned = (a.stat.earned or 0) + p.mail.money
          wb.log(string.format("supply: paid %dc", p.mail.money))
          -- Paid is delivered, whatever answer the customer got from its mailbox: told so, with how long ago it was posted.
          if was and was.guid and was.guid == p.mail.sender and was.at and obs.time >= was.at then
            wb.tell(was.to, string.format("supply:paid %d %d %d", was.entry, was.count, math.floor(obs.time - was.at)))
          end
        end
        for _, i in ipairs(p.mail.items or {}) do           -- a parcel nobody took, back again
          if was and (M.GOODS[i.entry] or was.made) then a.made[i.entry], a.dirty = (a.made[i.entry] or 0) + i.count, true end
        end
      else
        round.skip[p.mail.id] = true
      end
      round.listed = nil
    elseif p.what == "list" then
      if stage ~= "done" then round.lists = (round.lists or 0) + 1 round.listed = round.lists >= 3 or nil else round.listed = true end
    end
  end
  local j = s.jobs[1]
  if j then
    local guids, n = exact(obs, s, j.entry, j.count)
    if not guids then return true end
    if n < 1 then
      wb.tell(j.to, "supply:no " .. j.entry)
      wb.log(string.format("supply: no whole stack of %s for %s any more", name_of(j.entry), j.to))
      table.remove(s.jobs, 1) keep(s)
      return true
    end
    local cod, had = n * j.price, count_of(obs, j.entry)
    local ok, id = wb.mail_send(box, capital(j.to), name_of(j.entry), "", 0, guids, cod)
    if not ask(obs, s, "send", ok, id, { job = j, count = n, cod = cod, had = had, subject = name_of(j.entry) }) then return over(600) end
    return true
  end
  if not round.listed then
    local ok, id = wb.mail_list(box)
    if not ask(obs, s, "list", ok, id) then return over(600) end
    return true
  end
  for _, m in ipairs(wb.mail() or {}) do
    if parcel_of(s, m) and not round.skip[m.id] and #(m.items or {}) <= obs.free_slots then
      local ok, id = wb.mail_take(box, m.id)
      if not ask(obs, s, "take", ok, id, { mail = m }) then return over(600) end
      return true
    end
  end
  s.fetched = obs.time
  return over()
end

M.piece, M.side = piece, side
-- For market.lua, which shares the store, the bags and the one request at a time.
M.promised = function(entry) return promised(store(), entry) end      -- ordered of us and not yet handed over
M.own = { store = store, keep = keep, exact = exact, count_of = count_of, holdings = holdings, answered = answered, ask = ask, name_of = name_of, fared = fared }

return M
