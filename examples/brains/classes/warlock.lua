-- Warlock, Affliction. Damage-over-time on every enemy player in reach,
-- fear for whoever is on us, drain when hurt, Shadow Bolt otherwise.
local engine = include("class")
local M = {}

M.nuke = "Shadow Bolt"

-- Asked every tick of a fight, casting or not: a summoning takes ten seconds,
-- far too long with an enemy here, so it is dropped.
function M.ranged(c)
  local cast = c.obs.casting_spell
  if cast and cast == c.known("Summon Imp") then wb.cancel(cast) end
  return true
end

-- The imp costs no soul shard. We cannot ask whether we have a demon, only
-- look for one near us; not seeing one, call it, at most every two minutes.
local DEMONS = { [416] = true, [417] = true, [1860] = true, [1863] = true, [17252] = true }
local function summon(c)
  local o = c.obs
  if o.in_combat or c.enemies(30) > 0 then return false end
  if memory.called and o.tick >= memory.called and o.tick - memory.called < 480 then return false end
  for _, u in ipairs(o.units) do
    if DEMONS[u.entry] and not u.hostile and not u.dead and u.distance < 40 then return false end
  end
  if not c.cast("Summon Imp") then return false end
  if memory.pressed_at == o.tick then memory.called = o.tick end
  return true
end

local function armor(c)
  if c.known("Fel Armor") then return c.buff("Fel Armor") end
  if c.known("Demon Armor") then return c.buff("Demon Armor") end
  return c.buff("Demon Skin")
end

-- Each unit is feared once in twenty seconds: sooner, it hardly lasts.
local function fear(c, unit)
  local o = c.obs
  memory.fears = memory.fears or {}
  local at = memory.fears[unit.guid]
  if at and o.tick >= at and o.tick - at < 80 then return false end
  if c.aura(unit, "Fear") or c.aura(unit, "Howl of Terror") or not c.cast("Fear", unit) then return false end
  if memory.pressed_at == o.tick then memory.fears[unit.guid] = o.tick end
  return true
end

-- Drain Life runs five seconds and does not show as a cast: note the press
-- and leave it running.
local function drain(c, unit)
  if not c.cast("Drain Life", unit, { still = true }) then return false end
  if memory.pressed_at == c.obs.tick then memory.channel = c.obs.tick + 20 end
  return true
end

local function channelling(c)
  local till, last = memory.channel, c.obs.presses[1]
  if not till or c.obs.tick >= till or till - c.obs.tick > 20 then return false end
  local stopped = wb.channeling and till - c.obs.tick < 16 and not wb.channeling()
  if c.obs.moving or (last and last.stage == "failed") or stopped then
    memory.channel = nil
    return false
  end
  return true
end

local function spread(c, name)
  if c.dot(name, c.enemy) then return true end
  for _, u in ipairs(c.obs.units) do
    if u.hostile and u.is_player and not u.dead and u.health > 1 and u.distance < 28 and
       math.abs(u.bearing or 0) < 1.4 and not engine.avoided(c.obs, u.guid) and c.dot(name, u) then
      return true
    end
  end
  return false
end

function M.rest(c)
  return armor(c) or summon(c) or (c.mana < 0.7 and c.hp > 0.6 and c.cast("Life Tap"))
end

function M.fight(c)
  if channelling(c) then return true end
  local e = c.enemy
  local melee = c.pressed_by_melee(8)
  return (c.hp < 0.5 and c.cast("Death Coil", melee or e))
      or (melee and c.enemies(9) >= 2 and c.cast("Howl of Terror"))
      or (melee and fear(c, melee))
      or (c.has("Shadow Trance") and c.cast("Shadow Bolt", e))
      or (not c.closing and c.cast("Blood Fury"))
      or c.dot("Haunt", e)
      or c.dot("Corruption", e)
      or c.dot("Curse of Agony", e)
      or c.dot("Unstable Affliction", e)
      or (c.hp < 0.6 and drain(c, e))
      or (c.mana < 0.2 and c.hp > 0.5 and c.cast("Life Tap"))
      or spread(c, "Corruption")
      or spread(c, "Curse of Agony")
      or (not c.known("Unstable Affliction") and c.dot("Immolate", e))
      or c.cast("Shadow Bolt", e)
end

return M
