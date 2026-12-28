-- A shot from one who is no hunter: a crossbow shoots only what is set as its ammunition, and only a
-- hunter's own rules set it. Maldan's waking shot at Firemaw was refused, code 75, no ammunition, with 999
-- arrows in his bags, and the Throw after it, code 29, no throwing weapon (27 Dec 2026, 21:11:51).
local M = {}
local ARROWS, THROWN = 18042, 25      -- the arrows the raid carries; the inventory type of a throwing weapon (public item data)

-- The arrows in the bags are set, once every five minutes while they are there.
function M.load(obs, holdings, say)
  if not rawget(wb, "set_ammo") then return false end
  local set = memory.shot_ammo
  if type(set) == "table" and obs.tick >= set.tick and obs.tick - set.tick < 1200 then return false end
  for _, it in ipairs(holdings or {}) do
    if not it.worn and (it.entry == ARROWS or it.id == ARROWS or it.item == ARROWS) then
      memory.shot_ammo = { tick = obs.tick }
      wb.set_ammo(ARROWS)
      say("arrows set for the crossbow")
      return true
    end
  end
  return false
end

-- What the worn weapon does; `other`: what is tried by turns where the weapon is not known.
function M.shot(obs, other)
  for _, it in ipairs(obs.items or {}) do
    if it.worn and it.slot == 17 and it.inventory_type then return it.inventory_type == THROWN and "Throw" or "Shoot" end
  end
  return other
end

return M
