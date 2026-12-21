-- Warrior, Battle Stance. Charge in, keep Rend and Hamstring up, Mortal
-- Strike on cooldown, Execute under a fifth, spend spare rage on Heroic Strike.
local M = {}

function M.fight(c)
  local e = c.enemy
  if c.has("Bladestorm") then return false end   -- nothing else can be pressed while it spins
  local crowd = c.enemies(8) >= 2
  return (not c.obs.in_combat and c.cast("Charge", e))
      or (c.dist <= 8 and c.power < 300 and c.cast("Bloodrage"))
      or (c.hp < 0.4 and c.dist <= 8 and c.cast("Retaliation"))
      or c.cast("Victory Rush", e)
      or (e.health < e.max_health * 0.2 and c.cast("Execute", e))
      or (crowd and (c.cast("Sweeping Strikes") or c.cast("Bladestorm")))
      or c.cast("Mortal Strike", e)
      or c.cast("Overpower", e)
      or c.dot("Rend", e)
      or (e.is_player and c.dot("Hamstring", e))
      or (c.dist <= 8 and c.buff("Battle Shout"))
      or (crowd and c.cast("Thunder Clap"))
      or (c.power >= 600 and c.cast("Heroic Strike", e))
end

return M
