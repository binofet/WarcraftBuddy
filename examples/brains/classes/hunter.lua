-- Hunter, Survival. Shoots from range when it has a bow or gun and
-- ammunition; clips and steps away from whatever reaches it.
local M = {}

local function has_ranged(c)
  for _, item in ipairs(c.obs.items) do
    if item.worn and item.slot == 17 and (item.inventory_type == 15 or item.inventory_type == 26) then return true end
  end
  return false
end

M.ranged = has_ranged
M.nuke = "Arcane Shot"

-- Chooses what the bow shoots: any ammunition in the bags, asked again every five minutes.
local function ammo(c)
  local o = c.obs
  if memory.ammo_at and o.tick >= memory.ammo_at and o.tick - memory.ammo_at < 1200 then return false end
  for _, item in ipairs(o.items) do
    local facts = not item.worn and wb.item(item.entry)
    if facts and facts.class == 6 and facts.required_level <= o.level then
      memory.ammo_at = o.tick
      wb.set_ammo(item.entry)
      return true
    end
  end
  return false
end

function M.rest(c)
  return ammo(c) or c.buff("Aspect of the Hawk")
end

function M.fight(c)
  local e, o = c.enemy, c.obs
  if not c.ranged then
    return c.dot("Wing Clip", e) or c.cast("Mongoose Bite", e) or c.cast("Raptor Strike", e)
  end
  if c.dist < 6 then
    -- In its face: clip it, leap or step away, and swing meanwhile.
    if o.attack_target ~= e.guid then wb.attack(e.guid) end
    return c.dot("Wing Clip", e)
        -- No Disengage: the leap can land a character inside a wall (issue 8).
        or c.back_off(14)
        or c.cast("Raptor Strike", e)
  end
  if memory.shot ~= e.guid or o.tick - (memory.shot_at or 0) > 40 or o.tick < (memory.shot_at or 0) then
    if c.cast("Auto Shot", e, { off_gcd = true, repeating = true }) then
      memory.shot, memory.shot_at = e.guid, o.tick
      return true
    end
  end
  return (c.hp < 0.3 and c.cast("Deterrence"))
      or c.buff("Aspect of the Hawk")
      or (e.is_player and e.targeting_me and c.cast("Concussive Shot", e))
      or (e.is_player and c.dot("Hunter's Mark", e))
      or c.cast("Rapid Fire")
      or c.cast("Explosive Shot", e)
      or c.dot("Black Arrow", e)
      or c.dot("Serpent Sting", e)
      or c.cast("Multi-Shot", e)
      or c.cast("Arcane Shot", e)
      or c.cast("Steady Shot", e)
end

return M
