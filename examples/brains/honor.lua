-- Honor earned in battlegrounds, spent on gear: for every policy whose characters
-- fight there. Between two matches a character looks at what the honor sellers of
-- the land it stands in have for it, goes to the best, buys it and puts it on.
--
--   local honor = include("honor")
--   honor.step(obs[, leftover])   -- one call a tick, in and out of matches; true while on the errand:
--                                 -- then join no queue. leftover(obs, field): a queue entry that says nothing
--
-- Which piece: the one that gains most for each point of honor, among all whose
-- cost we have been told, by the measure everything else is worn by (class.gain).
-- While the honor for it is not there we play on: that is the saving. A seller's
-- costs are only told at the counter, so one with something for us is seen once;
-- what it asks is kept over a restart.
--
-- No limit is written here. A seller we cannot reach is left out until the policy
-- is loaded again, and the log says so.
--
-- Needs wb.honor (client of 26 Dec 2026, 09:43); on an older one it does nothing.
local M = {}

local class = include("class")
local combat = include("combat")
local travel

-- Who sells for honor what one can wear: from the public tables npc_vendor and
-- ItemExtendedCost (every seller with a cost in honor, 26 Dec 2026), both sides
-- and all levels. Where they stand and what they carry comes from the client;
-- one that is an enemy's or not in this land is not found there and drops out.
M.SELLERS = {
  12778, 12781, 12784, 12785, 12788, 12793, 12794, 12795, 12799, 12805, 13216, 13217, 13218, 13219,
  14753, 14754, 15126, 15127, 23447, 31864, 31865, 32380, 32381, 32383, 32385, 32832, 32834, 33915,
  33916, 33917, 33918, 33920, 33921, 33922, 33923, 33924, 33925, 33926, 33927, 33928, 33931, 33933,
  33934, 33935, 33936, 33937, 33938, 33939, 33940, 33941, 34036, 34037, 34038, 34058, 34059, 34060,
  34061, 34062, 34063, 34073, 34074, 34075, 34076, 34077, 34078, 34082, 34083, 34084, 40607 }

local TABARD, SHIRT = 19, 4      -- worn, and worth nothing in a fight

local function state()
  if type(memory.honor) ~= "table" then memory.honor = {} end
  local s = memory.honor
  if type(s.closed) ~= "table" then s.closed = {} end
  if type(s.cost) ~= "table" then
    local k = wb.kept and wb.kept()
    k = type(k) == "table" and type(k.honor) == "table" and k.honor.cost
    s.cost = type(k) == "table" and k or {}
  end
  return s
end

local function keep(s)
  if not (wb.keep and wb.kept) then return end
  local k = wb.kept() or {}
  k.honor = { cost = s.cost }
  wb.keep(k)
end

local function holdings(obs) return wb.items and wb.items() or obs.items or {} end

-- What a piece would gain us: how much, and whether that is by the score (else
-- only by item level: such pieces come after all that are scored, the two
-- measures do not compare). nil: not for us, no better, or one we hold.
local function gain(obs, entry, held)
  if held[entry] then return nil end
  local f = class.item(entry)
  if not f or f.inventory_type == TABARD or f.inventory_type == SHIRT or not combat.fits(obs, f) then return nil end
  local better, slot = combat.upgrade(obs, { entry = entry, inventory_type = f.inventory_type, quality = f.quality })
  if not better then return nil end
  local worn = {}
  for _, item in ipairs(obs.items) do if item.worn then worn[item.slot] = item end end
  if not slot then
    for _, at in ipairs(combat.SLOTS[f.inventory_type]) do if not slot or worn[slot] and not worn[at] then slot = at end end
  end
  local score, old = combat.worth(obs, entry), worn[slot]
  local before = old and combat.worth(obs, old.entry)
  if score and (before or not old) then return score - (before or 0), true, slot end
  local g = class.gain(obs, entry, old and old.entry)
  if g and g > 0 then return g, false, slot end
  return nil
end

local function held_now(obs)
  local held = {}
  for _, item in ipairs(holdings(obs)) do held[item.entry] = true end
  return held
end

-- Honor alone buys it: no arena points, rating or marks, and copper we have.
local function payable(obs, c)
  return type(c) == "table" and (c.honor or 0) > 0 and not c.more and (c.price or 0) <= (obs.money or 0)
