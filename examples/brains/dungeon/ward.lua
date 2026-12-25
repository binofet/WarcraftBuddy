-- Somebody we walk with (a stop with `follow`) stands where he is struck: he
-- does not fall back with us. (The Horde 19s, the Disciple of Naralex's walk,
-- 2026-12-25: the tank fell back about 35 yards at 15:27:12 with seven more
-- joined; the Disciple stood among them, was dead at 15:27:50, and Mutanus
-- the Devourer never came.) So the fight is where he is.
local M = {}

local SEEN = 60      -- yards: as far as escorted() reads what is on him
M.FROM = 10          -- yards between our place and him before it moves to him
M.REACH = 12         -- yards the tank may stand from him in such a fight
M.CALLER = 15        -- yards from him: a caller farther off is not gone to

-- Him, alive and in view and struck by one of the enemies; or nil.
function M.struck(obs, chore, foes)
  local who = type(chore) == "table" and type(chore.following) == "string" and chore.following
  if not who then return nil end
  local him
  for _, u in ipairs(obs.units or {}) do
    if u.guid == who and not u.dead and (u.health or 0) > 0 and type(u.x) == "number" and type(u.y) == "number" and (u.distance or 999) <= SEEN then him = u end
  end
  if not him then return nil end
  for _, u in ipairs(foes or {}) do if u.target == who and not u.dead then return him end end
  return nil
end

return M
