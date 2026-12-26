-- Enchants from an artisan straight onto what the customer wears: no vendor sells vellum, so there are no scrolls.
-- The two meet, the customer shows the piece in the trade window's slot for things not traded, the enchanter casts
-- on it there, the price lies in the same window, and the server does both or neither. Both sides are in this file.
--
--   local enchants = include("enchants")
--   enchants.heard(peer, text)    -- from on_message: true when the word was about an enchant
--   enchants.hand(obs, a)         -- every tick, BEFORE any other answer to a trade; a: the artisan's store, or nil.
--                                 -- True while a sale of ours is under way.
-- The customer:
--   enchants.want(obs, { keep = 500, share = 0.2, meet = { map =, x =, y =, z = } })
--                                 -- orders one for a piece it wears bare; never uses the tick. meet: where it will stand.
--   enchants.waiting(obs)         -- true while the enchanter is on the way there (six minutes at most)
-- The enchanter (artisan.lua calls these):
--   enchants.shop(obs, a)         -- keeps the list on the board, what our materials allow
--   enchants.meet(obs, a, go)     -- true while on the way to a customer
--
-- Needs wb.trade_show, wb.cast_trade and `enchant` on held things: without them nothing is offered or ordered.
local M = {}
local supply = include("supply")

local BOARD = "enchanters"
local FRESH, LOOK = 600, 60         -- seconds: a list older than that is of one not at work; a look at the board is good for
local OFF = 60                      -- seconds without work after which our list comes down and orders are refused
local WAIT = 360                    -- seconds from order to trade, for both
local FAR, RIDES = 1500, 2500       -- yards an enchanter goes for one customer: on foot, and from level 40, mounted
local REACH, PATIENCE, TRIES = 6, 60, 3
local ANSWER = 30
local AGAIN = 3600                  -- seconds between two orders of one customer

-- By spell: what it goes on, the enchant's id as an item carries it, the skill it is learnt at (the better of two),
-- the rod it needs (1 copper, 2 silver), and for whom, where not for all.
M.LIST = {
  [7788] = { on = "weapon", id = 250, rank = 90, rod = 1, who = "fighter" },       -- Minor Striking
  [7745] = { on = "two-hander", id = 241, rank = 100, rod = 1, who = "fighter" },  -- Minor Impact
  [7786] = { on = "weapon", id = 249, rank = 110, rod = 1, who = "fighter" },      -- Minor Beastslayer, glows
  [13503] = { on = "weapon", id = 241, rank = 140, rod = 2, who = "fighter" },     -- Lesser Striking
  [13529] = { on = "two-hander", id = 943, rank = 145, rod = 2, who = "fighter" }, -- Lesser Impact, glows
  [7420] = { on = "chest", id = 41, rank = 15, rod = 1 }, [7748] = { on = "chest", id = 242, rank = 60, rod = 1 },
  [7857] = { on = "chest", id = 254, rank = 120, rod = 2 },
  [7418] = { on = "bracer", id = 41, rank = 10, rod = 1 }, [7457] = { on = "bracer", id = 66, rank = 50, rod = 1 },
  [7782] = { on = "bracer", id = 248, rank = 105, rod = 1, who = "fighter" },
  [7771] = { on = "cloak", id = 783, rank = 70, rod = 1 }, [13421] = { on = "cloak", id = 744, rank = 115, rod = 1 },
  [7863] = { on = "boots", id = 66, rank = 125, rod = 2 }, [13378] = { on = "shield", id = 66, rank = 105, rod = 1 },
}
local ORDER = { "weapon", "two-hander", "chest", "bracer", "cloak", "boots", "shield" }      -- what a customer sees to first
local RODS = { [6218] = 1, [6339] = 2, [11130] = 3, [11145] = 4, [16207] = 5 }
local CASTER = { [5] = true, [8] = true, [9] = true }

-- What a piece of material counts for in the price, in copper: vendors pay nothing for it. The price then moves by
-- itself: up a tenth with each sale, down a tenth with each hour of offering and none.
local WORTH = { [10940] = 100, [10938] = 100, [10939] = 300, [10978] = 300, [10998] = 200, [11082] = 600, [11083] = 250, [11084] = 800 }
local OTHER = 300

