-- The tank in the water, on his way back to where we fight, the swim refused
-- for a wall: the walk that is left to us may start on a ledge over our head
-- and end behind that wall, some yards short. (Blackfathom Deeps, dg3h,
-- 2026-12-26 04:42:59: from -408 318 -61 up onto a sill at -405 315 -56, five
-- yards from the place and the wall between; every heal and taunt refused
-- "line of sight", the healer four yards off with mana to spare, hunter and
-- tank dead. By the dungeon's own geometry the healer had sight of the water
-- under the wall, where he had come from.) Such a way is not walked: we fight
-- where we are, and that is the place.
-- "here": fight here; "wait": the way is still asked for; false: walk it.
local M = {}

function M.stop(obs, place, say)
  local swimming = rawget(wb, "swimming")
  if not swimming or not swimming() or not rawget(wb, "path") or not rawget(wb, "sight") or type(place.z) ~= "number" then return false end
  local way, why = wb.path(place.x, place.y, place.z)
  if way == nil and why == "planning" then   -- three seconds for the answer, then the walk as before
    local w = memory.behind_wall
    if type(w) ~= "table" or w.x ~= place.x or type(w.since) ~= "number" or obs.tick < w.since or obs.tick - w.since > 80 then
      w = { x = place.x, since = obs.tick }
      memory.behind_wall = w
    end
    if obs.tick - w.since > 12 then return false end
    return "wait"
  end
  local e = type(way) == "table" and way.partial and type(way.points) == "table" and way.points[#way.points]
  if type(e) ~= "table" or type(e[3]) ~= "number" or wb.sight(e[1], e[2], e[3], place.x, place.y, place.z) ~= false then return false end
  memory.behind_wall = nil
  say(obs, string.format("the way back to %.0f %.0f ends behind a wall, at %.0f %.0f: we fight here, in the water", place.x, place.y, e[1], e[2]))
  return "here"
end

return M
