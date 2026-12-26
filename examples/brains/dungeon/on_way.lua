-- Who stands beside the way to the one we are going to pull: that one first.
--
-- (Blackfathom Deeps, dg4h, 2026-12-26 04:22:45: the tank came out of the
-- water below the Twilight's room and walked for a Voidwalker Minion in its
-- middle, past a Loreseeker and a Reaver at the edge. Thirteen came, tank,
-- healer and hunter dead. Every party before took those two first, and two
-- came. The pull takes the nearest it knows a way to, and an answer "no way"
-- given from the water is kept a minute.)
--
--   on_way.first(obs, unit, apart, skipped)   -- the one beside the way, and how far along; or nil
--
-- `apart`: this far from `unit` it is no part of its pack.
local field = include("field")
local M = {}
local SIDE = 12     -- yards to either side of the way
local HIGH = 6      -- and this much over or under it: another floor

-- The nearest of the way p-q to u, on the ground: yards off, yards from p.
local function off(p, q, u)
  local dx, dy = q[1] - p[1], q[2] - p[2]
  local l2 = dx * dx + dy * dy
  local t = l2 > 0 and math.max(0, math.min(1, ((u.x - p[1]) * dx + (u.y - p[2]) * dy) / l2)) or 0
  local x, y, z = p[1] + t * dx, p[2] + t * dy, p[3] + t * (q[3] - p[3])
  if math.abs(u.z - z) > HIGH then return nil end
  return math.sqrt((u.x - x) ^ 2 + (u.y - y) ^ 2), t * math.sqrt(l2)
end

function M.first(obs, unit, apart, skipped)
  if not rawget(wb, "path") or type(unit.x) ~= "number" or type(unit.z) ~= "number" then return nil end
  local way = wb.path(unit.x, unit.y, unit.z)
  if type(way) ~= "table" or way.partial or type(way.points) ~= "table" then return nil end
  local best, at
  for _, u in ipairs(obs.units) do
    if u.guid ~= unit.guid and field.real(u) and not u.is_player and type(u.x) == "number" and type(u.z) == "number" and
       field.gap(u, unit) >= apart and not skipped(u) then
      local p, gone, near, where = { obs.x, obs.y, obs.z }, 0, SIDE, nil
      for _, q in ipairs(way.points) do
        if type(q) ~= "table" or type(q[3]) ~= "number" then return nil end
        local d, along = off(p, q, u)
        if d and d <= near then near, where = d, gone + along end
        gone = gone + math.sqrt((q[1] - p[1]) ^ 2 + (q[2] - p[2]) ^ 2)
        p = q
      end
      if where and (not at or where < at) then best, at = u, where end
    end
  end
  return best, at
end

return M
