-- The tank pulls with a throwing weapon where walking up would wake others.
-- It walked to within a few yards of whatever it pulled, and so into the
-- notice of those behind. (The Horde 36s in the Cathedral, 2026-12-26
-- 14:55:29: a Chaplain pulled from fourteen yards, eighteen from an Abbot and
-- a Champion of 39, whose notice is 23; both came in the same instant, three
-- more two seconds later, all five dead.) Every warrior knows Throw, thirty
-- yards by the spell's own data, and none of our five tanks wore anything to
-- throw. Bought on the shop round (camp.lua, kind "w").
-- With a bow, a crossbow or a gun he shoots: the same thirty yards. (Stratholme,
-- 2026-12-27 04:49:15: Maldan, a crossbow and a thousand arrows on him, began a pull at
-- 3512 -3375 with a second pack in view 33 yards off and stood at 3542 seven seconds later, both packs
-- on him, dead nine seconds after; Vendan, Gardan, Hoxdan and Tibdan carry the same.)
-- A bear has Faerie Fire (Feral): thirty yards, and costs nothing.
-- And whatever is to be fought far back is drawn from as far as it reaches: each
-- yard nearer is one more to go with all of them on our back. (Stratholme,
-- packs of seven, 2026-12-27: Sevdan, a bear, pulled at 08:24:28 and was nine yards
-- from the one it was to pull when they came, 60 from the place; dead 6.5 seconds
-- later. Before that Sevdan 07:12:42 and Hoxdan 07:25:52, fought as far back, dead
-- 7 and 15 seconds after the first blow; how near they had come is not in the log.)
local field = include("field")
local camp = include("camp")
local M = {}

local function worn(obs)
  if obs.class == 11 then
    if camp.aura(obs.guid, "Dire Bear Form") or camp.aura(obs.guid, "Bear Form") then return "Faerie Fire (Feral)", "Faerie Fire" end
    -- Not yet a bear: he becomes one there, then throws.
    if include("raid/tank").unready(obs) then return "Faerie Fire (Feral)", "Faerie Fire", true end
    return
  end
  for _, item in ipairs(camp.holdings(obs)) do
    if item.worn and item.slot == 17 then
      if item.inventory_type == 25 then return "Throw", "throw" end
      if item.inventory_type == 15 or item.inventory_type == 26 then return "Shoot", "shot" end   -- a bow; a crossbow or a gun
    end
  end
end

-- On the way to `unit`: true when this tick is the throw's (or the wait for
-- it). `mates`: how near one stands that comes with it anyway. `back`: it is to
-- be fought back there.
function M.at(obs, unit, mates, say, back)
  local name, how, shift = worn(obs)
  local id = name and camp.known(name)
  if not id or type(unit.x) ~= "number" then return false end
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
  if not back and (#others == 0 or field.to_spare(obs, others, obs) <= 0 or field.to_spare(obs, others, unit) > 0) then return false end
  if obs.moving then wb.stop() return true end
  -- Pressed once for one pull; two seconds without the bear: walked up to.
  if shift then
    if type(t.bear) == "number" then return obs.tick - t.bear < 8 end
    if not include("raid/tank").ready(obs) then return false end
    t.bear = obs.tick
    return true
  end
  if camp.press(obs, name, unit.guid) and not t.said then
    t.said = true
    say(obs, string.format("pulled with a %s: %s, %.0f yards off, %s", how, unit.name or "?", unit.distance or 0,
                           back and string.format("to be fought %.0f yards back", field.gap(obs, back)) or "in the notice of others"))
  end
  return true
end

return M
