-- The tank stops a cast that hurts, with whatever of its own stops one. A warrior's class
-- file presses no stop for one who tanks, and the party's own (stop_caller) looks at calls, mends
-- and mana burns only. (Nexus-Prince Shaffar, Ouldan's five, 2026-12-27 00:07:10 to
-- 00:08:07, their recording: of 35,284 damage to the five 26,589 came from casts of
-- one second, his Frostbolt and Fireball and the Beacons' Arcane Bolt, 28 of them;
-- the mage's Counterspell was pressed twice, Shield Bash never; the healer dry
-- after 32 seconds.) A Shield Bash costs 10 rage and no global cooldown.
local camp = include("camp")
local M = {}

local HURTS = {}   -- by spell: does damage (effect 2) or goes on doing it (aura 3)
function M.hurts(spell)
  if type(spell) ~= "number" or spell <= 0 then return false end
  if HURTS[spell] == nil then
    local f = wb.spell(spell)
    if type(f) ~= "table" then return false end
    local yes = false
    for i = 1, 3 do
      local e, a = type(f.effects) == "table" and f.effects[i], type(f.auras) == "table" and f.auras[i]
      if e == 2 or e == 6 and a == 3 then yes = true end
    end
    HURTS[spell] = yes
  end
  return HURTS[spell]
end

-- One that takes one of us out of the fight: confuses (aura 5), charms (6), frightens
-- (7), stuns (12) or silences (27). (Doan's Polymorph on the healer, 03:20:12, a second
-- before his Detonation: nobody of the five stopped it, Shield Bash was not asked for.)
local TAKES, AWAY = {}, { [5] = true, [6] = true, [7] = true, [12] = true, [27] = true }
function M.takes(spell)
  if type(spell) ~= "number" or spell <= 0 then return false end
  if TAKES[spell] == nil then
    local f = wb.spell(spell)
    if type(f) ~= "table" then return false end
    local yes = false
    for i = 1, 3 do if type(f.effects) == "table" and f.effects[i] == 6 and type(f.auras) == "table" and AWAY[f.auras[i]] then yes = true end end
    TAKES[spell] = yes
  end
  return TAKES[spell]
end

