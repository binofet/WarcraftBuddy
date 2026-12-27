-- A cast whose target died, or that was broken off, says nothing about the spell: it goes at
-- the next enemy as soon as the global cooldown lets it. (dg5a-tombs-pk4, 27 Dec 2026, 03:27:02:
-- Frostbolt refused with 12, its target dead; the next one began 4.2 s later.)
local inc
function include(n) if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua"))() end return inc[n] end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

local SPELLS = { [172] = { "Corruption", 0, 18 }, [980] = { "Curse of Agony", 0, 24 }, [686] = { "Shadow Bolt", 2.5, 0 },
                 [702] = { "Curse of Weakness", 0, 120 }, [2974] = { "Wing Clip", 0, 10, 5 } }
-- sticks(name, guid, nth press): whether that press leaves its aura on the unit.
local SCHOOL   -- [spell name] = school, where the facts name one
local REFUSE, DEAD = nil, {}
local WHEN = {}
local WORN      -- function(tick) -> an effect the enemy wears then, { spell, remaining }
local CLASS = 9
local function fight(sticks, ticks, foes, cls, miss)
  inc, memory = { bars = false, ["classes/warlock"] = cls, ["classes/warrior"] = cls }, {}
  WHEN, DEAD = {}, {}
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
    pet = function() return nil end, item = function() return nil end, sight = function() return true end,
    log = function(t) said[#said + 1] = t end,
    cast = function(i)
      local name, g = SPELLS[i][1], target
      WHEN[#WHEN + 1] = { now, name, g }
      local k = name .. " " .. g
      count[k] = (count[k] or 0) + 1
      presses = { { id = now, spell = i, stage = "launched" } }
      if REFUSE and REFUSE.name == name and count[k] == REFUSE.nth then
        presses[1].stage, presses[1].reason, presses[1].interrupted = "failed", REFUSE.reason, true
        if REFUSE.dies then DEAD[g] = true end
      end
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
    now = tick
    for i = #units, 1, -1 do if DEAD[units[i].guid] then units[i].dead, units[i].health = true, 0 end end
    local foe = units[1].dead and units[2] or units[1]
    target = foe.guid
    local o = { guid = "me", class = CLASS, tick = tick, time = tick / 4, level = 30, health = 3000, max_health = 3000, power = 4000, max_power = 4000,
                power_type = 0, base_mana = 1000, moving = false, move_remaining = 0, x = 0, y = 0, z = 0, in_combat = tick > 100, map = 90,
                units = units, items = {}, auras = {}, presses = presses, party = {}, bar = {} }
    presses = {}
    class.fight(o, foe)
  end
  return count, said
end

SCHOOL = { ["Shadow Bolt"] = 32 }
local bolt = { ranged = true, nuke = "Shadow Bolt", fight = function(c) return c.cast("Shadow Bolt", c.enemy) end }
-- Ticks from the refused press to the next one, and whom that is at.
local function next_after(refuse)
  REFUSE = refuse
  fight(function() return true end, 200, { "first", "second" }, bolt)
  local n = 0
  for i, w in ipairs(WHEN) do
    if w[3] == "first" then n = n + 1 end
    if w[3] == "first" and n == refuse.nth then return WHEN[i + 1] and WHEN[i + 1][1] - w[1] or 999, WHEN[i + 1] and WHEN[i + 1][3] end
  end
  return 998
end
local gap, on = next_after({ name = "Shadow Bolt", nth = 2, reason = 12, dies = true })
expect(gap <= 8 and on == "second", "its target died in the cast: at the next one at once", gap .. " ticks, " .. tostring(on))
gap, on = next_after({ name = "Shadow Bolt", nth = 2, reason = 40 })
expect(gap <= 8 and on == "first", "broken off: again at once", gap .. " ticks, " .. tostring(on))
gap = next_after({ name = "Shadow Bolt", nth = 2, reason = 12 })
expect(gap >= 16, "refused as a target though it lives: held back as before", gap)
gap = next_after({ name = "Shadow Bolt", nth = 2, reason = 61 })
expect(gap >= 16, "refused for another reason: held back as before", gap)
if bad > 0 then error(bad .. " wrong") end
