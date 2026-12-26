-- Afloat, and bound for dry ground: the route search asks which piece of the
-- walking map lies under us, and over deep water that is the bed. From one
-- spot the way leads up the shore and round, from another two yards on it runs
-- along the bed and ends under the very place, a floor below it. (The Horde
-- 23s in Blackfathom Deeps, 2026-12-26 03:14: out of the pool where Old
-- Serra'kis had died, bound for Twilight Lord Kelris in the hall above; from
-- -812 -104 the way ended in the water beneath him, the leader swam there and
-- stood eight yards from him in plan, six under his floor.) So: when the way
-- from here is not whole, a spot of the same water close by from which it is,
-- swum to in a straight line; from there on foot as always.
local M = {}

local FAR = 200        -- yards to the goal: past that a route is planned a leg at a time and never whole
local SHORT = 4        -- yards: a way that ends this near the goal, height counted, is good enough
local RINGS = { 4, 8, 12, 17, 22, 28, 34, 41, 48 }
local ASKS = 6         -- routes asked in one tick
local LONG = 160       -- ticks for one search
local TRIES = 5        -- spots swum to for one goal
local AGAIN = 480      -- ticks before the same goal is looked at again after nothing was found

local function num(v) return type(v) == "number" end
local function gap(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 + (a.z - b.z) ^ 2) end

local function deep(p)
  local depth, surface = wb.water(p.x, p.y, p.z)
  if num(depth) and depth >= 1.4 then return surface end
end

-- true: it gets there. false: it ends short. nil: not answered yet.
local function whole(way, why, place)
  if type(way) ~= "table" then
    if why == "planning" then return nil end
    return false
  end
  if not way.partial then return true end
  local e = type(way.points) == "table" and way.points[#way.points]
  if type(e) ~= "table" then return false end
  local x, y, z = e.x or e[1], e.y or e[2], e.z or e[3]
  return num(x) and num(y) and num(z) and gap({ x = x, y = y, z = z }, place) <= SHORT
end

-- On the way to `place`. True while it holds the tick.
function M.step(obs, place, say)
  if not rawget(wb, "water") or not rawget(wb, "swim_to") or not rawget(wb, "path_from") or not wb.path then return false end
  if obs.in_combat or obs.dead or obs.ghost or not num(obs.x) or not num(obs.y) or not num(obs.z) or not num(place.x) or not num(place.y) or not num(place.z) then return false end
  if gap(obs, place) > FAR or not wb.swimming or not wb.swimming() then return false end
  local surface = deep(obs)
  if not num(surface) or deep(place) then return false end
  local key = string.format("%d:%d:%d", math.floor(place.x / 5), math.floor(place.y / 5), math.floor(place.z / 5))
  local m = memory.afloat
  if type(m) ~= "table" or m.key ~= key or m.map ~= obs.map or not num(m.tries) or not num(m.k) or not num(m.since) or type(m.been) ~= "table" or
     obs.tick < m.since or m.off and obs.tick - m.since > AGAIN then
    m = { key = key, map = obs.map, tries = 0, k = 1, since = obs.tick, been = {} }
    memory.afloat = m
  end
  if m.off then return false end
  if num(m.swam) and obs.moving and obs.tick >= m.swam and obs.tick - m.swam < 80 then return true end
  local way, why = wb.path(place.x, place.y, place.z)
  local good = whole(way, why, place)
  if good then return false end
  if num(m.swam) then m.swam, m.k, m.since, m.from = nil, 1, obs.tick, nil end   -- there, and still no way: the next spot
  if good == nil then
    if obs.tick - m.since < LONG then return true end
    m.off, m.since = true, obs.tick
    return false
  end
  local function none(text)
    m.off, m.since = true, obs.tick
    say(obs, string.format("afloat: no whole way to %.0f %.0f %.0f from here, and %s; as before", place.x, place.y, place.z, text))
    return false
  end
  if m.tries >= TRIES then return none(string.format("none from %d spots swum to", m.tries)) end
  if obs.tick - m.since > LONG then return none("no spot found in time") end
  if type(m.from) ~= "table" or not num(m.from.x) then m.from = { x = obs.x, y = obs.y } end
  if obs.moving then wb.stop() end
  for _ = 1, ASKS do
    local ring = RINGS[math.floor((m.k - 1) / 8) + 1]
    if not ring then return none("none of the water about us is better") end
    local a = ((m.k - 1) % 8) * math.pi / 4
    local p = { x = m.from.x + ring * math.cos(a), y = m.from.y + ring * math.sin(a), z = surface - 1.2 }
    local fresh = true
    for _, b in ipairs(m.been) do if type(b) == "table" and num(b.x) and num(b.y) and (b.x - p.x) ^ 2 + (b.y - p.y) ^ 2 < 9 then fresh = false end end
    if fresh and deep(p) then
      local on, no = wb.path_from(p.x, p.y, p.z, place.x, place.y, place.z)
      local ok = whole(on, no, place)
      if ok == nil then return true end   -- asked again next time
      if ok and wb.swim_to(p.x, p.y, p.z) then
        m.been[#m.been + 1], m.tries, m.swam = { x = p.x, y = p.y }, m.tries + 1, obs.tick
        say(obs, string.format("afloat: the way to %.0f %.0f %.0f from here ends short of it; %.0f yards through the water to %.0f %.0f first, from there it is whole%s",
                               place.x, place.y, place.z, ring, p.x, p.y, num(on.length) and string.format(", %.0f yards", on.length) or ""))
        return true
      end
    end
    m.k = m.k + 1
  end
  return true
end

return M
