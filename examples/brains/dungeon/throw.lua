-- The tank pulls with a throwing weapon where walking up would wake others.
-- It walked to within a few yards of whatever it pulled, and so into the
-- notice of those behind. (The Horde 36s in the Cathedral, 2026-12-26
-- 14:55:29: a Chaplain pulled from fourteen yards, eighteen from an Abbot and
-- a Champion of 39, whose notice is 23; both came in the same instant, three
-- more two seconds later, all five dead.) Every warrior knows Throw, thirty
-- yards by the spell's own data, and none of our five tanks wore anything to
-- throw. Bought on the shop round (camp.lua, kind "w").
local field = include("field")
local camp = include("camp")
local M = {}

local function worn(obs)
  for _, item in ipairs(camp.holdings(obs)) do
    if item.worn and item.slot == 17 and item.inventory_type == 25 then return item end
  end
end

-- On the way to `unit`: true when this tick is the throw's (or the wait for
-- it). `mates`: how near one stands that comes with it anyway.
function M.at(obs, unit, mates, say)
  local id = camp.known("Throw")
  if not id or type(unit.x) ~= "number" or not worn(obs) then return false end
  local f = wb.spell(id)
  local reach = f and f.range or 0
  if (unit.distance or 99) > reach or (unit.distance or 0) < 6 then return false end
  local t = memory.thrown
  if type(t) ~= "table" or type(t.tick) ~= "number" or t.guid ~= unit.guid or obs.tick < t.tick then t = { guid = unit.guid, tick = obs.tick } memory.thrown = t end
  -- Refused once: walked up to as ever.
  for _, p in ipairs(obs.presses or {}) do
    if p.spell == id and p.stage == "failed" and (p.age or 99) * 4 <= obs.tick - t.tick then t.no = true end
  end
  if t.no then return false end
  if wb.sight and wb.sight(unit.x, unit.y, unit.z or obs.z) == false then return false end
  local others = {}
  for _, u in ipairs(field.others(obs, { unit })) do
    if type(u.x) == "number" and field.gap(u, unit) > mates then others[#others + 1] = u end
  end
  -- Only from where nobody else notices us, and where walking on would change that.
  if #others == 0 or field.to_spare(obs, others, obs) <= 0 or field.to_spare(obs, others, unit) > 0 then return false end
  if obs.moving then wb.stop() return true end
  if camp.press(obs, "Throw", unit.guid) and not t.said then
    t.said = true
    say(obs, string.format("pulled with a throw: %s, %.0f yards off, in the notice of others", unit.name or "?", unit.distance or 0))
  end
  return true
end

return M
