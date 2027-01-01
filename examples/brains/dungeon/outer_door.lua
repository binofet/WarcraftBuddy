-- A locked door out in the open, before a dungeon's way in: the Scholomance's,
-- those of the Scarlet Monastery's Cathedral and Armory. It wants a key, one of
-- us has it, and it falls shut by itself some seconds after it is opened
-- (door_leaves.lua, the last number). So: everybody up to it first, then the one
-- with the key opens it, and all go through. Whoever is through waits behind it
-- until nobody is left before it; the one with the key opens again for them.
-- The same on the way out, and for whoever carries the key, not the leader alone.
local shut_doors = include("shut_doors")
local camp = include("camp")
local M = {}

local DOOR = 0
local CLICK = 4       -- a click from beyond 5 yards is refused (shut_doors.lua)
local AGAIN = 8       -- ticks before it is clicked again (shut_doors.lua)
local TRIES = 3       -- and how often (shut_doors.lua)
local LONGEST = 3600  -- ticks: fifteen minutes, the leader's wait for those outside (party.lua, "far")

-- The outer door in our view, and its leaf.
local function find(obs)
  local all = include("door_leaves")[obs.map]
  if not all then return nil end
  local best, leaf
  for _, o in ipairs(obs.objects or {}) do
    if o.type == DOOR and type(o.x) == "number" and (not best or (o.distance or 0) < (best.distance or 0)) then
      for _, l in ipairs(all) do
        if l[10] and l[1] == o.entry and math.abs(l[2] - o.x) < 1 and math.abs(l[3] - o.y) < 1 then best, leaf = o, l end
      end
    end
  end
  return best, leaf
end

-- On which side of the leaf: true or false.
local function line(l, p) return (l[6] - l[4]) * (p.y - l[5]) - (l[7] - l[5]) * (p.x - l[4]) > 0 end

-- Before the leaf or behind it. The line it lies in goes on across the whole country: behind
-- is only what is no farther from the leaf than the portal, or our meeting place there, and
-- a click's reach more. (Sevdan's five, out of the Scholomance to a smith, 2026-12-28. The
-- smith 141 yards off lies beyond that line: 03:35:00 to 03:40:05 four went through and the
-- leader, with the key, clicked by himself and stood while it fell shut. Then he crossed
-- the line on the road, 100 yards from the door, was "behind it" for the four, and they
-- waited for him at every step of the way.)
local inner   -- { side, depth }, set at each step
local function side(l, p)
  if not inner then return line(l, p) end
  return line(l, p) == inner.side and shut_doors.leaf_off(l, p) <= inner.depth
end

-- Does it stand at the door? By the same measure as our own stop before it: three to
-- four yards from the door's own place, which lies beside the leaf. (Ragdan's five,
-- 2026-12-27 20:20:47: Ragtok 3.8 yards from the door and 4.04 from its leaf, "waiting
-- for Ragtok" for five minutes.)
local function at_it(l, door, p)
  return shut_doors.leaf_off(l, p) <= CLICK or (p.x - door.x) ^ 2 + (p.y - door.y) ^ 2 <= CLICK * CLICK
end

-- Drinking, eating, at a body or in a fight: it stands there and does not go when the
-- door opens. (The same five, 20:20:29: Ragsyn drank, three yards before the open door.)
local function held_up(obs, m)
  local u = m.unit and obs.units and obs.units[m.unit]
  if u and type(u.unit_flags) == "number" and math.floor(u.unit_flags / 0x80000) % 2 == 1 then return true end
  local h = type(memory.heard) == "table" and memory.heard[string.lower(m.name or "")]
  return type(h) == "table" and type(h.time) == "number" and (memory.now or 0) - h.time < 15 and h.busy == true
end

-- Does the way from here to there go through the leaf? nil: not known yet.
local function crosses(obs, l, place)
  if not rawget(wb, "path") then return true end
  local way, why = wb.path(place.x, place.y, place.z or obs.z)
  if type(way) ~= "table" or type(way.points) ~= "table" then
    if why == "planning" then return nil end
    return true
  end
  local px, py, pz = obs.x, obs.y, obs.z
  for _, p in ipairs(way.points) do
    if shut_doors.through(l, px, py, pz, p[1], p[2], p[3]) then return true end
    px, py, pz = p[1], p[2], p[3]
  end
  return false
