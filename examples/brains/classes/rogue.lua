-- Rogue, Combat. Kick casts, build with Sinister Strike, keep Slice and
-- Dice up, finish with Eviscerate.
local M = {}

function M.fight(c)
  local e = c.enemy
  local points = c.combo(e)
  local close = c.dist <= 6
  return c.interrupt("Kick", "Gouge")
      or (c.hp < 0.5 and close and c.cast("Evasion"))
      or (c.dist > 14 and c.cast("Sprint"))
      or (close and (c.cast("Blade Flurry") or c.cast("Adrenaline Rush")))
      or c.cast("Killing Spree", e)
      or c.cast("Riposte", e)
      or (points >= 2 and c.buff("Slice and Dice"))
      or (points >= 4 and e.is_player and e.health > e.max_health * 0.5 and c.cast("Kidney Shot", e))
      or ((points >= 5 or (points >= 3 and e.health < e.max_health * 0.35)) and c.cast("Eviscerate", e))
      or c.cast("Sinister Strike", e)
end

return M
