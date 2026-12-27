-- A caster before a creature whose shield reflects every spell (reflect.lua) does what it has to
-- do for itself: a mage gathers mana, a warlock taps, and what is left is counted. (Pandemonius,
-- eight fights on 26 and 27 Dec 2026: a shell of 6 seconds in every 20 to 22.)
local inc
function include(n) if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua"))() end return inc[n] end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

local SPELLS = { [172] = { "Corruption", 0, 18 }, [980] = { "Curse of Agony", 0, 24 }, [686] = { "Shadow Bolt", 2.5, 0 },
                 [702] = { "Curse of Weakness", 0, 120 }, [2974] = { "Wing Clip", 0, 10, 5 } }
-- sticks(name, guid, nth press): whether that press leaves its aura on the unit.
local SCHOOL   -- [spell name] = school, where the facts name one
local MANA, HP, HIT, OVER, ITEMS = 4000, 3000, false, 9999, {}
local WHEN = {}
local WORN      -- function(tick) -> an effect the enemy wears then, { spell, remaining }
local CLASS = 9
local function fight(sticks, ticks, foes, cls, miss)
  inc, memory = { bars = false }, {}
  WHEN = {}
  local count, presses, on, nth, said = {}, {}, {}, {}, {}
  local book = {}
  for id, s in pairs(SPELLS) do book[#book + 1] = { id = id, name = s[1], level = 60, slot = id } end
  local none = function() return nil end
  local now, target
  wb = setmetatable({
    spell_count = function() return #book end, spellbook = function() return book end,
    spell = function(i)
      if i == 32358 or i == 23000 then return { name = 'Dark Shell', cost = 0, cost_percent = 0, power_type = 0, cooldown = 0, cast_time = 0, duration = 6, range = 0, range_friend = 0, range_min = 0, effects = { 6, 6, 0 },
        points = { 749, i == 23000 and 49 or 99, 0 }, auras = { 15, 28, 0 }, targets = { 1, 1, 0 } } end
      local s = SPELLS[i]
      return s and { name = s[1], cost = 10, cost_percent = 0, power_type = 0, cooldown = 0, cast_time = s[2], duration = s[3], range = s[4] or 30, school = SCHOOL and SCHOOL[s[1]] or nil, range_friend = 0,
                     range_min = 0, effects = { 6, 0, 0 }, points = { 10, 0, 0 }, auras = { s[3] > 0 and 3 or 0, 0, 0 }, targets = { 6, 0, 0 } } end,
    cooldown = function() return 0 end, mounted = function() return false end, combo_points = function() return 0 end,
    auras = function(guid)
      local out = {}
      for id, till in pairs(on[guid] or {}) do if now < till then out[#out + 1] = { spell = id, harmful = true, mine = true } end end
      local w = WORN and guid ~= 'me' and WORN(now)
      if w then out[#out + 1] = { spell = w[1], remaining = w[2], stacks = 1 } end
      return out
    end,
    pet = function() return nil end, item = function() return nil end, sight = function() return true end,
    log = function(t) said[#said + 1] = t end,
    cast = function(i)
      local name, g = SPELLS[i][1], target
      WHEN[#WHEN + 1] = { now, name }
      local k = name .. " " .. g
      count[k] = (count[k] or 0) + 1
      presses = { { id = #said + now, spell = i, stage = "launched", miss = miss and miss(name, g, count[k]) or nil } }
      if SPELLS[i][3] > 0 and sticks(name, g, count[k]) then on[g] = on[g] or {} on[g][i] = now + SPELLS[i][3] * 4 end
      return now
    end,
  }, { __index = function() return none end })
  local class = include("class")
  local units = {}
  for _, g in ipairs(foes) do
    units[#units + 1] = { guid = g, hostile = true, dead = false, health = 100000, max_health = 100000, x = 4, y = 0, z = 0, distance = 4, bearing = 0,
                          moving = false, targeting_me = HIT, target = HIT and "me" or nil, is_player = false, level = 30 }
  end
  for tick = 100, 100 + ticks do
    now, target = tick, units[1].guid
    local o = { guid = "me", class = CLASS, tick = tick, time = tick / 4, level = 30, health = HP, max_health = 3000, power = MANA, max_power = 4000,
                power_type = 0, base_mana = 1000, moving = false, move_remaining = 0, x = 0, y = 0, z = 0, in_combat = tick > 100 and tick < OVER, map = 90,
                units = units, items = ITEMS, auras = {}, presses = presses, party = {}, bar = {} }
    presses = {}
    class.fight(o, units[1])
  end
  return count, said
end

for id, s in pairs({ [12051] = { "Evocation", 0, 0 }, [116] = { "Frostbolt", 2.5, 0 }, [1454] = { "Life Tap", 0, 0 }, [5019] = { "Shoot", 0, 0 } }) do SPELLS[id] = s end
SCHOOL = { ["Corruption"] = 32, ["Curse of Agony"] = 32, ["Shadow Bolt"] = 32, ["Curse of Weakness"] = 32, ["Wing Clip"] = 1, ["Evocation"] = 64, ["Frostbolt"] = 16, ["Life Tap"] = 32, ["Shoot"] = 1 }
local function shell(tick)
  local s = (tick / 4 - 25) % 21
  if tick / 4 >= 41 and s < 6 then return { 32358, 6 - s } end
end
WORN = shell
-- Presses of `name` with the shell up, and all of them.
local function presses(name)
  local up, all = 0, 0
  for _, w in ipairs(WHEN) do if w[2] == name then all = all + 1 if shell(w[1]) then up = up + 1 end end end
  return up, all
end
local yes = function() return true end
CLASS, MANA = 8, 1200
fight(yes, 200, { "pandemonius" })
local up, all = presses("Evocation")
expect(up > 0 and up == all, "a mage at three tenths of her mana: Evocation, in the shell only", up .. "/" .. all)
MANA = 2000
fight(yes, 200, { "pandemonius" })
expect(select(2, presses("Evocation")) == 0, "at half: none", select(2, presses("Evocation")))
MANA, HIT = 1200, true
fight(yes, 200, { "pandemonius" })
expect(select(2, presses("Evocation")) == 0, "beaten on: none", select(2, presses("Evocation")))
HIT, MANA, OVER = false, 4000, 280
local n, said = fight(yes, 200, { "pandemonius" })
expect(#said == 1 and string.find(said[1], "with nothing to press, 0 presses", 1, true), "full of mana: the seconds stood are told after the fight, once", table.concat(said, " | "))
OVER = 9999
CLASS, MANA = 9, 2000
fight(yes, 200, { "pandemonius" })
up, all = presses("Life Tap")
expect(up > 0 and up == all, "a warlock at half her mana: Life Tap, in the shell only", up .. "/" .. all)
HIT, HP = true, 2100
fight(yes, 200, { "pandemonius" })
expect(select(2, presses("Life Tap")) == 0, "beaten on, at seven tenths of her health: none", select(2, presses("Life Tap")))
HIT, HP = false, 3000
-- The wand is a spell too.
ITEMS = { { worn = true, slot = 17, inventory_type = 26, entry = 1 } }
CLASS, MANA, HIT = 8, 200, true
fight(yes, 200, { "pandemonius" })
up, all = presses("Shoot")
expect(up == 0 and all > 0, "out of mana: the wand between the shells, never into one", up .. "/" .. all)
WORN = nil
CLASS, MANA, HIT = 9, 2000, false
n, said = fight(yes, 200, { "boar" })
expect(select(2, presses("Life Tap")) == 0 and #said == 0, "no shield: nothing of it", select(2, presses("Life Tap")))
if bad > 0 then error(bad .. " wrong") end
