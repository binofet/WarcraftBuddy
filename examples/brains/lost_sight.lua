-- An enemy that has us, and that class.lua gave up on for want of sight (class.avoided), is not stood by: we walk off to
-- where it must come round to us, and fight it there. A warlock (Nixwick) stood an hour and a half at 29 health, in combat
-- with a Twilight Geomancer 1.8 yards off behind a thin cave wall, every spell refused (47, line of sight): Searing Gorge,
-- 31 Dec, Bolvar's find. The map (wb.sight) did not call it hidden, or nothing would have been pressed: only what the
-- server refused counts here.
--
--   lost.here(obs, foe)   -- given up on for sight, and we still stand where it was
--   lost.step(obs, foe)   -- true while walking off from there; false: fight it
local class = include("class")
local M = {}

local APART = 5                                 -- yards from there before class.lua presses at it again (its `unseen`)
local STEP = 10                                 -- those, and as much again: out of a weapon's reach, so that it has to come
local WALK = 40                                 -- ticks a walk may take: ten yards are done in six
local AWAY = { 0, 45, -45, 90, -90, 135, -135, 180 }      -- degrees from straight away from it

function M.here(obs, foe)
  local u = memory.sight_lost
  return type(u) == "table" and u.guid == foe.guid and class.avoided(obs, foe.guid) and (obs.x - u.x) ^ 2 + (obs.y - u.y) ^ 2 < APART ^ 2
end

-- No nearer to another enemy than we stand now.
local function quiet(obs, foe, x, y)
  for _, u in ipairs(obs.units or {}) do
    if u.hostile and not u.dead and u.guid ~= foe.guid and u.target ~= obs.guid and u.x and u.y then
      local now, there = (u.x - obs.x) ^ 2 + (u.y - obs.y) ^ 2, (u.x - x) ^ 2 + (u.y - y) ^ 2
      if there < now and there < (4 * STEP) ^ 2 then return false end
    end
  end
  return true
end

function M.step(obs, foe)
  local w = memory.walk_off
  if type(w) ~= "table" or w.guid ~= foe.guid or obs.tick < w.tick then w = nil end
  if w and w.going then
    if obs.tick - w.tick < 2 or obs.moving and obs.tick - w.tick < WALK then return true end
    w.going = nil
  end
  if not M.here(obs, foe) then return false end
  w = w or { guid = foe.guid, n = 0 }
  w.tick = obs.tick
  memory.walk_off = w
  -- One way a tick; each refused place takes the next, and after all of them the same ones farther out.
  local turn, yards = math.rad(AWAY[w.n % #AWAY + 1]), STEP * (math.floor(w.n / #AWAY) + 1)
  local a = (foe.x and foe.y and (foe.x ~= obs.x or foe.y ~= obs.y)) and math.atan2(obs.y - foe.y, obs.x - foe.x) or 0
  local x, y = obs.x + yards * math.cos(a + turn), obs.y + yards * math.sin(a + turn)
  local way, why
  if rawget(wb, "path") then
    way, why = wb.path(x, y, obs.z)
    if way == nil and why == "planning" then return true end
  end
  w.n = w.n + 1
  if why == nil and not (type(way) == "table" and way.partial) and quiet(obs, foe, x, y) then
    wb.move_to(x, y, obs.z)
    w.going = true
    wb.log(string.format("lost sight of %s, %.0f yd off: %.0f yd away from there, for it to come round", foe.name or foe.guid, foe.distance or 0, yards))
  end
  return true
end

return M