end

-- As far on the other side of the leaf as we stand on this one, and a click's reach more.
local function beyond(l, p)
  local mx, my = (l[4] + l[6]) / 2, (l[5] + l[7]) / 2
  local nx, ny = l[7] - l[5], l[4] - l[6]
  local n = math.sqrt(nx * nx + ny * ny)
  if (p.x - mx) * nx + (p.y - my) * ny > 0 then n = -n end
  local far = shut_doors.leaf_off(l, p) + CLICK
  return { x = mx + nx / n * far, y = my + ny / n * far, z = l[8] }
end

-- Where one of ours is, and on which map: seen, else its frame's place and the map it
-- last said. One gone out of our sight since that word is where we last saw it: the word
-- is from before the door. (Guxdan's five at the Armory Door, 2026-12-27 17:04:06: two of
-- them inside already were waited for before it, and came out again, for minutes.)
local function where(obs, m, seen)
  local u = m.unit and obs.units and obs.units[m.unit]
  if u and type(u.x) == "number" then
    if m.name then seen[m.name] = { x = u.x, y = u.y, z = u.z, time = memory.now or 0 } end
    return u, obs.map
  end
  local h = type(memory.heard) == "table" and memory.heard[string.lower(m.name or "")]
  if type(h) ~= "table" or type(h.time) ~= "number" or (memory.now or 0) - h.time >= 15 then h = nil end
  local s = m.name and seen[m.name]
  if type(s) == "table" and type(s.time) == "number" and s.time <= (memory.now or 0) and not (h and h.time > s.time) then return s, obs.map end
  if h and type(m.x) == "number" and type(m.y) == "number" then return m, h.map end
end

