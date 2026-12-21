-- Getting from place to place, for both factions.
--
--   local travel = include("travel")
--   travel.to(obs, { map=, x=, y=, z= }, within)  -- one call a tick: "there", "going" or "stuck"
--
-- "stuck" is an answer, not an end: the caller should go and do something
-- else for a while. Calling again later starts afresh.

local M = {}

local PROGRESS_TICKS = 24     -- six seconds without moving two yards: blocked
local REPLAN_TICKS = 60       -- ask for the route again this often on the way
local GIVE_UP = 5             -- blocked this many times in a row on one journey

-- A place off a map has no height of its own: tried in turn above and below.
local HEIGHTS = { 0 }
for i = 1, 14 do HEIGHTS[2 * i], HEIGHTS[2 * i + 1] = 11 * i, -11 * i end

local function state()
  memory.travel = memory.travel or {}
  return memory.travel
end

local function flat(ax, ay, bx, by)
  return math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2)
end

function M.distance(obs, place)
  if place.map and place.map ~= obs.map then return math.huge end
  return flat(obs.x, obs.y, place.x, place.y)
end

-- Off the line for a moment: a point a dozen yards away, a different side each time.
local function sidestep(obs, s)
  local a = (s.blocked * 2.39996) + (tonumber(string.sub(obs.guid, -4), 16) or 0)
  wb.move_to(obs.x + 12 * math.cos(a), obs.y + 12 * math.sin(a), obs.z)
  s.aside = obs.tick + 10
end

-- ---------------------------------------------------------------- ground that killed us

local KEEP_OFF = 60           -- yards from where we died twice at this level
local EDGE = 15               -- this close to that ring and still nearing it: do not go in

-- The closed place (quest.lua's record of our deaths) that this journey would
-- cross. Not when we stand in it already, or when it is where we are going.
-- The route itself is not known here: only the straight line, and that we near.
local function in_the_way(obs, s, x, y)
  local hit
  s.off = s.off or {}
  for i, f in ipairs(memory.quest and memory.quest.falls or {}) do
    if (f.times or 0) >= 2 and obs.level <= f.level and f.map == obs.map and not (f.pass and obs.tick < f.pass) then
      local d = flat(obs.x, obs.y, f.x, f.y)
      if d > KEEP_OFF and d < 200 and flat(x, y, f.x, f.y) > KEEP_OFF then
        local lx, ly = x - obs.x, y - obs.y
        local t = ((f.x - obs.x) * lx + (f.y - obs.y) * ly) / math.max(lx * lx + ly * ly, 1)
        t = math.max(0, math.min(1, t))
        local edge = d < KEEP_OFF + EDGE and s.off[i] and d < s.off[i] - 0.2
        if edge or flat(obs.x + t * lx, obs.y + t * ly, f.x, f.y) < KEEP_OFF then
          if not hit or d < hit.d then hit = { f = f, d = d, edge = edge } end
        end
      end
      s.off[i] = d
    end
  end
  return hit
end

-- One leg along the ring, on the side that is nearer to where we are going.
local function go_round(obs, s, f, x, y)
  local from = math.atan2(obs.y - f.y, obs.x - f.x)
  local turn = (math.atan2(y - f.y, x - f.x) - from) % (2 * math.pi)
  local side = turn <= math.pi and 1 or -1
  for _, way in ipairs({ side, -side }) do
    local a = from + way * math.pi / 4
    local rx, ry = f.x + (KEEP_OFF + 35) * math.cos(a), f.y + (KEEP_OFF + 35) * math.sin(a)
    for h = 1, 7 do
      local ok, why = wb.move_to(rx, ry, obs.z + HEIGHTS[h])
      if ok or (why and string.find(why, "planning", 1, true)) then
        s.round = { x = rx, y = ry, till = obs.tick + 100 }
        return true
      end
    end
  end
  return false
end

-- Turned back at the edge. After many times we go through: better a fight
-- than standing before it until the next level.
local function turn_back(obs, s, f)
  f.refused = (f.refused or 0) + 1
  if f.refused >= 20 then f.refused, f.pass = 0, obs.tick + 1200 end
  wb.stop()
  s.x, s.round = nil, nil
  return "stuck"
end

function M.to(obs, place, within)
  local s = state()
  within = within or 5
  if place.map and place.map ~= obs.map then return "stuck" end   -- no transports in the harness yet
  local left = M.distance(obs, place)
  if left <= within and (not place.z or math.abs(place.z - obs.z) < 12) then
    s.x = nil
    return "there"
  end
  local fresh = not s.x or flat(s.x, s.y, place.x, place.y) > 3 or obs.tick < s.called or obs.tick - s.called > 40
  if fresh then
    s.x, s.y, s.blocked, s.aside, s.sent, s.nearest = place.x, place.y, 0, nil, nil, left
    s.at_x, s.at_y, s.at, s.height = obs.x, obs.y, obs.tick, 1
    s.round, s.rounds, s.off = nil, 0, nil
  elseif obs.tick - s.called > 2 then
    -- Something else had the body in between: that was no failure to move.
    s.at_x, s.at_y, s.at, s.sent = obs.x, obs.y, obs.tick, nil
  end
  s.called = obs.tick
  if left < s.nearest - 15 then s.nearest, s.blocked = left, 0 end
  if flat(obs.x, obs.y, s.at_x, s.at_y) > 2 then
    s.at_x, s.at_y, s.at = obs.x, obs.y, obs.tick
  elseif obs.tick - s.at > PROGRESS_TICKS then
    s.blocked, s.at = s.blocked + 1, obs.tick
    if s.blocked >= GIVE_UP then
      wb.log(string.format("stuck at %d %.0f %.0f %.0f on the way to %.0f %.0f %.0f",
                           obs.map, obs.x, obs.y, obs.z, place.x, place.y, place.z or 0))
      s.x = nil
      return "stuck"
    end
    sidestep(obs, s)
    return "going"
  end
  if s.aside and obs.tick < s.aside then return "going" end
  s.aside = nil
  if not (obs.dead or obs.ghost) then
    local hit = in_the_way(obs, s, place.x, place.y)
    if hit and hit.edge and s.round then return turn_back(obs, s, hit.f) end     -- Even the way round leads in.
    if s.round and (flat(obs.x, obs.y, s.round.x, s.round.y) < 12 or obs.tick > s.round.till or
                    not obs.moving and obs.tick > s.round.till - 90) then
      s.round, s.sent = nil, nil
    end
    if s.round then return "going" end
    if hit and (hit.edge or hit.d < KEEP_OFF + 60) then
      s.rounds = s.rounds + 1
      if s.rounds == 1 then
        wb.log(string.format("going round %.0f %.0f on the way to %.0f %.0f", hit.f.x, hit.f.y, place.x, place.y))
      end
      if s.rounds > 8 or not go_round(obs, s, hit.f, place.x, place.y) then return turn_back(obs, s, hit.f) end
      s.sent = nil
      return "going"
    end
  end
  if not s.sent or obs.tick - s.sent > REPLAN_TICKS or (not obs.moving and obs.tick - s.sent > 3) then
    s.sent = obs.tick
    for _ = 1, 3 do
      local ok, why = wb.move_to(place.x, place.y, (place.z or obs.z) + HEIGHTS[s.height])
      if ok or (why and string.find(why, "planning", 1, true)) then return "going" end
      s.height = s.height + 1
      if not HEIGHTS[s.height] then
        s.x = nil
        return "stuck"
      end
    end
    s.sent = nil            -- no ground there yet: try the next heights at once
  end
  return "going"
end

return M
