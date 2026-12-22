-- Mage, Frost. Counterspell casts, freeze or slow what gets into melee and
-- step away from it, Frostbolt otherwise, and instants for the dying.
local M = {}

-- Frostbolt comes at level 4: until then, Fireball.
function M.ranged(c)
  M.nuke = c.known("Frostbolt") and "Frostbolt" or "Fireball"
  return true
end

local function armor(c)
  if c.known("Ice Armor") then return c.buff("Ice Armor") end
  return c.buff("Frost Armor")
end

-- A channel does not show as a cast: note the press and hold still through it.
local function evocate(c)
  if not c.cast("Evocation", nil, { still = true }) then return false end
  if memory.pressed_at == c.obs.tick then memory.channel = c.obs.tick + 32 end
  return true
end

local function channelling(c)
  local till, last = memory.channel, c.obs.presses[1]
  if not till or c.obs.tick >= till or till - c.obs.tick > 32 then return false end
  if c.obs.moving or (last and last.stage == "failed") or c.pressed_by_melee(8) then
    memory.channel = nil
    return false
  end
  -- Seen to have stopped, once it has had a second to start.
  if wb.channeling and till - c.obs.tick < 28 and not wb.channeling() then return false end
  return true
end

-- A step away (c.back_off) runs to its end: we turn the way we walk at once,
-- but the walk shows a tick later, and a press in between goes off facing
-- away, is refused (134) and stops the step where it began. Then turn back to
-- the target once before the next cast. (21 Dec, hw: a mage of 14 pressed every
-- other Frostbolt facing away and died four times with 70% of its mana.)
local function stepping(c)
  local at, t = memory.backed, c.obs.tick
  if not at or t < at or t - at >= 12 then memory.turn_back = nil return false end
  if t - at < 2 or c.obs.moving then memory.turn_back = at return true end
  if memory.turn_back == at then
    memory.turn_back = nil
    wb.face_unit(c.enemy.guid)
    return true
  end
  return false
end

function M.rest(c)
  return channelling(c) or armor(c) or c.buff("Arcane Intellect") or (c.mana < 0.4 and evocate(c))
end

function M.fight(c)
  if channelling(c) then return true end
  if c.hp >= 0.2 and stepping(c) then return true end
  local e = c.enemy
  local melee = c.pressed_by_melee(9)
  local frozen = c.aura(e, "Frost Nova") or c.aura(e, "Frostbite")
  local dying = e.health < e.max_health * 0.2
  return c.interrupt("Counterspell")
      or (c.hp < 0.2 and (c.cast("Ice Block") or (c.known("Ice Block") and c.cast("Cold Snap"))))
      or (c.obs.in_combat and c.buff("Ice Barrier"))
      or (melee and c.cast("Frost Nova"))
      -- Away from what is frozen. Not from what is only slowed: it follows, and
      -- a step every three seconds leaves no time to cast.
      or (frozen and c.dist < 10 and c.back_off(15))
      or (dying and c.cast("Fire Blast", e))
      or (c.dist <= 9 and c.cast("Cone of Cold"))
      or (not c.closing and (c.cast("Summon Water Elemental") or c.cast("Icy Veins")))
      or (frozen and (c.cast("Deep Freeze", e) or c.cast("Ice Lance", e)))
      or (c.mana < 0.1 and not melee and evocate(c))
      or ((c.obs.moving or melee) and c.cast("Fire Blast", e))   -- in melee, an instant has no pushback
      or c.cast(M.nuke, e)
      or c.cast("Fire Blast", e)
      or c.cast("Ice Lance", e)
end

return M
