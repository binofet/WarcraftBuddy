-- Who sees our rogue in stealth, and from where: the server's own rule
-- (AzerothCore, WorldObject::CanDetectStealthOf), not a guessed distance.
--   within 1.5 yards: always, before or behind;
--   else only in the half circle before it, as far as
--   0.3 yards x (30 + 5 x (its level - 1) - the rogue's stealth) + its reach.
-- Stealth is worth 5 at level 1 and 5 more a level (Spell.dbc, 1784: 4 + 1,
-- 5 a level), so 5 x the rogue's level: one of our own level sees 7.5 yards
-- and its reach, each level more 1.5 yards further. What a creature may have
-- besides against stealth is not known here.
local M = {}

local CLOSE = 1.5   -- alwaysDetectDistance, same place
local REACH = 1.5   -- DEFAULT_COMBAT_REACH, for a unit whose own is not known

function M.range(unit, level)
  return math.max(0, 0.3 * (25 + 5 * ((unit.level or level) - level))) + ((unit.reach or 0) > 0 and unit.reach or REACH)
end

function M.sees(unit, p, level)
  if type(unit.x) ~= "number" or type(p.x) ~= "number" then return false end
  local dx, dy = p.x - unit.x, p.y - unit.y
  local d = math.sqrt(dx * dx + dy * dy)
  if d < CLOSE then return true end
  if dx * math.cos(unit.facing or 0) + dy * math.sin(unit.facing or 0) < 0 then return false end
  return d <= M.range(unit, level)
end

-- The first of `list` that would see the rogue on that way, and where.
function M.seen(list, from, way, level)
  local a = from
  for _, b in ipairs(way) do
    local n = math.max(1, math.ceil(math.sqrt((b.x - a.x) ^ 2 + (b.y - a.y) ^ 2)))   -- looked at every yard
    for i = 0, n do
      local p = { x = a.x + (b.x - a.x) * i / n, y = a.y + (b.y - a.y) * i / n }
      for _, u in ipairs(list) do if not u.dead and M.sees(u, p, level) then return u, p end end
    end
    a = b
  end
end

-- The rogue's way from where it stands to `back`, the spot behind `unit`,
-- unseen by all of `list` (the unit in it): straight; else by the side of it,
-- the nearer side first, as far out as it takes, to beyond the sight of the
-- farthest of them. `spare` is how near to a place a walk ends. The points, or
-- nil with who would see it and where.
function M.way(unit, from, back, level, spare, list)
  local way = { back }
  local who, at = M.seen(list, from, way, level)
  if not who then return way end
  local f = unit.facing or 0
  local lx, ly = -math.sin(f), math.cos(f)
  local near = (from.x - unit.x) * lx + (from.y - unit.y) * ly >= 0 and 1 or -1
  local least, most = M.range(unit, level) + spare, 0
  for _, u in ipairs(list) do
    if not u.dead and type(u.x) == "number" then
      local d = math.sqrt((u.x - from.x) ^ 2 + (u.y - from.y) ^ 2)
      -- Only those no farther from it than the rogue is: what stands beyond is not walked round.
      local gap = math.sqrt((u.x - unit.x) ^ 2 + (u.y - unit.y) ^ 2)
      if gap <= d then most = math.max(most, gap + M.range(u, level) + spare) end
    end
  end
  for off = least, math.max(least, most), 1 do
    for _, side in ipairs({ near, -near }) do
      way = { { x = unit.x + side * off * lx, y = unit.y + side * off * ly, z = unit.z }, back }
      if not M.seen(list, from, way, level) then return way end
    end
  end
  return nil, who, at
end

return M
