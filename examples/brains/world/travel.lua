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
