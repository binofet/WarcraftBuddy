-- Which spirit healer a ghost asks. The server raises it not where it asks: of the graveyards of the zone the ghost stands in
-- it takes the one nearest the body, and only where that is the one nearest the ghost too does it rise where it stands
-- (tools/graveyards.py). Urkdan (Horde, 42), killed in Hillsbrad, went to the nearest healer, at Chillwind Camp, and was set
-- down at the Alliance's way out of Alterac Valley among four guards of 61 (27 Dec, 17:14).
--
--   include("healers").pick(obs, side, corpse, passed, ways)
--     -> { x, y, z, way, down = { x, y, foe } }, first: the one to ask, how many yards to it, and where the nearest that can
--        be reached sets us down; "planning": ask again next tick; or nil where nothing is known. passed: those there was no
--        way to, by "x y". ways: a table of the caller's, kept until the choice is made (the ways already planned).
--
-- The nearest, unless it sets us down among such as would kill us and another, that does not, costs less than one more death
-- would: by the way there, not by the line. Sortok (51, 28 Dec, 03:55) was sent to one 820 yd off by the line, 6,800 by the
-- way, and was a ghost for over half an hour.
--
-- A place is one to rise at when nobody who attacks our side there is of our level or over: one rises at half health and
-- weakened. All our logs to 27 Dec, killed by creatures within a minute of rising: where nobody attacks 134 of 23,200, where
-- only weaker ones do 436 of 9,826, where one of our level or over does 1,016 of 9,004. (Which healer was asked is not in the
-- logs: taken to be the nearest to the body.) At Southshore 281 of 760 of the Horde, by creatures or players.
local M = {}
-- What a death costs, in seconds a ghost: the mean of the residents' 21,857 in the logs to 28 Dec, 04:27 (the newcomers'
-- 67,471: 96). Gear and weakness come on top, but not every rising among them is a death: so this is the most to give.
local DEATH = 114
local PACE = 7                                     -- yards a second of the living, where the client does not say our speed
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

-- Yards to healer h: false where the planner gives no whole way, nil while it plans.
local function way_to(h, line, ways)
  if line < 30 or not rawget(wb, "path") then return line end
  local key = string.format("%.0f %.0f", h[1], h[2])
  if ways[key] == nil then
    local way, why = wb.path(h[1], h[2], h[3])
    if not way and type(why) == "string" and string.find(why, "planning", 1, true) then return nil end
    if not way and why == "no navigation data" then return line end
    ways[key] = way and not way.partial and way.length or false
  end
  return ways[key]
end

function M.pick(obs, side, corpse, passed, ways)
  data = data or include("graveyards")
  ways = ways or {}
  local all = data.healers and data.healers[obs.map]
  if not all or not corpse or not corpse.x or side ~= "horde" and side ~= "alliance" then return nil end
  local near = {}
  for _, h in ipairs(all) do
    if not (passed and passed[string.format("%.0f %.0f", h[1], h[2])]) then near[#near + 1] = { h = h, d = apart(h[1], h[2], obs.x, obs.y) } end
  end
  table.sort(near, function(a, b) return a.d < b.d end)
  local function one(n, to, way) return { x = n.h[1], y = n.h[2], z = n.h[3], way = way, down = to } end
  local first, best, most
  for i, n in ipairs(near) do
    if best and n.d >= most then break end         -- no way is shorter than the line
    local to = down(n.h, obs.map, side, corpse)
    if i == 1 and to.foe < obs.level then return one(n, to, n.d), to end
    if not first or to.foe < obs.level then
      local way = way_to(n.h, n.d, ways)
      if way == nil then return "planning" end
      if way and not first then
        first, best = to, one(n, to, way)
        if to.foe < obs.level then return best, to end
        local speed = type(obs.run_speed) == "number" and obs.run_speed > 0 and obs.run_speed or PACE
        most = way + DEATH * speed
      elseif way and way < most then
        best, most = one(n, to, way), way
      end
    end
  end
  return best, first
end

return M
