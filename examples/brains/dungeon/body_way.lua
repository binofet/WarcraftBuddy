-- The way on foot to one of ours who lies dead, kept. The client plans one way at a time for us: another goal ends the one
-- being planned, and an answer is used up when it is read, so asked again it is "planning" once more (character.cpp,
-- book_view_.path). Read straight from there a body was reached and not reached by turns, and of two above us neither ever.
-- (Uther's reading of PR 2126 and his test, 1 January 2027.) So: one body is asked about at a time, and its answer stands
-- until we have gone a few yards; while it is asked anew, the old one still holds.
--
--   body_way.to(obs, p)   the way (wb.path's table), or nil and why: "planning" (not known yet), or there is none
local M = {}
local MOVED = 5      -- yards: far_body.lua's step between two places of a way that are asked about
local LEFT = 4       -- ticks: nobody has asked for that one since: the next may be asked
local OLD = 240      -- ticks: not read for a minute: forgotten

local function off(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 + ((a.z or 0) - (b.z or 0)) ^ 2) end

local function store(obs)
  local s = memory.body_ways
  if type(s) ~= "table" or s.map ~= obs.map or type(s.ways) ~= "table" then s = { map = obs.map, ways = {} } memory.body_ways = s end
  for key, w in pairs(s.ways) do
    if type(w) ~= "table" or type(w.read) ~= "number" or obs.tick < w.read or obs.tick - w.read > OLD then s.ways[key] = nil end
  end
  if type(s.asking) ~= "table" or type(s.asking.tick) ~= "number" or type(s.asking.at) ~= "table" or obs.tick < s.asking.tick or obs.tick - s.asking.tick > LEFT then s.asking = nil end
  return s
end

function M.to(obs, p)
  -- From a given point the client has a place of its own for the answer, and fewer ask there.
  local from = rawget(wb, "path_from")
  if not from and not rawget(wb, "path") then return nil, "no way known" end
  local s, key = store(obs), string.format("%.0f %.0f %.0f", p.x, p.y, p.z)
  local w = s.ways[key]
  if w then w.read = obs.tick end
  if not (w and off(w, obs) <= MOVED) and (not s.asking or s.asking.key == key) then
    -- From where we stood when we first asked: another start is another question to the client, and walking we never had an answer.
    local at, way, why = s.asking and s.asking.at or { x = obs.x, y = obs.y, z = obs.z }
    if from then way, why = from(at.x, at.y, at.z, p.x, p.y, p.z) else way, why = wb.path(p.x, p.y, p.z) end
    if type(way) ~= "table" and type(why) == "string" and string.find(why, "planning", 1, true) then
      s.asking = { key = key, tick = obs.tick, at = at }
    else
      s.asking = nil
      w = { x = at.x, y = at.y, z = at.z, read = obs.tick, way = type(way) == "table" and way or nil, why = why }
      s.ways[key] = w
    end
  end
  if not w then return nil, "planning" end
  return w.way, not w.way and (w.why or "no way") or nil
end

return M
