-- Lava (Molten Core): out of it before all else, never stepped into to get away from something,
-- never walked into for a body.
--
--   lava.out(obs, on, go)      `on`: this place has lava. In it: back to where we last stood dry.
--                              True while it uses the tick
--   lava.tell(x, y, z)         ("lava x y z" to any of us) the ground there, in the log
--   lava.dry(x, y, z)          solid ground within three yards up or eight down, no liquid over it
--   lava.away(obs, from, yards, angle)   a place that far from `from`, near that direction, with
--                              dry ground all the way; nil when there is none
--
-- Sixteen of forty died so round Baron Geddon (25 Dec 21:51), every healer among them: the step
-- to 27 yards from him ended in the lava three yards under his ledge, "the ground burns" tried
-- ten yards more of the same lava, and each healer waded in after the last one's body.
local M = {}

-- It burns at any depth. What the client calls swimming begins only where one cannot stand: led
-- "out" to the shallows five hunters and shamans and a sixth stood in it for 24 seconds and died
-- (25 Dec 22:05). So: any lava at all over the ground we stand on, or a hand's breadth under it.
local function wet(x, y, z, over)
  local depth, level = wb.water(x, y, z)
  return depth ~= nil and level ~= nil and level - z > -(over or 0.2)
end

function M.dry(x, y, z)
  if not rawget(wb, "water") or not rawget(wb, "walkable") then return true end
  for _, up in ipairs({ 0, 1.5, 3, -1.5, -3, -5, -7 }) do
    local gx, _, gz = wb.walkable(x, y, z + up, 1)
    if gx and gz then return not wet(x, y, gz, 0.6), gz end      -- well over it: the mesh lies a little above where we stand
  end
  return false
end

function M.away(obs, from, yards, angle)
  for _, far in ipairs({ yards, yards * 0.8 }) do
    for _, turn in ipairs({ 0, 0.4, -0.4, 0.8, -0.8, 1.2, -1.2, 1.6, -1.6 }) do
      local x, y = from.x + far * math.cos(angle + turn), from.y + far * math.sin(angle + turn)
      local d = math.sqrt((x - obs.x) ^ 2 + (y - obs.y) ^ 2)
      local n, clear, z = math.max(1, math.ceil(d / 4)), true, obs.z
      for i = 1, n do
        local ok, at = M.dry(obs.x + (x - obs.x) * i / n, obs.y + (y - obs.y) * i / n, z)
        if not ok then clear = false break end
        z = at or z
      end
      if clear then return { x = x, y = y, z = z } end
    end
  end
  return nil
end

function M.tell(x, y, z)
  local depth, level, bed = wb.water(x, y, z)
  local ok, ground = M.dry(x, y, z)
  wb.log(string.format("GROUND at %.1f %.1f %.1f: %s, mesh %s, lava %s, bed %s", x, y, z, ok and "dry" or "NOT dry", tostring(ground), tostring(depth and level), tostring(depth and bed)))
end

