-- Druid, Balance. Caster form between fights, where it can mend teammates,
-- Moonkin Form once it fights; roots and steps away from melee, then moon
-- and sun, with the instants spread over every enemy in reach.
local engine = include("class")
local M = {}

M.ranged = true
M.nuke = "Wrath"

function M.support(c)
  local form = c.aura(nil, "Moonkin Form")
  if form then      -- no healing in that form: leave it for someone in real trouble
    if not wb.cancel_aura or c.mana < 0.3 or not c.hurt(0.4) or c.pressed_by_melee(8) then return false end
    wb.cancel_aura(form.spell)
    return true
  end
  local who = c.hurt(0.5)
  if who then
    return (not c.aura(who, "Regrowth", true) and c.cast("Regrowth", who)) or c.cast("Healing Touch", who)
  end
  who = c.hurt(0.85)
  return who ~= nil and not c.aura(who, "Rejuvenation", true) and c.cast("Rejuvenation", who) or false
end

function M.rest(c)
  return c.buff("Mark of the Wild") or c.buff("Thorns")
end

-- Each unit is rooted once in twenty seconds: sooner, it hardly lasts.
local function root(c, unit)
  local o = c.obs
  memory.roots = memory.roots or {}
  local at = memory.roots[unit.guid]
  if at and o.tick >= at and o.tick - at < 80 then return false end
  if c.aura(unit, "Entangling Roots") or not c.cast("Entangling Roots", unit) then return false end
  if memory.pressed_at == o.tick then memory.roots[unit.guid] = o.tick end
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

function M.fight(c)
  local e = c.enemy
  local melee = c.pressed_by_melee(8)
  local dying = e.health < e.max_health * 0.15
  return (c.hp < 0.7 and melee and c.cast("Barkskin"))
      or (melee and c.cast("Typhoon"))
      or (not c.hurt(0.6) and c.buff("Moonkin Form"))
      or (c.mana < 0.3 and c.cast("Innervate", "self"))
      or (melee and melee.guid ~= e.guid and root(c, melee))
      or (c.aura(e, "Entangling Roots") and c.dist < 10 and c.back_off(15))
      or c.cast("Starfall")
      or c.dot("Insect Swarm", e)
      or c.dot("Moonfire", e)
      or (dying and c.cast("Moonfire", e))
      or (c.obs.moving and spread(c, "Moonfire"))
      or spread(c, "Insect Swarm")
      or (not melee and e.health > e.max_health * 0.5 and c.cast("Starfire", e))
      or c.cast("Wrath", e)
end

return M
