-- A shut door is a wall.
-- The walking map has no doors in it and the server lets a walk through a shut
-- one pass, so our ways went straight through. No player can do that. Degdan's
-- five walked through the shut Courtyard Door of Shadowfang Keep 23 times on
-- 2026-12-27 from 09:10:13, after a worg on its far side, and at 09:33:08
-- opened it with the lever that stands behind it; the prisoner who opens it was
-- never spoken to. Twelve of twenty-two recordings of our best runs show a way
-- through a door that stayed shut.
-- So: every walk and every approach asked for is laid over the leaves of the
-- doors that stand shut (door_leaves.lua: the published places, the client's
-- own boxes). One across it that a hand of ours may open is opened first, on
-- the way; by any other there is no way. And whoever is about to run into a
-- shut leaf all the same stops before it.
local camp = include("camp")
local M = {}

local DOOR = 0
local CLICK = 4    -- the server refuses a click from beyond 5 yards (party.lua, doors)
local AGAIN = 8    -- ticks before the same door is tried again: it takes a moment to be seen open
local now, row     -- this tick's look about, and the instance's row
local leads        -- we lead: one hand on a lever, not five

-- As far as two ticks carry us: this one, and the one in which the stop is told.
local function stride(obs) return (type(obs.run_speed) == "number" and obs.run_speed or 7) / 2 end

local function side(ax, ay, bx, by, px, py) return (bx - ax) * (py - ay) - (by - ay) * (px - ax) end

