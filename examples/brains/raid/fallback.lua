-- Set upon while others sleep near: where to fall back to.
--
--   fallback.place(near, back, x, y)   near: the living who are not in the fight yet, each with x and y
--                                x, y: where we stand; back(yards): the place so far back along our own way, or nil
--                                returns a place, how many yards back it is and how many slept near; or nil: stay
--
-- A pack we pull is fought 25 yards back in the Ruins. One that came to us while we waited for somebody
-- was fought where it met us: the next packs were in it at 11 to 34 seconds, from 26 to 46 yards off, up
-- to sixteen at once, and both halves died of it (29 Dec 23:06, 23:07 and 23:43; twenty who joined counted).
local M = {}
M.NEAR = 46                      -- yards: the farthest off that one of those twenty was seen joining
local STEPS = { 25, 40, 60 }     -- yards back: as for a pull of ours, then what the farthest of them needs, then more

local function count(near, x, y)
  local n = 0
  for _, u in ipairs(near) do if (u.x - x) ^ 2 + (u.y - y) ^ 2 < M.NEAR ^ 2 then n = n + 1 end end
  return n
end

function M.place(near, back, x, y)
  local now = count(near, x, y)
  if now == 0 then return nil end
  local best, yards, fewest
  for _, s in ipairs(STEPS) do
    local p = back(s)
    local n = p and count(near, p.x, p.y)
    if n and n < now and (not fewest or n < fewest) then best, yards, fewest = p, s, n end
    if fewest == 0 then break end
  end
  if best then return best, yards, now end
end

return M
