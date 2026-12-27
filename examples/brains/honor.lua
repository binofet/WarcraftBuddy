-- Honor earned in battlegrounds, spent on gear by a resident in its day: what the
-- honor sellers of the land it stands in have for it, bought at the nearest who has
-- something it can pay, and worn.
--
--   local honor = include("honor")
--   honor.step(obs, { walk =, free =, shut =, near = })   -- where the day's errands are; true while on one
--     walk(obs, place, within) -> "there" | "going" | "planning" | "stuck", as life.lua's
--     free(obs) -> whether to begin one now; shut(obs, place) -> ground not to go to now
--     near(obs, place) -> whether the seller is worth the way from here; asked on the way too
--     flying(obs) -> whether we are in a flight
--   honor.away()                 -- whether it is on such an errand
--
-- Which piece: for each place on the body the best a seller has, and of those first
-- the one that gains most for each point of honor. It has to be better twice: as we
-- dress every day (combat.upgrade, or it would be taken off again) and for the part
-- our talents say we play. Never in place of an heirloom. While the honor for it is
-- not there life goes on: that is the saving. What a better piece for the same place
-- replaces at our next level is not bought (Thrall, 26 Dec 2026).
--
-- Whose honor: what is in the purse, for everybody, one converted from a battleground
-- team too (the owner, 26 Dec 2026).
--
-- Who sells what, where and for how much is in honor_sellers.lua, generated from
-- public tables (tools/honor_sellers.py): the client's own list of sellers
-- (wb.vendor_stock) has only what is sold for copper. The counter has the last word: a
-- price it shows, or does not, is kept over a restart, and so is a seller we meet who
-- is not in the table.
--
-- No limit is written here; how far is for `near` to say. A seller we cannot reach is left out until the policy is
-- loaded again, one we died on the way to until our next level, and the log says so.
--
-- Needs wb.honor (client of 26 Dec 2026, 09:43); else it does nothing.
local M = {}

local class = include("class")
local combat = include("combat")

local DATA = include("honor_sellers")
local ALLIANCE = { [1] = true, [3] = true, [4] = true, [7] = true, [11] = true }
local TABARD, SHIRT = 19, 4      -- worn, and worth nothing in a fight

local function state()
  if type(memory.honor) ~= "table" then memory.honor = {} end
  local s = memory.honor
  if type(s.closed) ~= "table" then s.closed = {} end
  if type(s.told) ~= "table" then              -- npc -> { map, x, y, z, items = { item -> honor, or false: not to be had } }
    local k = wb.kept and wb.kept()
    k = type(k) == "table" and type(k.honor) == "table" and k.honor.told
    s.told = type(k) == "table" and k or {}
  end
  return s
end

local function keep(s)
  if not (wb.keep and wb.kept) then return end
  local k = wb.kept() or {}
  k.honor = { told = s.told }
  wb.keep(k)
end

local function purse_now() return (wb.honor() or {}).honor or 0 end

-- What each talent tree is for, in the order the game shows them. The other classes do one thing.
local PART = { [1] = { "melee", "melee", "tank" }, [2] = { "healer", "tank", "melee" }, [5] = { "healer", "healer", "caster" },
               [6] = { "melee", "melee", "melee" }, [7] = { "caster", "melee", "healer" }, [11] = { "caster", "melee", "healer" } }
local HEIRLOOM = 7

-- class.worth cannot score gear for a class of several parts without being told which. Said
-- only while we judge a piece here: memory.job means more elsewhere.
local function part(obs)
  if memory.job or not PART[obs.class] then return memory.job end
  local points, most = {}, nil
  for _, t in ipairs(wb.talents and wb.talents() or {}) do
    points[t.tab] = (points[t.tab] or 0) + (t.rank or 0)
    if points[t.tab] > 0 and (not most or points[t.tab] > points[most]) then most = t.tab end
  end
  return most and PART[obs.class][most] or nil
end

