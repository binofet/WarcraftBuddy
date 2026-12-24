-- Water for every mana user, wherever it plays (Joel: "Casters should never
-- be without water. They should either buy it or get it from a mage, just
-- like humans do."). From combat.upkeep, so battleground, world, resident and
-- dungeon characters all reach it:
--   water.hand(obs)   -- a trade under way, answered every tick; any character
--   water.keep(obs)   -- a mage conjures its own; the others buy from a vendor
--                        in reach, or ask a mage of ours nearby when dry (a
--                        person only in our party, once in ten minutes)
--   water.need(obs)   -- how much to hold: more with a battleground or a
--                        dungeon ahead than for a walk in the world, and at
--                        least memory.water_ahead when that is a number
--   water.stock(obs)  -- how much it holds that it can drink
--   water.heard(peer, text) -- a mage's "water yes|no" to our ask (on_message)
--   water.asking(obs) -- an ask of ours is out or its trade under way: a
--                        vendor's drink can wait for the answer (20 s at most)
-- Each returns true when it used the tick. The trade itself is Bolvar's from
-- dungeon/camp.lua (water from the party's mage), lifted here so every group
-- has it; it keeps the same memory, so the two never ask twice.
local M = {}
local MAGE = 8
-- By class, not by the power shown: a druid in a form still drinks to rest,
-- and hunters use mana (Muradin, 22 Dec: hunters walked to an innkeeper
-- every few minutes for an hour and bought nothing).
local USES_MANA = { [2] = true, [3] = true, [5] = true, [7] = true, [8] = true, [9] = true, [11] = true }

-- Everything held: wb.items() has no limit; obs.items stops at 64. Once a tick.
local holdings_obs, holdings_list
local function holdings(obs)
  if not wb.items then return obs.items or {} end
  if holdings_obs ~= obs then
    local all = wb.items()
    if type(all) ~= "table" then return obs.items or {} end
    holdings_obs, holdings_list = obs, all
  end
  return holdings_list
end

-- A drink: a consumable whose use gives the mana-over-time aura (85), from
-- the level it is drunk at.
local drinks = {}
local function drink_level(entry)
  local known = drinks[entry]
  if known ~= nil then return known or nil end
  local f = wb.item(entry)
  if not f then return nil end   -- facts not here yet: ask again later
  local level = false
  if f.class == 0 and f.use_spell then
    local s = wb.spell(f.use_spell)
    for _, aura in ipairs(s and s.auras or {}) do
      if aura == 85 then level = f.required_level or 0 end
    end
  end
  drinks[entry] = level
  return level or nil
end

function M.stock(obs)
  local n = 0
  for _, item in ipairs(holdings(obs)) do
    local level = not item.worn and drink_level(item.entry)
    if level and level <= obs.level then n = n + item.count end
  end
  return n
end

-- What is ahead, by where we have been: a character that has once been in a
-- battleground stocks for the next one between matches (nothing can be bought
-- in a match), a party of five for a dungeon. A policy may say better by
-- setting memory.water_ahead: a name ("world", "battleground", "dungeon",
-- "raid"), or a number, "hold at least this many" on top of the need (errands
-- sets one when the nearest seller is far).
local BATTLEGROUND = { [30] = true, [489] = true, [529] = true, [566] = true, [607] = true, [628] = true }
local NEED = { world = 20, battleground = 40, dungeon = 60, raid = 120 }
function M.ahead(obs)
  local said = memory.water_ahead
  if BATTLEGROUND[obs.map] then memory.water_mode = "battleground" end   -- kept apart, so a number set later does not wipe it
  if type(said) == "string" and not (said ~= "raid" and BATTLEGROUND[obs.map]) then return said end
  if memory.water_mode then return memory.water_mode end
  if #(obs.party or {}) >= 4 then return "dungeon" end
  return "world"
end
function M.need(obs)
  if not USES_MANA[obs.class] then return 0 end
  local need = NEED[M.ahead(obs)] or NEED.world
  local floor = memory.water_ahead
  if type(floor) == "number" and floor > need then need = math.floor(floor) end
  return need
end

local function pending(obs)
  local last = obs.presses[1]
  return obs.casting_spell ~= nil or (wb.channeling and wb.channeling() ~= nil) or
         (last and (last.age or 0) < 3 and (last.stage == "sent" or last.stage == "started")) or false
end

-- The highest rank known of a spell, by name.
local names, count = {}, -1
local function known(name)
  if wb.spell_count() ~= count then
    count, names = wb.spell_count(), {}
    for _, s in ipairs(wb.spellbook() or {}) do
      local have = names[s.name]
      if not s.passive and (not have or (s.level or 0) > (have.level or 0) or ((s.level or 0) == (have.level or 0) and s.id > have.id)) then
        names[s.name] = s
      end
    end
  end
  return names[name] and names[name].id
end

-- What each rank of Conjure Water makes, and from what level it is drunk. The
-- trade puts water by item id: the harness finds a stack among everything held.
local CONJURE = { [5504] = { 5350, 1 }, [5505] = { 2288, 5 }, [5506] = { 2136, 15 }, [6127] = { 3772, 25 },
                  [10138] = { 8077, 35 }, [10139] = { 8078, 45 }, [10140] = { 8079, 55 }, [37420] = { 30703, 65 }, [27090] = { 22018, 65 } }
local MADE = {}
for _, c in pairs(CONJURE) do MADE[c[1]] = true end
local function water_for(level)
  local best, from = nil, -1
  for _, s in ipairs(wb.spellbook() or {}) do
    local c = CONJURE[s.id]
    if c and c[2] <= level and c[2] > from then best, from = c[1], c[2] end
  end
  return best
end
local function conjured(obs)
  local n = 0
  for _, item in ipairs(holdings(obs)) do
    if not item.worn and MADE[item.entry] then n = n + item.count end
  end
  return n
end

-- Who may trade with us: a party member, or a friendly player in view (a
-- battleground raid, a passer-by in town). Name and level, or nil.
local function friend(obs, guid)
  for _, m in ipairs(obs.party or {}) do
    if m.guid == guid then return { name = m.name, level = m.level } end
  end
  for _, u in ipairs(obs.units) do
    if u.guid == guid and u.is_player and u.hostile == false then return { name = u.name, level = u.level } end
  end
end

-- Whether a player is one of ours (a wb character on this machine) rather
-- than a person at a keyboard.
local function ours(guid, name)
  if not wb.is_ours then return false end
  name = name or (wb.player_name and wb.player_name(guid))
  return name ~= nil and wb.is_ours(name) == true
end

-- Whom we may ask. One of ours, always. A person only when in our party, as
-- a player would: once in ten minutes, and never again after a no (Joel
-- streams his own mage among these characters).
local function askable(obs, guid, name, party)
  if ours(guid, name) then return true end
  if not party then return false end
  local at = (memory.water_people or {})[guid]
  if at == false then return false end
  return not (at and obs.tick >= at and obs.tick - at < 2400)
end

-- A mage to ask: of the party first, then any mage of ours in view.
local function mage_near(obs)
  for _, m in ipairs(obs.party or {}) do
    local unit = m.unit and obs.units[m.unit]
    if unit and unit.class == MAGE and m.online ~= false and not m.dead and m.in_view and askable(obs, unit.guid, m.name, true) then return unit end
  end
  local best
  for _, u in ipairs(obs.units) do
    if u.is_player and u.hostile == false and u.class == MAGE and not u.dead and u.distance <= 30 and
       (not best or u.distance < best.distance) and askable(obs, u.guid, u.name, false) then best = u end
  end
  return best
end

-- A trade under way, answered every tick. True when it used the tick.
function M.hand(obs)
  if not wb.trade then return false end
  local t = wb.trade()
  if not t then
    local h = memory.hand
    local last = h and wb.trade_last and wb.trade_last()
    if h and last == "complete" then
      if h.put > 0 then memory.conjures = 0 else memory.water_got = obs.tick end
      local a = memory.water_ask
      if a and a.guid == h.with and h.put == 0 then
        wb.log(string.format("water: got water from %s (offered %d), tipped %d", a.name or "a mage", a.n or 0, h.tipped or 0))
        memory.water_ask = nil
      end
    elseif h and not h.asked and h.they then
      -- The mage put water and accepted, and still no water came: the server
      -- found no room for it (a hunter's free slots may all be in its quiver).
      -- No more asking until we have more free slots than now.
      memory.water_full = { free = obs.free_slots or 0, at = obs.tick }
      wb.log(string.format("water: the trade ended (%s) after the mage accepted: no room for water, %d free slots", tostring(last), obs.free_slots or 0))
    elseif h and not h.asked and memory.water_people and memory.water_people[h.with] then
      memory.water_people[h.with] = false   -- a person said no: never ask them again
    end
    memory.hand = nil
    return false
  end
  local h = memory.hand
  if not h or h.with ~= t.with then
    h = { with = t.with, since = obs.tick, asked = t.stage == "asked", put = 0 }
    memory.hand = h
  end
  local m = friend(obs, t.with)
  -- In a fight, from a stranger, or open too long: no.
  local no = (obs.in_combat and "in a fight") or ((obs.dead or obs.ghost) and "dead") or (not m and "not a friend " .. tostring(t.with)) or
             ((obs.tick - h.since > 160 or obs.tick < h.since) and "open too long")
  if no then
    wb.log("water: trade " .. t.stage .. " cancelled: " .. no)
    wb.trade_cancel()
    memory.hand = nil
    return false
  end
  if obs.moving then wb.stop() end
  if t.stage == "asked" then
    wb.trade_agree()
    return true
  end
  if t.stage ~= "open" then return true end
  if h.asked and obs.class == MAGE then
    -- Two stacks of the best water they can drink, by item id.
    local id = water_for(m.level and m.level > 0 and m.level or obs.level)
    if id and h.put < 2 and not h.out then
      if wb.trade_put(id) then h.put = h.put + 1 else h.out = true end
      return true
    end
    if h.put == 0 then
      wb.log(string.format("water: none for %s (level %s) yet", m.name or "?", tostring(m.level)))
      memory.water_wanted = obs.tick   -- none to give: no, and make some
      wb.trade_cancel()
      memory.hand = nil
      return false
    end
    if not t.we_accepted and obs.tick - h.since > 4 and obs.tick - (h.accepted or -99) >= 8 then h.accepted = obs.tick wb.trade_accept() end
    if h.put > 0 and not h.said then h.said = true wb.log(string.format("water: %d stacks to %s", h.put, m.name or "?")) end
    return true
  end
  -- Ours to take: we put nothing but the tip, and accept once they have.
  local a = memory.water_ask
  if a and a.guid == t.with and not h.tipped and wb.trade_gold then
    h.tipped = M.tip(obs, a.n or 20)
    if h.tipped > 0 then wb.trade_gold(h.tipped) end
    return true
  end
  if t.they_accepted then h.they = true end
  if t.they_accepted and not t.we_accepted and obs.tick - (h.accepted or -99) >= 8 then h.accepted = obs.tick wb.trade_accept() end
  return true
end

-- A mage keeps what it will drink and give away: its need, half again when
-- someone was turned away lately.
local function conjure(obs)
  local id = known("Conjure Water")
  if not id then return false end
  -- Our own conjuring under way: hold still until it lands, or the next walk
  -- breaks it (wsg, 22 Dec: 13 of 57 interrupted casts were Conjure Water).
  local last = obs.presses[1]
  if (obs.casting_spell and obs.casting_spell == id) or
     (last and last.spell == id and (last.stage == "sent" or last.stage == "started") and (last.age or 0) < 4) then return true end
  if obs.free_slots <= 2 or pending(obs) then return false end
  -- Not from the saddle (64), and not inside the global cooldown of the
  -- class's last press (67): both refused on wsg, 22 Dec.
  if wb.mounted and wb.mounted() then return false end
  if memory.pressed and obs.tick >= memory.pressed and obs.tick - memory.pressed < 7 then return false end
  local wanted = memory.water_wanted and obs.tick >= memory.water_wanted and obs.tick - memory.water_wanted < 1200
  local enough = M.need(obs) * (wanted and 1.5 or 1)
  if BATTLEGROUND[obs.map] then enough = 10 end   -- in a match, only when nearly out: three seconds standing is dear there
  if conjured(obs) >= enough then return false end
  local at = memory.conjured_at
  if at and obs.tick >= at and obs.tick - at < 8 then return false end
  local f = wb.spell(id)
  if not f or f.cost + (f.cost_percent or 0) * (obs.base_mana or 0) / 100 > obs.power then return false end
  if obs.moving then wb.stop() return true end
  memory.conjured_at = obs.tick
  wb.cast(id)
  return true
end

-- Asking a mage of ours first (Joel, 23 Dec: "casters should be trying to get
-- water from mages ... a community helping each other", with a tip, never a
-- mage's whole evening). Only by convenience: a mage of ours in sight within
-- ASK_NEAR, never a trip made for it. The words go by wb.tell:
--   us -> mage: "water ask <our level> <want>"
--   mage -> us: "water yes <n>" | "water no <why>"; silence for 20 s is a no
--   on yes we walk up, open the trade, put the tip, and accept once it has
-- A no, a silence or a trade that does not complete: the vendor, as before,
-- and no ask for ten minutes. Never dry for it: 20 s at most.
local ASK_NEAR, ANSWER, TRADE_WAIT, AFTER_FAIL = 60, 80, 120, 2400
-- Vendor water by the level it is drunk from, for the tip: half its price.
local VENDOR_WATER = { { 45, 8766 }, { 35, 1645 }, { 25, 1708 }, { 15, 1205 }, { 5, 1179 }, { 1, 159 } }
function M.tip(obs, n)
  local money = obs.money or 0
  if money < 100 then return 0 end                 -- a thin purse: a thank-you
  local price = 0
  for _, v in ipairs(VENDOR_WATER) do
    if v[1] <= obs.level then
      local f = wb.item and wb.item(v[2])
      price = f and f.buy_price or 0
      break
    end
  end
  return math.floor(math.min(price * n * 0.5, money / 10))
end

-- An ask out: 20 s for the answer; after a yes, 30 s more to walk up and
-- trade. Never while we hold no water at all: a dry caster always buys.
function M.asking(obs)
  local a = memory.water_ask
  if not a or a.failed or obs.tick < a.at then return false end
  local limit = a.state == "asked" and ANSWER or ANSWER + TRADE_WAIT
  if obs.tick - a.at > limit then return false end
  return M.stock(obs) > 0
end

function M.heard(peer, text)
  local word, rest = string.match(text or "", "^water (%a+)%s*(.*)$")
  if not word then return false end
  local a = memory.water_ask
  if a and a.name == peer and a.state == "asked" then
    if word == "yes" then
      a.state, a.n = "yes", tonumber(string.match(rest, "^(%d+)")) or a.want
      a.yes = true
    elseif word == "no" then
      a.no = rest ~= "" and rest or "no"
    end
  end
  return true
end

local function ask_failed(obs, why, soon)
  local a = memory.water_ask
  wb.log("water: " .. why .. ": vendor")
  -- A mage with none spare yet ("dry") starts conjuring: ask again in 30 s.
  memory.water_ask, memory.water_ask_off = nil, soon and obs.tick - AFTER_FAIL + 120 or obs.tick
  if a and a.state == "trading" and wb.trade and wb.trade() then wb.trade_cancel() end
  return false
end

local function ask_mage(obs)
  if not (wb.tell and wb.trade_ask and wb.is_ours) then return false end
  local a = memory.water_ask
  if a and (obs.tick < a.at) then a = nil memory.water_ask = nil end
  if not a then
    if M.stock(obs) >= M.need(obs) then return false end
    local off = memory.water_ask_off
    if off and obs.tick >= off and obs.tick - off < AFTER_FAIL then return false end
    if memory.water_got and obs.tick >= memory.water_got and obs.tick - memory.water_got < 2400 then return false end
    local full = memory.water_full
    if full and (obs.free_slots or 0) <= full.free and obs.tick >= full.at and obs.tick - full.at < 2400 then return false end
    if BATTLEGROUND[obs.map] then return false end
    local mage
    for _, u in ipairs(obs.units) do
      if u.is_player and u.hostile == false and u.class == MAGE and not u.dead and u.distance <= ASK_NEAR and u.name and
         ours(u.guid, u.name) and (not mage or u.distance < mage.distance) then mage = u end
    end
    if not mage then return false end
    local want = math.min(M.need(obs) - M.stock(obs), 40)
    wb.tell(mage.name, string.format("water ask %d %d", obs.level, want))
    memory.water_ask = { guid = mage.guid, name = mage.name, at = obs.tick, state = "asked", want = want }
    wb.log("water: asked " .. mage.name .. " for water")
    return false                                     -- the answer comes by message; meanwhile our day goes on
  end
  if a.no then return ask_failed(obs, a.name .. " said no (" .. a.no .. ")", a.no == "dry") end
  if a.state == "asked" then
    if obs.tick - a.at > ANSWER then return ask_failed(obs, "no mage answered") end
    return false
  end
  local mage
  for _, u in ipairs(obs.units) do if u.guid == a.guid then mage = u end end
  if not mage or mage.dead or mage.distance > ASK_NEAR then return ask_failed(obs, (a.name or "the mage") .. " went out of reach") end
  if a.state == "yes" then
    if obs.tick - a.at > ANSWER + TRADE_WAIT then return ask_failed(obs, "no trade with " .. a.name) end
    if mage.distance > 8 then
      if not obs.moving then wb.approach(mage.guid, 4) end
      return true
    end
    if obs.moving then wb.stop() end
    wb.trade_ask(mage.guid)
    a.state, a.traded = "trading", obs.tick
    return true
  end
  -- Trading: M.hand answers the window; a trade that never opens or ends
  -- without water is a no.
  if wb.trade and wb.trade() then return true end
  if obs.tick - a.traded > 40 then return ask_failed(obs, "the trade with " .. a.name .. " did not complete") end
  return true
end

-- Dry, with a mage near: walk up to it and ask for a trade.
local function ask(obs)
  if not wb.trade_ask or M.stock(obs) >= 5 then memory.water_tries = nil return false end
  if M.asking(obs) then return false end              -- our ask by word is out: its answer first
  -- Water came by trade lately: not again for ten minutes.
  if memory.water_got and obs.tick >= memory.water_got and obs.tick - memory.water_got < 2400 then return false end
  -- Water offered and no room for it: wait for more free slots, or ten minutes.
  local full = memory.water_full
  if full and (obs.free_slots or 0) <= full.free and obs.tick >= full.at and obs.tick - full.at < 2400 then return false end
  local mage = mage_near(obs)
  if not mage or mage.distance > 30 then return false end
  -- In a battleground, only a mage beside us: no walk off an objective or
  -- away from a flag carrier for water.
  if BATTLEGROUND[obs.map] and mage.distance > 8 then return false end
  local tries = memory.water_tries or { n = 0, at = -999 }
  memory.water_tries = tries
  if obs.tick < tries.at then tries.at = -999 end
  if tries.n >= 6 and obs.tick - tries.at < 1200 then return false end   -- five minutes off after six asks
  if tries.n >= 6 then tries.n = 0 end
  if obs.tick - tries.at < 60 then return false end   -- fifteen seconds between asks
  if mage.distance > 8 then
    -- Fifteen seconds to reach it counts as an ask: a mage that keeps
    -- running off is left after six.
    local walk = memory.water_walk
    if not (walk and obs.tick >= walk and obs.tick - walk < 80) then walk = obs.tick memory.water_walk = walk end
    if obs.tick - walk > 60 then tries.n, tries.at, memory.water_walk = tries.n + 1, obs.tick, nil return false end
    if not obs.moving then wb.approach(mage.guid, 4) end
    return true
  end
  tries.n, tries.at, memory.water_walk = tries.n + 1, obs.tick, nil
  if obs.moving then wb.stop() end
  wb.trade_ask(mage.guid)
  if not ours(mage.guid, mage.name) then
    memory.water_people = memory.water_people or {}
    memory.water_people[mage.guid] = obs.tick
  end
  wb.log("water: asking " .. (mage.name or "a mage"))
  return true
end

-- Whether a vendor stocks a drink we can drink, by the reference data
-- (wb.vendor_stock): at Sentinel Hill water.lua walked to a profiteer and a
-- cook before the innkeeper (22 Dec). Unknown when the reference is missing:
-- then the open window tells.
local stocked = {}
local function sells_drink(obs, u)
  if not wb.vendor_stock or not u.entry then return true end
  local key = u.entry .. ":" .. obs.level
  if stocked[key] ~= nil then return stocked[key] end
  local list = wb.vendor_stock(u.entry)
  if type(list) ~= "table" then return true end
  local any, unknown = false, false
  for _, id in ipairs(list) do
    local level = drink_level(id)
    if level == nil and drinks[id] == nil then unknown = true end   -- facts not here yet
    if level and level <= obs.level then any = true end
  end
  if any or not unknown then stocked[key] = any end   -- ask again while facts are missing
  return any
end

-- Whether we can walk up to it: a path that gets there, not part of the way.
local reach_seen = {}
local function reachable(obs, u)
  if u.distance <= 4 or not wb.path then return true end
  local seen = reach_seen[u.guid]
  if seen and obs.tick >= seen.tick and obs.tick - seen.tick < 240 then return seen.ok end
  local route, why = wb.path(u.x, u.y, u.z)
  local ok
  if route == nil then ok = why == nil or why == "no navigation data"   -- no map to ask: try the walk
  else ok = not route.partial and (route.length or 0) < 80 end
  reach_seen[u.guid] = { tick = obs.tick, ok = ok }
  return ok
end

-- Under what is needed, with a vendor in reach: the best drink for our level
-- that a third of the purse buys, enough to reach the need. Nothing in a
-- battleground (no vendor there) or with full bags. A vendor with no drink, or
-- one we are done with, rests ten minutes.
local function buy(obs)
  if not wb.vendor or not wb.vendor_items or obs.free_slots == 0 then return false end
  local have, need = M.stock(obs), M.need(obs)
  local shop = memory.water_shop
  if shop and (obs.tick < shop.at or obs.tick - shop.at > 2400) then shop, memory.water_shop = nil, nil end
  if have >= need and not (shop and shop.buying) then return false end
  if M.asking(obs) then return false end   -- a mage's answer first, unless dry (asking says no then)
  local vendor
  for _, u in ipairs(obs.units) do
    if u.vendor and u.hostile == false and not u.is_player and not u.dead and u.distance <= 40 and
       not (shop and shop.done_with and shop.done_with[u.guid]) and (not vendor or u.distance < vendor.distance) and
       sells_drink(obs, u) and reachable(obs, u) then vendor = u end
  end
  if shop and shop.guid then
    for _, u in ipairs(obs.units) do if u.guid == shop.guid then vendor = u end end
  end
  if not vendor then return false end
  if not shop or shop.guid ~= vendor.guid then
    shop = { guid = vendor.guid, at = obs.tick, bought = 0, done_with = shop and shop.done_with or {} }
    memory.water_shop = shop
  end
  local function finish(why)
    if why then wb.log("water: " .. why) end
    shop.done_with[vendor.guid] = true
    shop.guid, shop.buying, shop.listed = nil, nil, nil
    return false
  end
  if vendor.distance > 4 then
    -- Fifteen seconds to get there, or it is out of reach for us.
    if obs.tick - shop.at > 60 then return finish("could not reach " .. (vendor.name or "the vendor")) end
    if not obs.moving then wb.approach(vendor.guid, 2.5) end
    return true
  end
  local list = wb.vendor_items()
  if not list or list.npc ~= vendor.guid then
    if not shop.listed then
      if obs.moving then wb.stop() end
      shop.listed = obs.tick
      wb.vendor(vendor.guid)
      return true
    end
    if obs.tick - shop.listed > 24 then return finish("no wares from " .. (vendor.name or "the vendor")) end
    return true
  end
  -- The best drink we can drink and pay for.
  local pick, level
  for _, item in ipairs(list.items or {}) do
    local l = drink_level(item.entry)
    if l and l <= obs.level and item.available ~= 0 and item.price <= (obs.money or 0) * 0.34 and
       (not pick or l > level or (l == level and item.price < pick.price)) then pick, level = item, l end
  end
  if not pick then return finish((vendor.name or "the vendor") .. " has no drink we can buy") end
  local stack = math.max(pick.stack or 1, 1)
  if have >= need or shop.bought >= 12 or pick.price > (obs.money or 0) * 0.34 then
    if shop.bought > 0 then wb.log(string.format("water: bought %d of %s, %d held", shop.bought * stack, pick.name or pick.entry, have)) end
    return finish()
  end
  shop.buying, shop.bought = true, shop.bought + 1
  wb.buy(pick.entry, 1)
  return true
end

-- Out of a fight, with nothing more pressing: keep the water up.
function M.keep(obs)
  if obs.in_combat or obs.dead or obs.ghost or not USES_MANA[obs.class] then return false end
  if obs.class == MAGE and known("Conjure Water") then return conjure(obs) end
  return ask_mage(obs) or buy(obs) or ask(obs)
end

return M
