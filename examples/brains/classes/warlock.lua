-- Warlock, Affliction. Every damage-over-time spell on the target, fear
-- what reaches it, drain when hurt, Shadow Bolt otherwise.
local M = {}

M.ranged = true
M.nuke = "Shadow Bolt"

local function armor(c)
  if c.known("Fel Armor") then return c.buff("Fel Armor") end
  if c.known("Demon Armor") then return c.buff("Demon Armor") end
  return c.buff("Demon Skin")
end

function M.rest(c)
  return armor(c) or (c.mana < 0.6 and c.hp > 0.7 and c.cast("Life Tap"))
end

function M.fight(c)
  local e, o = c.enemy, c.obs
  local melee = c.pressed_by_melee(8)
  local fear = false
  if melee and melee.guid == e.guid and not c.aura(e, "Fear") and
     not (memory.feared and o.tick >= memory.feared and o.tick - memory.feared < 60) then
    fear = c.cast("Fear", e)
    if fear then memory.feared = o.tick end
  end
  return fear
      or (c.hp < 0.4 and c.cast("Death Coil", e))
      or (melee and c.enemies(8) >= 2 and c.cast("Howl of Terror"))
      or c.dot("Haunt", e)
      or c.dot("Unstable Affliction", e)
      or c.dot("Corruption", e)
      or c.dot("Curse of Agony", e)
      or (not c.known("Unstable Affliction") and c.dot("Immolate", e))
      or (c.hp < 0.5 and c.cast("Drain Life", e, { still = true }))
      or (c.mana < 0.2 and c.hp > 0.5 and c.cast("Life Tap"))
      or c.cast("Shadow Bolt", e)
end

return M