-- The formula the owner named; it only drops. Whoever holds one says so in the log.
M.WANTED_FORMULA = 6348

local ALLIANCE = { [1] = true, [3] = true, [4] = true, [7] = true, [11] = true }
local function side(obs) return ALLIANCE[obs.race] and "alliance" or "horde" end
local function name_of(spell) local f = wb.spell and wb.spell(spell) return f and f.name or "enchant " .. spell end
local function able() return wb.trade_show ~= nil and wb.cast_trade ~= nil and wb.trade ~= nil end
local function reach(obs) return (obs.level or 0) >= 40 and RIDES or FAR end
local function apart(p, q) return math.sqrt((p.x - q.x) ^ 2 + (p.y - q.y) ^ 2) end

local seen                          -- the last observation: an order comes by word, between ticks
local function store()
  local s = memory.enchants
  if type(s) ~= "table" then s = {} memory.enchants = s end
  s.refused, s.ask = type(s.refused) == "table" and s.refused or {}, tonumber(s.ask) or 1
  return s
end
local held_obs, held_list
local function holdings(obs)
  if held_obs ~= obs then held_obs, held_list = obs, wb.items and wb.items() or obs.items or {} end
  return held_list
end

-- Whether an enchant for `on` goes on this thing, by what the client knows of it.
local MELEE = { [0] = true, [1] = true, [4] = true, [5] = true, [6] = true, [7] = true, [8] = true, [10] = true, [13] = true, [15] = true }
local TWO = { [1] = true, [5] = true, [6] = true, [8] = true, [10] = true }
local WHERE = { chest = { [5] = true, [20] = true }, bracer = { [9] = true }, cloak = { [16] = true }, boots = { [8] = true } }
local function fits(entry, on)
  local f = wb.item(entry)
  if not f then return false end
  if on == "weapon" then return f.class == 2 and MELEE[f.subclass] == true end
  if on == "two-hander" then return f.class == 2 and TWO[f.subclass] == true end
  if on == "shield" then return f.class == 4 and f.subclass == 6 end
  return f.class == 4 and (f.subclass or 0) >= 1 and f.subclass <= 4 and WHERE[on][f.inventory_type or 0] == true
end

-- ---------------------------------------------------------------- the enchanter

local function price_of(s, r)
  local cost = 0
  for _, g in ipairs(r.reagents or {}) do cost = cost + g.count * (WORTH[g.item] or OTHER) end
  return math.max(math.ceil(cost * 1.15 * s.ask / 10) * 10, 50)
end

local function down(s)
  if s.up and wb.post then wb.post(BOARD, nil) end
  s.up, s.goods = nil, nil
end