local function side(obs) return ALLIANCE[obs.race] and "alliance" or "horde" end

-- A seller as we know it: the table's place and prices, and over them what the counter told.
local function seller(s, entry)
  local own, told = DATA.sellers[entry], type(s.told[entry]) == "table" and s.told[entry] or nil
  local prices = {}
  for honor, items in pairs(own and own.asks or {}) do for _, item in ipairs(items) do prices[item] = honor end end
  for item, honor in pairs(told and told.items or {}) do prices[item] = honor or nil end
  return own or told, prices
end

local function holdings(obs) return wb.items and wb.items() or obs.items or {} end

-- What a piece would gain us: how much, and whether that is by the score (else
-- only by item level: such pieces come after all that are scored, the two
-- measures do not compare). nil: not for us, no better, or one we hold.
local function gain(obs, s, entry, held)
  if held[entry] then return nil end
  local f = class.item(entry)
  if not f or f.inventory_type == TABARD or f.inventory_type == SHIRT or not combat.fits(obs, f) then return nil end
  if (s.refused or {})[f.class .. "." .. f.subclass] == obs.level then return nil end
  local better, slot = combat.upgrade(obs, { entry = entry, inventory_type = f.inventory_type, quality = f.quality })
  if not better then return nil end
  local worn = {}
  for _, item in ipairs(obs.items) do if item.worn then worn[item.slot] = item end end
  if not slot then
    for _, at in ipairs(combat.SLOTS[f.inventory_type]) do if not slot or worn[slot] and not worn[at] then slot = at end end
  end
  -- One bought for this place is not on yet, whatever the reason: no second beside it at this level. What
  -- stays off leaves the place as it was, so the next piece down looked like a gain again: Sormir bought
  -- six belts in five seconds (26 Dec).
  local u = (s.unworn or {})[slot]
  if u and u.level == obs.level then
    local on = false
    for _, item in pairs(worn) do if item.entry == u.item then on = true end end
    if not on then return nil end
  end
  local old = worn[slot]                 -- worn to nothing or not: it can be mended
  if old and old.quality == HEIRLOOM then return nil end
  local job = memory.job
  memory.job = part(obs)
  local score, before = combat.worth(obs, entry), old and combat.worth(obs, old.entry)
  memory.job = job
  if score == 0 then return nil end      -- made for others
  if score and (before or not old) then
    if score <= (before or 0) then return nil end
    return score - (before or 0), true, slot
  end
  local g = class.gain(obs, entry, old and old.entry)
  if g and g > 0 then return g, false, slot end
  return nil
end

local function held_now(obs)
  local held = {}
  for _, item in ipairs(holdings(obs)) do held[item.entry] = true end
  return held
end