-- What we know that stops a cast at once: what interrupts (effect 68: Shield Bash, Pummel,
-- Mind Freeze, Kick) before what stuns (aura 12: a paladin's Hammer of Justice, a bear's
-- Bash). By name, so that camp.press takes the best rank.
local names, stuns, count = {}, {}, -1
local function own()
  if wb.spell_count and wb.spell_count() == count then return names, stuns end
  names, stuns, count = {}, {}, wb.spell_count and wb.spell_count() or -1
  local had = {}
  for _, s in ipairs(wb.spellbook() or {}) do
    local f = not s.passive and s.name and not had[s.name] and wb.spell(s.id)
    -- A button, not the effect of something else: whatever we press to stop a cast costs
    -- rage, energy or mana. Free are Revenge Stun, Impact, Throwing Specialization and
    -- Freezing Arrow Effect, which come by themselves, and Grovel (the client's Spell.dbc).
    if type(f) == "table" and (f.cast_time or 0) == 0 and (f.range or 0) > 0 and ((f.cost or 0) > 0 or (f.cost_percent or 0) > 0) then
      local stops, stun = false, false
      for i = 1, 3 do
        local e, a = type(f.effects) == "table" and f.effects[i], type(f.auras) == "table" and f.auras[i]
        -- Aimed at an enemy (target 6), each of them. Everybody knows Grovel (7267), a stun
        -- of three seconds on whoever casts it (target 1): Ourdan and Ragdan pressed it ten
        -- times in the first three minutes of this rule (2026-12-27 00:24 to 00:27).
        if type(f.targets) == "table" and f.targets[i] == 6 then
          if e == 68 then stops = true elseif e == 6 and a == 12 then stun = true end
        end
      end
      if stops or stun then had[s.name] = true table.insert(stops and names or stuns, s.name) end
    end
  end
  for _, n in ipairs(stuns) do names[#names + 1] = n end
  return names, stuns
end
-- What we know that stops a cast, interrupts before stuns; and of those the stuns, which
-- stop one that runs as well. party.lua asks for callers and menders.
-- Some of the stuns end at the next blow (Sap, Gouge, Repentance, Wyvern Sting). For a cast
-- that is enough, it is broken; for one that runs too: it stands when our blow lands.
M.own = own

-- Refused for the stance or form we are in (reason 94: Pummel in Defensive Stance), for
-- not being hidden (95: Sap, Cheap Shot, Pounce) or for the state the enemy is in (111:
-- Deep Freeze on one not frozen): not again in this fight, or it takes the quarter second
-- the right one needs.
local function wrong(obs)
  local w = memory.bolt_wrong
  if type(w) ~= "table" or w.fight ~= memory.fighting or type(w.ids) ~= "table" then
    w = { fight = memory.fighting, ids = {} }
    memory.bolt_wrong = w
  end
  for _, p in ipairs(obs.presses or {}) do if (p.reason == 94 or p.reason == 95 or p.reason == 111) and p.spell then w.ids[p.spell] = true end end
  -- Two of ours on one cooldown (Shield Bash and Pummel, category 88 in the client's
  -- tables): the client counts it for the one pressed only, and the other is refused as not
  -- ready (67). Learned from the refusal: one that was cooling when it was pressed. (Ourdan
  -- at Shaffar, 2026-12-27 00:39:01 to 00:40:08: Pummel pressed over and over, each refused.)
  if type(memory.bolt_shared) ~= "table" then memory.bolt_shared = {} end
  local shared = memory.bolt_shared
  for _, p in ipairs(obs.presses or {}) do
    if p.reason == 67 and p.spell and not shared[p.spell] and wb.cooldown(p.spell) == 0 then
      for _, name in ipairs((own())) do
        local id = camp.known(name)
        local f = id and id ~= p.spell and wb.spell(id)
        local left = f and wb.cooldown(id) or 0
        if left > 0 and (f.cooldown or 0) - left >= (p.age or 0) then shared[p.spell] = id break end
      end
    end
  end
  local out = {}
  for id in pairs(w.ids) do out[id] = true end
  for id, other in pairs(shared) do if type(other) == "number" and wb.cooldown(other) > 0 then out[id] = true end end
  return out
end
M.wrong = wrong

-- One immune (aura type 39) for longer than its cast has left: no stop of ours lands
-- before the cast does, and the next one would find it cooling. (Arcanist Doan's
-- Detonation, five seconds, in his Arcane Bubble, eight; his Polymorph, a second and a half,
-- wants the same button: recording dg4a-smlib-pk1. Varian's find.) An effect without
-- an end is left alone: which school it is against, the facts do not say.
local function immune(u)
  for _, a in ipairs(rawget(wb, "auras") and wb.auras(u.guid) or {}) do
    if type(a.remaining) == "number" and a.remaining > (u.cast_remaining or 0) then
      local f = wb.spell(a.spell)
      for i = 1, 3 do if type(f) == "table" and type(f.auras) == "table" and f.auras[i] == 39 then return true end end
    end
  end
  return false
end

-- Whether that button of ours ends that cast: a stun ends any, an interrupt only
-- some (stoppable.lua: 356 of 2,257 went at a cast that ran on, Throw Dynamite and such).
function M.ends(name, spell)
  local _, stun = own()
  for _, n in ipairs(stun) do if n == name then return true end end
  return include("stoppable").can(spell)
end

-- An interrupt just pressed: what became of it is looked at each tick (class.lua).
function M.pressed(obs, unit, name, id)
  local _, stun = own()
  for _, n in ipairs(stun) do if n == name then return end end
  include("stoppable").pressed(obs, unit, id)
end

-- True when pressed. `keep(u)`: one that calls others; while such a one is in the
-- fight, or one that mends or burns mana, the stop is kept for it.
function M.stop(obs, foes, keep, say)
  local ready, range, not_here = {}, 0, wrong(obs)
  for _, name in ipairs(own()) do
    local id = camp.known(name)
    local f = id and not not_here[id] and wb.cooldown(id) == 0 and wb.spell(id)
    if f then ready[#ready + 1] = { name = name, id = id, range = f.range } range = math.max(range, f.range) end
  end
  if #ready == 0 then return false end
  local function any(spell)
    for _, one in ipairs(ready) do if M.ends(one.name, spell) then return true end end
    return false
  end
  local best
  for _, u in ipairs(foes) do
    if not u.dead and keep(u) then return false end
    if not u.dead and u.distance <= range and (u.cast_remaining or 0) > 0.3 and (M.hurts(u.casting_spell) or M.takes(u.casting_spell)) and any(u.casting_spell) and (not best or u.distance < best.distance) and not immune(u) then best = u end
  end
  if not best or include("menders").about(obs, 40, function(guid) return include("hold").aura(guid) ~= nil end) then return false end
  for _, one in ipairs(ready) do
    if best.distance <= one.range and M.ends(one.name, best.casting_spell) and camp.press(obs, one.name, best.guid) then
      M.pressed(obs, best, one.name, one.id)
      local s = wb.spell(best.casting_spell)
      say(obs, string.format("%s on %s, its %s", one.name, best.name or "?", s and s.name or "cast"))
      return true
    end
  end
  return false
end

return M
