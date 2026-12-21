-- Druid, Balance. Heals while in caster form, Moonkin Form once it has
-- it, roots and steps away from melee, then moon and sun.
local M = {}

M.ranged = true
M.nuke = "Wrath"

function M.support(c)
  if c.has("Moonkin Form") then return false end   -- no healing in that form
  local who = c.hurt(0.4)
  if who then return c.cast("Regrowth", who) or c.cast("Healing Touch", who) end
  who = c.hurt(0.75)
  return who ~= nil and not c.aura(who, "Rejuvenation", true) and c.cast("Rejuvenation", who) or false
end

function M.rest(c)
  return c.buff("Mark of the Wild") or c.buff("Thorns")
      or (c.hp > 0.8 and c.buff("Moonkin Form"))
end

function M.fight(c)
  local e, o = c.enemy, c.obs
  local melee = c.pressed_by_melee(8)
  local rooted = c.aura(e, "Entangling Roots")
  local root = false
  if melee and melee.guid == e.guid and not rooted and
     not (memory.rooted and o.tick >= memory.rooted and o.tick - memory.rooted < 60) then
    root = c.cast("Entangling Roots", e)
    if root then memory.rooted = o.tick end
  end
  return (c.hp < 0.6 and melee and c.cast("Barkskin"))
      or (melee and c.cast("Typhoon"))
      or root
      or (rooted and c.dist < 10 and c.back_off(15))
      or c.buff("Moonkin Form")
      or (c.mana < 0.25 and c.cast("Innervate", "self"))
      or c.cast("Starfall")
      or c.dot("Insect Swarm", e)
      or c.dot("Moonfire", e)
      or (e.health > e.max_health * 0.5 and c.cast("Starfire", e))
      or c.cast("Wrath", e)
end

return M
