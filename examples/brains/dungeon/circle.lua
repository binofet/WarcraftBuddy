-- Out of a foe's reach without leading it away. Straight away from it is the
-- shortest step, but one that comes after us stays as near as before, and
-- the next step is again straight away: the rogue of the Horde 32s, a
-- Scarlet Evoker with its Fire Shield six yards behind him, walked 25 yards
-- into the next pack (the Armory, 2026-12-25 16:21:54 to 16:22:01; three more
-- in the fight, the healer dry, the tank dead at 16:23:23). So where that
-- step ends six yards farther from the tank than it is long, we go round the foe
-- instead: to the place at the same distance from it, a quarter turn at most
-- from where we stand, that is nearest the tank.
local M = {}
local TETHER = 6   -- yards from the tank, over the step itself

-- `from`: the foe; `out`: yards from it we go to; `lead`: the tank's name.
function M.place(obs, from, out, lead)
  local dx, dy = obs.x - from.x, obs.y - from.y
  local d = math.sqrt(dx * dx + dy * dy)
  if d < 0.5 then dx, dy, d = 1, 0, 1 end
  dx, dy = dx / d, dy / d
  local place = { x = from.x + dx * out, y = from.y + dy * out, z = obs.z }
  local tank
  for _, m in ipairs(obs.party or {}) do
    local u = type(m.name) == "string" and string.lower(m.name) == lead and m.unit and obs.units[m.unit]
    if u and not u.dead and type(u.x) == "number" and type(u.y) == "number" then tank = u end
  end
  if not tank then return place end
  local function off(p) return math.sqrt((p.x - tank.x) ^ 2 + (p.y - tank.y) ^ 2) end
  local best = off(place)
  if best <= out + TETHER then return place end
  for turn = -90, 90, 15 do
    local a = math.rad(turn)
    local p = { x = from.x + (dx * math.cos(a) - dy * math.sin(a)) * out, y = from.y + (dx * math.sin(a) + dy * math.cos(a)) * out, z = obs.z }
    if off(p) < best - 0.01 then place, best = p, off(p) end
  end
  return place
end

return M
