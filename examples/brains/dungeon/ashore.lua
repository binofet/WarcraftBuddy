-- The way out where the way on foot ends at water: round by the water, as to
-- a boss (party.lua), to a shore with a whole way to the door. (dg4h,
-- Blackfathom, 2026-12-25 22:04:02: Lady Sarevess, the last of five, reached
-- by a swim; on the way out all five stood on her island, the walk ending
-- where they stood, the straight swim refused for a wall.)
-- The shores nearest the door are no guide: those of the island are nearest.
-- So they are asked all along the water, twenty-five yards apart.
local field = include("field")
local shore = include("shore")
local M = {}

local STILL = 40        -- ticks at one place before we look: ten seconds
local VERSION = 4      -- of what is kept: another one's is dropped, and we begin anew
local APART = 25        -- yards between two shores asked
local ASKED = 16        -- shores asked at most
local PATIENCE = 120    -- ticks for all their answers
local TRIES = 2         -- a leaving; then as before
local OTHERS = 3        -- other waters walked to, a try
local AGAIN = 2400      -- ticks after which it is another leaving, or the tries begin anew
local LOOK, GRID = 90, 10   -- yards about us looked over for water, and between two places

local function num(v) return type(v) == "number" end
local function sound(m, obs)
  return type(m) == "table" and m.v == VERSION and num(m.tick) and obs.tick >= m.tick and obs.tick - m.tick < AGAIN and num(m.tries) and num(m.tried) and num(m.goes) and type(m.been) == "table" and num(m.still) and
         num(m.x) and num(m.y) and m.map == obs.map
end

