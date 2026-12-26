-- A door that fell shut between us in a fight or by a body.
-- The Chapel Door of the Cathedral closes by itself 299 seconds after it was
-- opened (gameobject_template 104591). The Alliance 36s fought in its frame
-- (2026-12-26 06:49:28, anchor 1066 1405, the door at 1070 1399): it shut, forty
-- of the healer's presses were refused for want of sight, the tank died a
-- yard from the healer, and the raise was refused from the same yard.
-- The server's sight counts doors, our map's does not. So: refused for want of
-- sight, and by the map nobody we could have meant is hidden: a shut door it
-- is, the nearest. Opened, by whoever it hinders.
local camp = include("camp")
local M = {}

local DOOR, NO_SIGHT = 0, 47

local function refused(obs)
  for _, p in ipairs(obs.presses or {}) do
    if p.stage == "failed" and p.reason == NO_SIGHT and p.age and p.age < 1 then return true end
  end
  return false
end

-- By the map, is one hidden whom the press may have been for? A hurt or dead
-- one of ours, or what we have targeted.
local function hidden(obs)
  for _, m in ipairs(obs.party or {}) do
    if m.in_view and m.guid and (m.dead or (m.health or 0) < (m.max_health or 0)) and wb.sight(m.guid) ~= true then return true end
  end
  for _, u in ipairs(obs.units or {}) do
    if (u.guid == obs.attack_target or u.guid == memory.target) and wb.sight(u.guid) ~= true then return true end
  end
  return false
end

-- True while we are at it.
function M.step(obs, say)
  if not rawget(wb, "sight") or obs.dead or obs.ghost then return false end
  local d = memory.leaf
  if type(d) ~= "table" or type(d.guid) ~= "string" then
    if not refused(obs) or hidden(obs) then return false end
    local best
    for _, o in ipairs(obs.objects or {}) do
      if o.type == DOOR and o.ready and (not best or o.distance < best.distance) then best = o end
    end
    if not best or not camp.may_use(obs, best) then return false end
    d = { guid = best.guid, tries = 0 }
    memory.leaf = d
    say(obs, string.format("%s fell shut between us, %.0f yards off: opening it", best.name or tostring(best.entry), best.distance))
  end
  local door
  for _, o in ipairs(obs.objects or {}) do if o.guid == d.guid then door = o end end
  if not door or not door.ready then memory.leaf = nil return false end   -- open, or out of view
  if type(d.at) == "number" and obs.tick >= d.at and obs.tick - d.at < 16 then return false end   -- the click is on its way, as at the other doors
  if d.tries >= 3 then memory.leaf = nil return false end
  if door.distance > 4 then   -- the server refuses a click from further off
    if not obs.moving then wb.approach(door.guid, 3) end
    return true
  end
  if obs.moving then wb.stop() return true end
  d.tries, d.at = d.tries + 1, obs.tick
  wb.use_object(door.guid)
  return true
end

return M