end

-- What one seller has for us, now and at the next level, added to l.pieces and l.next.
local function weigh(obs, s, l, entry)
  if s.closed[entry] then return end
  local stock = wb.vendor_stock and wb.vendor_stock(entry)
  if not stock or not stock[1] then return end
  local place
  for _, p in ipairs(wb.sellers(stock[1], 64) or {}) do if p.entry == entry then place = p break end end
  if not place then return end
  l.pieces, l.next = l.pieces or {}, l.next or {}
  l.grown = l.grown or setmetatable({ level = obs.level + 1 }, { __index = obs })
  for _, item in ipairs(stock) do
    local c, f = s.cost[item], class.item(item)
    if f and (c == nil or payable(obs, c)) then
      local soon = (f.required_level or 0) == obs.level + 1
      local g, scored, slot = gain(soon and l.grown or obs, item, l.held)
      if g and soon then
        local list = l.next[slot] or {}
        l.next[slot] = list
        list[scored] = math.max(list[scored] or 0, g)
      elseif g then
        l.pieces[#l.pieces + 1] = { item = item, gain = g, scored = scored, slot = slot, cost = c, place = place }
      end
    end
  end
end

-- All sellers weighed: the nearest who has something for us at a cost we do not know
-- (unseen), and the piece that gains most for a point of honor (best). A piece is no
-- purchase when a better one for its place waits at our next level (Thrall, 26 Dec).
local function choose(l)
  local unseen, best
  for _, p in ipairs(l.pieces or {}) do
    local later = l.next[p.slot] and l.next[p.slot][p.scored]
    if later and later > p.gain then      -- outgrown at the next level
    elseif not p.cost then
      if not unseen or p.place.distance < unseen.distance then unseen = p.place end
    else
      local rate = p.gain / p.cost.honor
      if not best or p.scored and not best.scored or p.scored == best.scored and
         (rate > best.rate or p.item == best.item and p.place.distance < best.place.distance) then
        best = { item = p.item, rate = rate, scored = p.scored, slot = p.slot, honor = p.cost.honor, place = p.place }
      end
    end
  end
  return unseen, best
end

-- The errand's own record of what we asked: nil while the answer is out.
local function answer(obs, id)
  for _, e in ipairs(obs.errands or {}) do
    if e.id == id then return e.stage ~= "sent" and e.stage ~= "not_sent" and e or nil end
  end
  return { stage = "unknown" }        -- so long ago that it is no longer listed
end

local function name_of(entry) return wb.item_name and wb.item_name(entry) or tostring(entry) end

local function give_up(s, why)
  wb.log(string.format("honor: seller %d: %s; not again until the next load", s.trip.entry, why))
  s.closed[s.trip.entry], s.trip, s.look, s.looked = true, nil, nil, nil
  return true
end

-- Dead on the way: back to the body.
local function recover(obs)
  if obs.tick % 12 ~= 0 then return end         -- as in the battlegrounds: one request, and time for its answer
  if not obs.ghost then wb.release() return end
  local c = obs.corpse
  if not c or not c.same_map then return end
  if c.distance > 30 then              -- the game lets one up within 39 yards
    if not obs.moving then wb.move_to(c.x, c.y, c.z) end
  elseif c.wait <= 0 then
    if obs.moving then wb.stop() end
    wb.reclaim()
  end
end

-- What the counter says each thing costs; what it does not show is not to be had.
local function read_costs(s, list)
  for _, item in ipairs(wb.vendor_stock(s.trip.entry) or {}) do if s.cost[item] == nil then s.cost[item] = false end end
  for _, row in ipairs(list.items) do
    if row.special and (row.honor or 0) > 0 then
      local more = (row.arena or 0) > 0 or (row.rating or 0) > 0 or row.tokens ~= nil and next(row.tokens) ~= nil
      s.cost[row.entry] = { honor = row.honor, price = row.price, more = more or nil }
    else
      s.cost[row.entry] = false
    end
  end
  keep(s)
end

local function counter(obs, s, unit)
  local t = s.trip
  if t.wearing then
    local e = answer(obs, t.wearing.id)
    if not e then return true end
    if e.stage ~= "done" then wb.log(string.format("honor: %s is not worn: %s %s", name_of(t.wearing.item), e.stage, tostring(e.code))) end
    t.wearing = nil
  end
  if t.buying then
    local b = t.buying
    local e = answer(obs, b.id)
    if not e then return true end
    if e.stage == "failed" then return give_up(s, string.format("would not sell %s (code %s)", name_of(b.item), tostring(e.code))) end
    local purse, piece = wb.honor() or {}, nil
    for _, item in ipairs(holdings(obs)) do if item.entry == b.item and not item.worn then piece = item end end
    if not piece then
      -- Never asked again while we do not know: an uncertain purchase is not repeated.
      if e.stage == "done" then return true end
      return give_up(s, "no answer about " .. name_of(b.item))
    end
    wb.log(string.format("honor: bought %s (item %d) for %d, %d before, %d left", name_of(b.item), b.item, b.honor, b.before, purse.honor or 0))
    t.buying = nil
    local ok, id = wb.equip(piece.guid, b.slot)
    if ok then t.wearing = { id = id, item = b.item } end
    return true
  end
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
    read_costs(s, list)
    t.read = true
  end
  -- The best of all we know, if it is sold here and we have what it asks.
  local l = { held = held_now(obs) }
  for _, entry in ipairs(M.SELLERS) do weigh(obs, s, l, entry) end
  local _, b = choose(l)
  local purse = wb.honor() or {}
  if b and b.honor <= (purse.honor or 0) and obs.free_slots > 0 then
    for _, item in ipairs(wb.vendor_stock(t.entry) or {}) do
      if item == b.item then
        local ok, id = wb.buy(b.item, 1)
        if not ok then return give_up(s, "cannot be asked for " .. name_of(b.item) .. ": " .. tostring(id)) end
        t.buying = { id = id, item = b.item, honor = b.honor, slot = b.slot, before = purse.honor }
        return true
      end
    end
  end
  wb.log(string.format("honor: done here, %d left%s", purse.honor or 0,
                       b and string.format("; next %s for %d", name_of(b.item), b.honor) or ""))
  s.trip, s.look, s.looked = nil, nil, nil        -- another seller may have more
  return true
end

local function on_the_way(obs, s)
  local t = s.trip
  if obs.dead or obs.ghost then recover(obs) return true end
  if obs.map ~= t.map then s.trip, s.looked = nil, nil return false end
  for _, unit in ipairs(obs.units) do
    if unit.targeting_me and unit.hostile and not unit.dead then combat.fight(obs, unit) return true end
  end
  if obs.casting_spell then return true end
  if not (t.buying or t.wearing) and not obs.in_combat and combat.upkeep(obs) then return true end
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
  travel = travel or include("world/travel")
  local how = travel.to(obs, t, 5)
  if how == "stuck" then return give_up(s, "no way there") end
  if how == "there" then return give_up(s, "nobody there") end
  return true
end

function M.step(obs, leftover)
  if not rawget(wb, "honor") then return false end
  local s = state()
  for _, field in ipairs(obs.battlefields) do
    if field.status == "in_progress" then s.look, s.looked, s.trip = nil, nil, nil return false end
  end
  if s.trip then return on_the_way(obs, s) end
  if s.looked or obs.dead or obs.ghost or obs.in_combat or obs.free_slots == 0 then return false end
  for _, field in ipairs(obs.battlefields) do
    if field.status ~= "none" and not (leftover and leftover(obs, field)) then return false end
  end
  local purse = wb.honor()
  if not purse or purse.honor <= 0 then return false end
  -- One seller a tick, once after each match.
  local l = s.look
  if type(l) ~= "table" then l = { i = 0, held = held_now(obs) } s.look = l end
  l.i = l.i + 1
  if M.SELLERS[l.i] then weigh(obs, s, l, M.SELLERS[l.i]) return true end
  s.look, s.looked = nil, true
  local unseen, best = choose(l)
  local to = unseen or best and best.honor <= purse.honor and best.place
  if not to then return false end
  s.trip = { entry = to.entry, map = obs.map, x = to.x, y = to.y, z = to.z }
  wb.log(string.format("honor: %d to spend, to seller %d, %.0f yards, %s", purse.honor, to.entry, to.distance,
                       unseen and "to see what it asks" or "for " .. name_of(best.item)))
  return true
end

return M
