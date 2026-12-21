-- Paladin, Retribution. Seal and judge, strike on cooldown, stun players,
-- and keep itself and nearby teammates alive in an emergency.
local M = {}

local function seal(c)
  if c.known("Seal of Command") then return c.buff("Seal of Command") end
  return c.buff("Seal of Righteousness")
end

function M.rest(c)
  return seal(c)
      or (c.known("Retribution Aura") and c.buff("Retribution Aura") or c.buff("Devotion Aura"))
      or c.buff("Blessing of Might")
end

function M.support(c)
  local dying = c.hurt(0.15, 38)
  if dying and c.cast("Lay on Hands", dying) then return true end
  local who = c.hurt(0.4, 38)
  if not who then return false end
  return c.cast("Flash of Light", who) or c.cast("Holy Light", who)
end

function M.fight(c)
  local e = c.enemy
  return (c.hp < 0.2 and c.cast("Divine Shield"))
      or c.interrupt("Hammer of Justice")
      or seal(c)
      or (e.health < e.max_health * 0.2 and c.cast("Hammer of Wrath", e))
      or (e.is_player and c.cast("Hammer of Justice", e))
      or c.cast("Judgement of Light", e)
      or c.cast("Crusader Strike", e)
      or c.cast("Divine Storm")
      or (c.dist <= 8 and c.mana > 0.4 and c.cast("Consecration"))
      or (c.mana < 0.3 and c.cast("Divine Plea"))
end

return M
