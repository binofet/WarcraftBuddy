-- A planted thing that mends the enemy (the instance's row, `mends`, by its
-- entry): those of us who shoot kill it before anything else, and nobody
-- steps off it. (The Slave Pens, dg5h, 2026-12-26 04:51-04:53: Mennu's
-- Healing Ward, five health, gave him 17,498 of his 75,174 back in seven
-- beats; each of us walked away from it as from a mine, and the healer was
-- dry with a third of him left.)
local M = {}
M.REACH = 30   -- yards

function M.is(here, u)
  return type(here) == "table" and type(here.mends) == "table" and type(u) == "table" and here.mends[u.entry] == true
end

-- The nearest one standing in reach and in sight, or nil.
function M.first(obs, here)
  if type(here) ~= "table" or type(here.mends) ~= "table" then return nil end
  local best
  for _, u in ipairs(obs.units or {}) do
    if M.is(here, u) and u.hostile and not u.dead and (u.health or 0) > 0 and type(u.distance) == "number" and u.distance <= M.REACH and
       (not best or u.distance < best.distance) and not (rawget(wb, "sight") and wb.sight(u.guid) == false) then best = u end
  end
  return best
end

return M
