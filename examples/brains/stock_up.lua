-- A caster's potions before a dungeon run, at one stop of the party's round through a town (called as
-- supply.stock_up). Bolvar's party.lua says when; what is bought, where and for how much is decided here.
--
--   supply.stock_up(obs, { mana = 5, keep = 3000, share = 0.25, near = 150, limit = 720, at = leader, parcels = false }, go)
--     true only while it walks, or waits for an answer it asked for; else false: nothing to do or to be had, a fight,
--     dead, or `limit` ticks spent at this stop. Then it is safe to go on.
--     near     yards from `at` (where the leader stands; without it, from where we were when the stop began)
--     parcels  only what waits in the mail (at a dungeon's door)
--     go       function(obs, place, within) -> "there" | "going" | anything else for no way
--
-- In turn: parcels that wait, an order to our alchemists (comes by post later), and only
-- when none of ours sells a fitting one, a vendor, then the auction house. Only the two best ranks we can drink; where
-- neither is to be had, the third (from 55 the fourth), of ours or a vendor (the healer of the Horde's 61s died at Omor with 1% mana, 25 Dec).
local M = {}
local supply = include("supply")
local market = include("market")

local EVERY = 40                    -- ticks between two searches that found nothing
local GAP = 240                     -- ticks not called after which it is another stop
local APART = 60                    -- so many yards from the last stop, too
local LIMIT, NEAR = 720, 150
local REPLY = 12                    -- ticks a purchase or a vendor's list is waited for
local BY_POST = { [0] = true, [1] = true, [530] = true }

local function apart(p, q) return math.sqrt((p.x - q.x) ^ 2 + (p.y - q.y) ^ 2) end

local function stop_of(obs, wants)
  local t, here = memory.stock_up, wants.at or obs
  if type(t) ~= "table" or type(t.at) ~= "number" or type(t.last) ~= "number" or type(t.x) ~= "number" or type(t.y) ~= "number" or
     obs.tick < t.last or obs.tick - t.last > GAP or t.map ~= obs.map or wants.at and apart(t, here) > APART then
    t = { at = obs.tick, map = obs.map, x = here.x, y = here.y, bought = 0 }
    memory.stock_up = t
  end
  t.tried, t.bought, t.last = type(t.tried) == "table" and t.tried or {}, tonumber(t.bought) or 0, obs.tick
  return t
end

-- From a vendor who stands near: true while under way. ranks: what is looked for; what counts as held is the last of
-- them or better.
local function vendor(obs, t, kind, want, most, near, go, ranks)
  if not (wb.sellers and wb.vendor and wb.vendor_items and wb.buy) or obs.free_slots == 0 then return false end
  local v = t.vendor
  if type(v) == "table" and v.n ~= #ranks then return false end
  if type(v) ~= "table" then
    for _, r in ipairs(ranks) do
      for _, p in ipairs(wb.sellers(r.entry, 4) or {}) do
        local key = p.entry .. ":" .. r.entry
        if not v and not t.tried[key] and apart(p, t) <= near then v = { key = key, entry = p.entry, item = r.entry, x = p.x, y = p.y, z = p.z, map = obs.map, n = #ranks, least = ranks[#ranks].level } end
      end
      if v then break end
    end
    if not v then return false end
    t.vendor = v
  end
  local function over(why)
    if why then wb.log(string.format("stock up: no %s from vendor %d: %s", supply.own.name_of(v.item), v.entry, why)) end
    t.tried[v.key], t.vendor = true, nil
    return false
  end
  local have = supply.counted(obs, kind, v.least)
  if v.buying then
    if have > v.had then
      t.bought = t.bought + have - v.had
      wb.log(string.format("stock up: bought %d %s from a vendor, %d held", have - v.had, supply.own.name_of(v.item), have))
      return over()
    end
    if obs.tick - v.buying <= REPLY then return true end
    return over("bought, and it did not come")
  end
  local unit
  for _, u in ipairs(obs.units or {}) do
    if u.entry == v.entry and not u.dead and not u.is_player and u.hostile ~= true and apart(u, t) <= near + 10 and (not unit or u.distance < unit.distance) then unit = u end
  end
  if not unit then
    local how = go(obs, v, 5)
    if how == "going" then return true end
    return over(how == "there" and "nobody there" or "no way there")
  end
  if unit.distance > 4 then
    if not v.near_at then v.near_at = obs.tick end
    if obs.tick - v.near_at > 80 then return over("out of reach") end
    if not obs.moving then wb.approach(unit.guid, 2.5) end
    return true
  end
  if obs.moving then wb.stop() return true end
  local list = wb.vendor_items()
  if not v.asked or not list or list.npc ~= unit.guid then
    if not v.asked then v.asked = obs.tick wb.vendor(unit.guid) return true end
    if obs.tick - v.asked <= REPLY then return true end
    return over("it showed nothing")
  end
  for _, row in ipairs(list.items or {}) do
    if row.entry == v.item then
      local stack = math.max(row.stack or 1, 1)
      local lots = math.ceil((want - have) / stack)
      if row.available == 0 then return over("sold out") end
      if (row.available or 0) > 0 and row.available < 1000 then lots = math.min(lots, row.available) end
      if (row.price or 0) > 0 then lots = math.min(lots, math.floor(most / row.price)) end
      if lots < 1 then return over(string.format("%dc each, %dc to spend", row.price or 0, math.max(most, 0))) end
      v.had, v.buying = have, obs.tick
      wb.buy(v.item, lots)
      return true
    end
  end
  return over("not on its list")
end

function M.step(obs, wants, go)
  if obs.in_combat or obs.dead or obs.ghost then return false end
  local t = stop_of(obs, wants)
  if t.over then return false end
  if obs.tick - t.at >= (wants.limit or LIMIT) then
    t.over, t.vendor = true, nil
    supply.own.store().purchase = nil                      -- a visit to the auctioneer half done is left
    -- Only when it held somebody up, and by what: said at every long stop, it read as if it had (dgh in Brill, 25 Dec).
    if t.busy then
      local parts = {}
      for what, n in pairs(t.busy) do parts[#parts + 1] = string.format("%s %.0f s", what, n / 4) end
      table.sort(parts)
      wb.log("stock up: the time at this stop is over; busy with " .. table.concat(parts, ", "))
    end
    return false
  end
  if t.idle and obs.tick < t.idle then return false end
  local function nothing() t.idle = obs.tick + EVERY return false end
  go = go or function(o, place, within)
    local how = include("world/travel").to(o, place, within)
    return how == "planning" and "going" or how
  end
  local function busy(what)
    if type(t.busy) ~= "table" then t.busy = {} end
    t.busy[what] = (t.busy[what] or 0) + 1
    return true
  end
  local near = wants.near or NEAR
  -- What is left of the leash from where we are: a mailbox and an auctioneer are searched for from us, not from the leader.
  local leash = near - apart(obs, t)
  if leash > 0 and supply.collect(obs, leash, go) then return busy("the post") end
  if wants.parcels then return nothing() end
  local short
  for _, kind in ipairs({ "mana", "heal" }) do
    if not short and (wants[kind] or 0) > 0 and (kind ~= "mana" or obs.power_type == 0) and supply.counted(obs, kind, math.huge) < wants[kind] then short = kind end
  end
  if not short then supply.wish(obs, nil) return nothing() end
  -- Ours first.
  local function order(fit)
    if not BY_POST[obs.map] or t.vendor or supply.own.store().purchase then return end
    supply.want(obs, { mana = wants.mana, heal = wants.heal, keep = wants.keep, share = wants.share or 0.25, full = true, quiet = true, fit = fit })
  end
  order(2)
  local most = math.floor(math.min((obs.money or 0) * (wants.share or 0.25), (obs.money or 0) - (wants.keep or 0)))
  -- One on its way: the rest stays wished for, or nobody brews it.
  local function waits()
    if most >= 100 then supply.wish_rest(obs, short, wants[short]) else supply.wish(obs, nil) end
    return nothing()
  end
  if supply.awaited(obs, short) then return waits() end
  if vendor(obs, t, short, wants[short], most, near, go, supply.ranks(obs, short)) then return busy("a vendor") end
  if supply.counted(obs, short, math.huge) >= wants[short] then return nothing() end
  if leash > 0 and market.buy(obs, { [short] = wants[short], keep = wants.keep or 0, share = wants.share or 0.25, reach = leash, fit = true }, go) then return busy("the auction house") end
  -- Nothing better to be had: the third kind, ours first again. From 55 the fourth too: the best is Super Mana then,
  -- which few sell, and Greater Mana is the best any of ours brews.
  for n = 3, (obs.level or 0) >= 55 and 4 or 3 do
    local ranks = supply.ranks(obs, short, n)
    if ranks[n] and supply.counted(obs, short, ranks[n].level) < wants[short] then order(n) end
    if supply.awaited(obs, short, n) then return waits() end
    if ranks[n] and supply.counted(obs, short, ranks[n].level) < wants[short] and
       vendor(obs, t, short, wants[short], most, near, go, ranks) then return busy("a vendor") end
  end
  -- Nobody has any: our alchemists are told, for the next stop.
  local deep = (obs.level or 0) >= 55 and 4 or 3
  local ranks = supply.ranks(obs, short, deep)
  local lack = #ranks > 0 and wants[short] - supply.counted(obs, short, ranks[#ranks].level) or 0
  if most >= 100 and lack > 0 then supply.wish(obs, short, lack, deep) end
  return nothing()
end

return M
