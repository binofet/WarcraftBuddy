-- An effect gone from a target before its time twice (missed, resisted,
-- dispelled, immune) is not pressed on it again in this fight. (Gnomeregan,
-- 24 Dec: a warlock pressed Curse of Agony 11 times and Corruption 8 times on
-- one Arcane Nullifier X-21, which was never under them for long.)
local inc
function include(n) if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua"))() end return inc[n] end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

local SPELLS = { [172] = { "Corruption", 0, 18 }, [980] = { "Curse of Agony", 0, 24 }, [686] = { "Shadow Bolt", 2.5, 0 },
                 [702] = { "Curse of Weakness", 0, 120 }, [2974] = { "Wing Clip", 0, 10, 5 } }
-- sticks(name, guid, nth press): whether that press leaves its aura on the unit.
local SCHOOL   -- [spell name] = school, where the facts name one
local function fight(sticks, ticks, foes, cls, miss)
  inc, memory = { bars = false, ["classes/warlock"] = cls }, {}
  local count, presses, on, nth, said = {}, {}, {}, {}, {}
  local book = {}
  for id, s in pairs(SPELLS) do book[#book + 1] = { id = id, name = s[1], level = 60 } end
  local none = function() return nil end
  local now, target
  wb = setmetatable({
    spell_count = function() return #book end, spellbook = function() return book end,
    spell = function(i)
      local s = SPELLS[i]
      return s and { name = s[1], cost = 10, cost_percent = 0, power_type = 0, cooldown = 0, cast_time = s[2], duration = s[3], range = s[4] or 30, school = SCHOOL and SCHOOL[s[1]] or nil, range_friend = 0,
                     range_min = 0, effects = { 6, 0, 0 }, points = { 10, 0, 0 }, auras = { s[3] > 0 and 3 or 0, 0, 0 }, targets = { 6, 0, 0 } } end,
    cooldown = function() return 0 end, mounted = function() return false end, combo_points = function() return 0 end,
    auras = function(guid)
      local out = {}
      for id, till in pairs(on[guid] or {}) do if now < till then out[#out + 1] = { spell = id, harmful = true, mine = true } end end
      return out
    end,
    pet = function() return nil end, item = function() return nil end, sight = function() return true end,
    log = function(t) said[#said + 1] = t end,
    cast = function(i)
      local name, g = SPELLS[i][1], target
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
                          moving = false, targeting_me = false, is_player = false, level = 30 }
  end
  for tick = 100, 100 + ticks do
    now, target = tick, units[1].guid
    local o = { guid = "me", class = 9, tick = tick, time = tick / 4, level = 30, health = 3000, max_health = 3000, power = 4000, max_power = 4000,
                power_type = 0, base_mana = 1000, moving = false, move_remaining = 0, x = 0, y = 0, z = 0, in_combat = tick > 100, map = 90,
                units = units, items = {}, auras = {}, presses = presses, party = {}, bar = {} }
    presses = {}
    class.fight(o, units[1])
  end
  return count, said
end

-- Two minutes on one that shakes everything off: each effect twice, then none.
local n, said = fight(function() return false end, 480, { "nullifier" })
expect(n["Curse of Agony nullifier"] == 2, "never stays on it: Curse of Agony twice, no more", n["Curse of Agony nullifier"])
expect(n["Corruption nullifier"] == 2, "Corruption twice, no more", n["Corruption nullifier"])
expect((n["Shadow Bolt nullifier"] or 0) > 10, "and Shadow Bolt goes on at it", n["Shadow Bolt nullifier"])
expect(#said == 2, "said once for each", #said)
-- One that takes them: kept up as before, pressed again when each has run its time.
n = fight(function() return true end, 480, { "gnome" })
expect(n["Corruption gnome"] >= 6 and n["Curse of Agony gnome"] >= 5, "one that keeps them: renewed each time they run out", tostring(n["Corruption gnome"]) .. "/" .. tostring(n["Curse of Agony gnome"]))
-- One miss, then it lands: still kept up for the rest of the fight.
n = fight(function(_, _, k) return k ~= 1 end, 480, { "gnome" })
expect(n["Corruption gnome"] >= 6, "one miss is not held against it", n["Corruption gnome"])
-- Pressed straight through c.cast (a curse a class file lays itself): the same count.
local direct = { ranged = true, nuke = "Shadow Bolt", fight = function(c)
  local e = c.enemy
  return (not c.aura(e, "Curse of Weakness", true) and c.cast("Curse of Weakness", e)) or c.cast("Shadow Bolt", e)
end }
n = fight(function() return false end, 480, { "nullifier" }, direct)
expect(n["Curse of Weakness nullifier"] == 2, "a curse pressed through c.cast: twice, no more", n["Curse of Weakness nullifier"])
-- A strike in arm's reach is dodged and parried every day: never counted.
local clip = { fight = function(c) return c.dot("Wing Clip", c.enemy) end }
n = fight(function() return false end, 480, { "boar" }, clip)
expect((n["Wing Clip boar"] or 0) > 10, "Wing Clip dodged over and over: still pressed", n["Wing Clip boar"])
-- The server names what became of a press (press.miss). Immune or reflected:
-- off that target at once for twelve seconds (it may be a bubble that passes);
-- again after that, and it is left for the fight.
SCHOOL = { ["Corruption"] = 32, ["Curse of Agony"] = 32, ["Shadow Bolt"] = 32, ["Curse of Weakness"] = 32, ["Immolate"] = 4 }
SPELLS[348] = { "Immolate", 2, 15 }
local fire = { ranged = true, nuke = "Shadow Bolt", fight = function(c)
  local e = c.enemy
  return c.dot("Immolate", e) or c.cast("Shadow Bolt", e)
end }
local function only_fire(name) return name == "Immolate" end
n, said = fight(only_fire, 480, { "nullifier" }, fire, function(name) return name == "Shadow Bolt" and "immune" or nil end)
expect(n["Shadow Bolt nullifier"] == 2, "immune to Shadow Bolt for good: once, once more after twelve seconds, then never", n["Shadow Bolt nullifier"])
expect((n["Immolate nullifier"] or 0) >= 5 and #said == 1, "Immolate goes on; said once", tostring(n["Immolate nullifier"]) .. "/" .. #said)
-- A bubble: immune for the first ten seconds only. Pressed again after twelve, and from then on.
local t0
n = fight(only_fire, 480, { "paladin" }, fire, function(_, _, k) return k == 1 and "immune" or nil end)
expect((n["Shadow Bolt paladin"] or 0) > 10, "a shield that passes: Shadow Bolt back after twelve seconds", n["Shadow Bolt paladin"])
-- Reflected: nothing of that school on it; another school goes on.
local both = { ranged = true, nuke = "Shadow Bolt", fight = function(c)
  local e = c.enemy
  return c.dot("Corruption", e) or c.dot("Immolate", e) or c.cast("Shadow Bolt", e)
end }
n = fight(only_fire, 480, { "nullifier" }, both, function(name) return name ~= "Immolate" and "reflect" or nil end)
local shadow = (n["Corruption nullifier"] or 0) + (n["Shadow Bolt nullifier"] or 0)
expect(shadow == 2, "shadow reflected: one shadow spell, one more after twelve seconds, then none", shadow)
expect((n["Immolate nullifier"] or 0) >= 5, "fire goes on", n["Immolate nullifier"])
-- No school in the facts (a client not yet restarted): the reflected spell alone.
SCHOOL = nil
n = fight(only_fire, 480, { "nullifier" }, both, function(name) return name == "Corruption" and "reflect" or nil end)
expect(n["Corruption nullifier"] == 2 and (n["Shadow Bolt nullifier"] or 0) > 10, "no school known: the reflected spell alone is left", tostring(n["Corruption nullifier"]) .. "/" .. tostring(n["Shadow Bolt nullifier"]))
-- An evade is never held against the target.
n = fight(only_fire, 480, { "boar" }, fire, function(name, _, k) return name == "Shadow Bolt" and k <= 3 and "evade" or nil end)
expect((n["Shadow Bolt boar"] or 0) > 10, "evaded three times: still pressed", n["Shadow Bolt boar"])
if bad > 0 then error(bad .. " wrong") end
