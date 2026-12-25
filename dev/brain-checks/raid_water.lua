-- Water in a raid (water.lua with memory.water_low set): whoever has fewer than
-- twenty drinks asks a mage of ours by word, gets forty by trade, tries the other
-- mage after a no; and a mage gives down to twenty of its own.
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local told, held, mage = {}, 0, false
local none = function() end
wb = setmetatable({
  item = function(e) return e == 8079 and { class = 0, use_spell = 430, required_level = 55 } or nil end,
  items = function() return { { guid = "i1", entry = 8079, count = held } } end,
  spell = function(i) if i == 430 then return { name = "Drink", auras = { 0, 85, 0 } } end
                      return { name = "Conjure Water", cost = 0, cost_percent = 0, power_type = 0, auras = {} } end,
  spellbook = function() return mage and { { id = 10140, name = "Conjure Water", level = 60 } } or {} end,
  spell_count = function() return mage and 1 or 0 end,
  is_ours = function() return true end, player_name = function(g) return g end,
  tell = function(n, t) told[#told + 1] = n .. ": " .. t end, trade_ask = none, log = none, mounted = function() return true end,
}, { __index = function() return none end })
local water = include("water")
local function look(tick, class)
  return { tick = tick, guid = "me", class = class, level = 60, map = 309, power = 4000, max_power = 4000, health = 1, max_health = 1, base_mana = 1000, money = 0,
           in_combat = false, moving = false, dead = false, ghost = false, free_slots = 20, items = {}, presses = {}, auras = {}, party = {},
           units = { { guid = "Tibbel", class = 8, is_player = true, hostile = false, distance = 5 }, { guid = "Norbel", class = 8, is_player = true, hostile = false, distance = 9 } } }
end
memory = { water_low = 20 }
held = 25 water.keep(look(1, 3))
expect(#told == 0, "with twenty-five nobody is asked", told[1])
held = 12 water.keep(look(2, 3))
expect(told[1] == "Tibbel: water ask 60 40 20", "with twelve the nearest mage is, for forty", told[1])
water.heard("tibbel", "water no fight")
for t = 3, 140 do water.keep(look(t, 3)) end
expect(told[2] == "Norbel: water ask 60 40 20", "a no: the other mage half a minute later", told[2])
told, memory, mage = {}, { water_low = 20, water_ahead = 80 }, true
held = 84 water.keep(look(1, 8))
water.heard("tibtok", "water ask 60 40")
expect(told[1] == "tibtok: water yes 40", "a mage with eighty-four gives forty", told[1])
told, held = {}, 20 water.keep(look(2, 8))
water.heard("tibtok", "water ask 60 40")
expect(told[1] == "tibtok: water no dry", "and with twenty none", told[1])
if bad > 0 then error(bad .. " wrong") end
