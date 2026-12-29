-- A ghost at the spirit healer's own place that does not see it: some steps off, and the healer is there.
-- The server shows a player what is about only once that player has moved from where it last looked, by 1 to 4.5 yards (more
-- players, more yards: AzerothCore, DynamicVisibility.h, requiredMoveDistanceSq). One raised at a graveyard, killed beside it and
-- released is put back on the very place, has moved nowhere, and is not shown the healer; we stood there and waited for it.
-- (The newcomers' fives in the Burning Steppes, 28 and 29 Dec 2026: Seldan, Tusnus, Zoldan, Polfay and Deldan, ghosts at
-- -7919 -1354 for fifteen to twenty-one hours, each raised by that healer once and killed within the minute. Seldan sent a few
-- steps away by hand on 29 Dec, 10:06:00: the healer in view one second later, at eleven yards, and Seldan up at 10:06:05.)
local M = {}
local AT, OFF = 4, 11   -- yards: as near as we go to a healer (party.lua), and where it was seen again

-- `d`: the death's own record (memory.died); `spot`: where the healer stands, and none is in view. True while it has the tick.
function M.step(obs, d, spot, say)
  if type(obs.x) ~= "number" or type(obs.y) ~= "number" then return false end
  local a = type(d.aside) == "table" and type(d.aside.x) == "number" and d.aside or nil
  if (spot.x - obs.x) ^ 2 + (spot.y - obs.y) ^ 2 > AT * AT then
    if a and obs.moving then return true end
    d.aside = nil
    return false
  end
  if obs.moving then return true end
  if not a then
    local n = type(d.asides) == "number" and d.asides or 0
    if n == 0 then say(string.format("at the spirit healer's place, %.0f %.0f, and none in view: some steps off, and back", spot.x, spot.y)) end
    local first
    for i = 0, 7 do   -- round the compass, another way each time
      local b = (n + i) * math.pi / 4
      local x, y, z = spot.x + OFF * math.cos(b), spot.y + OFF * math.sin(b), spot.z
      first = first or { x = x, y = y, z = z }
      if rawget(wb, "walkable") then x, y, z = wb.walkable(x, y, z, 1) end
      if x then a = { x = x, y = y, z = z } n = n + i break end
    end
    a = a or first
    d.aside, d.asides = a, n + 1
  end
  local ok, why = wb.move_to(a.x, a.y, a.z)
  if not ok and not (type(why) == "string" and string.find(why, "planning", 1, true)) then d.aside = nil end   -- no way there: the next
  return true
end

return M
