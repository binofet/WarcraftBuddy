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
--   water.heard(peer, text) -- a "water ..." line (on_message): a mage's
--                        "water yes|no" to our ask, and a mage answering
--                        "water ask <level> <want>" with yes <n> or no <why>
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
  -- One wb.items() a tick for every file: the list is left on the
  -- observation (obs.held) for the next to ask, and taken from there.
  if obs.held then return obs.held end
  if holdings_obs ~= obs then
    -- With 64 or fewer there is nothing more to ask for, and the look's own list stays the same table until something
    -- held changes, so what is counted for it (stock, below) stays good from tick to tick.
    local all = obs.items
    if not all or #all == 0 or #all == 64 then all = wb.items() end
    if type(all) ~= "table" then return obs.items or {} end
    holdings_obs, holdings_list = obs, all
  end
  obs.held = holdings_list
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

-- What we hold does not change within one look at the world, and stock is asked
-- for every question of a tick (keep, asking, buy, ask): counted once for each list
-- of items and level, the way bag_room counts bag room in world/errands.lua. An
-- answer counted while an item's facts were still missing is not kept -- drink_level
-- answers nil then ("ask again later"), and the count could still grow once the
-- server has described the item.
local stock_of, stock_level, stock_n
function M.stock(obs)
  local list = holdings(obs)
  if stock_of == list and stock_level == obs.level then return stock_n end
  local n, unknown = 0, false
  for _, item in ipairs(list) do
    local level = not item.worn and drink_level(item.entry)
    if level == nil and drinks[item.entry] == nil then unknown = true end   -- facts not here yet
    if level and level <= obs.level then n = n + item.count end
  end
  if not unknown then stock_of, stock_level, stock_n = list, obs.level, n end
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
  local best, from, rank = nil, -1, -1
  for _, s in ipairs(wb.spellbook() or {}) do
    local c = CONJURE[s.id]
    -- Two are drunk from 65 (37420, learned at 65, and 27090, at 70): the higher rank, which is the one we press.
    if c and c[2] <= level and (c[2] > from or c[2] == from and (s.level or 0) > rank) then best, from, rank = c[1], c[2], s.level or 0 end
  end
  return best
end
local function conjured(obs, entry)
  local n = 0
  for _, item in ipairs(holdings(obs)) do
    if not item.worn and MADE[item.entry] and (not entry or item.entry == entry) then n = n + item.count end
  end
  return n
end
-- The rank of Conjure Water we know that makes this water.
local function conjure_spell(entry)
  for _, s in ipairs(wb.spellbook() or {}) do
    local c = CONJURE[s.id]
    if c and c[1] == entry then return s.id end
  end
end