-- A tank's place at one who stands in the lava himself (Ragnaros) is its last hand's breadth of
-- ground, and with no tank there he kills everybody: within three yards of it he is let be.
function M.edge(obs, stops)
  for _, s in ipairs(stops or {}) do
    if s.rooted then
      local list = { s.stand }
      for _, side in ipairs(s.rim or {}) do for _, p in ipairs(side) do list[#list + 1] = p end end
      for _, p in ipairs(list) do if (p.x - obs.x) ^ 2 + (p.y - obs.y) ^ 2 < 3 ^ 2 then return true end end
    end
  end
  return false
end

-- The nearest dry ground about us, from `from` yards on, sixteen ways and up to thirty yards; nil when there is none.
function M.nearest(obs, from)
  for far = from or 3, 30, 3 do
    for i = 0, 15 do
      local x, y = obs.x + far * math.cos(i * math.pi / 8), obs.y + far * math.sin(i * math.pi / 8)
      local ok, z = M.dry(x, y, obs.z)
      if ok and z then return { x = x, y = y, z = z } end
    end
  end
  return nil
end

function M.out(obs, on, go)
  if not on or obs.dead or obs.ghost or not rawget(wb, "water") then memory.in_lava = nil return false end
  if not (rawget(wb, "swimming") and wb.swimming()) and not wet(obs.x, obs.y, obs.z) then
    memory.dry_at = { x = obs.x, y = obs.y, z = obs.z, map = obs.map, tick = obs.tick }
    memory.in_lava, memory.lava_edge = nil, nil
    return false
  end
  local l = memory.in_lava
  -- Only touched in passing: out of a fight, walking and not a point of health lost, one walks on,
  -- three seconds at most. On the way out of Ragnaros' chamber 155 were turned back in seven
  -- minutes, nearly all in full health, and the way took those minutes (25 Dec 22:58 to 23:05).
  local e = memory.lava_edge
  if not e or obs.tick < e.at then e = { at = obs.tick, health = obs.health or 0 } memory.lava_edge = e end
  if not l and obs.moving and not obs.in_combat and (obs.health or 0) >= e.health and obs.tick - e.at < 12 then return false end
  -- There and it burns still, or five seconds on the way: the nearest dry ground instead. A place
  -- an older version had called dry outlived the load, and three rogues burned on it (25 Dec 22:14).
  -- Asked anew every two seconds there, every five on the way, each time from three yards further:
  -- asked once only, a shaman stood a minute on the second place and died (25 Dec 22:17).
  local since = l and obs.tick - (l.asked or l.at) or 0
  if l and l.to and obs.tick >= l.at and (since > 20 or (since >= 8 or not l.n) and (l.to.x - obs.x) ^ 2 + (l.to.y - obs.y) ^ 2 < 1.5 ^ 2) then
    l.n, l.asked = (l.n or 0) + 1, obs.tick
    l.to = M.nearest(obs, 3 * math.min(l.n, 6)) or M.nearest(obs) or l.to
    wb.log(string.format("LAVA still, at %.0f %.0f %.0f, health %d: to %.0f %.0f", obs.x, obs.y, obs.z, obs.health or 0, l.to.x, l.to.y))
  end
  if not l or obs.tick < l.at then
    local to, o = memory.dry_at, memory.orders
    if to and not M.dry(to.x, to.y, to.z) then to = nil end
    if to and (to.map ~= obs.map or obs.tick < to.tick or (to.x - obs.x) ^ 2 + (to.y - obs.y) ^ 2 > 60 ^ 2) then to = nil end
    if not to and o and o.x and o.map == obs.map and M.dry(o.x, o.y, o.z or obs.z) then to = { x = o.x, y = o.y, z = o.z or obs.z } end
    to = to or M.nearest(obs)
    -- A way of the client's own may lead through it: turned back three times in half a minute, we
    -- cross, or one would go in and out until dead or left behind.
    local t = memory.lava_turns
    if not t or obs.tick < t.tick or obs.tick - t.tick > 120 then t = { tick = obs.tick, n = 0 } end
    t.n, memory.lava_turns = t.n + 1, t
    if t.n > 3 then to = nil end
    l = { at = obs.tick, to = to }
    memory.in_lava = l
    wb.log(string.format("LAVA at %.0f %.0f %.0f, health %d: %s", obs.x, obs.y, obs.z, obs.health or 0,
      to and string.format("out to %.0f %.0f %.0f", to.x, to.y, to.z) or t.n > 3 and "turned back three times, across it" or "no dry place known"))
  end
  if not l.to then return false end
  go(obs, l.to)
  return true
end

-- raise.lua asks this before it steps towards a body: would `within` yards of it be in the lava?
function M.bars(obs, u, within)
  if not u.x or (u.distance or 0) <= 0 then return false end
  local t = math.max(0, 1 - within / u.distance)
  return not M.dry(obs.x + (u.x - obs.x) * t, obs.y + (u.y - obs.y) * t, obs.z)
end

return M
