-- Mage, Frost. Counterspell casts, freeze and step away from melee,
-- shatter what is frozen, Frostbolt otherwise.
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

function M.rest(c)
  return armor(c) or c.buff("Arcane Intellect")
      or (c.mana < 0.4 and c.cast("Evocation", nil, { still = true }))
end

function M.fight(c)
  local e = c.enemy
  local melee = c.pressed_by_melee(8)
  local frozen = c.aura(e, "Frost Nova") or c.aura(e, "Frostbite") or c.aura(e, "Deep Freeze")
  return c.interrupt("Counterspell")
      or (c.hp < 0.2 and c.cast("Ice Block"))
      or (c.obs.in_combat and c.buff("Ice Barrier"))
      or (melee and c.cast("Frost Nova"))
      or (frozen and c.dist < 10 and c.back_off(15))
      or c.cast("Icy Veins")
      or (frozen and (c.cast("Deep Freeze", e) or c.cast("Ice Lance", e)))
      or (c.dist <= 8 and c.cast("Cone of Cold"))
      or (c.mana < 0.1 and not melee and c.cast("Evocation", nil, { still = true }))
      or c.cast(M.nuke, e)
      or c.cast("Fire Blast", e)
      or c.cast("Ice Lance", e)
end

return M
