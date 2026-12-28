-- Water by trade (dungeon/camp.lua): a mana user with none asks the party's
-- mage; the mage agrees to a party member, puts two stacks of conjured water
-- the other can drink and accepts; the one asked puts nothing and accepts only
-- after the mage. Never in a fight, never with a stranger. Against a stand-in.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

local calls, trade = {}, nil
HELD, LAST = 0, nil
local function did(what) return function(...) calls[#calls + 1] = { what, ... } return true end end
local NAMES = { [8079] = "Conjured Crystal Water", [8078] = "Conjured Sparkling Water", [8766] = "Morning Glory Dew" }
local none = function() end
wb = setmetatable({
  item = function(e) return NAMES[e] and { class = 0, subclass = 5 } or nil end,
  item_name = function(e) return NAMES[e] end,
  spell = function(i) if i == 430 then return { name = "Drink", auras = { 0, 85, 0 } } end
                      if i == 10140 then return { name = "Conjure Water", cost = 0, cost_percent = 0, power_type = 0, cast_time = 3, cooldown = 0, range_min = 0, range = 0, range_friend = 0, auras = { 0, 0, 0 }, effects = { 24, 0, 0 }, points = { 0, 0, 0 }, targets = { 1, 0, 0 } } end end,
  spellbook = function() return MAGE and BOOK or MAGE and { { id = 10140, name = "Conjure Water", level = 60 } } or {} end,
  spell_count = function() return MAGE and 1 or 0 end,
  channeling = function() return nil end, auras = function() return {} end,
  trade = function() return trade end,
  trade_ask = did("ask"), trade_agree = did("agree"), trade_accept = did("accept"),
  trade_put = function(id) calls[#calls + 1] = { "put", id } return HELD > 0 and (function() HELD = HELD - 1 return true end)() end,
  trade_last = function() return LAST end,
  trade_cancel = did("cancel"), approach = did("approach"), cast = did("cast"), log = none,
}, { __index = function() return none end })
memory = {}
local camp = include("camp")
local function n(what) local k = 0 for _, c in ipairs(calls) do if c[1] == what then k = k + 1 end end return k end

local ARLEN, MIRA, STRANGER = "0000000000000a10", "0000000000000a11", "0000000000000f00"
local function me(tick, class, items, mage_distance)
  return { tick = tick, guid = class == 8 and MIRA or ARLEN, class = class, level = 56, power_type = 0, power = 4000, max_power = 4000,
           health = 3000, max_health = 3000, base_mana = 1000, in_combat = false, moving = false, dead = false, ghost = false,
           free_slots = 20, items = items or {}, presses = {},
           units = { { guid = MIRA, class = 8, is_player = true }, { guid = ARLEN, class = 5, is_player = true } },
           party = { { guid = class == 8 and ARLEN or MIRA, name = class == 8 and "Arlen" or "Mira", unit = class == 8 and 2 or 1,
                       online = true, in_view = true, dead = false, distance = mage_distance or 5, level = 56 } } }
end

-- Arlen, no water, Mira five yards off: asks her, once a quarter minute.
for t = 1, 40 do camp.consume(me(t, 5)) end
expect(n("ask") == 1 and calls[1][2] == MIRA, "no water: the priest asks the mage, once", n("ask"))
calls, memory = {}, {}
for t = 1, 10 do camp.consume(me(t, 5, nil, 20)) end
expect(n("approach") > 0 and n("ask") == 0, "the mage twenty yards off: walks up first", n("approach") .. "/" .. n("ask"))
calls, memory = {}, {}
local o = me(1, 5) o.in_combat = true
camp.consume(o)
expect(n("ask") == 0, "in a fight: no asking", n("ask"))
calls, memory = {}, {}
local dew = { { guid = "i1", entry = 8766, count = 40, use_spell = 430, required_level = 45 } }
camp.consume(me(1, 5, dew))
expect(n("ask") == 0, "with a run's worth of water of its own: no asking", n("ask"))
-- Below a run's worth, the mage beside her: asks before the run (Thrall,
-- 2026-12-24 11:50: Ragmir held 40 of a run's worth, Ragtok some 270).
calls, memory = {}, {}
dew = { { guid = "i1", entry = 8766, count = 5, use_spell = 430, required_level = 45 } }
camp.consume(me(1, 5, dew))
expect(n("ask") == 1, "five of its own, a mage beside her: asks", n("ask"))
-- Bags full: not asked, the stacks could not land (dga Kharanos 12:10-12:16).
calls, memory = {}, {}
local full = me(1, 5, dew)
full.free_slots = 0
camp.consume(full)
expect(n("ask") == 0, "bags full: no asking", n("ask"))

-- Arlen's side of the trade: puts nothing, accepts once Mira has.
calls, memory = {}, {}
trade = { with = MIRA, stage = "open", they_accepted = false, we_accepted = false }
camp.hand(me(1, 5))
expect(n("accept") == 0 and n("put") == 0, "the trade open, the mage not yet accepted: wait", n("accept"))
trade.they_accepted = true
camp.hand(me(2, 5))
expect(n("accept") == 1 and n("put") == 0, "she has accepted: accept, having put nothing", n("accept") .. "/" .. n("put"))

-- Mira's side: agrees to a party member, puts two stacks of the best water
-- Arlen can drink by item id (the harness finds stacks past the 64 items
-- obs.items shows), accepts.
MAGE = true
calls, memory = {}, {}
HELD = 5
trade = { with = ARLEN, stage = "asked", they_accepted = false, we_accepted = false }
local function made(count) return { { guid = "w", entry = 8079, count = count, use_spell = 430, required_level = 55 } } end
camp.hand(me(1, 8))
expect(n("agree") == 1, "asked by a party member: the mage agrees", n("agree"))
trade.stage = "open"
for t = 2, 12 do camp.hand(me(t, 8, made(60))) end
local put = {}
for _, c in ipairs(calls) do if c[1] == "put" then put[#put + 1] = c[2] end end
expect(#put == 2 and put[1] == 8079 and put[2] == 8079, "two stacks of Conjured Crystal Water, by item id", table.concat(put, " "))
expect(n("accept") == 1, "then she accepts", n("accept"))
LAST, trade = "complete", nil
camp.hand(me(13, 8))
expect(memory.hand == nil, "a gift made: the trade is over", memory.hand)

-- One stack held: kept, and the next one made (Garsyn, the gate of Stratholme, 27 Dec 2026, 06:32:37).
for held, want in pairs({ [20] = 0, [40] = 1, [60] = 2, [100] = 2 }) do
  calls, memory, HELD, LAST = {}, {}, 5, nil
  trade = { with = ARLEN, stage = "open", they_accepted = false, we_accepted = false }
  memory.hand = { with = ARLEN, since = 1, asked = true, put = 0 }
  for t = 2, 12 do if trade then camp.hand(me(t, 8, made(held))) end if n("cancel") > 0 then trade = nil end end
  expect(n("put") == want and n("accept") == (want > 0 and 1 or 0), held .. " held: " .. want .. " stacks given", n("put") .. "/" .. n("accept"))
end

-- None held: no, and more is made, till there are two stacks to give and one to keep.
calls, memory, HELD, LAST = {}, {}, 0, nil
trade = { with = ARLEN, stage = "asked", they_accepted = false, we_accepted = false }
camp.hand(me(1, 8))
trade.stage = "open"
for t = 2, 4 do camp.hand(me(t, 8)) end
expect(n("cancel") == 1 and n("accept") == 0, "none to give: the mage says no", n("cancel"))
trade = nil
camp.hand(me(5, 8))
for t = 10, 400, 10 do camp.consume(me(t, 8, made(20 * n("cast")))) end
expect(n("cast") == 3, "and conjures water, three stacks", n("cast"))
for t = 410, 800, 10 do camp.consume(me(t, 8, made(20))) if n("cast") > 3 then break end end
expect(n("cast") == 4, "two of them drunk: more is made, with no gift between", n("cast"))

-- Older water in the bags too (Delzin held 77 of the best and 68 of the rank before; Bolvar): it counts for nothing here.
calls, memory = {}, {}
local function two(best) local l = made(best) l[2] = { guid = "v", entry = 8078, count = 60, use_spell = 430, required_level = 45 } return l end
for t = 10, 400, 10 do camp.consume(me(t, 8, two(20 + 20 * n("cast")))) end
expect(n("cast") == 2, "twenty of the best and sixty older: two stacks more of the best", n("cast"))
calls, memory, HELD = {}, {}, 5
trade = { with = ARLEN, stage = "open", they_accepted = false, we_accepted = false }
memory.hand = { with = ARLEN, since = 1, asked = true, put = 0 }
for t = 2, 12 do camp.hand(me(t, 8, two(60))) end
expect(n("put") == 2, "then two stacks to give", n("put"))
trade = nil

-- A mage of 70 knows two waters drunk from 65: she counts and gives the one she makes, whichever stands first in her book.
local OLD, NEW = { id = 37420, name = "Conjure Water", level = 65 }, { id = 27090, name = "Conjure Water", level = 70 }
NAMES[22018], NAMES[30703] = "Conjured Glacier Water", "Conjured Mountain Spring Water"
for _, book in ipairs({ { OLD, NEW }, { NEW, OLD } }) do
  BOOK, calls, memory, HELD = book, {}, {}, 5
  local function at70(t, count)
    local o = me(t, 8, { { guid = "w", entry = 22018, count = count, use_spell = 430, required_level = 65 } })
    o.level, o.party[1].level = 70, 70
    return o
  end
  for t = 10, 400, 10 do camp.consume(at70(t, 60)) end
  expect(n("cast") == 0, "sixty of the higher one held: enough", n("cast"))
  trade = { with = ARLEN, stage = "open", they_accepted = false, we_accepted = false }
  memory.hand = { with = ARLEN, since = 401, asked = true, put = 0 }
  for t = 402, 412 do camp.hand(at70(t, 60)) end
  local id
  for _, c in ipairs(calls) do if c[1] == "put" then id = c[2] end end
  expect(n("put") == 2 and id == 22018, "and two stacks of it to give", tostring(id) .. " " .. n("put"))
  trade = nil
end
BOOK = nil

-- Arlen, given water a moment ago that he may not be shown: no asking for ten minutes.
MAGE, calls, memory, LAST = nil, {}, {}, "complete"
memory.hand = { with = MIRA, since = 1, asked = false, put = 0 }
camp.hand(me(2, 5))
for t = 3, 100 do camp.consume(me(t, 5)) end
expect(n("ask") == 0, "water just received: no asking again for ten minutes", n("ask"))
for t = 2500, 2520 do camp.consume(me(t, 5)) end
expect(n("ask") == 1, "after ten minutes, asks again", n("ask"))
LAST = nil

-- A stranger, or a fight: cancelled.
MAGE = true
calls, memory = {}, {}
trade = { with = STRANGER, stage = "asked" }
camp.hand(me(1, 8))
expect(n("cancel") == 1 and n("agree") == 0, "a stranger's trade is cancelled", n("cancel"))
calls, memory = {}, {}
trade = { with = ARLEN, stage = "open" }
o = me(1, 8) o.in_combat = true
camp.hand(o)
expect(n("cancel") == 1 and n("put") == 0, "a fight cancels the trade", n("cancel"))

-- Water past the 64 items obs.items shows: wb.items() has it, so it is drunk
-- and nobody asks for more (Arlen in Blackrock Depths, 19:51).
MAGE, trade, LAST = nil, nil, nil
calls, memory = {}, {}
local used = 0
wb.use_item = function(g) if g == "far" then used = used + 1 end return true end
wb.items = function() return { { guid = "far", entry = 8079, count = 20, use_spell = 430, required_level = 55 } } end
o = me(1, 5) o.power = 1000
camp.consume(o)
expect(used == 1 and n("ask") == 0, "water held past the 64 shown: drunk, not asked for", used .. "/" .. n("ask"))
wb.items, wb.use_item = nil, nil

-- A build without the trade calls: nothing happens, nothing breaks.
MAGE, trade = nil, nil
calls, memory = {}, {}
wb.trade, wb.trade_ask = nil, nil
camp.hand(me(1, 5))
camp.consume(me(2, 5))
expect(#calls == 0, "without the trade calls: nothing", #calls)

-- Stock is counted once per look at the items, not once per question: water.stock
-- is asked for every question of a tick (keep, asking, buy, ask), and what we hold
-- does not change within one look. The count is kept for the same list of items and
-- level, the way bag_room keeps bag room in world/errands.lua; a count made while an
-- item's facts were still missing is not kept, for drink_level answers nil then ("ask
-- again later") and the count could still grow once the server describes it.
do
  memory = {}
  local walked, facts = 0, {}
  -- A thing counts the one look a walk gives it: "worn" is read once per walk.
  local function thing(entry, count)
    return setmetatable({ entry = entry, count = count }, { __index = function(_, k)
      if k == "worn" then walked = walked + 1 end
    end })
  end
  wb = {
    log = function() end,
    item = function(e)
      local f = facts[e]
      if not f then return nil end                     -- the server has not described it yet
      return { class = 0, use_spell = 900, required_level = f }
    end,
    spell = function(id) if id == 900 then return { auras = { 85, 0, 0 } } end return { auras = { 0, 0, 0 } } end,
  }
  local water = include("water")
  local function look(tick, level, list)
    return { tick = tick, level = level, items = list, presses = {} }
  end
  -- Asked twice with the same list: the items are walked through once, not twice.
  facts[601], facts[602] = 45, 50
  local o = look(1, 56, { thing(601, 20), thing(602, 10) })
  walked = 0
  local a, b = water.stock(o), water.stock(o)
  expect(a == 30 and b == 30 and walked == 2, "the same list asked twice: 30 drunk, the items walked once", a .. "/" .. b .. ", walked " .. walked)
  -- A new list is walked again.
  facts[603] = 55
  local before = walked
  local c = water.stock(look(2, 56, { thing(603, 30) }))
  expect(c == 30 and walked == before + 1, "a new list: walked again, 30 drunk", c .. ", walked " .. (walked - before))
  -- A count made while a fact is missing is not remembered: the same list is walked again.
  local o3 = look(3, 56, { thing(604, 40) })           -- 604 the server has not described
  walked = 0
  local d = water.stock(o3)
  local mid = walked
  local e = water.stock(o3)
  expect(d == 0 and e == 0 and walked == mid + 1, "a fact missing: nothing counted, and not remembered", d .. "/" .. e .. ", walked " .. walked)
  -- Once the server describes it, the count is made and kept.
  facts[604] = 45
  local f = water.stock(o3)
  local g = water.stock(o3)
  expect(f == 40 and g == 40 and walked == mid + 2, "described at last: 40 counted, and kept", f .. "/" .. g .. ", walked " .. walked)
end

if bad > 0 then error("failed: " .. bad) end
