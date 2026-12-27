-- Where the way ends short of a big one, its girth is reckoned in: a bolt of thirty yards goes to
-- 35.7 at a reach of 4.2. (Ghaz'an, dg5a-ubog-pk5, 26 Dec 2026: three shooters stood 34.3 and 34.9
-- yards off for a minute and a half and asked for the way each tick.)
local inc
function include(n) if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua"))() end return inc[n] end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

local SPELLS = { [172] = { "Corruption", 0, 18 }, [980] = { "Curse of Agony", 0, 24 }, [686] = { "Shadow Bolt", 2.5, 0 },
                 [702] = { "Curse of Weakness", 0, 120 }, [2974] = { "Wing Clip", 0, 10, 5 } }
-- sticks(name, guid, nth press): whether that press leaves its aura on the unit.
local SCHOOL   -- [spell name] = school, where the facts name one
local FAR, MOVES, X, ON, asks = 34.3, nil, nil, nil, 0
local WHEN = {}
local WORN      -- function(tick) -> an effect the enemy wears then, { spell, remaining }
local CLASS = 9
local function fight(sticks, ticks, foes, cls, miss)
  inc, memory = { bars = false, ["classes/warlock"] = cls, ["classes/warrior"] = cls }, {}
  WHEN, asks = {}, 0
  local count, presses, on, nth, said = {}, {}, {}, {}, {}
  local book = {}
  for id, s in pairs(SPELLS) do book[#book + 1] = { id = id, name = s[1], level = 60 } end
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
    pet = function() return nil end, approach = function() asks = asks + 1 return true end, item = function() return nil end, sight = function() return true end,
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
    units[#units + 1] = { guid = g, hostile = true, dead = false, health = 100000, max_health = 100000, x = FAR, y = 0, z = 0, distance = FAR, reach = 4.2, bearing = 0,
                          moving = false, targeting_me = false, is_player = false, level = 30 }
  end
  for tick = 100, 100 + ticks do
    now, target = tick, units[1].guid
    local o = { guid = "me", class = CLASS, tick = tick, time = tick / 4, level = 30, health = 3000, max_health = 3000, power = 4000, max_power = 4000,
                power_type = 0, base_mana = 1000, moving = MOVES and MOVES(tick, asks) or false, move_remaining = 0, x = X or 0, y = 0, z = 0, in_combat = tick > 100, map = 90,
                units = units, items = {}, auras = {}, presses = presses, party = {}, bar = {} }
    presses = {}
    if ON then ON(tick, o, units[1]) end
    class.fight(o, units[1])
  end
  return count, said
end

SCHOOL = { ["Shadow Bolt"] = 32 }
local bolt = { ranged = true, nuke = "Shadow Bolt", fight = function(c) return c.cast("Shadow Bolt", c.enemy) end }
local yes = function() return true end
local n = fight(yes, 200, { "ghazan" }, bolt)
expect((n["Shadow Bolt ghazan"] or 0) >= 10 and WHEN[1][1] <= 108, "no way nearer: cast from there, within two seconds", tostring(n["Shadow Bolt ghazan"]) .. " " .. tostring(WHEN[1] and WHEN[1][1]))
expect(asks < 10, "and the way not asked for any more", asks)
FAR = 37
n = fight(yes, 200, { "ghazan" }, bolt)
expect(not n["Shadow Bolt ghazan"] and asks > 20, "beyond even that: no cast, still asking", tostring(n["Shadow Bolt ghazan"]) .. " " .. asks)
-- The way goes on: walked, not cast from the far edge.
FAR = 34.3
MOVES = function(tick) return tick > 101 end
n = fight(yes, 40, { "ghazan" }, bolt)
expect(not n["Shadow Bolt ghazan"], "walking there: no cast on the way", n["Shadow Bolt ghazan"])
-- Moved on from where the way ended: it is asked for anew.
MOVES = nil
local before
ON = function(tick, o) if tick >= 150 then o.x = 3 before = before or asks end end
FAR = 34.3
fight(yes, 60, { "ghazan" }, bolt)
expect(before and asks > before, "from another place: the way is asked for again", asks)
if bad > 0 then error(bad .. " wrong") end
