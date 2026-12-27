-- A door that fell shut between us in a fight or by a body.
-- The Chapel Door of the Cathedral closes by itself 299 seconds after it was
-- opened (gameobject_template 104591). The Alliance 36s fought in its frame
-- (2026-12-26 06:49:28, anchor 1066 1405, the door at 1070 1399): it shut, forty
-- of the healer's presses were refused for want of sight, the tank died a
-- yard from the healer, and the raise was refused from the same yard.
-- The server's sight counts doors, our map's does not. So: refused for want of
-- sight, and by the map nobody we could have meant is hidden: a shut door it
-- is, the nearest. Opened, by whoever it hinders.
-- Only a door we have seen open, and one no farther off than the refused spell
-- reaches: what hides the one it was meant for is nearer than that. (The
-- Deadmines, 2026-12-26 07:43 to 10:55: other things hide too, and the nearest
-- shut door was a Heavy Door 51 to 80 yards on. Forty-five times one of ours
-- set out for one more than thirty yards off, out of the fight and through
-- the miners; nineteen were dead within a minute, most in ten to twenty
-- seconds. Desfay, 10:55:21.)
local camp = include("camp")
local M = {}

local DOOR, NO_SIGHT = 0, 47
local IN_FIGHT = 0x80000   -- of unit_flags

-- How far the spell reaches that was refused for want of sight; nil: none was.
local function refused(obs)
  local reach
  for _, p in ipairs(obs.presses or {}) do
    if p.stage == "failed" and p.reason == NO_SIGHT and p.age and p.age < 1 then
      local f = p.spell and wb.spell(p.spell)
      reach = math.max(reach or 0, type(f) == "table" and type(f.range) == "number" and f.range or 0)
    end
  end
  return reach
end

-- The doors we have seen standing open, by guid. Every tick inside.
local function look(obs)
  if type(memory.stood_open) ~= "table" then memory.stood_open = {} end
  for _, o in ipairs(obs.objects or {}) do
    if o.type == DOOR and not o.ready and o.guid then memory.stood_open[o.guid] = true end
  end
  return memory.stood_open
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

-- By the ground too it is no farther than the spell reaches: else it stands on
-- another floor, or round the house, and hides nobody from us. "Planning": not
-- known yet, asked again. (Degzan, Uldaman, 2026-12-26 21:38:55 to 21:49: the
-- Temple Door 17 yards off is 25 yards below, 288 by the way there; not a step
-- was made, this took every tick, and the party stood ten minutes for its mage.)
local function near_on_foot(o, reach)
  if not rawget(wb, "path") then return true end
  local way, why = wb.path(o.x, o.y, o.z)
  if type(way) ~= "table" then return why == nil, why == "planning" end
  return not way.partial and (way.length or 0) <= reach
end

-- True while we are at it.
function M.step(obs, say)
  if not rawget(wb, "sight") or obs.dead or obs.ghost then return false end
  local stood = look(obs)
  local d = memory.leaf
  if type(d) ~= "table" or type(d.guid) ~= "string" then
    local reach = refused(obs)
    if not reach or hidden(obs) then return false end
    local best
    for _, o in ipairs(obs.objects or {}) do
      if o.type == DOOR and o.ready and stood[o.guid] and o.distance <= reach and (not best or o.distance < best.distance) and near_on_foot(o, reach) then best = o end
    end
    if not best or not camp.may_use(obs, best) then return false end
    -- Nor past one that is not in the fight: it would be on us alone.
    if include("on_way").first(obs, best, 0, function(u) return math.floor((u.unit_flags or 0) / IN_FIGHT) % 2 == 1 end) then return false end
    d = { guid = best.guid, tries = 0, reach = reach }
    memory.leaf = d
    say(obs, string.format("%s fell shut between us, %.0f yards off: opening it", best.name or tostring(best.entry), best.distance))
  end
  local door
  for _, o in ipairs(obs.objects or {}) do if o.guid == d.guid then door = o end end
  if not door or not door.ready then memory.leaf = nil return false end   -- open, or out of view
  local near, planning = true, nil
  if type(d.reach) == "number" then near, planning = near_on_foot(door, d.reach) end
  if type(d.reach) ~= "number" or not near and not planning then memory.leaf = nil return false end   -- begun before this rule, or no short way there any more
  if type(d.at) == "number" and obs.tick >= d.at and obs.tick - d.at < 16 then return false end   -- the click is on its way, as at the other doors
  if d.tries >= 3 then memory.leaf = nil return false end
  if door.distance > 4 then   -- the server refuses a click from further off
    if obs.moving then return true end
    local ok, why = wb.approach(door.guid, 3)
    if not ok and not string.find(tostring(why), "^planning") then memory.leaf = nil return false end   -- refused: it is not ours to stand for
    return true
  end
  if obs.moving then wb.stop() return true end
  d.tries, d.at = d.tries + 1, obs.tick
  wb.use_object(door.guid)
  return true
end

return M
