-- Nothing that it dares to fight: on to what it can do. It sees places nobody showed it, which is experience, by ways
-- off the ground of those it does not dare, and takes the quests of whoever it meets there.
--   first.step(obs, go) -> true while on such a walk
--
-- What a character dares is its class's measure times its nerve, and a lone creature of its own level is 1 (quest.lua,
-- dares_nothing). At level 1 there is nothing weaker. Of the twenty born on 31 Dec the five under 1 took 68 and 94
-- minutes to level 2, or had not come there in eleven hours; the other fifteen took four to seven minutes. The three that
-- had not searched at random, and one died 18 times among creatures of level 5 and 6. The nerve stays as it was born (the
-- owner, 1 Jan: no floor under it; they "fall back on what they can do").
--
-- The first step of a wider rule (the owner, 1 Jan): a character moves on when its area's quests are used up or nothing
-- there suits it, at any level. Here the one reason is that it dares nothing, and the walks known are those of the starting
-- valleys (first_walks.lua): for each race one from its starting place with as little as can be in reach of hostile creatures above
-- level 1, with more than level 2 takes. Nobody can have found so much elsewhere that the rest is too little: what was
-- found elsewhere is experience too. Another reason is another line in `reason`, other ground another table.
local M = {}
local travel, quest = include("travel"), include("quest")

local walks
local function walk_of(obs)
  if walks == nil then
    local ok, t = pcall(include, "first_walks")
    walks = ok and type(t) == "table" and t or {}
  end
  for _, w in ipairs(walks) do
    if w.map == obs.map then for _, r in ipairs(w.races) do if r == obs.race then return w.points end end end
  end
end

local function nearest(obs, points)
  local at, least
  for i, p in ipairs(points) do
    local d = math.sqrt((p[1] - obs.x) ^ 2 + (p[2] - obs.y) ^ 2)
    if not least or d < least then at, least = i, d end
  end
  return at, least
end

-- The next place worth seeing after number `i` of the walk.
local function next_area(points, i)
  for n = i + 1, #points do if points[n][4] then return n end end
end

-- Why it should move on, or nil.
local function reason(obs)
  if quest.dares_nothing(obs) then return "dares nothing here" end
end

function M.step(obs, go)
  if obs.in_combat or obs.dead or obs.ghost then return false end
  local w = memory.first_walk
  local why = reason(obs)
  if not why then
    if type(w) == "table" and w.area and not w.done then wb.log(string.format("the walk is over at level %d: there are creatures it dares", obs.level)) end
    memory.first_walk = nil
    return false
  end
  if type(w) ~= "table" or type(w.to) ~= "number" then w = { to = 0 } end
  if w.done then return false end
  local points = walk_of(obs)
  if not points then return false end
  local deaths = (memory.stats or {}).deaths or 0
  if not w.area then
    w.area, w.to, w.deaths = next_area(points, 0), 0, deaths
    if not w.area then return false end
    memory.first_walk = w
    wb.log(string.format("%s: on to see places, %s first", why, points[w.area][5]))
  end
  local function on(how)                     -- each place once, found or not
    wb.log(string.format("%s: %s, experience %d", points[w.area][5], how, wb.xp and wb.xp() or 0))
    w.area = next_area(points, w.area)
    if not w.area then w.done = true wb.log("no more places on the first walk") return false end
    return true
  end
  -- Killed on the way to one: that one is left. And from wherever we rise, back to the walk where it is nearest.
  if deaths > (w.deaths or deaths) then
    w.deaths, w.to, w.at = deaths, 0, nil
    if not on("killed on the way") then return false end
  end
  if w.to == 0 or not points[w.to] then w.to = nearest(obs, points) end
  if quest.talk(obs) then return true end      -- in sight of the walk: a quest to take or hand in
  local function off(q, x, y) return math.sqrt((x - q.x) ^ 2 + (y - q.y) ^ 2) > 150 end
  local p = points[w.to]
  -- Drawn off it (a flight from players, a fight): to where it is nearest now, and that one is kept until we are there. No
  -- leg is as long as 150 yards (tools/first_walks.py), so further than that from where the walk last had us, and from the
  -- next place, we are not on it. The next place alone does not say so: from the edge of Camp Narache the ground below is
  -- 42 yards off and 827 by the way round, and 150 yards out Hakoda was sent back to the edge, for 45 minutes (1 Jan 2027).
  local last = w.at
  if not (type(last) == "table" and last.x and last.y) or off(obs, last.x, last.y) then
    w.back = nil
    if off(obs, p[1], p[2]) then
      w.to = nearest(obs, points)
      p = points[w.to]
      w.back = off(obs, p[1], p[2]) or nil
    end
  end
  local far = w.back
  -- No way back to it from about here: the hearthstone, or what else life has for us until we are somewhere else.
  local cut = w.cut
  if far and type(cut) == "table" and math.sqrt((cut.x - obs.x) ^ 2 + (cut.y - obs.y) ^ 2) < 150 then return false end
  w.at = { x = obs.x, y = obs.y }
  local state = go(obs, { map = obs.map, x = p[1], y = p[2], z = p[3] }, 5)
  if state == "going" then return true end
  w.back = nil
  if state ~= "there" then w.at = nil end      -- no way: where the walk is nearest is asked anew
  if far and state ~= "there" then
    w.cut = { x = obs.x, y = obs.y }
    return travel.home(obs, "no way back to the first walk") and true or false
  end
  w.cut = nil
  if w.to == w.area then return on(state == "there" and "seen" or "no way there") end
  w.to = w.to + (w.to < w.area and 1 or -1)
  return true
end

return M