-- Whether a way out by the water is being swum or looked for: the rule that
-- takes us out of water we stand in is silent as long. (dg4h, 2026-12-25
-- 22:23:44 to 22:30:41: "out of the water" to the shore behind them and "out
-- across the water" in turns, every fifteen seconds.) Each has its end.
function M.busy(obs)
  local m = memory.ashore
  if not sound(m, obs) or not num(m.since) or obs.tick < m.since then return false end
  if type(m.route) == "table" then return obs.tick - m.since < 240 + 40 * #m.route end
  return (type(m.back) == "table" or m.asking == true) and obs.tick - m.since < 240
end

-- The cells of our way behind `place`, as good for a dive as itself: that one
-- may lie in the rock. (dg4h, 2026-12-25 22:23:17: -363 296, in the wall over
-- the arch they had come in by, the only place the dive looked for a way to.)
function M.later(place)
  local m, out = memory.ashore, {}
  if type(m) == "table" and type(m.route) == "table" and num(m.at) and m.route[m.at] == place then
    for k = m.at + 1, #m.route do out[#out + 1] = m.route[k] end
  end
  return out
end

-- The wet cells with a dry one beside them, nearest the door first, spread.
local function shores(f, door)
  local all, out = {}, {}
  for _, c in pairs(f.cells) do
    if type(c) == "table" and not c.dry and num(c.x) and num(c.i) and num(c.j) then
      for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
        local by = f.cells[(c.i + d[1]) .. ":" .. (c.j + d[2])]
        if by and by.dry then all[#all + 1] = c break end
      end
    end
  end
  table.sort(all, function(a, b)
    local da, db = field.gap(a, door), field.gap(b, door)
    if da ~= db then return da < db end
    return a.x < b.x or a.x == b.x and a.y < b.y
  end)
  for _, c in ipairs(all) do
    local free = #out < ASKED
    for _, o in ipairs(out) do free = free and field.gap(o, c) >= APART end
    if free then out[#out + 1] = c end
  end
  return out
end

local function route_to(f, c)
  local route, n = {}, 0
  while c and n < 400 do
    table.insert(route, 1, { x = c.x, y = c.y, z = f.z - 0.5 })
    c, n = c.from and f.cells[c.from], n + 1
  end
  return route
end

-- Deep water farther off that we can walk to: the nearest place whose way on
-- foot ends within ten yards of it; "wait" while it is looked for, nil with
-- none. (The same evening, 22:12:44, "no deep water by us": the lake was fifty
-- yards off, and our trail of 240 yards no longer held where we had landed.)
local function farther(obs, m, f)
  local s = m.look
  if type(s) ~= "table" or not num(s.k) or type(s.at) ~= "table" or type(s.wet) ~= "table" then
    s = { k = 1, at = {}, wet = {}, w = 1 } m.look = s
    for i = -LOOK / GRID, LOOK / GRID do
      for j = -LOOK / GRID, LOOK / GRID do
        local d = GRID * math.sqrt(i * i + j * j)
        if d > 14 and d <= LOOK then s.at[#s.at + 1] = { x = obs.x + i * GRID, y = obs.y + j * GRID, d = d } end
      end
    end
    table.sort(s.at, function(a, b) if a.d ~= b.d then return a.d < b.d end return a.x < b.x or a.x == b.x and a.y < b.y end)
  end
  for _ = 1, 16 do
    local p = s.at[s.k]
    if not p then break end
    s.k = s.k + 1
    for down = 0, 15, 1.5 do
      local depth = wb.water(p.x, p.y, obs.z - down)
      if num(depth) and depth >= 1.4 then
        local known = false
        for _, c in pairs(f and type(f.cells) == "table" and f.cells or {}) do known = known or not c.dry and num(c.x) and field.gap(c, p) <= 12 end
        for _, b in ipairs(m.been) do known = known or type(b) == "table" and num(b.x) and num(b.y) and field.gap(b, p) < 8 end
        if not known then s.wet[#s.wet + 1] = { x = p.x, y = p.y, z = obs.z - down } end
        break
      end
    end
  end
  if s.at[s.k] then return "wait" end
  for _ = 1, 4 do
    local p = s.wet[s.w]
    if not p or s.w > 40 then break end
    local way, why = wb.path(p.x, p.y, p.z)
    if way == nil and why == "planning" and obs.tick - m.since < 400 then return "wait" end
    s.w = s.w + 1
    local last = type(way) == "table" and type(way.points) == "table" and way.points[#way.points]
    if type(last) == "table" then
      local e = { x = last.x or last[1], y = last.y or last[2], z = last.z or last[3] }
      if num(e.x) and num(e.y) and num(e.z) and field.gap(e, p) <= GRID and field.gap(e, obs) > 3 then m.been[#m.been + 1] = { x = p.x, y = p.y } return e end
    end
  end
  return s.wet[s.w] and s.w <= 40 and "wait" or nil
end

-- On the way to `door`, inside. True while it holds the tick. `t`: go, say and
-- flood (party.lua's own, the water about us a few cells a tick).
function M.step(obs, door, t)
  if not rawget(wb, "water") or not rawget(wb, "swim_to") or not rawget(wb, "path_from") or not wb.path or not num(obs.x) or not num(obs.y) then return false end
  if obs.in_combat or obs.dead or obs.ghost or field.gap(obs, door) < 30 then return false end   -- by the door: the door's own rules
  local m = memory.ashore
  if not sound(m, obs) then m = { v = VERSION, tries = 0, tried = obs.tick, goes = 0, been = {}, still = 0, x = obs.x, y = obs.y, map = obs.map } memory.ashore = m end
  m.tick = obs.tick

  -- On the way round.
  if type(m.route) == "table" and num(m.at) and num(m.since) then
    local n = #m.route
    for k = n, m.at, -1 do
      if type(m.route[k]) == "table" and num(m.route[k].x) and field.gap(obs, m.route[k]) < 4 then m.at = k + 1 break end
    end
    local p = m.route[m.at]
    if type(p) == "table" and num(p.x) and obs.tick >= m.since and obs.tick - m.since < 240 + 40 * n then
      t.go(obs, p, "out across the water")
      return true
    end
    t.say(obs, p and "out by the water: not across in time" or "out by the water: across, on foot from here")
    m.route, m.still, m.x, m.y = nil, 0, obs.x, obs.y
    return false
  end
  -- Back along our own way to other water.
  if type(m.back) == "table" and num(m.back.x) and num(m.since) then
    if field.gap(obs, m.back) > 3 and obs.tick >= m.since and obs.tick - m.since < 240 then
      t.go(obs, m.back, "back to the other water")
      return true
    end
    -- Looked over from here at once: a tick let go, and the walk to the door
    -- takes us back to where its way ends. (22:17:47: at the lake's edge five
    -- seconds later, ten seconds' pause, and in the middle of the island again.)
    m.back, m.still, m.x, m.y, m.asking, m.since = nil, STILL, obs.x, obs.y, true, obs.tick
  end

  -- While it is looked over we may still glide a few yards: no new beginning.
  if field.gap(obs, m) > (m.asking and 12 or 2) then m.still, m.x, m.y, m.asking, m.list, m.look = 0, obs.x, obs.y, nil, nil, nil else m.still = m.still + 1 end
  if m.tries >= TRIES and (obs.tick < m.tried or obs.tick - m.tried > AGAIN) then m.tries, m.goes, m.been = 0, 0, {} end
  if m.still < STILL or m.tries >= TRIES then return false end
  if not m.asking then
    local way, why = wb.path(door.x, door.y, door.z)
    if way == nil and why == "planning" then return false end
    if type(way) == "table" and not way.partial then m.still = 0 return false end
    m.asking, m.since = true, obs.tick
  end
  local function over(why)
    t.say(obs, "out by the water: " .. why)
    m.asking, m.list, m.look, m.still, m.tries, m.tried, m.goes = nil, nil, nil, 0, m.tries + 1, obs.tick, 0
    return false
  end
  if not num(m.since) or obs.tick < m.since then return over("asked afresh") end
  local f = t.flood(obs, string.format("out:%d:%d:%.0f:%.0f", m.tries, m.goes, m.x, m.y))
  if obs.moving then wb.stop() end
  memory.waited = obs.tick
  if f and not f.done then return true end
  local best
  if f and f.z then
    if type(m.list) ~= "table" then m.list = { k = 1, whole = 0, since = obs.tick, shores = shores(f, door) } end
    local l, asked = m.list, 0
    while l.k <= #l.shores and asked < 4 and obs.tick - l.since < PATIENCE do
      local c = l.shores[l.k]
      local way, why = wb.path_from(c.x, c.y, f.z, door.x, door.y, door.z)
      if way == nil and why == "planning" then return true end
      asked, l.k = asked + 1, l.k + 1
      if type(way) == "table" and not way.partial then
        local cost = 10 * #route_to(f, c) + (num(way.length) and way.length or 0)
        l.whole = l.whole + 1
        if not l.cost or cost < l.cost then l.cost, l.best = cost, c end
      end
    end
    if l.k <= #l.shores and obs.tick - l.since < PATIENCE then return true end
    best = l.best
    if best then
      m.route, m.at, m.since = route_to(f, best), 1, obs.tick
      t.say(obs, string.format("no way on foot to the door: out by the water, %d cells of %d flooded, to %.0f %.0f, then on foot (%.0f yards swim and walk; %d of %d shores with a whole way)",
                               #m.route, f.n or 0, best.x, best.y, l.cost, l.whole, #l.shores))
      m.asking, m.list, m.look, m.tries, m.tried = nil, nil, nil, m.tries + 1, obs.tick
      return true
    end
  end
  local other = m.goes == 0 and shore.other(obs, f)
  if not other and m.goes < OTHERS then other = farther(obs, m, f) end
  if other == "wait" then return true end
  if other then
    m.goes, m.back, m.since, m.asking, m.list, m.look = m.goes + 1, other, obs.tick, nil, nil, nil
    t.say(obs, string.format("no water way to the door from here: %.0f yards to other water, by %.0f %.0f", field.gap(obs, other), other.x, other.y))
    return true
  end
  return over(f and f.z and "no shore with a whole way to the door" or "no deep water by us")
end

return M
