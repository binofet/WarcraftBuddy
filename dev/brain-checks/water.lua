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
local function did(what) return function(...) calls[#calls + 1] = { what, ... } return true end end
local NAMES = { [8079] = "Conjured Crystal Water", [8078] = "Conjured Sparkling Water", [8766] = "Morning Glory Dew" }
local none = function() end
wb = setmetatable({
  item = function(e) return NAMES[e] and { class = 0, subclass = 5 } or nil end,
  item_name = function(e) return NAMES[e] end,
  spell = function(i) if i == 430 then return { name = "Drink", auras = { 0, 85, 0 } } end
                      if i == 10140 then return { name = "Conjure Water", cost = 0, cost_percent = 0, power_type = 0, cast_time = 3 } end end,
  spellbook = function() return MAGE and { { id = 10140, name = "Conjure Water", level = 60 } } or {} end,
  spell_count = function() return MAGE and 1 or 0 end,
  channeling = function() return nil end, auras = function() return {} end,
  trade = function() return trade end,
  trade_ask = did("ask"), trade_agree = did("agree"), trade_put = did("put"), trade_accept = did("accept"),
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
local dew = { { guid = "i1", entry = 8766, count = 5, use_spell = 430, required_level = 45 } }
camp.consume(me(1, 5, dew))
expect(n("ask") == 0, "with water of its own: no asking", n("ask"))

-- Arlen's side of the trade: puts nothing, accepts once Mira has.
calls, memory = {}, {}
trade = { with = MIRA, stage = "open", they_accepted = false, we_accepted = false }
camp.hand(me(1, 5))
expect(n("accept") == 0 and n("put") == 0, "the trade open, the mage not yet accepted: wait", n("accept"))
trade.they_accepted = true
camp.hand(me(2, 5))
expect(n("accept") == 1 and n("put") == 0, "she has accepted: accept, having put nothing", n("accept") .. "/" .. n("put"))

-- Mira's side: agrees to a party member, puts two stacks Arlen can drink
-- (not the dew, not one above his level), keeps one, accepts.
MAGE = true
calls, memory = {}, {}
local water = { { guid = "w1", entry = 8079, count = 20, use_spell = 430, required_level = 55 },
                { guid = "w2", entry = 8079, count = 20, use_spell = 430, required_level = 55 },
                { guid = "w3", entry = 8078, count = 20, use_spell = 430, required_level = 45 },
                { guid = "w4", entry = 8079, count = 20, use_spell = 430, required_level = 60 },
                { guid = "d1", entry = 8766, count = 20, use_spell = 430, required_level = 45 } }
trade = { with = ARLEN, stage = "asked", they_accepted = false, we_accepted = false }
camp.hand(me(1, 8, water))
expect(n("agree") == 1, "asked by a party member: the mage agrees", n("agree"))
trade.stage = "open"
for t = 2, 12 do camp.hand(me(t, 8, water)) end
local put = {}
for _, c in ipairs(calls) do if c[1] == "put" then put[#put + 1] = c[2] end end
expect(#put == 2 and put[1] ~= "d1" and put[2] ~= "d1" and put[1] ~= "w4" and put[2] ~= "w4", "two stacks of conjured water he can drink",
       table.concat(put, " "))
expect(n("accept") == 1, "then she accepts", n("accept"))

-- No conjured water: no, and more is made.
calls, memory = {}, {}
trade = { with = ARLEN, stage = "asked", they_accepted = false, we_accepted = false }
camp.hand(me(1, 8, { dew[1] }))
expect(n("cancel") == 1 and n("agree") == 0, "none to give: the mage says no", n("cancel"))
trade = nil
camp.hand(me(2, 8, { dew[1] }))
o = me(3, 8, { dew[1] })
camp.consume(o)
expect(n("cast") == 1, "and conjures water", n("cast"))

-- A stranger, or a fight: cancelled.
calls, memory = {}, {}
trade = { with = STRANGER, stage = "asked" }
camp.hand(me(1, 8, water))
expect(n("cancel") == 1 and n("agree") == 0, "a stranger's trade is cancelled", n("cancel"))
calls, memory = {}, {}
trade = { with = ARLEN, stage = "open" }
o = me(1, 8, water) o.in_combat = true
camp.hand(o)
expect(n("cancel") == 1 and n("put") == 0, "a fight cancels the trade", n("cancel"))

-- A build without the trade calls: nothing happens, nothing breaks.
MAGE, trade = nil, nil
calls, memory = {}, {}
wb.trade, wb.trade_ask = nil, nil
camp.hand(me(1, 5))
camp.consume(me(2, 5))
expect(#calls == 0, "without the trade calls: nothing", #calls)

if bad > 0 then error("failed: " .. bad) end
