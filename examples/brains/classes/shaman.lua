-- Shaman, Elemental. Wind Shear casts, Flame Shock then lightning, and
-- blow away whatever gets into melee.
local M = {}

M.ranged = true
M.nuke = "Lightning Bolt"

local function shield(c)
  if c.known("Water Shield") then return c.buff("Water Shield") end
  return c.buff("Lightning Shield")
end

-- A weapon imbue is not an aura we can see: put it on every twenty minutes.
local function imbue(c)
  local o = c.obs
  if memory.imbue and o.tick >= memory.imbue and o.tick - memory.imbue < 4800 then return false end
  if not c.cast("Flametongue Weapon") then return false end
  memory.imbue = o.tick
  return true
end

function M.support(c)
  local who = c.hurt(0.35)
  if not who then return false end
  return c.cast("Lesser Healing Wave", who) or c.cast("Healing Wave", who)
end

function M.rest(c)
  return shield(c) or imbue(c)
end

function M.fight(c)
  local e = c.enemy
  return c.interrupt("Wind Shear")
      or (c.pressed_by_melee(8) and c.cast("Thunderstorm"))
      or shield(c)
      or c.cast("Elemental Mastery")
      or c.dot("Flame Shock", e)
      or (e.is_player and e.moving and c.cast("Frost Shock", e))
      or c.cast("Chain Lightning", e)
      or c.cast("Lightning Bolt", e)
      or c.cast("Earth Shock", e)
end

return M
