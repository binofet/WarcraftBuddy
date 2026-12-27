-- An effect that reflects, worn by a creature for a while (Pandemonius's Dark Shell, 6 seconds
-- every 21): nothing cast into it, and everything again as soon as it is off. (dg5a-tombs-pk4,
-- 27 Dec 2026, 03:30: after the second one mage and warlock cast nothing more at him.)
local inc
function include(n) if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua"))() end return inc[n] end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

local SPELLS = { [172] = { "Corruption", 0, 18 }, [980] = { "Curse of Agony", 0, 24 }, [686] = { "Shadow Bolt", 2.5, 0 },
                 [702] = { "Curse of Weakness", 0, 120 }, [2974] = { "Wing Clip", 0, 10, 5 } }
-- sticks(name, guid, nth press): whether that press leaves its aura on the unit.
local SCHOOL   -- [spell name] = school, where the facts name one
local WHEN = {}
local WORN      -- function(tick) -> an effect the enemy wears then, { spell, remaining }
local CLASS = 9
local function fight(sticks, ticks, foes, cls, miss)
  inc, memory = { bars = false, ["classes/warlock"] = cls, ["classes/warrior"] = cls }, {}
  WHEN = {}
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
                          moving = false, targeting_me = false, is_player = false, level = 30 }
  end
  for tick = 100, 100 + ticks do
    now, target = tick, units[1].guid
    local o = { guid = "me", class = CLASS, tick = tick, time = tick / 4, level = 30, health = 3000, max_health = 3000, power = 4000, max_power = 4000,
                power_type = 0, base_mana = 1000, moving = false, move_remaining = 0, x = 0, y = 0, z = 0, in_combat = tick > 100, map = 90,
                units = units, items = {}, auras = {}, presses = presses, party = {}, bar = {} }
    presses = {}
    class.fight(o, units[1])
  end
  return count, said
end

SCHOOL = { ["Corruption"] = 32, ["Curse of Agony"] = 32, ["Shadow Bolt"] = 32, ["Curse of Weakness"] = 32, ["Wing Clip"] = 1 }
local bolt = { ranged = true, nuke = "Shadow Bolt", fight = function(c) return c.cast("Shadow Bolt", c.enemy) end }
local function shell(id) return function(tick)
  local s = (tick / 4 - 25) % 21
  if tick / 4 >= 41 - 0 and s >= 0 and s < 6 then return { id or 32358, 6 - s } end
end end
local function up(tick) return WORN(tick) ~= nil end
local function tally()
  local inside, after = 0, 0
  for _, w in ipairs(WHEN) do if up(w[1]) then inside = inside + 1 elseif w[1] > 300 then after = after + 1 end end
  return inside, after
end
WORN = shell()
local reflect = function() return nil end
local n, said = fight(reflect, 480, { "pandemonius" }, bolt)
local inside, after = tally()
for _, w in ipairs(WHEN) do local a = WORN(w[1]) if a and a[2] > 2.5 then inside = inside + 100 end end
expect(inside < 100 and after > 10 and #said == 0, "nothing that would land in it, and on with it between", inside .. " in it, " .. after .. " later")
-- One got into it all the same (begun before it came up): said reflected.
local k = 0
n, said = fight(reflect, 480, { "pandemonius" }, bolt, function() k = k + 1 return (k == 6 or k == 14 or k == 20) and "reflect" or nil end)
inside, after = tally()
expect(after > 10 and #said == 0, "reflected three times, the shell off again by then: never for the rest of the fight", after .. " later; " .. table.concat(said, " | "))
-- Half a chance only: cast into, and after a reflection held back while it is up.
WORN = shell(23000)
n = fight(reflect, 480, { "pandemonius" }, bolt)
expect(tally() > 6, "one that reflects half of them: cast into it", tally())
local into = {}
n, said = fight(reflect, 480, { "pandemonius" }, bolt, function() local w = WORN(WHEN[#WHEN][1]) local on = w and w[2] > 2.5 if on then into[#into + 1] = WHEN[#WHEN][1] end return on and "reflect" or nil end)
inside, after = tally()
expect(after > 10 and #said == 0 and #into == 1, "and once it has: not again whenever it is up, on when it is off", #into .. " into it, " .. after .. " later")
-- A warrior's blows are not spells.
WORN, CLASS = shell(), 1
n = fight(reflect, 480, { "pandemonius" }, { fight = function(c) return c.cast("Wing Clip", c.enemy) end })
expect(tally() > 6, "blows go on into it", tally())
CLASS = 9
-- One made that way: as before.
WORN = nil
n, said = fight(reflect, 480, { "nullifier" }, bolt, function() return "reflect" end)
expect(n["Shadow Bolt nullifier"] == 2 and #said == 1, "no such effect to be seen: once more after twelve seconds, then never", n["Shadow Bolt nullifier"])
if bad > 0 then error(bad .. " wrong") end
