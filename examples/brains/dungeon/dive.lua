-- A wall between us and a place in the same water: under it, where the water
-- goes under it. (The Horde 24s in Blackfathom Deeps, 2026-12-25 16:14:34:
-- "swim: not to -364 290 -56: a wall is in the way", two minutes in the lake,
-- and Lady Sarevess left out. By the dungeon's own geometry the wall closes
-- the whole surface there, and the one way is an arch some fourteen yards
-- down.) party.lua's swim asks here when it is refused for a wall; from then
-- on the tick is this file's until we are through or it is given up.
local M = {}

local STEP = 4         -- yards between two places looked at
local REACH = 60       -- yards from where we begin: no farther
local DEEP = 30        -- yards under the surface: no deeper
local LAND = 12        -- yards: from here, with sight of it, the goal is swum to straight
local RAYS = 100       -- questions a tick
local MOST = 4000      -- questions in all: some ten seconds
local LONGEST = 90     -- yards of diving: well inside one breath
local AGAIN = 240      -- ticks before the same dive is looked for again

local function placed(p) return type(p) == "table" and type(p.x) == "number" and type(p.y) == "number" and type(p.z) == "number" end
local function gap(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 + (a.z - b.z) ^ 2) end
-- The question is put for one standing there, eyes two yards up; the swim's
-- own test looks one yard over the place.
local function clear(a, b) return wb.sight(a.x, a.y, a.z - 1, b.x, b.y, b.z - 1) end
local function current(d, obs)
  return type(d) == "table" and d.map == obs.map and type(d.since) == "number" and obs.tick >= d.since and obs.tick - d.since < 400 and
         (type(d.open) == "table" and type(d.seen) == "table" and type(d.goals) == "table" and placed(d.from) or type(d.way) == "table" and type(d.at) == "number")
end

-- Refused for a wall on the way to `place`: look for a way under. `later`:
-- other places as good, farther along (a cell of the way may lie in the rock).
-- True when the search is begun or a dive is under way.
function M.start(obs, place, later, say)
  if current(memory.dive, obs) then return true end
  local water = rawget(wb, "water")
  if obs.in_combat or obs.dead or obs.ghost or not water or not wb.sight or not placed(place) or not placed(obs) then return false end
  local depth, surface = water(obs.x, obs.y, obs.z)
  if type(depth) ~= "number" or depth < 1.4 or type(surface) ~= "number" or obs.z > surface + 1 then return false end   -- one who floats bobs over it
  local no = memory.dive_no
  -- Nor for a place near that one: a leader who drifts a yard began it anew
  -- each ten seconds (dg4h, 2026-12-25 17:06:32-17:07:28).
  if type(no) == "table" and placed(no.to) and gap(no.to, place) < 15 and placed(no.at) and gap(no.at, obs) < 15 and type(no.tick) == "number" and obs.tick >= no.tick and obs.tick - no.tick < AGAIN then return false end
  local goals = {}
  for _, p in ipairs({ place, unpack(later or {}) }) do
    if #goals < 12 and placed(p) and gap(obs, p) < REACH then goals[#goals + 1] = { x = p.x, y = p.y, z = math.min(p.z, surface - 0.5) } end
  end
  if #goals == 0 then return false end
  memory.dive = { map = obs.map, since = obs.tick, to = { x = place.x, y = place.y, z = place.z }, goals = goals, surface = surface, rays = 0,
                  from = { x = obs.x, y = obs.y, z = math.min(obs.z, surface - 1) }, open = { "0:0:0" }, seen = { ["0:0:0"] = { i = 0, j = 0, k = 0, g = 0, h = 0 } } }
  if obs.moving then wb.stop() end
  say(obs, string.format("dive: a wall before %.0f %.0f %.0f: looking for a way under it", place.x, place.y, place.z))
  return true
end

-- Whether the last search, from hereabouts, found no way to that place.
function M.vain(obs, place)
  local no = memory.dive_no
  return type(no) == "table" and placed(no.to) and placed(place) and gap(no.to, place) < 4 and placed(no.at) and gap(no.at, obs) < 15 and
         type(no.tick) == "number" and obs.tick >= no.tick and obs.tick - no.tick < AGAIN
end

-- Whether a place we remember lies behind the wall we last dived under: nearer
-- to where that dive began than to where it ended. (Guxdan's five, 2026-12-26
-- 15:23:15: through to Lady Sarevess' side, and fifteen seconds on "out of the
-- water, to the ground at -412 318", on the side just left; the five parted,
-- and she was given up.)
function M.behind(obs, place)
  local d = memory.dived
  return type(d) == "table" and d.map == obs.map and placed(d.from) and placed(d.to) and placed(place) and gap(place, d.from) < gap(place, d.to)