function M.shop(obs, a)
  if not able() then return end
  local s = store()
  seen, s.now, s.worked = obs, obs.time, obs.time
  if s.listed and obs.time >= s.listed and obs.time - s.listed < 60 then return end
  s.listed = obs.time
  local have, rod = {}, 0
  for _, i in ipairs(holdings(obs)) do
    if not i.worn then have[i.entry] = (have[i.entry] or 0) + (i.count or 1) end
    rod = math.max(rod, RODS[i.entry] or 0)
  end
  local goods = {}
  for _, r in ipairs(wb.recipes and wb.recipes() or {}) do
    local e = M.LIST[r.spell]
    if e and rod >= e.rod then
      local can = 20
      for _, g in ipairs(r.reagents or {}) do can = math.min(can, math.floor((have[g.item] or 0) / g.count)) end
      if can > 0 then goods[#goods + 1] = { spell = r.spell, name = name_of(r.spell), price = price_of(s, r), stock = can } end
    end
  end
  if #goods == 0 then return down(s) end
  s.goods = goods
  -- An hour of offering without a sale: a tenth off, down to half.
  if not s.priced or obs.time < s.priced then s.priced = obs.time
  elseif obs.time - s.priced >= 3600 then s.ask, s.priced = math.max(s.ask * 0.9, 0.5), obs.time end
  s.up = true
  if wb.post then wb.post(BOARD, { side = side(obs), far = reach(obs), at = math.floor(obs.time / 120) * 120, map = obs.map, x = math.floor(obs.x), y = math.floor(obs.y), goods = goods }) end
end

local function drop_job(s, why, tell)
  local j = s.job
  if not j then return end
  if tell then wb.tell(j.to, "enchant:off " .. j.spell) end
  wb.log(string.format("enchant: nothing came of %s for %s: %s", name_of(j.spell), j.to, why))
  s.job = nil
end

local function take_order(s, peer, spell, most, guid, place)
  local function no(why) wb.tell(peer, "enchant:no " .. spell) wb.log(string.format("enchant: %s asked for %s: no, %s", peer, name_of(spell), why)) end
  local now = s.now or 0
  if not s.up or not s.worked or now - s.worked > OFF or not seen then return no("not at work") end
  if s.job then return no("on the way to another") end
  local good
  for _, g in ipairs(s.goods or {}) do if g.spell == spell and g.stock > 0 then good = g end end
  if not good then return no("no materials") end
  if good.price > most then return no("the price has risen") end
  if place.map ~= seen.map or apart(place, seen) > reach(seen) then return no("too far") end
  if supply.deadly and supply.deadly(seen, place) then return no("no way for us there") end
  s.job = { to = peer, spell = spell, price = good.price, guid = guid, place = place, at = now, tries = 0 }
  wb.tell(peer, string.format("enchant:yes %d %d %s", spell, good.price, seen.guid))
  wb.log(string.format("enchant: order from %s: %s at %dc, %.0f yd", peer, name_of(spell), good.price, apart(place, seen)))
end

function M.meet(obs, a, go)
  local s = store()
  local j = s.job
  if not j then return false end
  s.now, seen = obs.time, obs
  if obs.time < j.at or obs.time - j.at > WAIT then drop_job(s, "too late", true) return false end
  if obs.in_combat or obs.dead or obs.ghost or wb.trade() then return false end
  a.doing = "to a customer for an enchant"
  local near
  for _, u in ipairs(obs.units or {}) do if u.guid == j.guid and u.distance <= 60 then near = u end end
  if near and near.distance > REACH then
    if not obs.moving then wb.approach(j.guid, 4) end
    return true
  end
  if not near then
    local how = go(obs, j.place, 4)
    if how == "stuck" then j.stuck = (j.stuck or 0) + 1 if j.stuck > 5 then drop_job(s, "no way there", true) return false end end
    if how ~= "there" then return true end
  end
  if wb.mounted and wb.mounted() then wb.dismount() return true end
  if obs.moving then wb.stop() return true end
  if j.asked and obs.time - j.asked < 12 then return true end
  if j.tries >= TRIES then drop_job(s, "no trade", true) return false end
  j.tries, j.asked = j.tries + 1, obs.time
  wb.tell(j.to, "enchant:now " .. j.spell)          -- which of its orders the window is for: potions go by hand too
  wb.trade_ask(j.guid)
  return true
end

-- ---------------------------------------------------------------- the customer

local function look_round(obs, s)
  local d = s.sellers
  if type(d) ~= "table" or obs.time < d.at or obs.time - d.at > LOOK then
    d = { at = obs.time, list = {} }
    for _, name in ipairs(wb.posters and wb.posters(BOARD) or {}) do
      local shop = wb.posted(BOARD, name)
      if type(shop) == "table" and shop.side == side(obs) and string.lower(name) ~= string.lower(wb.name or "") then d.list[#d.list + 1] = { name = string.lower(name), shop = shop } end
    end
    s.sellers = d
  end
  return d.list
end

-- What we wear of a sort, bare. A client that does not tell enchants (nil): nothing.
local function bare(obs, on)
  for _, i in ipairs(holdings(obs)) do
    if i.worn and i.enchant == 0 and (on ~= "weapon" and on ~= "two-hander" or i.slot == 15) and fits(i.entry, on) then return i end
  end
end

function M.want(obs, wants)
  local s = store()
  s.now, seen = obs.time, obs
  if not able() or obs.dead or obs.ghost or obs.in_combat then return end
  if not s.told_formula then
    for _, i in ipairs(holdings(obs)) do
      if i.entry == M.WANTED_FORMULA then s.told_formula = true wb.log("enchant: holding the formula for Minor Beastslayer, wanted by our enchanters") end
    end
  end
  local o = s.order
  if o then
    if obs.time < o.at or obs.time - o.at > (o.from and WAIT + 30 or ANSWER) then
      wb.log(string.format("enchant: %s from %s never came", name_of(o.spell), o.seller))
      s.refused[o.seller], s.order = obs.time + 1800, nil
    end
    return
  end
  local place = wants.meet
  if not place or s.had and obs.time >= s.had and obs.time - s.had < AGAIN then return end
  local money = obs.money or 0
  local most = math.floor(math.min(money * (wants.share or 0.2), money - (wants.keep or 0)))
  if most < 50 then return end
  local list = look_round(obs, s)
  if #list == 0 then return end
  for _, on in ipairs(ORDER) do
    local item, best = bare(obs, on), nil
    if item then
      for _, one in ipairs(list) do
        local shop, off = one.shop, s.refused[one.name]
        if obs.time - (shop.at or 0) < FRESH and shop.map == place.map and apart(shop, place) <= (shop.far or FAR) and not (off and obs.time < off and off - obs.time <= 1800) then
          for _, g in ipairs(shop.goods or {}) do
            local e = M.LIST[g.spell]
            if e and e.on == on and g.price <= most and g.stock > 0 and not (e.who == "fighter" and CASTER[obs.class]) and
               (not best or e.rank > best.rank or e.rank == best.rank and g.price < best.price) then
              best = { spell = g.spell, price = g.price, rank = e.rank, seller = one.name }
            end
          end
        end
      end
    end
    if best then
      s.order = { spell = best.spell, price = best.price, seller = best.seller, item = item.guid, entry = item.entry, at = obs.time }
      wb.tell(best.seller, string.format("enchant:order %d %d %s %d %.1f %.1f %.1f", best.spell, best.price, obs.guid, place.map, place.x, place.y, place.z))
      wb.log(string.format("enchant: ordered %s of %s at %dc", name_of(best.spell), best.seller, best.price))
      return
    end
  end
end

function M.waiting(obs)
  local o = store().order
  return o ~= nil and o.from ~= nil and obs.time >= o.at and obs.time - o.at <= WAIT
end

function M.heard(peer, text)
  local word, spell, rest = string.match(text or "", "^enchant:(%a+) (%d+) ?(.*)$")
  if not word then return false end
  peer, spell = string.lower(peer), tonumber(spell)
  local s = store()
  if word == "order" then
    local most, guid, map, x, y, z = string.match(rest, "^(%d+) (%x+) (%d+) (%-?[%d.]+) (%-?[%d.]+) (%-?[%d.]+)$")
    if tonumber(x) and tonumber(y) and tonumber(z) then
      take_order(s, peer, spell, tonumber(most), guid, { map = tonumber(map), x = tonumber(x), y = tonumber(y), z = tonumber(z) })
    end
    return true
  end
  local o = s.order
  if not o or o.seller ~= peer or o.spell ~= spell then return true end
  if word == "yes" then
    local price, guid = string.match(rest, "^(%d+) (%x+)$")
    price = tonumber(price)
    if guid and price and price <= o.price then o.price, o.from = price, guid end
  elseif word == "now" then o.called = s.now
  elseif word == "no" or word == "off" then s.refused[peer], s.order = (s.now or 0) + (word == "no" and 600 or 1800), nil end
  return true
end

-- ---------------------------------------------------------------- the trade window, both sides

local function shown(items) for _, i in ipairs(items or {}) do if i.slot == 6 then return i end end end

function M.hand(obs, a)
  if not able() then return false end
  local s = store()
  s.now, seen = obs.time, obs
  if s.up and (not s.worked or obs.time < s.worked or obs.time - s.worked > OFF) then down(s) end      -- no longer at work: off the board
  -- What we paid for: told by the piece itself, a moment after.
  if s.proof and (obs.time < s.proof.at or obs.time - s.proof.at >= 3) then
    local p, now_on = s.proof, nil
    for _, i in ipairs(holdings(obs)) do if i.guid == p.item then now_on = i.enchant end end
    wb.log(string.format("enchant: our %s %s %s", wb.item_name and wb.item_name(p.entry) or p.entry, now_on == p.id and "now carries" or "does not show", name_of(p.spell)))
    s.proof = nil
  end
  local t, h = wb.trade(), s.hand
  if not t then
    if not h then return false end
    s.hand = nil
    local done = not h.why and h.accepted and wb.trade_last and wb.trade_last() == "complete"
    local why = h.why or wb.trade_last and tostring(wb.trade_last()) or "ended"
    if h.job then
      if s.job ~= h.job then return false end
      if done then
        local j = h.job
        s.job, s.listed, s.ask, s.priced = nil, nil, math.min(s.ask * 1.1, 3), obs.time
        a.stat.earned, a.stat.enchanted, a.dirty = (a.stat.earned or 0) + j.price, (a.stat.enchanted or 0) + 1, true
        wb.log(string.format("enchant: put %s on %s's gear for %dc, %.0f s after the order", name_of(j.spell), j.to, j.price, obs.time - j.at))
      else wb.log(string.format("enchant: trade with %s: %s", h.job.to, why)) end
    elseif s.order == h.order then
      local o = h.order
      if done then
        s.order, s.had = nil, obs.time
        s.proof = { item = o.item, entry = o.entry, spell = o.spell, id = (M.LIST[o.spell] or {}).id, at = obs.time }
        wb.log(string.format("enchant: got %s from %s for %dc", name_of(o.spell), o.seller, o.price))
      else o.called = nil wb.log(string.format("enchant: trade with %s: %s", o.seller, why)) end
    end
    return false
  end
  if not h or h.with ~= t.with then
    s.hand = nil
    local j, o = s.job, s.order
    if a and j and j.guid == t.with and t.stage ~= "asked" and j.asked and obs.time - j.asked <= PATIENCE then h = { with = t.with, at = obs.time, job = j }
    elseif o and o.from == t.with and t.stage ~= "asking" and o.called and obs.time - o.called <= PATIENCE then h = { with = t.with, at = obs.time, order = o }
    else return false end
    s.hand = h
  end
  local function no(why) h.why = why wb.trade_cancel() return true end
  if obs.in_combat then return no("in a fight") end
  if obs.dead or obs.ghost then return no("dead") end
  if obs.time < h.at or obs.time - h.at > PATIENCE then return no("open too long") end
  if obs.moving then wb.stop() end
  if t.stage == "asked" then if h.order then wb.trade_agree() end return true end
  if t.stage ~= "open" then return true end
  local function accept()
    if not t.we_accepted and not (h.said and obs.time - h.said < 2) then h.said, h.accepted = obs.time, true wb.trade_accept() end
    return true
  end
  if h.job then
    local j, e, it = h.job, M.LIST[h.job.spell], shown(t.their_items)
    if not it then return true end
    if it.enchant ~= 0 then return no("the piece carries an enchant") end
    if not fits(it.entry, e.on) then return no("not a piece it goes on") end
    if not h.cast then
      h.cast, h.casts = obs.time, (h.casts or 0) + 1
      wb.cast_trade(j.spell)
      return true
    end
    -- The server only notes the spell, casts it once both have accepted, and answers the press "failed" with reason 27
    -- (do not report). Taken for a failure, that cancelled each of the first trades at the moment it had
    -- worked, the second press having been refused as "already enchanted" (Mira, 15 windows, 25 Dec).
    local noted = t.our_spell == j.spell
    for _, p in ipairs(not noted and obs.presses or {}) do
      if p.spell == j.spell and p.reason ~= 27 and (p.stage == "failed" or p.stage == "not_sent") and (p.age or 0) <= obs.time - h.cast then
        if h.casts >= 2 then return no("the enchant failed") end
        h.cast = nil
        return true
      end
    end
    -- They accept only once they see the enchant on their piece and have put the price in.
    if not t.they_accepted then return true end
    if (t.their_gold or 0) ~= j.price then return no("not the price: " .. (t.their_gold or 0) .. "c for " .. j.price) end
    return accept()
  end
  local o = h.order
  if not h.shown then
    if o.price > (obs.money or 0) then return no("too dear for the purse") end
    if wb.trade_show(o.item) == false then return no("the piece would not go in") end
    h.shown = true
    return true
  end
  if (t.their_spell or 0) == 0 then return true end
  if t.their_spell ~= o.spell then return no("not the enchant we ordered") end
  if #(t.their_items or {}) > 0 then return no("something else in the window") end
  if not h.paid then
    if wb.trade_gold(o.price) == false then return no("the money would not go in") end
    h.paid = obs.time
    return true
  end
  if obs.time - h.paid < 1 then return true end
  return accept()
end

return M
