-- Which spirit healer a ghost asks. The server raises it not where it asks: of the graveyards of the zone the ghost stands in
-- it takes the one nearest the body, and only where that is the one nearest the ghost too does it rise where it stands
-- (tools/graveyards.py). Urkdan (Horde, 42), killed in Hillsbrad, went to the nearest healer, at Chillwind Camp, and was set
-- down at the Alliance's way out of Alterac Valley among four guards of 61 (27 Dec, 17:14).
--
--   include("healers").pick(obs, side, corpse, passed)
--     -> { x, y, z, down = { x, y, foe }, first = { x, y, foe } }, false where each sets us down among such as would kill
--        us, or nil where nothing is known. passed: those there was no way to, by "x y". first: the nearest one's place.
--
-- A place is one to rise at when nobody who attacks our side there is of our level or over: one rises at half health and
-- weakened. All our logs to 27 Dec, killed by creatures within a minute of rising: where nobody attacks 134 of 23,200, where
-- only weaker ones do 436 of 9,826, where one of our level or over does 1,016 of 9,004. (Which healer was asked is not in the
-- logs: taken to be the nearest to the body.) At Southshore 281 of 760 of the Horde, by creatures or players.
local M = {}
-- As far as a ghost comes in the six minutes life.lua gives it to a healer, at the seven yards a second of the living.
local REACH = 2520
local data
local function apart(ax, ay, bx, by) return math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2) end

-- Where healer h (a row of graveyards.lua) sets us down.
local function down(h, map, side, corpse)
  local horde = side == "horde"
  local here, body, dh, db = nil, nil, math.huge, math.huge
  for _, id in ipairs(data[side][h[horde and 4 or 5]] or {}) do
    local g = data.graves[id]
    if g[1] == map then
      local a, b = apart(g[2], g[3], h[1], h[2]), apart(g[2], g[3], corpse.x, corpse.y)
      if a < dh then here, dh = g, a end
      if b < db then body, db = g, b end
    end
  end
  if body == here then return { x = h[1], y = h[2], foe = h[horde and 6 or 7] } end
  return { x = body[2], y = body[3], foe = body[horde and 4 or 5] }
end

function M.pick(obs, side, corpse, passed)
  data = data or include("graveyards")
  local all = data.healers and data.healers[obs.map]
  if not all or not corpse or not corpse.x or side ~= "horde" and side ~= "alliance" then return nil end
  local near = {}
  for _, h in ipairs(all) do
    local d = apart(h[1], h[2], obs.x, obs.y)
    if d < REACH and not (passed and passed[string.format("%.0f %.0f", h[1], h[2])]) then near[#near + 1] = { h = h, d = d } end
  end
  if #near == 0 then return nil end
  table.sort(near, function(a, b) return a.d < b.d end)
  local first
  for _, n in ipairs(near) do
    local to = down(n.h, obs.map, side, corpse)
    first = first or to
    if to.foe < obs.level then return { x = n.h[1], y = n.h[2], z = n.h[3], down = to, first = first } end
  end
  return false, first
end

return M
