-- Priest, Discipline. A healer first: shields and heals teammates, and
-- puts damage on the team's target when nobody needs it.
local M = {}

M.ranged = true
M.nuke = "Smite"

local function shield(c, who)
  if c.aura(who, "Weakened Soul") or c.aura(who, "Power Word: Shield") then return false end
  return c.cast("Power Word: Shield", who)
end

function M.support(c)
  local who = c.hurt(0.3)
  if who and c.cast("Pain Suppression", who) then return true end
  who = c.hurt(0.6)
  if who then
    return shield(c, who)
        or c.cast("Penance", who, { still = true })
        or c.cast("Flash Heal", who)
        or c.cast("Lesser Heal", who)
  end
  who = c.hurt(0.85)
  return who ~= nil and not c.aura(who, "Renew", true) and c.cast("Renew", who) or false
end

function M.rest(c)
  return c.buff("Power Word: Fortitude") or c.buff("Inner Fire")
end

function M.fight(c)
  local e = c.enemy
  return M.support(c)
      or (c.pressed_by_melee(8) and (c.cast("Psychic Scream") or shield(c, "self")))
      or c.buff("Inner Fire")
      or c.cast("Power Infusion", "self")
      or c.dot("Shadow Word: Pain", e)
      or c.dot("Devouring Plague", e)
      or c.cast("Mind Blast", e)
      or c.cast("Holy Fire", e)
      or c.cast("Penance", e, { still = true })
      or c.cast("Smite", e)
end

return M
