-- Pieces against fire, worn where it burns, by each piece's own numbers.
--
--   fire.dress(obs)   out of a fight, in a place that burns: puts one on. True when it did
--   fire.off()        in a place that does not: combat.gear_up chooses by its own measure again
--
-- A piece goes on for the one it replaces when we would live longer against fire in it: a spell of an enemy
-- of level 63 loses, on average, 0.75 * resistance / (5 * 63) of its damage, at most 0.75 (the published
-- formula of 3.3.5), and a point of stamina is ten health. What a boss dropped (epic) stays on, body pieces
-- are changed only for the same kind of armour, a shield only for a shield, and no weapon, ring or trinket is:
-- those of the tanks are named in data.fire_gear. The cloak's place is left to the one worn against Shadow Flame.
local camp = include("camp")
local combat = include("combat")
local M = {}
local SLOT = { [1] = 0, [2] = 1, [3] = 2, [5] = 4, [6] = 5, [7] = 6, [8] = 7, [9] = 8, [10] = 9, [14] = 16, [16] = 14, [20] = 4 }      -- inventory type -> place
local FIRE, STAMINA = 2, 7      -- wb.item: resist (holy, fire, nature, frost, shadow, arcane), stats by kind

local function of(entry)
  local f = wb.item(entry)
  if not f then return end
  return (f.resist or {})[FIRE] or 0, (f.stats or {})[STAMINA] or 0, f
end

function M.off() memory.fire_kept = nil end

function M.dress(obs)
  if obs.in_combat or obs.dead or obs.ghost then return false end
  local list, on, total = camp.holdings(obs), {}, 0
  for _, item in ipairs(list) do
    if item.worn then on[item.slot] = item total = total + (of(item.entry) or 0) end
  end
  memory.fire_kept = memory.fire_kept or {}
  memory.fire_put = memory.fire_put or {}
  local function lives(fire, health) return health / (1 - math.min(0.75, 0.75 * fire / (5 * 63))) end
  local now, most, best = lives(total, obs.max_health), nil, nil
  for _, item in ipairs(list) do
    local slot = SLOT[item.inventory_type or 0]
    local worn = slot and on[slot]
    if worn and not item.worn and (worn.quality or 0) < 4 and (memory.fire_put[item.guid] or 0) < 3 and
       not (item.max_durability and item.max_durability > 0 and item.durability == 0) and not (slot == 14 and memory.cloak_kept) then
      local a, sa, f = of(item.entry)
      local b, sb, g = of(worn.entry)
      if a and b and a > b and f.subclass == g.subclass and combat.fits(obs, f) then
        local then_ = lives(total + a - b, obs.max_health + 10 * (sa - sb))
        if then_ > now and (not most or then_ > most) then most, best = then_, { item = item, worn = worn, slot = slot, gain = a - b } end
      end
    end
  end
  if not best then return false end
  memory.fire_put[best.item.guid] = (memory.fire_put[best.item.guid] or 0) + 1
  memory.fire_kept[best.item.inventory_type] = true
  wb.log(string.format("FIRE %s goes on, %s comes off: %d more against fire, %d in all", best.item.name or best.item.entry, best.worn.name or best.worn.entry, best.gain, total + best.gain))
  wb.equip(best.item.guid, best.slot)
  return true
end

return M
