-- One of ours died, was told to release and comes back in through the door:
-- we go to the entrance and take them along. The others stood where the fight
-- had been and waited; the way in has what we left standing. (dg5h, the Blood
-- Furnace, 2026-12-26 01:24:08: the priest in at the door, the four 790 yards
-- on; a Laughing Skull Rogue killed the priest after a minute's fight alone,
-- 336 yards from the nearest of us.)
local M = {}

local NEAR = 25       -- yards from the entrance: there
local SHORT = 60      -- yards of way: from here one is waited for
local LONG = 1500     -- yards of way: no farther
local SEEN = 35       -- yards: with us again
local MOST = 2400     -- ticks for one fetching: ten minutes, then the wait as before
local LIVE = 3        -- of us, to go

local function gap(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end

-- Where we came in, kept by the leader at each arrival.
function M.arrived(obs, here)
  if here and obs.map == here.map then memory.came_in = { map = obs.map, x = obs.x, y = obs.y, z = obs.z } end
end

local function entrance(obs, here)
  local p = memory.came_in
  if type(p) == "table" and p.map == obs.map and type(p.x) == "number" and type(p.y) == "number" and type(p.z) == "number" then return p end
  local h = here.hearth_out
  return not (type(h) == "table" and h.above) and here.exit or nil   -- the door out is the door in, but where one leaves by the stone
end

-- The leader's, while it waits: `why` is "<name> elsewhere" or "<name> far".
-- True when it walked. `go`: the leader's own walk, with its phase.
function M.step(obs, here, why, go, say)
  local name, how = string.match(why or "", "^(%S+) (%a+)$")
  local f = memory.meet_back
  local run = type(memory.run) == "table" and memory.run or {}
  if type(f) ~= "table" or type(f.since) ~= "number" or f.run ~= run.n or obs.tick < f.since then f = nil memory.meet_back = nil end
  if not here or obs.map ~= here.map or obs.in_combat or obs.dead or obs.ghost or (run.pulls or 0) == 0 or memory.resupply then return false end
  if how ~= "elsewhere" and not (how == "far" and f and f.name == name) then return false end
  if not f or f.name ~= name then
    -- Begun for one who is out of the instance alone, the others with us.
    local with = 1
    for _, m in ipairs(obs.party or {}) do if not m.dead and m.in_view and (m.distance or 999) < 60 then with = with + 1 end end
    local e = entrance(obs, here)
    if with < LIVE or not e or not rawget(wb, "path") then return false end
    local route = wb.path(e.x, e.y, e.z)
    if type(route) ~= "table" or route.partial or type(route.length) ~= "number" or route.length < SHORT or route.length > LONG then return false end
    f = { name = name, since = obs.tick, run = run.n, x = e.x, y = e.y, z = e.z }
    memory.meet_back = f
    say(obs, string.format("%s comes back in alone: the %d of us to the entrance to meet them, %.0f yards", name, with, route.length))
  end
  if obs.tick - f.since > MOST or f.there then return false end
  if gap(obs, f) < NEAR and math.abs((obs.z or f.z) - f.z) < 12 then
    f.there = true
    say(obs, "at the entrance: waiting here for " .. name)
    return false
  end
  go(f)
  return true
end

-- With us again: the next one is a new fetching.
function M.met(obs)
  local f = memory.meet_back
  if type(f) ~= "table" then return end
  for _, m in ipairs(obs.party or {}) do
    if string.lower(m.name or "") == f.name and not m.dead and m.in_view and (m.distance or 999) < SEEN then memory.meet_back = nil return end
  end
end

return M
