-- Hunter. Shoots from range when it has a bow or gun and ammunition; what
-- reaches it is slowed, trapped or stung, and then walked away from.
--
-- Disengage is left out on purpose: the leap is not checked against walls,
-- and one taken in a flag room left the hunter inside the wall, unable to
-- move or see anybody, for the rest of the match.
local M = {}

local NOW = { off_gcd = true }
local NEXT_SWING = { off_gcd = true, repeating = true }
local STILL = { still = true }     -- refused on the move although the client data gives it no cast time
local HEALER = { [2] = true, [5] = true, [7] = true, [11] = true }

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

-- Raptor Strike goes with the next swing; asking again before then cancels it.
local function raptor(c, e)
  local tick = c.obs.tick
  if memory.swung and tick >= memory.swung and tick - memory.swung < 14 then return false end
  if not c.cast("Raptor Strike", e, NEXT_SWING) then return false end
  memory.swung = tick
  return true
end

local function has_ranged(c)
  for _, item in ipairs(c.obs.items) do
    if item.worn and item.slot == 17 and (item.inventory_type == 15 or item.inventory_type == 26) then return true end
  end
  return false
end

M.ranged = has_ranged
M.nuke = "Arcane Shot"

-- Chooses what we shoot: the hardest-hitting ammunition in the bags that fits
-- the weapon (arrows for bows and crossbows, bullets for guns), looked for
-- again every five minutes.
local GUN, BULLET = 3, 3
local function ammo(c)
  local o = c.obs
  if memory.ammo_at and o.tick >= memory.ammo_at and o.tick - memory.ammo_at < 1200 then return false end
  local gun
  for _, item in ipairs(o.items) do
    if item.worn and item.slot == 17 then
      local facts = wb.item(item.entry)
      if facts then gun = facts.subclass == GUN end
    end
  end
  if gun == nil then return false end
  local best, most
  for _, item in ipairs(o.items) do
    local facts = not item.worn and wb.item(item.entry)
    if facts and facts.class == 6 and (facts.subclass == BULLET) == gun and (facts.required_level or 0) <= o.level and
       (not best or (facts.dps or 0) > most) then
      best, most = item.entry, facts.dps or 0
    end
  end
  if not best then
    -- Auto Shot stops with the last arrow. Somebody has to bring more.
    memory.ammo_at = o.tick
    wb.log("hunter: no ammunition left for the ranged weapon")
    return false
  end
  memory.ammo_at = o.tick
  wb.set_ammo(best)
  return true
end

-- Hawk to shoot with; Viper from a nearly empty mana bar until it is half full.
local function aspect(c)
  if c.known("Aspect of the Viper") then
    if c.mana < 0.12 then memory.viper = true elseif c.mana > 0.5 then memory.viper = false end
    if memory.viper then return c.buff("Aspect of the Viper") end
  end
  return c.buff("Aspect of the Hawk")
end

-- Our pet, when it is out, alive and in view.
local function companion(c)
  local guid = wb.pet and wb.pet()
  if not guid then return nil end
  for _, unit in ipairs(c.obs.units) do
    if unit.guid == guid and not unit.dead and unit.health > 0 then return unit end
  end
  return nil
end

-- Mend Pet heals over several seconds: once it is on, let it run.
local function mend(c, below)
  local pet = companion(c)
  return pet ~= nil and pet.health < pet.max_health * below and not c.aura(pet, "Mend Pet") and c.cast("Mend Pet", pet) or false
end

function M.rest(c)
  return mend(c, 0.8) or ammo(c) or aspect(c)
end

-- An enemy player other than our target worth putting to sleep: one casting
-- a heal or on us first of all, and never one already held.
local function sleeper(c)
  for _, unit in ipairs(c.obs.units) do
    if unit.hostile and unit.is_player and not unit.dead and unit.guid ~= c.enemy.guid and unit.distance <= 34 and
       unit.distance >= 10 and
       (unit.targeting_me or HEALER[unit.class] and unit.casting_spell) then
      local it = afflicted(unit.guid)
      if not it.stun and not it.lost and not it.root then return unit end
    end
  end
  return nil
end

-- On the way somewhere that matters: Cheetah while nobody is near enough to
-- hit us, because a hit in it dazes. Resting or fighting puts Hawk back on.
function M.travel(c)
  if c.run < 40 or not (c.carrying or c.chasing) then return false end
  if c.enemies(35) > 0 then return c.has("Aspect of the Cheetah") and aspect(c) or false end
  return c.buff("Aspect of the Cheetah")
end

function M.fight(c)
  local e, o = c.enemy, c.obs
  local me = afflicted(o.guid)
  if me.stun or me.lost then
    return c.cast("Every Man for Himself", nil, NOW) or c.cast("Will of the Forsaken", nil, NOW)
  end
  local it = afflicted(e.guid)
  local held = it.stun or it.root or it.lost
  local slowed = held or it.slow
  if not c.ranged then
    return (not slowed and c.dot("Wing Clip", e)) or c.cast("Mongoose Bite", e) or raptor(c, e)
  end
  if c.dist < 6 then
    -- In its face: slow it, walk off, and swing until that is possible.
    memory.shot = nil   -- Auto Shot has to be started again from range
    if o.attack_target ~= e.guid then wb.attack(e.guid) end
    return (c.hp < 0.3 and c.cast("Deterrence", nil, NOW))
        or (not held and e.targeting_me and c.cast("Scatter Shot", e))
        or (not slowed and c.dot("Wing Clip", e))
        or (e.targeting_me and not held and (c.cast("Frost Trap") or c.cast("Freezing Trap") or c.cast("Immolation Trap")))
        or (slowed and not me.root and c.back_off(16))
        or c.cast("Mongoose Bite", e)
        or raptor(c, e)
  end
  if memory.shot ~= e.guid or o.tick - (memory.shot_at or 0) > 40 or o.tick < (memory.shot_at or 0) then
    if c.cast("Auto Shot", e, NEXT_SWING) then
      memory.shot, memory.shot_at = e.guid, o.tick
      return true
    end
  end
  local left = e.health / math.max(e.max_health, 1)
  local second = c.ready("Wyvern Sting") and sleeper(c)
  return (c.hp < 0.3 and c.pressed_by_melee(8) and c.cast("Deterrence", nil, NOW))
      or (second and c.cast("Wyvern Sting", second))
      or (e.is_player and not slowed and (e.targeting_me or e.moving) and c.cast("Concussive Shot", e))
      or aspect(c)
      or (c.hp > 0.4 and mend(c, 0.5))
      or (companion(c) and c.cast("Kill Command"))
      or (left > 0.5 and (c.cast("Rapid Fire", nil, NOW) or c.cast("Blood Fury", nil, NOW)))
      or (e.is_player and left > 0.4 and c.dot("Hunter's Mark", e))
      or (left < 0.2 and c.cast("Kill Shot", e))
      or c.cast("Explosive Shot", e)
      or c.dot("Black Arrow", e)
      or (left > 0.25 and c.dot("Serpent Sting", e))
      or c.cast("Multi-Shot", e, STILL)
      or c.cast("Arcane Shot", e)
      or c.cast("Steady Shot", e)
end

return M
