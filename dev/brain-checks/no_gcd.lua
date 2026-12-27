-- Icy Veins and its like cost no global cooldown: the next spell goes on the next tick, and they go in
-- the middle of another's. (Mages, 25 to 27 Dec 2026: 1.5 s lost after each of 695.)
local inc
function include(n) if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua"))() end return inc[n] end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

local SPELLS = { [172] = { "Corruption", 0, 18 }, [980] = { "Curse of Agony", 0, 24 }, [686] = { "Shadow Bolt", 2.5, 0 },
                 [702] = { "Curse of Weakness", 0, 120 }, [2974] = { "Wing Clip", 0, 10, 5 } }
-- sticks(name, guid, nth press): whether that press leaves its aura on the unit.
local SCHOOL   -- [spell name] = school, where the facts name one
local MANA, HP, HIT, OVER, ITEMS = 4000, 3000, false, 9999, {}
local FOE = 5
local GCD
local WHEN = {}
local WORN      -- function(tick) -> an effect the enemy wears then, { spell, remaining }
local CLASS = 9
local function fight(sticks, ticks, foes, cls, miss)
  inc, memory = { bars = false, ["classes/mage"] = cls }, {}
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
      return s and { name = s[1], gcd = GCD and GCD[i], cost = 10, cost_percent = 0, power_type = 0, cooldown = 0, cast_time = s[2], duration = s[3], range = s[4] or 30, school = SCHOOL and SCHOOL[s[1]] or nil, range_friend = 0,
                     range_min = 0, effects = { s[5] and 2 or 6, 0, 0 }, points = { s[5] or 10, 0, 0 }, auras = { s[3] > 0 and 3 or 0, 0, 0 }, targets = { 6, 0, 0 } } end,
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
    units[#units + 1] = { guid = g, hostile = true, dead = false, health = FOE, max_health = FOE, x = 4, y = 0, z = 0, distance = 4, bearing = 0,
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
FOE = 100000
SPELLS[12472] = { "Icy Veins", 0, 20, 0 }
SPELLS[116] = { "Frostbolt", 2.5, 0, 30, 17 }
SPELLS[2136] = { "Fire Blast", 0, 0, 20, 23 }
CLASS = 8
local yes = function() return true end
local function order(first, second)
  local did, tick = {}, 0
  local cls = { ranged = true, nuke = "Frostbolt", fight = function(c)
    tick = tick + 1
    if not did[1] then if c.cast(first, first ~= "Icy Veins" and c.enemy or nil) then did[1] = tick end
    elseif not did[2] then if c.cast(second, second ~= "Icy Veins" and c.enemy or nil) then did[2] = tick end end
    return true
  end }
  fight(yes, 20, { "foe" }, cls)
  return did[1] and did[2] and did[2] - did[1] or 99
end
local n = order("Icy Veins", "Frostbolt")
expect(n <= 2, "Icy Veins, then Frostbolt at once", n)
n = order("Fire Blast", "Icy Veins")
expect(n <= 2, "Icy Veins in the global cooldown of Fire Blast", n)
n = order("Fire Blast", "Frostbolt")
expect(n >= 5, "Frostbolt after Fire Blast: waits for the global cooldown, as before", n)
-- A client that gives it (`gcd`, seconds) is believed, whatever the name.
GCD = { [2136] = 0, [12472] = 1.5, [116] = 1.5 }
n = order("Fire Blast", "Frostbolt")
expect(n <= 2, "the client says none for the first: the next at once", n)
n = order("Icy Veins", "Frostbolt")
expect(n >= 5, "the client says it costs one, though it is on our list: waited for", n)
if bad > 0 then error(bad .. " wrong") end