end
-- On the ground again: what is remembered from here on is of this side.
function M.landed() memory.dived = nil end

local function give_up(obs, d, why, say)
  memory.dive, memory.dive_no = nil, { to = d.to, at = { x = obs.x, y = obs.y, z = obs.z }, tick = obs.tick }
  say(obs, "dive: " .. why)
  return false
end

local function at(d, c) return { x = d.from.x + c.i * STEP, y = d.from.y + c.j * STEP, z = d.from.z + c.k * STEP } end

-- The search: a hundred questions a tick, the nearest the goal first.
local function search(obs, d, say)
  local water, budget = rawget(wb, "water"), RAYS
  while budget > 0 do
    if #d.open == 0 then return give_up(obs, d, string.format("no way under it (%d questions)", d.rays), say) end
    if d.rays >= MOST then return give_up(obs, d, "no way under it found in time", say) end
    local pick = 1
    for n = 2, #d.open do
      local a, b = d.seen[d.open[n]], d.seen[d.open[pick]]
      if a.g + 1.5 * a.h < b.g + 1.5 * b.h then pick = n end
    end
    local id = d.open[pick]
    d.open[pick] = d.open[#d.open]
    d.open[#d.open] = nil
    local c = d.seen[id]
    local here = at(d, c)
    for _, goal in ipairs(d.goals) do
      if gap(here, goal) <= LAND then
        budget, d.rays = budget - 1, d.rays + 1
        if clear(here, goal) then
          -- Found: the bends only, each in sight of the one before.
          local all = { goal }
          while c do table.insert(all, 1, at(d, c)) c = c.from and d.seen[c.from] end
          local way, i = {}, 1
          while i < #all do
            local j = #all
            while j > i + 1 and not clear(all[i], all[j]) do j = j - 1 end
            way[#way + 1] = all[j]
            i = j
          end
          local long, low, last = 0, d.from.z, d.from
          for _, p in ipairs(way) do long, low, last = long + gap(last, p), math.min(low, p.z), p end
          if long > LONGEST then return give_up(obs, d, string.format("the way under it is %.0f yards long: not on one breath", long), say) end
          memory.dive = { map = d.map, since = obs.tick, to = d.to, way = way, at = 1, no = 0, from = d.from }
          say(obs, string.format("dive: under it in %d legs, %.0f yards, %.0f down (%d questions)", #way, long, d.surface - low, d.rays))
          return true
        end
      end
    end
    for i = -1, 1 do for j = -1, 1 do for k = -1, 1 do
      local n = { i = c.i + i, j = c.j + j, k = c.k + k, from = id, g = c.g + STEP * math.sqrt(i * i + j * j + k * k) }
      local nid = n.i .. ":" .. n.j .. ":" .. n.k
      if not d.seen[nid] then
        local p = at(d, n)
        if p.z <= d.surface - 0.5 and p.z >= d.surface - DEEP and gap(p, d.from) <= REACH then
          budget, d.rays = budget - 1, d.rays + 1
          if type(water(p.x, p.y, p.z)) == "number" and clear(here, p) then
            n.h = math.huge
            for _, goal in ipairs(d.goals) do n.h = math.min(n.h, gap(p, goal)) end
            d.seen[nid] = n
            d.open[#d.open + 1] = nid
          end
        end
      end
    end end end
  end
  return true
end

-- Every tick, before anything else moves us; one short of air asks first
-- (party.lua's breath rule). True while the tick is ours.
function M.step(obs, say)
  local d = memory.dive
  if d == nil then return false end
  if not current(d, obs) or obs.in_combat or obs.dead or obs.ghost then memory.dive = nil return false end
  if not d.way then return search(obs, d, say) end
  while placed(d.way[d.at]) and gap(obs, d.way[d.at]) < 1.5 do d.at, d.asked = d.at + 1, nil end
  local p = d.way[d.at]
  if not placed(p) then
    memory.dive = nil
    memory.dived = placed(d.from) and { map = d.map, from = d.from, to = { x = obs.x, y = obs.y, z = obs.z } } or nil
    say(obs, string.format("dive: through, at %.0f %.0f %.0f after %.0f s", obs.x, obs.y, obs.z, (obs.tick - d.since) / 4))
    return false
  end
  if not d.asked or not obs.moving and obs.tick - d.asked >= 4 then
    d.asked = obs.tick
    local ok, why = wb.swim_to(p.x, p.y, p.z)
    if not ok then
      d.no = (type(d.no) == "number" and d.no or 0) + 1
      if d.no >= 4 then return give_up(obs, d, string.format("not to %.0f %.0f %.0f: %s", p.x, p.y, p.z, tostring(why)), say) end
    end
  end
  return true
end

return M