-- Every seller of this land who deals with our side.
local function sellers(obs, s)
  local list = {}
  local function add(entry, p)
    if p.map == obs.map and (not p.side or p.side == side(obs)) and s.closed[entry] ~= true and s.closed[entry] ~= obs.level then list[#list + 1] = entry end
  end
  for entry, p in pairs(DATA.sellers) do add(entry, p) end
  for entry, p in pairs(s.told) do if not DATA.sellers[entry] and type(p) == "table" and p.map then add(entry, p) end end
  table.sort(list)
  return list
end

-- What one seller has for us now goes to l.has, what will be better at our next level
-- to l.next. l.waits: a piece the server has not described yet.
local function weigh(obs, s, l, entry)
  local place, prices = seller(s, entry)
  l.grown = l.grown or setmetatable({ level = obs.level + 1 }, { __index = obs })
  local has = { entry = entry, place = place, distance = math.sqrt((place.x - obs.x) ^ 2 + (place.y - obs.y) ^ 2), pieces = {} }
  for item, honor in pairs(prices) do
    local f = class.item(item)
    if not f or not f.inventory_type then l.waits = math.min(l.waits or item, item)
    else
      local soon = (f.required_level or 0) == obs.level + 1
      local g, scored, slot = gain(soon and l.grown or obs, s, item, l.held)
      if g and soon then
        local list = l.next[slot] or {}
        l.next[slot] = list
        list[scored] = math.max(list[scored] or 0, g)
      elseif g then
        has.pieces[#has.pieces + 1] = { item = item, honor = honor, gain = g, scored = scored, slot = slot }
      end
    end
  end
  if #has.pieces > 0 then l.has[#l.has + 1] = has end
end

local function new_look(obs, s) return { i = 0, has = {}, next = {}, held = held_now(obs), sellers = sellers(obs, s) } end

-- One seller's best for each place, unless our next level has a better one for it; of
-- those the most gain for a point of honor. (By honor alone it was every cheap step:
-- a ring of level 18, then 28, 38, 48 and 58.)
local function best_of(l, has)
  local top, best = {}, nil
  for _, p in ipairs(has.pieces) do
    local t = top[p.slot]
    if not t or p.scored and not t.scored or p.scored == t.scored and
       (p.gain > t.gain or p.gain == t.gain and (p.honor < t.honor or p.honor == t.honor and p.item < t.item)) then top[p.slot] = p end
  end
  for slot, p in pairs(top) do
    local later = l.next[slot] and l.next[slot][p.scored]
    if not (later and later > p.gain) and
       (not best or p.scored and not best.scored or p.scored == best.scored and
        (p.gain / p.honor > best.gain / best.honor or p.gain / p.honor == best.gain / best.honor and p.item < best.item)) then best = p end
  end
  return best
end

-- ------------------------------------------------------------- at the counter

-- The errand's own record of what we asked: nil while the answer is out.
local function answer(obs, id)
  for _, e in ipairs(obs.errands or {}) do
    if e.id == id then return e.stage ~= "sent" and e.stage ~= "not_sent" and e or nil end
  end
  return { stage = "unknown" }        -- so long ago that it is no longer listed
end

local function name_of(entry) return wb.item_name and wb.item_name(entry) or tostring(entry) end

local function give_up(s, why, level)
  wb.log(string.format("honor: seller %d: %s; not again until %s", s.trip.entry, why, level and "our next level" or "the next load"))
  s.closed[s.trip.entry], s.trip, s.look, s.wish = level or true, nil, nil, nil
  return true
end

-- What a counter asks for each thing, where that is not what we know. For honor alone:
-- what also asks arena points, a rating, marks or copper we have not is not to be had.
local function read_counter(obs, s, unit, list)
  local entry = unit.entry
  local place, prices = seller(s, entry)
  local shown, any = {}, false
  for _, row in ipairs(list.items or {}) do
    if row.special and (row.honor or 0) > 0 then
      local more = (row.arena or 0) > 0 or (row.rating or 0) > 0 or row.tokens ~= nil and next(row.tokens) ~= nil or
                   (row.price or 0) > (obs.money or 0) or row.available == 0
      if not more then shown[row.entry], any = row.honor, true end
    end
  end
  if not place and not any then return end
  local told = type(s.told[entry]) == "table" and s.told[entry] or nil
  local new = not told and { map = obs.map, x = unit.x, y = unit.y, z = unit.z, items = {} } or told
  local changed = false
  for item, honor in pairs(shown) do if prices[item] ~= honor then new.items[item], changed = honor, true end end
  for item in pairs(prices) do if not shown[item] then new.items[item], changed = false, true end end
  if not changed then return end
  if not place then wb.log(string.format("honor: a seller not in the table: %d", entry)) end
  s.told[entry] = new
  keep(s)
end

local function counter(obs, s, unit)
  local t = s.trip
  if t.wearing then
    local e = answer(obs, t.wearing.id)
    if not e then return true end
    if e.stage ~= "done" then
      wb.log(string.format("honor: %s is not worn: %s %s", name_of(t.wearing.item), e.stage, tostring(e.code)))
      -- We may not wear its kind (AzerothCore's InventoryResult 8): no more of it at this level.
      local f = e.code == 8 and class.item(t.wearing.item)
      if f then s.refused = s.refused or {} s.refused[f.class .. "." .. f.subclass] = obs.level end
    elseif s.unworn then
      s.unworn[t.wearing.slot or -1] = nil
    end
    t.wearing = nil
  end
  if t.buying then
    local b = t.buying
    local e = answer(obs, b.id)
    if not e then return true end
    if e.stage == "failed" then return give_up(s, string.format("would not sell %s (code %s)", name_of(b.item), tostring(e.code))) end
    local piece
    for _, item in ipairs(holdings(obs)) do if item.entry == b.item then piece = item end end
    if not piece then
      -- Never asked again while we do not know: an uncertain purchase is not repeated.
      if e.stage == "done" then return true end
      return give_up(s, "no answer about " .. name_of(b.item))
    end
    t.buying = nil
    wb.log(string.format("honor: bought %s (item %d) for %d, in place of %s, %d before, %d left",
      name_of(b.item), b.item, b.honor, b.off and string.format("%s (item %d)", name_of(b.off), b.off) or "nothing", b.before, purse_now()))
    if piece.worn then return true end       -- the day's own dressing was quicker
    s.unworn = s.unworn or {}
    s.unworn[b.slot] = { item = b.item, level = obs.level }
    local ok, id = wb.equip(piece.guid, b.slot)
    if ok then t.wearing = { id = id, item = b.item, slot = b.slot } end
    return true
  end
  if not unit.guid then return true end
  if not t.asked then
    local ok, id = wb.vendor(unit.guid)
    if not ok then return give_up(s, "cannot be asked: " .. tostring(id)) end
    t.asked = id
    return true
  end
  if not t.read then
    if not answer(obs, t.asked) then return true end
    local list = wb.vendor_items()
    if not list or list.npc ~= unit.guid then return give_up(s, "shows nothing") end
    read_counter(obs, s, unit, list)
    t.read = true
  end
  local l = { has = {}, next = t.next or {}, held = held_now(obs) }    -- next: what all sellers have for our next level
  weigh(obs, s, l, t.entry)
  local b, purse = l.has[1] and best_of(l, l.has[1]), purse_now()
  if b and b.honor <= purse and obs.free_slots > 0 then
    local ok, id = wb.buy(b.item, 1)
    if not ok then return give_up(s, "cannot be asked for " .. name_of(b.item) .. ": " .. tostring(id)) end
    local off
    for _, item in ipairs(obs.items) do if item.worn and item.slot == b.slot then off = item.entry end end
    t.buying = { id = id, item = b.item, honor = b.honor, slot = b.slot, before = purse, off = off }
    return true
  end
  wb.log(string.format("honor: done here, %d left%s", purse, b and string.format("; next %s for %d", name_of(b.item), b.honor) or ""))
  s.trip, s.look, s.wish = nil, nil, nil        -- another seller may have more
  return true
end

local function on_the_way(obs, s, o)
  local t = s.trip
  if t.buying or t.wearing then return counter(obs, s, { entry = t.entry }) end    -- wherever we are by now
  if obs.map ~= t.map then s.trip, s.wish = nil, nil return false end
  if ((memory.stats or {}).deaths or 0) > t.deaths and not t.asked then give_up(s, "died on the way", obs.level) return false end
  if obs.casting_spell then return true end
  for _, unit in ipairs(obs.units) do
    if unit.entry == t.entry and not unit.dead and not unit.is_player then
      if unit.distance > 4 then
        if not obs.moving then wb.approach(unit.guid, 2.5) end
        return true
      end
      if obs.moving then wb.stop() return true end
      return counter(obs, s, unit)
    end
  end
  if o.shut and o.shut(obs, t) then s.trip = nil return false end
  -- Still worth the way? Gilsyn, Calnus and Barnus set out for Stormwind by air from Arathi, were told there is
  -- no flight, and went on over 8,000 yards on foot (26 Dec). One who has flown for it goes on to the counter.
  if o.flying and o.flying(obs) then t.flew = true end
  if not t.flew and obs.tick % 40 == 0 and o.near and not o.near(obs, t) then
    wb.log(string.format("honor: seller %d is too far from here after all: no flight there", t.entry))
    s.trip = nil
    return false
  end
  local how = o.walk(obs, t, 5)
  if how == "stuck" or how == "there" then      -- the errands' turn, in this same tick
    give_up(s, how == "stuck" and "no way there" or "nobody there")
    return false
  end
  return true
end

-- What each seller of this land has for us, one seller a tick, once for each land and level and
-- after each errand: s.wish, their best pieces. What the server has not described yet we wait for,
-- the day going on meanwhile; at the next level or land we no longer do.
local function look(obs, s)
  local l = s.look
  if type(l) ~= "table" or l.map ~= obs.map or l.level ~= obs.level then
    local list = wb.vendor_items and wb.vendor_items()      -- a counter we stood at for something else
    for _, unit in ipairs(list and obs.units or {}) do if unit.guid == list.npc then read_counter(obs, s, unit, list) end end
    local old = type(l) == "table" and l.waits
    l = { map = obs.map, level = obs.level, i = 0, has = {}, next = {}, held = held_now(obs), sellers = sellers(obs, s), never = old }
    s.look = l
  end
  if l.waits and l.waits ~= l.never then
    if class.item(l.waits) then s.look = nil end
    return
  end
  l.i = l.i + 1
  if l.sellers[l.i] then weigh(obs, s, l, l.sellers[l.i]) return end
  if l.waits and l.waits ~= l.never then return end
  s.look, s.wish = nil, { map = obs.map, level = obs.level, next = l.next }
  for _, has in ipairs(l.has) do
    local b = best_of(l, has)
    if b then s.wish[#s.wish + 1] = { entry = has.entry, honor = b.honor, x = has.place.x, y = has.place.y, z = has.place.z } end
  end
end

-- Whether a walk to a seller has begun.
function M.away() return type(memory.honor) == "table" and memory.honor.trip ~= nil end

function M.step(obs, o)
  if not rawget(wb, "honor") or obs.dead or obs.ghost or obs.in_combat then return false end
  local s = state()
  if s.trip then return on_the_way(obs, s, o) end
  local purse = purse_now()
  if purse <= 0 then return false end          -- most of the newcomers: no look at the sellers for them
  local w = s.wish
  if type(w) ~= "table" or w.map ~= obs.map or w.level ~= obs.level then
    s.wish = nil
    look(obs, s)
    return false
  end
  -- Every ten seconds, as resident.lua looks round its town.
  if obs.tick % 40 ~= 0 or obs.free_slots == 0 or o.free and not o.free(obs) then return false end
  local to, near
  for _, v in ipairs(w) do
    local d = v.honor <= purse and (v.x - obs.x) ^ 2 + (v.y - obs.y) ^ 2
    local place = { map = w.map, x = v.x, y = v.y, z = v.z }
    if d and (not near or d < near) and not (o.shut and o.shut(obs, place)) and (not o.near or o.near(obs, place)) then to, near = v, d end
  end
  if not to then return false end
  -- Since the look we may have found something better: the same seller once more before the walk.
  local l = { has = {}, next = w.next, held = held_now(obs) }
  weigh(obs, s, l, to.entry)
  local b = l.has[1] and best_of(l, l.has[1])
  if not b or b.honor > purse then s.wish = nil return false end
  s.trip = { entry = to.entry, map = obs.map, x = to.x, y = to.y, z = to.z, next = w.next, deaths = (memory.stats or {}).deaths or 0 }
  wb.log(string.format("honor: %d to spend, to seller %d, %.0f yards, for %s", purse, to.entry, math.sqrt(near), name_of(b.item)))
  return true
end

return M
