-- Off bad ground, the tank does not leave his healer behind: of the bearings that lead out of it, the one nearest the
-- straight way off from which the healer sees him, and that ends no farther from the healer than he stands now (or than the step
-- itself is long). With none, the one that ends nearest the healer.
-- (Ragdan's five, Maraudon, 29 Dec 2026, 04:26:47 to 04:27:23: four Noxious Slimes, a cloud every few seconds; six steps
-- straight away from the clouds, 45 yards in all; the healer without sight of the tank from the eighteenth second, at 29, 35, 37
-- and 49 yards, the clouds in the way between; dead. In our logs to that day 24 fights of the five parties lost their tank,
-- and in 11 of them he, or others, had stepped off ground five times or more and the healer had lost sight of him.)
--
-- And the healer the same way toward the tank: never so that the ground lies between the two, as nobody walks over it for as
-- long as it lies. (The same five, with the tank's part of this in it, 29 Dec 2026, 12:40:10 to 12:40:26: one cloud between
-- them, the tank off it to the one side, the healer to the other; "no sight of the tank, 32 yards: stepping up", the clouds
-- in the way for 70 seconds more; no heal in twelve seconds, and the tank dead.)
local field = include("field")
local M = {}

-- Our healer (or `role`), alive and in view, from the party's frames; nil otherwise.
function M.healer(obs, role)
  for _, m in ipairs(obs.party or {}) do
    local h = type(memory.heard) == "table" and memory.heard[string.lower(m.name or "")]
    if type(h) == "table" and h.role == (role or "healer") and h.map == obs.map and not m.dead and m.in_view ~= false and type(m.x) == "number" and type(m.y) == "number" then return m end
  end
end

-- `spots`: { x, y, z, dot }, all out of the ground's reach; `dot`: how near the straight way off. Nil: none to choose from.
-- Where the walking map knows the place, only spots one can stand on. (The same fight, at its end: "cannot go to 852 -233: the
-- destination is not on walkable ground", three times.)
-- `grounds`, `reach(g)`: what we step off; first of all, spots from which the straight way to the other crosses none of it.
local function between(s, to, grounds, reach)
  local dx, dy = to.x - s.x, to.y - s.y
  local long = dx * dx + dy * dy
  for _, g in ipairs(grounds) do
    local part = long > 0 and math.max(0, math.min(1, ((g.x - s.x) * dx + (g.y - s.y) * dy) / long)) or 0
    if math.sqrt((s.x + dx * part - g.x) ^ 2 + (s.y + dy * part - g.y) ^ 2) < reach(g) then return true end
  end
  return false
end

function M.pick(obs, spots, healer, step, grounds, reach)
  local on = {}
  for _, s in ipairs(rawget(wb, "walkable") and spots or {}) do
    local x, y, z = wb.walkable(s.x, s.y, s.z, 1)   -- a yard: the least it takes
    if x then on[#on + 1] = { x = x, y = y, z = z, dot = s.dot } end
  end
  if #on > 0 then spots = on end
  if grounds then
    local clear = {}
    for _, s in ipairs(spots) do if not between(s, healer, grounds, reach) then clear[#clear + 1] = s end end
    if #clear > 0 then spots = clear end
  end
  local most = math.max(field.gap(obs, healer), step)
  local best, near, least
  for _, s in ipairs(spots) do
    local d = field.gap(s, healer)
    local seen = not (rawget(wb, "sight") and wb.sight(s.x, s.y, s.z, healer.x, healer.y, healer.z or s.z) == false)
    if seen and d <= most and (not best or s.dot > best.dot) then best = s end
    if not least or d < least then near, least = s, d end
  end
  return best or near
end

return M
