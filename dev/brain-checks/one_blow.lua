-- A mage kills with an instant what one instant kills: a totem of 5 health is not worth a
-- Frostbolt of 2.5 seconds. (Mennu's Earthgrab Totem, dg5a-slave-pk4, 26 Dec 2026.)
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
SPELLS[2136] = { "Fire Blast", 0, 0, 20, 23 }
SPELLS[116] = { "Frostbolt", 2.5, 0, 30, 17 }
CLASS = 8
local yes = function() return true end
fight(yes, 12, { "totem" })
expect(WHEN[1] and WHEN[1][2] == "Fire Blast", "a totem of 5 health: Fire Blast first", WHEN[1] and WHEN[1][2])
FOE = 5000
fight(yes, 12, { "boss" })
expect(WHEN[1] and WHEN[1][2] == "Frostbolt", "one of 5,000: Frostbolt first", WHEN[1] and WHEN[1][2])
FOE = 24
fight(yes, 12, { "imp" })
expect(WHEN[1] and WHEN[1][2] == "Frostbolt", "a point more than it is certain to do: Frostbolt", WHEN[1] and WHEN[1][2])
SPELLS[2136], FOE = nil, 5
SPELLS[30455] = { "Ice Lance", 0, 0, 30, 160 }
fight(yes, 12, { "totem" })
expect(WHEN[1] and WHEN[1][2] == "Ice Lance", "no Fire Blast: Ice Lance", WHEN[1] and WHEN[1][2])
if bad > 0 then error(bad .. " wrong") end