-- One tick at such a door on the way to `goal` ({ x, y, z }). `o`: go(obs, place,
-- why), say(obs, text), halt(), and `portal` and `meet`, the row's. `inside`: the dungeon's map when that is where we are
-- going, so whoever is in there already is through. `away`: to the side the goal is
-- not on (a member sent off to the shops knows only the dungeon's own door).
-- "busy": the tick is ours. "locked": all stand at it and nobody opened it.
-- nil: no such door between us and the goal, or everybody is through.
function M.step(obs, goal, inside, o, away)
  if obs.dead or obs.ghost or obs.in_combat or type(goal) ~= "table" or type(goal.x) ~= "number" then return nil end
  local door, leaf = find(obs)
  if not door then return nil end
  inner = nil
  if type(o.portal) == "table" and type(o.portal.x) == "number" then
    inner = { side = line(leaf, o.portal), depth = shut_doors.leaf_off(leaf, o.portal) + CLICK }
    local meet = o.meet
    if type(meet) == "table" and type(meet.x) == "number" and line(leaf, meet) == inner.side then inner.depth = math.max(inner.depth, shut_doors.leaf_off(leaf, meet) + CLICK) end
  end
  local there = side(leaf, goal) ~= (away == true)
  local before = side(leaf, obs) ~= there
  if before then
    -- On the way out no way is asked for, so the height is: from above the door's top
    -- nobody walks through it. (Ouldan's five on their shop round, 2026-12-27 23:40: the
    -- bridge of the Hellfire Citadel, nineteen yards over the top of the Shattered Halls'
    -- locked door. Two of them crossed its line up there, were "through", and stood
    -- five minutes waiting for the three on the other side.) Below it is another thing:
    -- the Scholomance's portal lies nine yards under its door, down a stair.
    if away and type(obs.z) == "number" and obs.z > leaf[9] then return nil end
    local on = away or crosses(obs, leaf, goal)
    if on == false then return nil end
    if on == nil then   -- the way not known yet: up to it no nearer
      if shut_doors.leaf_off(leaf, obs) > CLICK then return nil end
      if obs.moving then o.halt() end
      return "busy"
    end
  end
  local w = memory.outer_door
  if type(w) ~= "table" or w.guid ~= door.guid or w.there ~= there or type(w.since) ~= "number" or type(w.last) ~= "number" or type(w.n) ~= "number" or
     obs.tick < w.last or obs.tick - w.last > 40 then
    w = { guid = door.guid, there = there, since = obs.tick, last = obs.tick, n = 0 }
    memory.outer_door = w
  end
  w.last = obs.tick
  -- A door our own way never led through is not ours to wait at. (Ouldan's five at the
  -- Ramparts, 2026-12-27 17:08:45: the Shattered Halls' locked door in view beside the
  -- portal; two stood six minutes for the three who had gone in, "still before it".)
  if before then w.met = true elseif not w.met then memory.outer_door = nil return nil end
  if type(w.seen) ~= "table" then w.seen = {} end
  local name = door.name or tostring(door.entry)
  local missing, close = nil, true   -- who is still before it; do they all stand at it
  for _, m in ipairs(obs.party or {}) do
    if m.online ~= false and not m.dead and not m.ghost then
      local p, map = where(obs, m, w.seen)
      if not (p and inside and map == inside) and (not p or map ~= obs.map or side(leaf, p) ~= there) then
        missing = missing or m.name or "one of us"
        if not p or map ~= obs.map or not at_it(leaf, door, p) or held_up(obs, m) then close = false missing = m.name or missing end
      end
    end
  end
  if not before and not missing then   -- all through: only where we saw them is kept
    memory.outer_door = { guid = w.guid, there = there, since = obs.tick, last = obs.tick, n = 0, seen = w.seen }
    return nil
  end
  if obs.tick - w.since > LONGEST then   -- somebody never came: without them
    if not w.late then
      w.late = true
      o.say(obs, string.format("fifteen minutes at %s and %s is not there: on without them", name, missing or "nobody"))
    end
    if not before then return nil end
    close = true
  end
  if not door.ready then
    w.open = w.open or obs.tick
    w.at, w.all, w.n = nil, nil, 0   -- it does open: the tries begin anew for whoever is left
    if not before then if obs.moving and side(leaf, obs) == there and shut_doors.leaf_off(leaf, obs) > CLICK then o.halt() end return "busy" end
    -- Only where we get through before it falls shut again.
    local left = leaf[10] - (obs.tick - w.open) / 4
    if leaf[10] == 0 or shut_doors.leaf_off(leaf, obs) <= left * (obs.run_speed or 7) then
      if not w.through then w.through = true o.say(obs, "through " .. name .. ", all together") end
      w.up = nil
      o.go(obs, away and beyond(leaf, obs) or goal, "through " .. name)
      return "busy"
    end
  else
    w.open, w.through = nil, nil
  end
  local may = camp.may_use(obs, door) == true
  if not before and not may then   -- through, and no key: out of the way, and wait
    if obs.moving then o.halt() end
    return "busy"
  end
  if (door.distance or 0) > CLICK then
    if not obs.moving or not w.up then w.up = true o.halt() wb.raw_approach(door.guid, 3) end
    return "busy"
  end
  if obs.moving then o.halt() return "busy" end
  if not close or not door.ready then
    w.all = nil
    if missing and w.said ~= missing then
      w.said = missing
      if may then o.say(obs, string.format("at %s with its key: waiting for %s, then all through at once", name, missing)) end
    end
    return "busy"
  end
  w.all = w.all or obs.tick
  if may and w.n < TRIES then
    if w.at and obs.tick - w.at < AGAIN then return "busy" end
    w.n, w.at = w.n + 1, obs.tick
    o.say(obs, "all at " .. name .. ": opening it")
    wb.use_object(door.guid)
    return "busy"
  end
  -- Time for whoever has the key to try as often as we would.
  if obs.tick - w.all < (TRIES + 1) * AGAIN then return "busy" end
  if not w.locked then
    w.locked = true
    local _, wants = camp.may_use(obs, door)
    o.say(obs, string.format("%s stays shut with all of us at it (%s)", name, may and "clicked three times" or "it wants " .. tostring(wants)))
  end
  return "locked"
end

return M
