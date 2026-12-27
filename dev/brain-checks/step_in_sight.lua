-- A step away from the target (class.lua, c.back_off): not to where we no longer see it, and a mage
-- in a party none at all from a creature that casts. (Oultok at Shaffar, 27 Dec 2026, 04:52:26.)
local inc
function include(n) if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua"))() end return inc[n] end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

local SPELLS = { [172] = { "Corruption", 0, 18 }, [980] = { "Curse of Agony", 0, 24 }, [686] = { "Shadow Bolt", 2.5, 0 },
                 [702] = { "Curse of Weakness", 0, 120 }, [2974] = { "Wing Clip", 0, 10, 5 } }
-- sticks(name, guid, nth press): whether that press leaves its aura on the unit.
local SCHOOL   -- [spell name] = school, where the facts name one
local MANA, HP, HIT, OVER, ITEMS = 4000, 3000, false, 9999, {}
local FOE = 100000
local MANA, PARTY, HIDDEN, STEP = 0, {}, nil, nil
local WHEN = {}
local WORN      -- function(tick) -> an effect the enemy wears then, { spell, remaining }
local CLASS = 9
local function fight(sticks, ticks, foes, cls, miss)
  inc, memory = { bars = false, ["classes/mage"] = cls, ["classes/hunter"] = cls }, {}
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
    pet = function() return nil end, item = function() return nil end, sight = function(x, y, z, ex) if not ex then return true end return not HIDDEN or not HIDDEN(x, y) end, move_to = function(x, y) STEP = STEP or { x, y } return true end,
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
                          moving = false, power_type = 0, max_power = MANA, power = MANA, targeting_me = HIT, target = HIT and "me" or nil, is_player = false, level = 30 }
  end
  for tick = 100, 100 + ticks do
    now, target = tick, units[1].guid
    local o = { guid = "me", class = CLASS, tick = tick, time = tick / 4, level = 30, health = HP, max_health = 3000, power = MANA, max_power = 4000,
                power_type = 0, base_mana = 1000, moving = false, move_remaining = 0, x = 0, y = 0, z = 0, in_combat = tick > 100 and tick < OVER, map = 90,
                units = units, items = ITEMS, auras = {}, presses = presses, party = PARTY, bar = {} }
    presses = {}
    class.fight(o, units[1])
  end
  return count, said
end

for id, s in pairs({ [12051] = { "Evocation", 0, 0 }, [116] = { "Frostbolt", 2.5, 0 }, [1454] = { "Life Tap", 0, 0 }, [5019] = { "Shoot", 0, 0 } }) do SPELLS[id] = s end
SPELLS[116] = { "Frostbolt", 2.5, 0, 30, 17 }
CLASS = 8
local yes = function() return true end
local function step(flee)
  STEP = nil
  local cls = { ranged = true, nuke = "Frostbolt", fight = function(c) c.back_off(15, flee) return true end }
  fight(yes, 3, { "foe" }, cls)
  return STEP
end
local pal = { { name = "Tank", guid = "t" } }
local s = step()
expect(s and s[1] < -5 and math.abs(s[2]) < 1, "in sight: straight away", s and s[1] .. " " .. s[2])
HIDDEN = function(x, y) return math.abs(y) < 5 end
s = step()
expect(s and math.abs(s[2]) > 5, "straight away is out of sight: aside", s and s[1] .. " " .. s[2])
HIDDEN = function() return true end
expect(not step(), "no place in sight: no step", STEP and STEP[1])
expect(step(true), "a getaway: all the same", "none")
HIDDEN, MANA, PARTY = nil, 2790, pal
expect(not step(), "a mage in a party, from one that casts: no step", STEP and STEP[1])
expect(step(true), "but a getaway", "none")
PARTY = {}
expect(step(), "alone, from one that casts: a step, as before", "none")
MANA, PARTY = 0, pal
expect(step(), "in a party, from one without mana: a step, as before", "none")
MANA, CLASS = 2790, 3
expect(step(), "a hunter in a party, from one that casts: a step, to shoot at all", "none")
if bad > 0 then error(bad .. " wrong") end
