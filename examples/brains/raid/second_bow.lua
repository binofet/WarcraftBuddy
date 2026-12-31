-- A hunter whose bow is broken goes on with another from its bags.
--
--   second_bow.take(obs)     true in the tick another is put on
--   second_bow.is(item)      is it a bow, a crossbow or a gun: a hunter keeps the second one
--
-- Nefarian's call on the hunters (23436) breaks the ranged weapon they hold, 141 and 338 seconds after he landed. Four
-- fell from about 11,000 damage a minute each to about 1,500 for the rest of the fight, some 170,000 together, and he was
-- left at 6% (31 Dec 08:06:49 to 08:11:16). One in a bag is not touched. Of the same kind of shot only, the best first.
local M = {}
local BOWS = { [2] = "arrows", [18] = "bolts", [3] = "bullets" }      -- weapon subclasses: bow, crossbow, gun
local SHOT = { arrows = "arrows", bolts = "arrows", bullets = "bullets" }
local HELD = 17

local function kind(item)
  local f = wb.item(item.entry)
  return f and f.class == 2 and SHOT[BOWS[f.subclass] or 0], f
end

function M.is(item) return kind(item) and true or false end

function M.take(obs)
  if obs.class ~= 3 or obs.dead or obs.ghost or obs.tick % 2 ~= 0 then return false end
  local items, broken = wb.items() or {}, nil
  for _, i in ipairs(items) do
    if i.worn and i.bag == 255 and i.slot == HELD and (i.max_durability or 0) > 0 and (i.durability or 0) <= 0 then broken = i end
  end
  if not broken then memory.second_bow = nil return false end
  local tried = type(memory.second_bow) == "table" and memory.second_bow or {}
  memory.second_bow = tried
  local shot, best, most = kind(broken), nil, nil
  for _, i in ipairs(items) do
    local k, f = kind(i)
    if shot and k == shot and not i.worn and (i.durability or 0) > 0 and (f.required_level or 0) <= (obs.level or 0) and not tried[i.guid] and (not most or (f.dps or 0) > most) then
      best, most = i, f.dps or 0
    end
  end
  if not best then
    if not tried.said then tried.said = true wb.log("BOW: mine is broken and I carry no other") end
    return false
  end
  tried[best.guid] = true
  wb.log(string.format("BOW: %s is broken, on with %s", broken.name or broken.entry, best.name or best.entry))
  wb.equip(best.guid, HELD)
  return true
end
return M
