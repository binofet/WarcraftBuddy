-- The tank alone at the entrance, the others deep inside and not coming: it
-- goes to them only by a whole way that nobody watches. (Ouldan, the Slave
-- Pens, 2026-12-26: risen at the entrance, the four past a leap with no way
-- back up; 311 yards to them alone after two minutes, and four Bogstroks on
-- the way killed it at 14:08:22.) If there is no such way the run is over for
-- all: out by the door here, and there by the stone.
local M = {}

local BY = 60      -- yards: one of ours nearer than this is with us (as party.lua counts the near)

function M.alone(obs)
  for _, m in ipairs(obs.party or {}) do
    if not m.dead and m.in_view and (m.distance or 999) < BY then return false end
  end
  return true
end

-- Asked when we would set out for `m`, and each tick on the way there. True: we do not.
function M.stays(obs, here, m, say, leave)
  local run = memory.run
  if not here or obs.map ~= here.map or type(run) ~= "table" or (run.pulls or 0) == 0 or not M.alone(obs) then return false end
  local why, asking = include("far_body").no_way(obs, m)
  if not why then return false end
  if asking then return true end   -- the way there is being planned: neither off nor out yet
  say(obs, string.format("alone, and %s %.0f yards off does not come: %s; not going there alone, all of us out", string.lower(m.name or "one of ours"), m.distance or 0, why))
  leave()
  return true
end

return M
