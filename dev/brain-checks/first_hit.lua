-- A player three or more levels above us, on us: each melee class presses
-- what buys time at the first blow, not once a slow has landed (Tirion, 23
-- Dec: players killed some residents in a median 17 s, before any slow).
-- A player of our own level gets the usual rotation.
local inc
function include(n) if inc[n] == nil then inc[n] = assert(loadfile(BRAINS.."/"..n..".lua"))() end return inc[n] end
local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

local STUN = 9001
local AURAS = { [STUN] = { "Hammer of Justice", 12 } }
local NAMES = { [1] = "warrior", [2] = "paladin", [3] = "hunter", [4] = "rogue" }

-- spells: { name = { range, range_min } }; how: hp, level (the foe's), dist, fclass, combo, on_it, power, ranged
local function hit(class_id, spells, how)
  inc, memory = { bars = false }, {}
  local names, book, pressed = {}, {}, {}
  local id = 100
  for name in pairs(spells) do id = id + 1; names[id] = name; book[#book + 1] = { id = id, name = name, level = 10 } end
  local none = function() return nil end
  local auras = { foe = how.on_it or {} }
  wb = setmetatable({
    spell_count = function() return #book end, spellbook = function() return book end,
    spell = function(i)
      local a = AURAS[i]
      if a then return { name = a[1], cost = 0, cost_percent = 0, power_type = 0, cooldown = 0, cast_time = 0, range = 30, range_friend = 30, range_min = 0,
                         effects = { 6, 0, 0 }, points = { 0, 0, 0 }, auras = { a[2], 0, 0 }, targets = { 0, 0, 0 } } end
      local f = names[i] and spells[names[i]]
      return f and { name = names[i], cost = 0, cost_percent = 0, power_type = 0, cooldown = 0, cast_time = f[3] or 0, range = f[1], range_friend = f[1],
                     range_min = f[2] or 0, effects = { 0, 0, 0 }, points = { 0, 0, 0 }, auras = { 0, 0, 0 }, targets = { 0, 0, 0 } } end,
    cooldown = function() return 0 end, mounted = function() return false end, combo_points = function() return how.combo or 0 end,
    auras = function(guid)
      local out = {}
      for _, s in ipairs(auras[guid] or {}) do out[#out + 1] = { spell = s, harmful = true } end
      return out
    end,
    pet = function() return nil end, item = function() return nil end,
    cast = function(i) pressed[#pressed + 1] = names[i] return #pressed end }, { __index = function() return none end })
  local class = include("class")
  local d = how.dist or 3
  local foe = { guid = "foe", hostile = true, dead = false, health = 1000, max_health = 1000, x = -d, y = 0, z = 0, distance = d, bearing = 0,
                moving = false, targeting_me = true, target = "me", is_player = true, class = how.fclass or 1, level = how.level or 35, swinging = true }
  local o = { guid = "me", class = class_id, tick = 100, time = 25, level = 30, health = math.floor((how.hp or 0.9) * 1000), max_health = 1000,
              power = how.power or 100, max_power = class_id == 1 and 1000 or 100, moving = false, move_remaining = 0,
              power_type = class_id == 4 and 3 or class_id == 1 and 1 or 0, base_mana = 500, x = 0, y = 0, z = 0, in_combat = true,
              units = { foe }, items = {}, auras = {}, presses = {}, party = {}, attack_target = "foe", attacking = true, bar = {} }
  class.fight(o, foe)
  return table.concat(pressed, ",")
end

local p
-- Warrior: its legs at the first blow; a player of our level gets the rotation.
local WAR = { ["Hamstring"] = { 5 }, ["Retaliation"] = { 0 }, ["Intimidating Shout"] = { 10 }, ["Heroic Strike"] = { 5 } }
p = hit(1, WAR, { power = 300 })
expect(p == "Hamstring", "warrior, a player five above, first blow: Hamstring", p)
p = hit(1, WAR, { power = 300, on_it = { STUN } })
expect(p == "Retaliation", "warrior, it already held: Retaliation", p)
p = hit(1, { ["Retaliation"] = { 0 }, ["Intimidating Shout"] = { 10 } }, { power = 300, level = 30 })
expect(p ~= "Retaliation", "warrior, a player of our level: no Retaliation at 90%", p)

-- Paladin: Hammer of Justice at the first blow, Holy Light inside the stun.
local PAL = { ["Hammer of Justice"] = { 10 }, ["Holy Light"] = { 40, 0, 2.5 }, ["Judgement of Light"] = { 10 } }
p = hit(2, PAL, {})
expect(p == "Hammer of Justice", "paladin, a player five above, first blow: Hammer of Justice", p)
p = hit(2, PAL, { hp = 0.6, on_it = { STUN } })
expect(p == "Holy Light", "paladin, it stunned, at 60%: Holy Light on ourselves", p)
p = hit(2, PAL, { level = 31 })
expect(p == "Judgement of Light", "paladin, a player one above at 90%: the rotation", p)

-- Rogue: Evasion against a melee player, then a stun with any points, Blind before half.
local ROG = { ["Evasion"] = { 0 }, ["Kidney Shot"] = { 5 }, ["Blind"] = { 10 }, ["Sinister Strike"] = { 5 } }
p = hit(4, ROG, { power = 60 })
expect(p == "Evasion", "rogue, a warrior five above, first blow: Evasion", p)
p = hit(4, { ["Kidney Shot"] = { 5 }, ["Sinister Strike"] = { 5 } }, { combo = 1, power = 60 })
expect(p == "Kidney Shot", "rogue, one point on it: Kidney Shot", p)
p = hit(4, { ["Blind"] = { 10 }, ["Sinister Strike"] = { 5 } }, { hp = 0.55, power = 60 })
expect(p == "Blind", "rogue, at 55%: Blind", p)
p = hit(4, { ["Kidney Shot"] = { 5 }, ["Sinister Strike"] = { 5 } }, { combo = 1, power = 60, level = 30 })
expect(p == "Sinister Strike", "rogue, a player of our level, one point: no Kidney Shot yet", p)

-- Hunter, at range: Deterrence before half health.
local HUN = { ["Deterrence"] = { 0 }, ["Arcane Shot"] = { 35 } }
p = hit(3, HUN, { hp = 0.45, dist = 20 })
expect(p == "Deterrence", "hunter, a player five above, at 45%: Deterrence", p)
p = hit(3, HUN, { hp = 0.45, dist = 20, level = 30 })
expect(p ~= "Deterrence", "hunter, a player of our level at 45%: not yet", p)

if bad > 0 then error(bad .. " wrong") end
