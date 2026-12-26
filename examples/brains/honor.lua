-- Honor earned in battlegrounds, spent on gear: for every policy whose characters
-- fight there. Between two matches a character looks at what the honor sellers of
-- the land it stands in have for it, goes to the nearest who has something, buys it
-- and puts it on.
--
--   local honor = include("honor")
--   honor.step(obs[, leftover])   -- one call a tick, in and out of matches; true while on the errand:
--                                 -- then join no queue. leftover(obs, field): a queue entry that says nothing
--
-- Which piece: for each place on the body the best a seller has, and of those first
-- the one that gains most for each point of honor, by the measure everything else is
-- worn by (class.gain), for the part we play (memory.job, else by our talents). Never
-- in place of an heirloom. While the honor for it is
-- not there we play on: that is the saving. What a better piece for the same place
-- replaces at our next level is not bought (Thrall, 26 Dec 2026).
--
-- Who sells what, where and for how much is in honor_sellers.lua, generated from
-- public tables (tools/honor_sellers.py). The counter has the last word: a price it
-- shows, or does not, is kept over a restart, and so is a seller we meet who is not
-- in the table.
--
-- Turns: only so many are away at once that the others can still begin a match. How
-- many we are is counted when a match is decided (our side of it, residents too);
-- how many it takes is the battleground's own minimum. Where we were fewer than
-- that, our staying makes no match and nobody waits; nor does a deserter, whom no
-- queue takes. The richest go first.
--
-- No limit is written here. A seller we cannot reach is left out until the policy
-- is loaded again, and the log says so.
--
-- Needs wb.honor (client of 26 Dec 2026, 09:43); on an older one it does nothing.
local M = {}

local class = include("class")
local combat = include("combat")
local travel

local DATA = include("honor_sellers")
local ALLIANCE = { [1] = true, [3] = true, [4] = true, [7] = true, [11] = true }
local TABARD, SHIRT = 19, 4      -- worn, and worth nothing in a fight
local DESERTER = 26013           -- the mark of who left a battle: no queue takes them while it lasts
local BOARD = "honor"            -- who is away, or asks to be (wb.post)

local function state()
  if type(memory.honor) ~= "table" then memory.honor = {} end
  local s = memory.honor
  if type(s.closed) ~= "table" then s.closed = {} end
  if type(s.told) ~= "table" then              -- npc -> { map, x, y, z, items = { item -> honor, or false: not to be had } }
    local k = wb.kept and wb.kept()
    k = type(k) == "table" and type(k.honor) == "table" and k.honor.told
    s.told = type(k) == "table" and k or {}
    if wb.post then wb.post(BOARD, nil) end    -- an entry left from before a restart
  end
  return s
end

local function keep(s)
  if not (wb.keep and wb.kept) then return end
  local k = wb.kept() or {}
  k.honor = { told = s.told }
  wb.keep(k)
end

-- What each talent tree is for, in the order the game shows them. The other classes do one thing.
local PART = { [1] = { "melee", "melee", "tank" }, [2] = { "healer", "tank", "melee" }, [5] = { "healer", "healer", "caster" },
               [6] = { "melee", "melee", "melee" }, [7] = { "caster", "melee", "healer" }, [11] = { "caster", "melee", "healer" } }
local HEIRLOOM = 7

-- class.worth cannot score gear for a class of several parts without being told which.
local function part(obs)
  if memory.job or not PART[obs.class] then return end
  local points, most = {}, nil
  for _, t in ipairs(wb.talents and wb.talents() or {}) do
    points[t.tab] = (points[t.tab] or 0) + (t.rank or 0)
    if points[t.tab] > 0 and (not most or points[t.tab] > points[most]) then most = t.tab end
  end
  memory.job = most and PART[obs.class][most] or nil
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
  if old and old.quality == HEIRLOOM then return nil end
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

