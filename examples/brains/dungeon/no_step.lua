-- An approach to a living foe that the client refuses: its reason is said, and
-- where a whole way leads there it is walked. (Ghaz'an, the Underbog, dg5a,
-- 2026-12-26 19:59:34 to 20:00:41: his Tail Sweep threw mage, hunter and
-- warlock to 40 yards from him; the three stood there 66 seconds, no step and
-- no spell, and no line said why. Tank and healer died. Our map has a whole
-- way of 41 yards from each of the three places. Fifty-two such standstills of
-- twenty seconds and more in our logs, ten at the Black Stalker, who throws
-- too.) Known: the client keeps an answer "cannot get closer" for a minute for
-- the same place and goal. Not known: whether it was that; the line will tell.
local M = {}

local SAID = 40     -- ticks between two lines of one foe: as "behind", every ten seconds

local function gap(a, b) return math.sqrt((a[1] - b[1]) ^ 2 + (a[2] - b[2]) ^ 2) end

-- `seen`: the unit; `yards`: how near; `why`: the client's word; `walk`: the
-- bare walk. True when we walk after all.
function M.walk(seen, yards, why, walk)
  if type(seen) ~= "table" or not seen.hostile or seen.dead or type(seen.x) ~= "number" or type(seen.y) ~= "number" or type(seen.distance) ~= "number" then return false end
  yards = type(yards) == "number" and yards or 3
  if seen.distance <= yards + 1 then return false end      -- there already: it only turned us
  why = tostring(why or "no reason given")
  if string.find(why, "planning", 1, true) then return false end
  local way = rawget(wb, "path") and wb.path(seen.x, seen.y, seen.z)
  local whole = type(way) == "table" and not way.partial and type(way.points) == "table" and #way.points >= 2
  local tick = type(memory.last_tick) == "number" and memory.last_tick or 0
  local s = memory.no_step
  if type(s) ~= "table" or s.guid ~= seen.guid or type(s.tick) ~= "number" or tick < s.tick or tick - s.tick >= SAID then
    memory.no_step = { guid = seen.guid, tick = tick }
    wb.log(string.format("DG %.1f no step toward %s, %.0f yards off: %s; %s", memory.now or 0, seen.name or tostring(seen.entry), seen.distance,
                         (string.gsub(why, "%s+$", "")), whole and "a whole way leads there: walked" or "no whole way either"))
  end
  if not whole then return false end
  -- The first place on the way that is near enough, on the leg that gets there.
  local goal, before = { seen.x, seen.y }, nil
  for _, p in ipairs(way.points) do
    if type(p) ~= "table" or type(p[1]) ~= "number" or type(p[2]) ~= "number" then return false end
    if before and gap(p, goal) <= yards then
      local a, b = 0, 1       -- halved eight times: to a tenth of a yard on a leg of 25
      for _ = 1, 8 do
        local m = (a + b) / 2
        if gap({ before[1] + (p[1] - before[1]) * m, before[2] + (p[2] - before[2]) * m }, goal) <= yards then b = m else a = m end
      end
      local z0, z1 = before[3] or seen.z or 0, p[3] or seen.z or 0
      return walk(before[1] + (p[1] - before[1]) * b, before[2] + (p[2] - before[2]) * b, z0 + (z1 - z0) * b) and true or false
    end
    before = p
  end
  return false
end

return M
