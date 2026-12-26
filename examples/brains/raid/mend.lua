-- A druid as the healer. Its class file mends only the badly hurt (half
-- health, less in Moonkin Form) because on its own it is there to do damage;
-- named the healer, it stays in its own shape, keeps the tank topped up and
-- leaves the fighting to the others.
--
--   mend.shape(obs)        out of any form: true when it used the tick
--   mend.run(obs, tank, early)    the most needed heal; `tank`: guid of whoever takes the hits.
--                          `early`: the tank is still bringing the pack and has hurt none of it, so
--                          any healing brings the pack to us (Garmir, 09:13: dead in six seconds of a
--                          pull of seven): only those under half health
local camp = include("dungeon/camp")
local M = {}
local FORMS = { "Moonkin Form", "Travel Form", "Cat Form", "Dire Bear Form", "Bear Form", "Aquatic Form" }

function M.shape(obs)
  if obs.class ~= 11 then return false end
  for _, name in ipairs(FORMS) do
    local a = camp.aura(obs.guid, name)
    if a then wb.cancel_aura(a.spell) return true end
  end
  return false
end

local function one(obs, unit, guid)
  local part = unit.health / math.max(unit.max_health, 1)
  local tank = unit.guid == guid
  if part < (tank and 0.65 or 0.5) then
    if not camp.aura(unit.guid, "Regrowth") and part < 0.4 and camp.press(obs, "Regrowth", unit.guid) then return true end
    if camp.press(obs, "Healing Touch", unit.guid) then return true end
  end
  if part < (tank and 0.8 or 0.6) and not camp.aura(unit.guid, "Regrowth") and camp.press(obs, "Regrowth", unit.guid) then return true end
  if part < (tank and 0.95 or 0.8) and not camp.aura(unit.guid, "Rejuvenation") and camp.press(obs, "Rejuvenation", unit.guid) then return true end
  return false
end

function M.run(obs, guid, early)
  if obs.class ~= 11 then return false end
  if obs.casting_spell then return true end      -- our heal is on its way
  -- A heal refused for want of sight: up to four seconds of walking to whom it was for.
  local last
  for _, p in ipairs(obs.presses or {}) do if p.age and p.age < 2 and (not last or p.age < last.age) then last = p end end
  if last and last.stage == "failed" and last.reason == 47 and memory.mended then
    memory.unseen, memory.mended = { guid = memory.mended, tick = obs.tick }, nil
  end
  local seek = memory.unseen
  if type(seek) == "table" and obs.tick >= seek.tick and obs.tick - seek.tick < 16 then
    for _, u in ipairs(obs.units) do
      if u.guid == seek.guid and not u.dead and u.distance > 6 then
        if not obs.moving then wb.approach(u.guid, math.max(5, u.distance - 8)) end
        return true
      end
    end
  end
  memory.unseen = nil
  local list = { obs }
  for _, u in ipairs(obs.units) do
    if u.is_player and u.hostile == false and not u.dead and u.health > 1 and u.max_health > 0 and u.distance < 38 then list[#list + 1] = u end
  end
  -- The tank counts as worse off than it is: when it falls, all do.
  local function need(u) return u.health / math.max(u.max_health, 1) - (u.guid == guid and 0.15 or 0) end
  table.sort(list, function(a, b) local x, y = need(a), need(b) if x ~= y then return x < y end return a.guid < b.guid end)
  if obs.power < obs.max_power * 0.3 and camp.press(obs, "Innervate", obs.guid) then return true end
  for _, u in ipairs(list) do
    if (not early or u.health < u.max_health * 0.5) and one(obs, u, guid) then memory.mended = u.guid return true end
  end
  return false
end

return M