-- Water to give away (Joel, 23 Dec: "casters should be trying to get water
-- from mages ... I used to have a script to make like 200-300 water so I'd
-- just have it to give out"). A mage keeps its own need and, conjured in idle
-- moments in a town, five stacks more for whoever asks. To one outside our
-- party it gives only from that spare, once in ten minutes each.
local STACK, SPARE_STACKS, AGAIN = 20, 5, 2400
-- How much of the water a player of `level` can drink we could give now:
-- what we hold of it, less our own need when it is also what we drink.
local function spare(obs, level)
  local id = water_for(level)
  if not id then return 0, nil end
  local have = conjured(obs, id)
  if id == water_for(obs.level) then have = have - (memory.water_low or M.need(obs)) end
  return math.max(have, 0), id
end
-- A town: a friendly seller or trainer within 30 yd, no hostile player in
-- sight. A quiet moment there costs the mage no quest step or fight.
local function town(obs)
  local ok = false
  for _, u in ipairs(obs.units) do
    if u.hostile and u.is_player and not u.dead then return false end
    if not u.is_player and u.hostile == false and (u.vendor or u.trainer) and not u.dead and u.distance <= 30 then ok = true end
  end
  return ok
end
-- Names compare without case: the bus gives a peer's name in lower case
-- ("rakmir"), the name book with its capital ("Rakmir").
local function same(a, b) return a ~= nil and b ~= nil and string.lower(a) == string.lower(b) end

-- In a raid (memory.water_low: ask below this many) the mages are there to give: they
-- keep that many for themselves, and nobody waits ten minutes for a second word.
local function pause(ticks) return memory.water_low and math.min(ticks, 240) or ticks end

-- What an asker said it has room for (see answer, below), while fresh.
local ROOM_FRESH = 240
local function room_for(obs, name)
  local all = memory.water_room
  local r = type(all) == "table" and name and all[string.lower(name)]
  if type(r) == "table" and type(r.n) == "number" and type(r.at) == "number" and obs.tick >= r.at and obs.tick - r.at <= ROOM_FRESH then return r.n end
end

local function given_lately(obs, key)
  if not key then return false end
  for k, at in pairs(memory.water_given or {}) do
    if (k == key or (type(k) == "string" and type(key) == "string" and same(k, key))) and obs.tick >= at and obs.tick - at < pause(AGAIN) then return true end
  end
  return false
end

-- A player's name: units carry none for players (only creatures have one),
-- so the client's name book, which knows it once the server has told us.
local function name_of(u)
  return u.name or (wb.player_name and wb.player_name(u.guid)) or nil
end

-- Who may trade with us: a party member, or a friendly player in view (a
-- battleground raid, a passer-by in town). Name and level, or nil.
local function friend(obs, guid)
  for _, m in ipairs(obs.party or {}) do
    if m.guid == guid then return { name = m.name, level = m.level, party = true } end
  end
  for _, u in ipairs(obs.units) do
    if u.guid == guid and u.is_player and u.hostile == false then return { name = name_of(u), level = u.level } end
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
       (not best or u.distance < best.distance) and askable(obs, u.guid, name_of(u), false) then best = u end
  end
  return best
end

-- A trade under way, answered every tick. True when it used the tick.
function M.hand(obs)
  seen_obs = obs
  if not wb.trade then return false end
  local t = wb.trade()
  if not t then
    local h = memory.hand
    local last = h and wb.trade_last and wb.trade_last()
    if h and last == "complete" then
      if h.put > 0 then
        -- What went, by what we hold now; the tip, by our purse (the asker
        -- puts copper with wb.trade_gold before it accepts).
        local n = h.held and h.id and h.held - conjured(obs, h.id) or 0
        local tip = h.money and (obs.money or 0) - h.money or 0
        if n <= 0 then n = h.put * STACK end
        if h.key then memory.water_given = memory.water_given or {} memory.water_given[h.key] = obs.tick end
        wb.log(string.format("water: gave %d water to %s, tipped %d, %.0f s", n, h.name or "?", math.max(tip, 0), (obs.tick - (h.since or obs.tick)) / 4))
      else memory.water_got = obs.tick end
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
    local level = m.level and m.level > 0 and m.level or obs.level
    -- Two stacks of the best water they can drink, by item id. To our party
    -- as before; to anyone else only from what we hold beyond our own need,
    -- and once in ten minutes each.
    local id = water_for(level)
    if not h.money then
      h.money, h.id, h.name = obs.money or 0, id, m.name
      h.held = id and conjured(obs, id) or 0
      h.key = m.name or t.with
      if not m.party then
        local n = spare(obs, level)
        h.stacks = math.min(2, math.floor(n / STACK))
        if given_lately(obs, h.key) or given_lately(obs, t.with) then h.stacks, h.again = 0, true end
      end
      -- No more stacks than the asker said it has slots for (one at least:
      -- with none it would not have asked).
      local room = room_for(obs, m.name)
      if room then h.stacks = math.min(h.stacks or 2, math.max(room, 1)) end
      -- Never the last stack of what we drink ourselves: the next is made first (as in dungeon/camp.lua). In a
      -- match no second one is made, so there it is given.
      if id and id == water_for(obs.level) and not BATTLEGROUND[obs.map] then
        h.stacks = math.min(h.stacks or 2, math.max(math.ceil(h.held / STACK) - 1, 0))
      end
    end
    if id and h.put < (h.stacks or 2) and not h.out then
      if wb.trade_put(id) then h.put = h.put + 1 else h.out = true end
      return true
    end
    if h.put == 0 then
      wb.log(string.format("water: none for %s (level %s)%s", m.name or "?", tostring(m.level), h.again and ": given within ten minutes" or " yet"))
      if not h.again then
        memory.water_wanted = obs.tick   -- none to give: no, and make some
        if id and id ~= water_for(obs.level) then memory.water_rank = { level = level, at = obs.tick } end
      end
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

-- A mage keeps what it will drink and give away: its need, a stack more when
-- someone was turned away lately, five stacks more in a quiet town.
local function conjure(obs)
  local id = known("Conjure Water")
  if not id then return false end
  -- Asked for water lower than ours: that rank, for the one hand-over only
  -- (our own stock is always the best rank: Joel's standing rule).
  local low = memory.water_rank
  if low and (obs.tick < low.at or obs.tick - low.at > 480) then low, memory.water_rank = nil, nil end
  local low_id = low and water_for(low.level)
  if low_id and conjured(obs, low_id) >= STACK then low_id, memory.water_rank = nil, nil end
  local low_spell = low_id and not BATTLEGROUND[obs.map] and conjure_spell(low_id)
  -- Our own conjuring under way: hold still until it lands, or the next walk
  -- breaks it (wsg, 22 Dec: 13 of 57 interrupted casts were Conjure Water).
  local last = obs.presses[1]
  if (obs.casting_spell and CONJURE[obs.casting_spell]) or
     (last and CONJURE[last.spell] and (last.stage == "sent" or last.stage == "started") and (last.age or 0) < 4) then return true end
  if obs.free_slots <= 2 or pending(obs) then return false end
  -- Not from the saddle (64), and not inside the global cooldown of the
  -- class's last press (67): both refused on wsg, 22 Dec.
  if wb.mounted and wb.mounted() then return false end
  if memory.pressed and obs.tick >= memory.pressed and obs.tick - memory.pressed < 7 then return false end
  local wanted = memory.water_wanted and obs.tick >= memory.water_wanted and obs.tick - memory.water_wanted < 1200
  -- Someone turned away lately: a stack more than our own, enough to give.
  local enough = M.need(obs) + (wanted and STACK or 0)
  if BATTLEGROUND[obs.map] then enough = 10 end   -- in a match, only when nearly out: three seconds standing is dear there
  -- A quiet moment in a town at full mana: five stacks to give away. Begun
  -- at 95% mana, it goes on down to half while we stand there.
  local was = memory.water_giving
  local going = was and obs.tick >= was and obs.tick - was < 40
  local giving = not BATTLEGROUND[obs.map] and not obs.moving and obs.free_slots > 4 and
                 obs.power >= (going and 0.5 or 0.95) * (obs.max_power or obs.power) and town(obs)
  if giving then enough = math.max(enough, M.need(obs) + SPARE_STACKS * STACK) end
  if low_spell then id = low_spell
  elseif conjured(obs, water_for(obs.level)) >= enough then return false end
  local at = memory.conjured_at
  if at and obs.tick >= at and obs.tick - at < 8 then return false end
  local f = wb.spell(id)
  if not f or f.cost + (f.cost_percent or 0) * (obs.base_mana or 0) / 100 > obs.power then return false end
  if obs.moving then wb.stop() return true end
  memory.conjured_at = obs.tick
  if giving and conjured(obs, water_for(obs.level)) >= M.need(obs) then memory.water_giving = obs.tick end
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

-- The last observation, for an answer given from on_message (which has none).
local seen_obs

-- An ask over the bus: "water ask <level> <want> [<room>]". Yes with how many
-- we can give, or no with why: fight (in combat), busy (a trade with another),
-- again (given to them within ten minutes), dry (nothing spare: we make some).
-- Room is the asker's free bag slots: a stack needs one, and a trade with more
-- stacks than slots is closed by the server with nothing given (dg4h, 25 Dec:
-- seven trades of two stacks to a priest with one slot, all "bag full").
-- memory.water_room[name] = { n, at } keeps it for the trade that follows.
local function answer(peer, level, want, room)
  local obs = seen_obs
  if not obs or obs.class ~= MAGE then return end
  -- Only the fresh ones are kept: a handful at most.
  local rooms = {}
  if type(memory.water_room) == "table" then
    for name, r in pairs(memory.water_room) do
      if type(r) == "table" and type(r.at) == "number" and obs.tick >= r.at and obs.tick - r.at <= ROOM_FRESH then rooms[name] = r end
    end
  end
  rooms[string.lower(peer)] = room and { n = room, at = obs.tick } or nil
  memory.water_room = rooms
  local function say(text) if wb.tell then wb.tell(peer, text) end wb.log("water: " .. peer .. " asked, " .. text) end
  -- A mage that cannot conjure says so (most residents had not trained, 24
  -- Dec): the asker goes to the vendor at once, not after 20 s of silence.
  if not known("Conjure Water") then return say("water no cannot") end
  if obs.in_combat or obs.dead or obs.ghost then return say("water no fight") end
  if wb.trade and wb.trade() then return say("water no busy") end
  if given_lately(obs, peer) then return say("water no again") end
  level = level or obs.level
  local n, id = spare(obs, level)
  -- Under a whole stack is none: the trade gives stacks, and a yes of six ended in "none for" (25 Dec).
  if not id or n < STACK then
    memory.water_wanted = obs.tick
    if id and id ~= water_for(obs.level) then memory.water_rank = { level = level, at = obs.tick } end
    return say("water no dry")
  end
  return say(string.format("water yes %d", math.min(n, want or 2 * STACK, 2 * STACK, room and math.max(room, 1) * STACK or 2 * STACK)))
end

function M.heard(peer, text)
  local word, rest = string.match(text or "", "^water (%a+)%s*(.*)$")
  if not word then return false end
  if word == "ask" then
    local level, want, room = string.match(rest, "^(%d+)%s*(%d*)%s*(%d*)")
    answer(peer, tonumber(level), tonumber(want), tonumber(room))
    return true
  end
  local a = memory.water_ask
  if a and same(a.name, peer) and a.state == "asked" then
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
  memory.water_no = a and a.guid
  wb.log("water: " .. why .. ": vendor")
  -- A mage with none spare yet ("dry") starts conjuring: ask again in 30 s.
  memory.water_ask, memory.water_ask_off = nil, soon and not memory.water_low and obs.tick - AFTER_FAIL + 120 or obs.tick
  if a and a.state == "trading" and wb.trade and wb.trade() then wb.trade_cancel() end
  return false
end

local function ask_mage(obs)
  if not (wb.tell and wb.trade_ask and wb.is_ours) then return false end
  local a = memory.water_ask
  if a and (obs.tick < a.at) then a = nil memory.water_ask = nil end
  if not a then
    if M.stock(obs) >= (memory.water_low or M.need(obs)) then return false end
    local off = memory.water_ask_off
    if off and obs.tick >= off and obs.tick - off < pause(AFTER_FAIL) / (memory.water_low and 2 or 1) then return false end
    if memory.water_got and obs.tick >= memory.water_got and obs.tick - memory.water_got < pause(2400) then return false end
    local full = memory.water_full
    if full and (obs.free_slots or 0) <= full.free and obs.tick >= full.at and obs.tick - full.at < 2400 then return false end
    if BATTLEGROUND[obs.map] then return false end
    if obs.free_slots == 0 then return false end      -- nowhere to put a stack
    local mage
    for _, u in ipairs(obs.units) do
      local name = u.is_player and u.hostile == false and u.class == MAGE and not u.dead and u.distance <= ASK_NEAR and name_of(u)
      if name and ours(u.guid, name) and (not mage or (u.distance + (u.guid == memory.water_no and 100 or 0)) < mage.distance) then
        mage = { guid = u.guid, name = name, distance = u.distance + (u.guid == memory.water_no and 100 or 0) }   -- the other one, after a no
      end
    end
    if not mage then return false end
    local want = memory.water_low and 40 or math.min(M.need(obs) - M.stock(obs), 40)
    -- With our free slots, where we know them: the mage puts no more stacks.
    wb.tell(mage.name, obs.free_slots and string.format("water ask %d %d %d", obs.level, want, obs.free_slots)
                       or string.format("water ask %d %d", obs.level, want))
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
  if not wb.trade_ask then return false end
  if M.stock(obs) >= 5 then
    -- Enough for us, but dungeon/camp.lua asks below forty and counts its asks
    -- in the same place: cleared here each tick, its fifteen seconds between
    -- asks never held, and a healer with 5 to 39 asked every two seconds, the
    -- mage hardly conjuring in between (dg4h, 26 Dec 07:15; dg5h the day before). So a count goes
    -- only once its five minutes off are over.
    local t = memory.water_tries
    if t and (obs.tick < t.at or obs.tick - t.at >= 1200) then memory.water_tries = nil end
    return false
  end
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
  if not ours(mage.guid, name_of(mage)) then
    memory.water_people = memory.water_people or {}
    memory.water_people[mage.guid] = obs.tick
  end
  wb.log("water: asking " .. (name_of(mage) or "a mage"))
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
-- Copper that is not for drink: whoever knows of a coming cost sets this to a
-- function (obs) -> copper (the residents' repair). Nil: the whole purse counts.
M.keep_back = nil
-- What drink may cost now: the purse less that. With nothing at all to drink it
-- is the whole purse, but for the cheapest only: a dry caster earns no repair.
-- (Rakhil, a priest of 47, filled up to forty again and again between
-- battlegrounds and stood at 51 copper; Tirion, 26 Dec.)
local function to_spend(obs)
  local money = obs.money or 0
  local back = M.keep_back and M.keep_back(obs) or 0
  if back <= 0 then return money, false end
  if M.stock(obs) == 0 then return money, true end
  return math.max(money - back, 0), false
end

local function buy(obs)
  if not wb.vendor or not wb.vendor_items or obs.free_slots == 0 then return false end
  -- One owner per purchase: an errand that came for drink buys it, to the
  -- same mark (Tirion, 24 Dec: Gorfay, back from Warsong Gulch, spent 1,026 c
  -- of 1,308 in 50 s at Undercity, both buying from Ronald Burch at once).
  local e = memory.errands
  local job = type(e) == "table" and type(e.job) == "table" and e.job
  if job and type(job.wanted) == "table" and job.wanted.drink then return false end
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
  local money, cheap = to_spend(obs)
  for _, item in ipairs(list.items or {}) do
    local l = drink_level(item.entry)
    if l and l <= obs.level and item.available ~= 0 and item.price <= money * 0.34 and
       (not pick or (cheap and item.price < pick.price) or (not cheap and (l > level or (l == level and item.price < pick.price)))) then pick, level = item, l end
  end
  if not pick then return finish((vendor.name or "the vendor") .. " has no drink we can buy") end
  local stack = math.max(pick.stack or 1, 1)
  if have >= need or shop.bought >= 12 or pick.price > money * 0.34 then
    if shop.bought > 0 then wb.log(string.format("water: bought %d of %s, %d held", shop.bought * stack, pick.name or pick.entry, have)) end
    return finish()
  end
  shop.buying, shop.bought = true, shop.bought + 1
  wb.buy(pick.entry, 1)
  return true
end

-- Out of a fight, with nothing more pressing: keep the water up.
-- Bags full of our own conjured water: what is over KEPT goes, a stack a second, until there is ROOM again. It costs
-- nothing to make, cannot be sold or mailed, and 300 is what Joel used to carry to give away. (Mira stood idle in
-- Westfall with 640 of it and two slots free, 25 Dec.) The lowest rank first. True when it used the tick.
local KEPT, ROOM = 300, 12
local spilling = false
function M.spill(obs)
  if obs.free_slots >= ROOM then spilling = false end
  if obs.free_slots <= 3 then spilling = true end
  if not spilling or obs.class ~= MAGE or not wb.destroy or obs.in_combat or obs.dead or obs.ghost or (wb.trade and wb.trade()) then return false end
  local keep, all, worst, low = math.max(KEPT, M.need(obs)), conjured(obs), nil, nil
  for _, item in ipairs(holdings(obs)) do
    if not item.worn and MADE[item.entry] then
      local level = drink_level(item.entry) or 99
      if not low or level < low then worst, low = item, level end
    end
  end
  if not worst or all - worst.count < keep then spilling = false return false end
  if obs.tick % 4 ~= 0 then return true end
  wb.log(string.format("water: bags full, %d of %d conjured thrown away", worst.count, all))
  wb.destroy(worst.guid)
  return true
end

function M.keep(obs)
  seen_obs = obs
  if obs.in_combat or obs.dead or obs.ghost or not USES_MANA[obs.class] then return false end
  if obs.class == MAGE and known("Conjure Water") then return conjure(obs) end
  return ask_mage(obs) or buy(obs) or ask(obs)
end

M.known = known                 -- a spell we know, by name: its id (errands: role lessons we lack)

return M
