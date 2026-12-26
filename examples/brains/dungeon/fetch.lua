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
local HELD = 90       -- seconds the leader's "stay at the door" holds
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
  if obs.tick - f.since > MOST then return false end
  -- "Stay at the door": every ten seconds, for as long as we are coming.
  if type(f.told) ~= "number" or obs.tick < f.told or obs.tick - f.told >= 40 then
    f.told = obs.tick
    wb.tell(name, "atdoor")
  end
  if f.there then return false end
  if gap(obs, f) < NEAR and math.abs((obs.z or f.z) - f.z) < 12 then
    f.there = true
    say(obs, "at the entrance: waiting here for " .. name)
    return false
  end
  go(f)
  return true
end

-- The one coming back: in by the door alone it stands there till the leader is
-- in sight, and does not walk toward us. (01:33: the priest in at the door
-- again, on its way to the same rogue, the four still 600 yards off.) Held
-- by the leader's word only, ninety seconds after the last: a long fight on
-- its way. What bites is fought before this is asked. True: stand.
function M.heard(peer, text, leader)
  if peer == leader and string.find(text, "^hi %S+ %S+ 1") then memory.lead_fell = memory.now or 0 end
  if text ~= "atdoor" then return false end
  if peer == leader then memory.door_wait = memory.now or 0 end
  return true
end

function M.hold(obs, here, leader, go, say)
  local at, e = memory.door_wait, memory.came_in
  if type(at) ~= "number" or obs.time < at or obs.time - at > HELD then memory.door_wait = nil return false end
  if not here or obs.map ~= here.map or type(e) ~= "table" or e.map ~= obs.map or type(e.x) ~= "number" or type(e.y) ~= "number" or type(e.z) ~= "number" then return false end
  if leader and (leader.distance or 999) < SEEN then memory.door_wait = nil return false end
  if gap(obs, e) > SHORT then return false end   -- well on its way: by the leader's own coming
  if memory.door_said ~= at and (type(memory.door_said) ~= "number" or at - memory.door_said > HELD) then
    say(obs, "alone at the entrance: waiting here, the others are coming")
  end
  memory.door_said = at
  if gap(obs, e) > 8 then go(e) elseif obs.moving then wb.stop() end
  return true
end

-- The tank fell, was told to release and stands at the entrance: the others
-- come to him, but gathered first and in one body. (dg4a, Gnomeregan,
-- 2026-12-26 01:54 to 01:56: the four each by themselves through what was
-- still standing, up to 330 yards apart, the mage at 46%.) One goes first, of
-- those who do not heal the first by the party's own order, the same for all
-- of us; the others keep by them. They set out, and go on, only with all by
-- them and nobody hurt: 45 seconds at most for each such wait. True: seen to.
local FELL, BY, HURT, PAUSE = 900, 20, 0.7, 45
function M.together(obs, party, me, here, role, go, say)
  local fell = memory.lead_fell
  if type(fell) ~= "number" then return false end
  local run = here and obs.map == here.map
  if not run or obs.time < fell or obs.time - fell > FELL then memory.lead_fell, memory.go_together = nil, nil return false end
  local h = type(memory.heard) == "table" and memory.heard[party[1]]
  if type(h) ~= "table" or type(h.time) ~= "number" or obs.time - h.time > 15 or h.dead or h.map ~= obs.map then return false end
  local leader   -- by the frames: he may be far out of sight
  for _, m in ipairs(obs.party or {}) do if string.lower(m.name or "") == party[1] then leader = m end end
  if not leader or leader.dead then return false end
  local far = type(leader.distance) == "number" and leader.distance or 999
  if far < SEEN then memory.lead_fell, memory.go_together = nil, nil return false end
  -- Who goes first, and the others of us in here. One beside the tank
  -- already is no longer of those who gather. (dga, the Cathedral, 2026-12-26
  -- 05:14:39: three up again at the entrance with the tank, one still alive
  -- 318 yards inside, sent to the first of the three as the one to gather by.)
  local function by_him(f)
    return f.in_view == leader.in_view and type(f.x) == "number" and type(leader.x) == "number" and type(f.y) == "number" and type(leader.y) == "number" and
           (f.x - leader.x) ^ 2 + (f.y - leader.y) ^ 2 < SEEN * SEEN
  end
  local first, others = nil, {}
  for i = 2, #party do
    local name = party[i]
    local o, frame = name ~= me and memory.heard[name], nil
    for _, m in ipairs(obs.party or {}) do if string.lower(m.name or "") == name then frame = m end end
    if frame and by_him(frame) then frame = nil end
    local here_too = name == me or type(o) == "table" and type(o.time) == "number" and obs.time - o.time < 15 and not o.dead and o.map == obs.map and frame and not frame.dead
    if here_too then
      if not first and (name == me and role or name ~= me and o.role) ~= "healer" then first = { name = name, frame = frame } end
      if name ~= me then others[#others + 1] = frame end
    end
  end
  if not first or #others == 0 then return false end
  local t = memory.go_together
  if type(t) ~= "table" or t.first ~= first.name then
    t = { fell = fell, first = first.name }
    memory.go_together = t
    say(obs, string.format("the tank comes back by the entrance, %.0f yards off: the %d of us gather by %s and go to him together", far, #others + 1, first.name))
  end
  -- No whole way back to them: we stay, and do not walk to where it ends.
  -- (Ouldan's four, the Slave Pens, 2026-12-26 14:16:57: from past the leap to
  -- a hole at 21 -426, shut in there.) Asked once; a leader who comes to us, or
  -- calls us out, is heard as ever.
  local orders = memory.orders
  if type(orders) == "table" and orders.phase == "leave" then return false end
  if t.cut == nil and rawget(wb, "path") then
    local z = type(leader.z) == "number" and leader.z or h.z
    if type(leader.x) == "number" and type(leader.y) == "number" and type(z) == "number" then
      local way = wb.path(leader.x, leader.y, z)
      if type(way) == "table" then
        t.cut = way.partial == true
        if t.cut then say(obs, string.format("no whole way back to the tank, %.0f yards off: staying here", far)) end
      end
    end
  end
  if t.cut then
    if obs.moving then wb.stop() end
    return true
  end
  if first.name ~= me then
    local f = first.frame
    if (f.distance or 999) > 8 and type(f.x) == "number" and type(f.y) == "number" then go({ x = f.x, y = f.y, z = f.z or obs.z })
    elseif obs.moving and (f.distance or 999) < 4 then wb.stop() end
    return true
  end
  local why
  for _, m in ipairs(others) do
    if (m.distance or 999) > BY then why = "far" elseif (m.max_health or 0) > 0 and (m.health or 0) < m.max_health * HURT then why = "hurt" end
  end
  if (obs.max_health or 0) > 0 and (obs.health or 0) < obs.max_health * HURT then why = why or "hurt" end
  if not why then t.wait = nil return false end   -- on to him, as ever
  if type(t.wait) ~= "number" or obs.time < t.wait then t.wait = obs.time end
  if obs.time - t.wait > PAUSE then return false end
  if obs.moving then wb.stop() end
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
