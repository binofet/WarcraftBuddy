-- Thrown up onto something no way leads down from: over its edge, to ground
-- that leads back to the fight. (The Black Stalker, the Underbog, 2026-12-26
-- 15:41 to 15:50: her Levitate left healer, mage and warlock one after another
-- on the cap of a great mushroom, 35 yards over the floor; "no path" for eight
-- minutes, the tank and the hunter dead below, she at 8,687 of 75,696.)
--
-- Nothing here knows of a boss or a place. Asked for: one thrown in a fight,
-- up or down faster than anybody walks or jumps, and an enemy of that fight
-- lower than us that we have no whole way to on foot, nor sight of (one that
-- fights hand to hand: sight is no help to it). Who stands high by its own
-- walk stays: a bridge over shooters is no edge to go over. Then the ground about us is
-- gone through, ring by ring, for a place to jump from: clear air outward and
-- down to a landing with a whole way to that enemy, near enough for the jump,
-- and a fall we live through. The fight goes on meanwhile; only the walk to
-- the edge and the jump take the tick.
--
--   down.step(obs, use)         true while the tick is ours
--                               use = { go = , say = , hands = fights hand to hand }
--   down.told()                 the word from outside that we were thrown: before this was
--                               loaded nobody looked (party.lua's input "thrown")
local jump = include("over_jump")
local field = include("field")
local M = {}

-- A jump's flight, from the client's own (Mover::jump).
local LAUNCH, GRAVITY = 7.955547, 19.291105
local STEP = 3    -- yards between two places asked about: the walking map's own cells are finer, a person's step wider than none
local AIM = 16    -- directions of a jump
-- The walking map lies over the ground: on that cap 62.4 where we stood at
-- 61.9, and 59.6 to our 59.0 at its edge. Looked from there a rim was clear
-- that the client then found "in the way, 1.9 yd along" (15:58:30 to 15:59:07,
-- two of three refused at every jump).
local OVER = 0.6

-- How far a jump carries over the ground that lands `drop` yards lower.
local function carry(drop, speed)
  return speed * (LAUNCH + math.sqrt(LAUNCH * LAUNCH + 2 * GRAVITY * math.max(0, drop))) / GRAVITY
end

-- "way", "none", or nil: not answered yet.
local function answer(path, no)
  if type(path) == "table" then return path.partial and "none" or "way" end
  if no and string.find(tostring(no), "planning", 1, true) then return nil end
  return "none"
end

-- Nothing in the air between `a` and the ground `b`: straight, and out level
-- first and then down; the curve of a jump lies between the two.
local function clear(a, b)
  return wb.sight(a.x, a.y, a.z, b.x, b.y, a.z) == true and wb.sight(b.x, b.y, a.z, b.x, b.y, b.z) == true and wb.sight(a.x, a.y, a.z, b.x, b.y, b.z) == true
end

local function flat(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end

-- The jumps from `a` with clear air, the shortest each way, put on the list
-- (`first`: at its head, we stand there). True: there is one.
local function from_here(obs, d, a, first)
  local speed = (obs.run_speed or 0) > 0 and obs.run_speed or 7
  local reach, had, put = carry(a.z - d.goal.z, speed), {}, 0
  for far = STEP, reach, STEP do
    for k = 0, AIM - 1 do
      local t = k * 2 * math.pi / AIM
      local x, y, z
      if not had[k] then x, y, z = wb.walkable(a.x + far * math.cos(t), a.y + far * math.sin(t), d.goal.z) end
      if x then
        local b = { x = x, y = y, z = z }
        local over = flat(a, b)
        if a.z - z > STEP and over >= 0.5 and over < carry(a.z - z, speed) and clear(a, b) then
          had[k], put = true, put + 1
          table.insert(d.ways, first and put or #d.ways + 1, { from = a, to = b, here = first })
        end
      end
    end
  end
  return put > 0
end

-- The places of one ring about where we stood, `n` steps out.
local function ring(d, n)
  local list = {}
  if n == 0 then return { { x = d.at.x, y = d.at.y } } end
  for i = -n, n do
    for j = -n, n do
      if math.max(math.abs(i), math.abs(j)) == n then list[#list + 1] = { x = d.at.x + i * STEP, y = d.at.y + j * STEP } end
    end
  end
  return list
end

-- One place more of the search. False: the ground about us is all gone through.
local function search(obs, d)
  if not d.ring then d.n, d.i, d.found, d.ring, d.high = 0, 0, false, ring(d, 0), d.at.z end
  d.i = d.i + 1
  local p = d.ring[d.i]
  if not p then
    if not d.found then return false end   -- a whole ring without ground: past the edge on every side
    d.n = d.n + 1
    d.i, d.found, d.ring = 0, false, ring(d, d.n)
    return true
  end
  local x, y, z = wb.walkable(p.x, p.y, d.high, STEP + d.n * STEP / 2)   -- it may slope as we go out
  if x and flat({ x = x, y = y }, p) <= STEP / 2 and z - d.goal.z > STEP then
    d.found = true
    from_here(obs, d, { x = x, y = y, z = z - OVER })
  end
  return true
end

-- Thrown: the height changed faster than a jump's own start.
local function look(obs)
  local was = memory.height
  memory.height = { z = obs.z, time = obs.time, map = obs.map }
  if type(was) ~= "table" or was.map ~= obs.map or type(was.z) ~= "number" or type(was.time) ~= "number" then return false end
  local dt = obs.time - was.time
  return dt > 0 and math.abs(obs.z - was.z) > LAUNCH * dt
end

function M.told() memory.perched = "thrown" end

local function sound(d, obs)
  return type(d) == "table" and d.map == obs.map and type(d.goal) == "table" and type(d.at) == "table" and type(d.ways) == "table" and
         type(d.since) == "number" and obs.tick >= d.since
end

function M.step(obs, use)
  local d = memory.perched
  if look(obs) and (obs.in_combat or d ~= nil) and not (type(d) == "table" and d.jumped) then d = "thrown" memory.perched = d end
  if d ~= nil and d ~= "thrown" and not sound(d, obs) then d, memory.perched = nil, nil end
  if obs.dead or obs.ghost or not wb.jump or not wb.sight or not wb.walkable or not wb.path_from then memory.perched = nil return false end
  if rawget(wb, "riding") and wb.riding() then return false end
  if d == nil then return false end
  if jump.falling(obs) then return true end

  if d == "thrown" then
    if obs.moving or obs.tick % 4 ~= 0 then return false end
    local to
    for _, u in ipairs(obs.units) do   -- not field.engaged: one that cannot come to us is set aside there, and it is she
      if u.hostile and not u.dead and field.in_fight(u) and type(u.z) == "number" and obs.z - u.z > STEP and (use.hands or wb.sight(u.guid) == false) then to = u break end
    end
    if not to and not obs.in_combat then   -- the fight is over: down to the others
      for _, m in ipairs(obs.party) do
        if m.guid ~= obs.guid and m.in_view and type(m.z) == "number" and obs.z - m.z > STEP then to = m break end
      end
      if not to then memory.perched = nil end
    end
    if not to then return false end
    d = { map = obs.map, goal = { x = to.x, y = to.y, z = to.z }, name = to.name, since = obs.tick, at = { x = obs.x, y = obs.y, z = obs.z }, ways = {} }
    memory.perched = d
  end

  -- Is there a way on foot after all (asked first, and again once we are down)?
  if not d.none then
    if obs.moving then return false end
    local a = answer(wb.path(d.goal.x, d.goal.y, d.goal.z))
    if a == nil then return false end
    if a == "way" then memory.perched = nil return false end
    d.none = true
    d.at = { x = obs.x, y = obs.y, z = obs.z }
  end
  if d.jumped then   -- landed: asked anew from here
    use.say(obs, string.format("down again, at %.0f %.0f %.0f", obs.x, obs.y, obs.z))
    memory.perched = nil
    return false
  end

  local w = d.ways[1]
  if not w then
    if not d.over then
      if search(obs, d) then return false end
      d.over = true
      use.say(obs, string.format("no way down to %s and no place to jump from: %d steps about %.0f %.0f %.0f gone through",
                                 d.name or "the fight", d.n, d.at.x, d.at.y, d.at.z))
    end
    -- Gone through for nothing: again from another place, for one enemy that has moved.
    if flat(d.at, obs) > STEP then memory.perched = nil end
    return false
  end
  -- Both ends on foot: to the edge from here, and from the landing to the fight.
  if not w.good then
    if w.on == nil then w.on = answer(wb.path_from(w.to.x, w.to.y, w.to.z, d.goal.x, d.goal.y, d.goal.z)) end
    if w.on == "way" and w.off == nil then w.off = flat(w.from, obs) <= 1 and "way" or answer(wb.path(w.from.x, w.from.y, w.from.z)) end
    if w.on == "none" or w.off == "none" then table.remove(d.ways, 1) return false end
    if w.on == nil or w.off == nil then return false end
    w.good = true
  end
  if not jump.safe(obs, w.to) then
    if not d.weak then
      d.weak = true
      use.say(obs, string.format("no way down to %s but a fall that would kill us at %.0f%%: healed first", d.name or "the fight", 100 * (obs.health or 0) / math.max(1, obs.max_health or 1)))
    end
    return false
  end
  if flat(w.from, obs) > 1 then
    if not obs.moving then
      if w.asked and obs.tick - w.asked > 8 then table.remove(d.ways, 1) return false end   -- stood still on the way: another
      w.asked = w.asked or obs.tick
      use.go(obs, w.from, "to the edge")
    else w.asked = nil end
    return true
  end
  if obs.moving then return true end
  -- Looked at anew from where we really came to stand.
  if not w.here and (flat(w.from, obs) > 0.1 or math.abs(w.from.z - obs.z) > 0.1) then
    table.remove(d.ways, 1)
    from_here(obs, d, { x = obs.x, y = obs.y, z = obs.z }, true)
    return true
  end
  local ok, why = jump.leap(obs, w.to)
  if ok then
    d.jumped = true
    use.say(obs, string.format("thrown up here, no way down to %s: over the edge at %.0f %.0f %.0f to %.0f %.0f %.0f, %.0f%% of our health",
                               d.name or "the fight", obs.x, obs.y, obs.z, w.to.x, w.to.y, w.to.z, 100 * jump.fall(obs, w.to)))
  else
    use.say(obs, "no jump: " .. tostring(why))
    table.remove(d.ways, 1)
  end
  return true
end

return M