-- Every seller of this land who deals with our side.
local function sellers(obs, s)
  local list = {}
  local function add(entry, p)
    if p.map == obs.map and (not p.side or p.side == side(obs)) and not s.closed[entry] then list[#list + 1] = entry end
  end
  for entry, p in pairs(DATA.sellers) do add(entry, p) end
  for entry, p in pairs(s.told) do if not DATA.sellers[entry] and type(p) == "table" and p.map then add(entry, p) end end
  table.sort(list)
  return list
end

-- What one seller has for us now goes to l.has, what will be better at our next level
-- to l.next. l.missing counts the pieces the server has not described yet.
local function weigh(obs, s, l, entry)
  local place, prices = seller(s, entry)
  l.grown = l.grown or setmetatable({ level = obs.level + 1 }, { __index = obs })
  local has = { entry = entry, place = place, distance = math.sqrt((place.x - obs.x) ^ 2 + (place.y - obs.y) ^ 2), pieces = {} }
  for item, honor in pairs(prices) do
    local f = class.item(item)
    if not f or not f.inventory_type then l.missing = l.missing + 1
    else
      local soon = (f.required_level or 0) == obs.level + 1
      local g, scored, slot = gain(soon and l.grown or obs, item, l.held)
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

local function new_look(obs, s) return { i = 0, missing = 0, has = {}, next = {}, held = held_now(obs), sellers = sellers(obs, s) } end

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

-- The nearest seller whose best piece we can pay.
local function choose(l, purse)
  local to, piece
  for _, has in ipairs(l.has) do
    local b = best_of(l, has)
    if b and b.honor <= purse and (not to or has.distance < to.distance) then to, piece = has, b end
  end
  return to, piece
end

-- ------------------------------------------------------------------- turns

local function put_up(obs, s, away)
  if wb.post then wb.post(BOARD, { away = away, honor = wb.honor().honor, type = s.type, side = side(obs), tens = math.floor(obs.level / 10) }) end
end
local function take_down() if wb.post then wb.post(BOARD, nil) end end

local function barred(obs)
  for _, a in ipairs(obs.auras or {}) do if a.spell == DESERTER then return true end end
  return false
end

-- Whether we may go: those away come first, then those who ask, the richest before the others.
local function my_turn(obs, s)
  local takes = DATA.takes[s.type]
  if barred(obs) or not takes or s.ours < takes or not wb.post then return true end
  local list, me = {}, string.lower(wb.name)
  for _, name in ipairs(wb.posters(BOARD) or {}) do
    local e = wb.posted(BOARD, name)
    if type(e) == "table" and e.type == s.type and e.side == side(obs) and e.tens == math.floor(obs.level / 10) and type(e.honor) == "number" then
      list[#list + 1] = { name = name, away = e.away == true, honor = e.honor }
    end
  end
  table.sort(list, function(a, b)
    if a.away ~= b.away then return a.away end
    if a.honor ~= b.honor then return a.honor > b.honor end
    return a.name < b.name
  end)
  for i, e in ipairs(list) do if e.name == me then return i <= s.ours - takes end end
  return false
end

-- When a match is decided: which it was and how many we were.
local function count_us(s, field)
  if s.counted or not wb.match_ended or not wb.match_ended() then return end
  local group = rawget(wb, "roster") and wb.roster()
  if not group or not group.members then return end
  s.counted, s.type, s.ours = true, field.type, #group.members + 1
  s.never = s.missing            -- not described in a whole match: it will not be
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
    read_counter(obs, s, unit, list)
    t.read = true
  end
  local l = { missing = 0, has = {}, next = t.next or {}, held = held_now(obs) }    -- next: what all sellers have for our next level
  weigh(obs, s, l, t.entry)
  local b, purse = l.has[1] and best_of(l, l.has[1]), (wb.honor() or {}).honor or 0
  if b and b.honor <= purse and obs.free_slots > 0 then
    local ok, id = wb.buy(b.item, 1)
    if not ok then return give_up(s, "cannot be asked for " .. name_of(b.item) .. ": " .. tostring(id)) end
    t.buying = { id = id, item = b.item, honor = b.honor, slot = b.slot, before = purse }
    return true
  end
  wb.log(string.format("honor: done here, %d left%s", purse, b and string.format("; next %s for %d", name_of(b.item), b.honor) or ""))
  s.trip, s.look, s.looked = nil, nil, nil        -- another seller may have more
  return true
end

local function on_the_way(obs, s)
  local t = s.trip
  if obs.dead or obs.ghost then recover(obs) return true end
  if obs.map ~= t.map then s.trip, s.looked = nil, nil take_down() return false end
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
    if field.status == "in_progress" then
      if s.look or s.trip then take_down() end
      s.look, s.looked, s.trip = nil, nil, nil
      count_us(s, field)
      return false
    end
  end
  s.counted = nil
  if s.trip then return on_the_way(obs, s) end
  if s.looked or not s.ours and not barred(obs) or obs.dead or obs.ghost or obs.in_combat or obs.free_slots == 0 then return false end
  for _, field in ipairs(obs.battlefields) do
    if field.status ~= "none" and not (leftover and leftover(obs, field)) then return false end
  end
  local purse = wb.honor()
  if not purse or purse.honor <= 0 then return false end
  -- One seller a tick, once after each match, and again while the server still has pieces to
  -- describe; meanwhile the queue is joined.
  local l = s.look
  if type(l) ~= "table" then
    local list = wb.vendor_items and wb.vendor_items()      -- a counter somebody else of ours stood at
    for _, unit in ipairs(list and obs.units or {}) do if unit.guid == list.npc then read_counter(obs, s, unit, list) end end
    l = new_look(obs, s)
    s.look = l
    part(obs)
    put_up(obs, s, false)
  end
  l.i = l.i + 1
  if l.sellers[l.i] then weigh(obs, s, l, l.sellers[l.i]) return true end
  s.missing = l.missing
  if l.missing > 0 and l.missing ~= s.never then s.look = nil take_down() return false end
  s.look, s.looked = nil, true
  local to, piece = choose(l, purse.honor)
  if not to or not my_turn(obs, s) then
    if to then wb.log("honor: something to buy, but enough of us are away: later") end
    take_down()
    return false
  end
  put_up(obs, s, true)
  s.trip = { entry = to.entry, map = obs.map, x = to.place.x, y = to.place.y, z = to.place.z, next = l.next }
  wb.log(string.format("honor: %d to spend, to seller %d, %.0f yards, for %s", purse.honor, to.entry, to.distance, name_of(piece.item)))
  return true
end

return M