-- Does the step from p to q go through this leaf?
local function through(l, px, py, pz, qx, qy, qz)
  if side(l[4], l[5], l[6], l[7], px, py) * side(l[4], l[5], l[6], l[7], qx, qy) >= 0 or
     side(px, py, qx, qy, l[4], l[5]) * side(px, py, qx, qy, l[6], l[7]) >= 0 then return false end
  -- The height where the step goes through the leaf, not the step's middle: one long step
  -- of a way may lead from the door down a whole stair. (Degdan's five, Shadowfang Keep,
  -- 2026-12-27 16:42:12: from the Courtyard Door to 83.6 in one step, its middle 3.5
  -- yards under the door's foot: taken for one that passes below, and through it they went.)
  local a, b = side(l[4], l[5], l[6], l[7], px, py), side(l[4], l[5], l[6], l[7], qx, qy)
  local z = pz or qz or l[8]
  z = z + ((qz or z) - z) * a / (a - b)
  return z > l[8] - 3 and z < l[9]   -- a step's height below its foot: the floor is not the door's to the inch
end

-- The leaves that stand shut in view: { leaf, object }. Worked out once a tick.
local function shut()
  if not now then return {} end
  if now.shut then return now.shut end
  local out, all = {}, include("door_leaves")[now.map]
  for _, o in ipairs(all and now.objects or {}) do
    if o.type == DOOR and o.ready and type(o.x) == "number" then
      for _, l in ipairs(all) do
        if l[1] == o.entry and math.abs(l[2] - o.x) < 1 and math.abs(l[3] - o.y) < 1 then out[#out + 1] = { leaf = l, o = o } end
      end
    end
  end
  now.shut = out
  return out
end

-- The first shut door the way to a place goes through, or nil. Second:
-- "planning" while the way is not known yet.
function M.between(place)
  if type(place) ~= "table" or type(place.x) ~= "number" or #shut() == 0 or not rawget(wb, "path") then return nil end
  local key = string.format("%.0f %.0f %.0f", place.x, place.y, place.z or 0)
  local known = now.ways[key]
  if known ~= nil then return known or nil end
  local way, why = wb.path(place.x, place.y, place.z or now.z)
  if type(way) ~= "table" or type(way.points) ~= "table" then return nil, why end
  local px, py, pz = now.x, now.y, now.z
  for _, p in ipairs(way.points) do
    for _, d in ipairs(shut()) do
      -- (To the door itself is not through it.)
      if (math.abs(d.o.x - place.x) > 1 or math.abs(d.o.y - place.y) > 1) and through(d.leaf, px, py, pz, p[1], p[2], p[3]) then now.ways[key] = d return d end
    end
    px, py, pz = p[1], p[2], p[3]
  end
  now.ways[key] = false
  return nil
end

-- Is it nobody's in particular? Not one that a death opens, that a stop's own
-- thing opens, or that is a prisoner's cell.
local function common(o)
  if row then
    if row.cells and row.cells[o.entry] then return false end
    if row.opened_by and (row.opened_by[o.entry] or row.opened_by[o.name or ""]) then return false end
    for _, s in ipairs(row.stops or {}) do if (s.with or s.click) and s.opens == o.entry then return false end end
  end
  return true
end

-- Does somebody we speak to open this door (a `talk` stop's `opens`)? Then it is not a hand's, whatever
-- its lock says: Zul'Farrak's End Door has none at all, and is Weegli's to blow open. (A lever beside
-- such a door is still a lever: Shadowfang Keep's, from the inside.)
function M.asked(inst, entry)
  for _, s in ipairs(type(inst) == "table" and inst.stops or {}) do if s.talk and s.opens and s.opens == entry then return true end end
  return false
end

-- May a hand of ours open it? One that is nobody's, and by what its lock says.
function M.by_hand(o)
  return common(o) and not M.asked(row, o.entry) and (camp.may_use(now, o)) == true
end

-- The lever that stands by such a door on our side of it: the nearest to the
-- door within the reach doors() looks in (party.lua, 25 yards). (Degdan's five,
-- Shadowfang Keep, 2026-12-27 14:12:02 to 14:18: the run over, the Courtyard Door
-- shut before them, its lever six yards off, and nobody pulled it.)
local BUTTON = 1
function M.lever(door)
  if not common(door) then return nil end
  local best, off
  local cells = {}   -- a cell's own lever opens the cell
  for _, lever in pairs(row and row.cells or {}) do cells[lever] = true end
  for _, o in ipairs(now.objects or {}) do
    if o.type == BUTTON and o.ready and not cells[o.entry] and type(o.x) == "number" then
      local d = math.sqrt((o.x - door.x) ^ 2 + (o.y - door.y) ^ 2)
      if d < 25 and (not off or d < off) and (camp.may_use(now, o)) == true then
        local shut_off, planning = M.between(o)
        if not shut_off and not planning then best, off = o, d end
      end
    end
  end
  return best
end

-- The stop before stop `i` whose own thing opens a door that stands shut in our
-- view, when that stop was given up on the way (`left`, by its number): back to
-- it, once. (Ourdan's five, the Blood Furnace, 2026-12-27 13:21:29: the lever of
-- Broggok's cells given up 122 yards off, for a bomb on the way there; at his
-- door by 13:25:12, opened by hand, and Broggok never came.)
function M.owed(stops, i, left)
  local j = type(i) == "number" and i - 1 or 0
  local s = type(stops) == "table" and stops[j]
  if type(s) ~= "table" or not s.opens or type(left) ~= "table" or left[j] ~= "left" then return nil end
  for _, d in ipairs(shut()) do
    if d.o.entry == s.opens then left[j] = "again" return j, d.o.name or tostring(d.o.entry) end
  end
end

local function say(text) wb.log(string.format("DG %.1f %s", memory.now or 0, text)) end
local function once(what, o, text)
  if type(memory.wall_said) ~= "table" then memory.wall_said = {} end
  local key = what .. tostring(o.guid)
  if memory.wall_said[key] then return end
  memory.wall_said[key] = true
  say(text)
end

local function leaf_off(l, who)   -- how far we stand from the leaf, or `who`
  who = who or now
  local dx, dy = l[6] - l[4], l[7] - l[5]
  local t = math.max(0, math.min(1, ((who.x - l[4]) * dx + (who.y - l[5]) * dy) / math.max(dx * dx + dy * dy, 0.01)))
  return math.sqrt((l[4] + t * dx - who.x) ^ 2 + (l[5] + t * dy - who.y) ^ 2)
end
M.through, M.leaf_off = through, leaf_off   -- outer_door.lua

-- Stands `u` beyond this shut door, seen from where we are? What a door hides wakes to nobody.
function M.beyond(o, u)
  for _, d in ipairs(shut()) do
    if d.o.guid == o.guid and through(d.leaf, now.x, now.y, now.z, u.x, u.y, u.z) then return true end
  end
  return false
end

-- Before a walk to a place. nil: no shut door on the way, walk. Else what to
-- answer in its stead: true, we are at the door; or false and why.
-- `creature`: a living thing, which nobody walks up to a closed door for.
function M.before(place, creature, approach)
  if not now or now.dead or now.ghost then return nil end
  -- (No place known: forgotten, not kept from the walk before.)
  memory.walk_to = type(place) == "table" and type(place.x) == "number" and { x = place.x, y = place.y, z = place.z } or nil
  local d, planning = M.between(place)
  if not d then
    -- The way not known yet and a shut leaf so near that we would be through it
    -- before the look below sees us move: not begun until it is known. (The same
    -- five, 12:57:31 to 13:04:43: each of them through the Courtyard Door like that.)
    if planning then
      for _, l in ipairs(shut()) do
        if leaf_off(l.leaf) <= stride(now) and math.abs((now.z or 0) - l.leaf[8]) < 5 then return false, "planning: beside a shut door, " .. (l.o.name or tostring(l.o.entry)) end
      end
    end
    return nil
  end
  local o, name = d.o, d.o.name or tostring(d.o.entry)
  local tried = memory.door_tried
  if type(tried) ~= "table" or tried.guid ~= o.guid or type(tried.at) ~= "number" or type(tried.n) ~= "number" or now.tick < tried.at then tried = nil end
  -- Three clicks and still shut: this one is not a hand's to open after all.
  local hand = M.by_hand(o) and not (tried and tried.n >= 3 and now.tick - tried.at >= AGAIN)
  if not hand then
    once("wall", o, string.format("%s stands shut across our way to %.0f %.0f: no way there while it does", name, place.x, place.y))
    -- Only from the door itself, where the leader has led the party (key_holder.lua).
    if leads and row and now.map == row.map and leaf_off(d.leaf) <= 6 and math.abs((now.z or 0) - d.leaf[8]) < 5 and common(o) then
      local may, wants = camp.may_use(now, o)
      if not may and type(wants) == "string" and not string.find(wants, "a script", 1, true) then include("key_holder").call(now, o, wants, say) end
    end
    local lever = leads and not now.in_combat and M.lever(o)
    if lever then
      local t = memory.door_tried
      if type(t) ~= "table" or t.guid ~= lever.guid or type(t.at) ~= "number" or type(t.n) ~= "number" or now.tick < t.at then t = nil end
      if not t or t.n < 3 or now.tick - t.at < AGAIN then
        if (lever.distance or 0) > CLICK then return approach(lever.guid, 3) end
        if now.moving then wb.stop() return true end
        if t and now.tick - t.at < AGAIN then return true end
        memory.door_tried = { guid = lever.guid, at = now.tick, n = (t and t.n or 0) + 1 }
        say(string.format("pulling the %s by %s, shut across our way", lever.name or "lever", name))
        wb.use_object(lever.guid)
        return true
      end
    end
    if creature or (o.distance or 0) <= 6 or leaf_off(d.leaf) <= 6 then return false, "no path: a shut door, " .. name end
    return approach(o.guid, 3)   -- up to it: what opens it is looked for there (party.lua, doors)
  end
  if (o.distance or 0) > CLICK and leaf_off(d.leaf) > 3 then return approach(o.guid, 3) end
  if now.moving then wb.stop() return true end
  if tried and now.tick - tried.at < AGAIN then return true end
  memory.door_tried = { guid = o.guid, at = now.tick, n = (tried and tried.n or 0) + 1 }
  say("opening " .. name .. ", shut across our way")
  wb.use_object(o.guid)
  return true
end

-- Are we on the way to that place at all? Not when it sets out behind us, nor
-- when it ends before `far` yards while we run on. (Nordan's five, Stratholme,
-- 2026-12-27 11:48:01: forty yards at a run and through the shut Hoard Door,
-- all five; the way looked at was that of an earlier walk.)
local function on_it(place, far)
  local way = wb.path(place.x, place.y, place.z or now.z)
  if type(way) ~= "table" or type(way.points) ~= "table" then return true end
  local px, py, length, ahead = now.x, now.y, 0, nil
  for _, p in ipairs(way.points) do
    local dx, dy = p[1] - px, p[2] - py
    local d = math.sqrt(dx * dx + dy * dy)
    if ahead == nil and d > 0.5 then ahead = dx * math.cos(now.facing) + dy * math.sin(now.facing) > 0 end
    length, px, py = length + d, p[1], p[2]
  end
  return ahead == true and length >= far
end

-- Every tick, before anything else is decided. Stops one about to run into a
-- shut leaf: a way asked for before the door was in view, or before it shut.
-- True when it did.
function M.look(obs, here, leading)
  now, row, leads = obs, here, leading
  -- A door that is no wall, whatever its state (`hollow`, by entry): the row says why.
  if here and here.hollow and obs.map == here.map then
    for _, o in ipairs(obs.objects or {}) do if here.hollow[o.entry] then o.ready = false end end
  end
  now.ways = {}
  local tried, opened = memory.door_tried, false
  if type(tried) == "table" then
    -- It opened: counted afresh, and the walk we stood still for is asked for anew at once
    -- (true: party.lua forgets it), not at its next look five seconds on: some fall shut in three.
    for _, o in ipairs(obs.objects or {}) do if o.guid == tried.guid and not o.ready then memory.door_tried, opened = nil, not obs.moving end end
  end
  if not (here and (obs.map == here.map or here.outside and obs.map == here.outside.map)) or obs.dead or obs.ghost or not obs.moving or type(obs.facing) ~= "number" or #shut() == 0 then return opened end
  local far = stride(obs)
  local qx, qy = obs.x + far * math.cos(obs.facing), obs.y + far * math.sin(obs.facing)
  for _, d in ipairs(shut()) do
    if through(d.leaf, obs.x, obs.y, obs.z, qx, qy, obs.z) then
      -- Passing it by round a corner is no fault: the way we were sent tells.
      local on, why = M.between(memory.walk_to)
      if on or why or not memory.walk_to or not on_it(memory.walk_to, far) then
        wb.stop()
        obs.moving = false
        once("stop", d.o, "stopped before " .. (d.o.name or tostring(d.o.entry)) .. ", which stands shut")
        return true
      end
    end
  end
  return opened
end

return M
