-- Rogue. Opens from stealth with a stun, keeps the target stunned and
-- kicked, finishes with Eviscerate, and has ways out when it goes wrong.
local M = {}

local NOW = { off_gcd = true }
local MELEE = { [1] = true, [2] = true, [4] = true, [3] = true }
-- Going into stealth, or vanishing, puts a carried flag on the ground.
local FLAGS = { "Warsong Flag", "Silverwing Flag", "Netherstorm Flag" }

-- What kinds of control a unit is under, from what its harmful auras do.
local KIND = { [5] = "lost", [7] = "lost", [12] = "stun", [26] = "root", [33] = "slow" }
local kinds = {}
local function afflicted(guid)
  local found = {}
  for _, a in ipairs(wb.auras(guid) or {}) do
    if a.harmful then
      local k = kinds[a.spell]
      if k == nil then
        local f = wb.spell(a.spell)
        k = {}
        for i = 1, 3 do
          local kind = f and KIND[f.auras[i]]
          if kind then k[#k + 1] = kind end
        end
        kinds[a.spell] = k
      end
      for _, kind in ipairs(k) do found[kind] = true end
    end
  end
  return found
end

-- Whether a passive ability has been learned (the engine's book leaves them out).
local passives, passives_of = {}, -1
local function trained(name)
  local n = wb.spell_count()
  if n ~= passives_of then
    passives, passives_of = {}, n
    for _, s in ipairs(wb.spellbook() or {}) do
      if s.passive then passives[s.name] = true end
    end
  end
  return passives[name] == true
end

local function carrying(c)
  for _, name in ipairs(FLAGS) do
    if c.has(name) then return true end
  end
  return false
end

-- A second enemy player who is on us, within `yards`: somebody to put out of the fight.
local function other(c, yards)
  for _, unit in ipairs(c.obs.units) do
    if unit.hostile and unit.is_player and not unit.dead and unit.targeting_me and unit.guid ~= c.enemy.guid and
       unit.distance <= yards then
      return unit
    end
  end
  return nil
end

-- Hidden: say nothing until we are in arm's reach, then the best opener known.
local function open(c, e)
  -- The engine has just turned auto-attack on; a white swing would give us
  -- away before the opener lands.
  wb.stop_attack()
  return c.cast("Cheap Shot", e)
      -- These two only work from behind, so they are for whoever has nothing better.
      or (not c.known("Cheap Shot") and (c.cast("Ambush", e) or c.cast("Garrote", e)))
      or (c.dist <= 4.5 and not c.ready("Cheap Shot") and c.power >= 60 and c.cast("Sinister Strike", e))
      or (c.dist > 15 and c.cast("Sprint", nil, NOW))
end

function M.fight(c)
  local e, o = c.enemy, c.obs
  local me = afflicted(o.guid)
  if me.stun or me.lost then
    return c.cast("Every Man for Himself", nil, NOW) or c.cast("Will of the Forsaken", nil, NOW)
  end
  if c.has("Stealth") or c.has("Vanish") then return open(c, e) end
  local left = e.health / math.max(e.max_health, 1)
  -- Creeping up is slow: only on somebody fresh and far enough off to be worth it.
  if not o.in_combat and c.dist > 12 and left > 0.6 and not carrying(c) and c.cast("Stealth", nil, NOW) then return true end

  local close = c.dist <= 5
  local points = c.combo(e)
  local on_us = c.pressed_by_melee(8)
  local it = afflicted(e.guid)
  local second = c.hp < 0.7 and other(c, 9.5)
  return c.interrupt("Kick", "Gouge")
      or (c.hp < 0.25 and on_us and not carrying(c) and c.cast("Vanish", nil, NOW))
      or (c.hp < 0.6 and on_us and c.cast("Evasion", nil, NOW))
      or (second and c.cast("Blind", second))
      or (c.dist > 10 and c.cast("Sprint", nil, NOW))
      or (e.is_player and points >= 4 and left > 0.5 and not it.stun and not it.lost and c.cast("Kidney Shot", e))
      or (e.is_player and MELEE[e.class] and e.targeting_me and not it.stun and c.cast("Dismantle", e))
      or (close and left > 0.4 and
          (c.cast("Blood Fury", nil, NOW) or c.cast("Berserking", nil, NOW) or
           (c.power < 40 and c.cast("Adrenaline Rush")) or c.cast("Blade Flurry") or c.cast("Killing Spree", e)))
      -- Riposte wants a parry, which only somebody swinging at us can hand us.
      or (trained("Parry") and on_us and on_us.guid == e.guid and MELEE[e.class or 1] and c.hp < 1 and not it.stun and c.cast("Riposte", e))
      or ((points >= 4 or (points >= 3 and left < 0.6) or (points >= 2 and left < 0.25)) and c.cast("Eviscerate", e))
      -- A target the whole side is on is dead before Slice and Dice has paid for itself.
      or (points >= 2 and left > 0.8 and c.buff("Slice and Dice"))
      or c.cast("Sinister Strike", e)
end

return M
