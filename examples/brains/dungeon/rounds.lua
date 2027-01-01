-- A patrol that walks a round comes back to where it has been. (The Alliance
-- 61s in the Blood Furnace, 2026-12-25 17:03:10, by the film: three guards
-- circle a room in some 56 seconds. They had passed twenty yards from the
-- pack 37 seconds before the pull, were out of the patrol rule's sight when
-- it began, and were back nineteen seconds after it: six at once, all five
-- dead.) So where each one that walks a beat has been is remembered for two
-- minutes, and a pack it passes is pulled when it has just gone by.
local M = {}

local NEAR = 26        -- yards from the pack: it passes there
local EVERY = 8        -- ticks between two places kept of one walker
local KEEP = 480       -- ticks: what is older is forgotten
local GONE_BY = 48     -- ticks after its last pass: its back is turned
local WITH = 12        -- yards between those that walk together
local MANY = 4         -- the pack and the patrol together: fewer are fought as they come
local MOST = 360       -- ticks we wait for one to pass, then pulled as before

local function gap(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end
local function log_of() if type(memory.rounds) ~= "table" then memory.rounds = {} end return memory.rounds end
local function whole(r) return type(r) == "table" and type(r.x) == "number" and type(r.y) == "number" and type(r.tick) == "number" and type(r.way) == "table" end

-- Every tick: where those that walk a beat are, out of a fight.
function M.track(obs, patrols)
  local log = log_of()
  if obs.in_combat then return end
  for _, u in ipairs(obs.units or {}) do
    if u.dead then log[u.guid] = nil
    elseif u.hostile and not u.is_player and type(u.x) == "number" and patrols(u) then
      local r = log[u.guid]
      if not whole(r) or obs.tick < r.tick then r = { way = {}, tick = -EVERY } log[u.guid] = r end
      if obs.tick - r.tick >= EVERY then
        r.x, r.y, r.tick, r.name = u.x, u.y, obs.tick, u.name
        r.way[#r.way + 1] = { x = u.x, y = u.y, tick = obs.tick }
        while r.way[1] and (type(r.way[1].tick) ~= "number" or obs.tick - r.way[1].tick > KEEP) do table.remove(r.way, 1) end
      end
    end
  end
  if obs.tick % 40 == 0 then
    for guid, r in pairs(log) do if not whole(r) or obs.tick < r.tick or obs.tick - r.tick > KEEP then log[guid] = nil end end
  end
end

-- Its whole way lies about the pack: it is never gone by, for a fight there is
-- as long as its round. Waited for wherever it is, and taken by itself when
-- it is apart from what stands (party.lua, "the patrol first"). (The Alliance
-- 61s in the Blood Furnace, 2026-12-25 20:25:30: the same three guards, once
-- a minute round a Summoner and two more at 23 to 29 yards; 24 to 26 off at
-- that moment, so neither near nor away by the two rules, and pulled. Back
-- nineteen seconds later; all five dead.)
local ABOUT, SEEN = 36, 8   -- yards from the pack, all of it; places kept of it at least (sixteen seconds)
local function circles(r, p)
  if #r.way < SEEN then return false end
  for _, w in ipairs(r.way) do
    if type(w) ~= "table" or type(w.x) ~= "number" or type(w.y) ~= "number" or gap(w, p) > ABOUT then return false end
  end
  return true
end

-- Before a pull: the patrol that has passed `pack` and is on its way round
-- again, not just gone by. Its record, or nil; how many walk together.
local function due(obs, pack)
  local log, mine = log_of(), {}
  for _, u in ipairs(pack) do mine[u.guid] = true end
  for guid, r in pairs(log) do
    local about = not mine[guid] and whole(r) and circles(r, pack[1])
    if not mine[guid] and whole(r) and obs.tick >= r.tick and (about or gap(r, pack[1]) > NEAR) then
      local last = about and r.tick or nil
      for i = about and 0 or #r.way, 1, -1 do
        local p = r.way[i]
        if type(p) == "table" and type(p.x) == "number" and type(p.tick) == "number" and obs.tick - p.tick <= KEEP and gap(p, pack[1]) <= NEAR then last = p.tick break end
      end
      if last and (about or obs.tick - last > GONE_BY) then
        local n = 0
        for g2, o in pairs(log) do if not mine[g2] and whole(o) and gap(o, r) <= WITH then n = n + 1 end end
        if #pack + n >= MANY then return r, n end
      end
    end
  end
end

-- True while the pull waits for it to pass, ninety seconds at most.
-- `bars` (one_wait.lua): asked when it would wait; true: not this time.
function M.wait(obs, pack, say, bars)
  -- Another place is another wait only once there was a fight. A pack that walks
  -- itself is somewhere else each time: Sevdan's five stood in Scholomance from
  -- 10:59 to 12:20 (2026-12-28), the ninety seconds begun anew each time.
  local fought = type(memory.run) == "table" and memory.run.last_fight or 0
  local w = memory.round_wait
  if type(w) ~= "table" or type(w.n) ~= "number" or type(w.tick) ~= "number" or type(w.x) ~= "number" or type(w.y) ~= "number" or obs.tick < w.tick or
     obs.tick - w.tick > KEEP or gap(w, pack[1]) > 15 and w.fought ~= fought then w = nil end
  local r, n = due(obs, pack)
  if not r then return false end
  w = w or { n = 0, fought = fought }
  memory.round_wait = w
  w.x, w.y, w.tick = pack[1].x, pack[1].y, obs.tick
  if w.n >= MOST or bars and bars() then return false end
  w.n = w.n + 1
  if w.n == 1 then
    say(obs, string.format("waiting: %s and %d with it walk a round past %s: pulled when they have gone by, ninety seconds at most", r.name or "a patrol", n - 1,
                           pack[1].name or tostring(pack[1].entry)))
  elseif w.n == MOST then
    say(obs, string.format("%s has not come by in ninety seconds: pulled as it stands", r.name or "the patrol"))
  end
  return true
end

-- One that walks a beat, alive, seen within `yards` of `place` in the last two
-- minutes: its record, or nil.
function M.passes(obs, place, yards)
  for _, r in pairs(log_of()) do
    if whole(r) and obs.tick >= r.tick and obs.tick - r.tick <= KEEP then
      for _, p in ipairs(r.way) do
        if type(p) == "table" and type(p.x) == "number" and type(p.y) == "number" and gap(p, place) <= yards then return r end
      end
    end
  end
end

return M
