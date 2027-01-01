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
-- Before that, in the air itself: down at once, before any walk. The client
-- does not fall where a spell leaves us, and a walk ordered from the air goes
-- to the ground nearest to us, the cap. (Ourdan, tank, the Underbog, 16:16:00:
-- left at 141 -4 52 over a floor at 27, walked up through the air to 67 and
-- onto the cap in eight seconds; all five dead by 16:17:27. Every one of the
-- six thrown that day was left at that same point.) Hovering by the spell's
-- own aura (201, flight): straight down, as a flier would; without it: a fall.
-- Under that aura the ground costs nothing: the server counts no fall while a
-- flight aura is on us (Player::HandleFall, HasFlyAura). (Ouldan, the Underbog,
-- 2026-12-26 17:36:57: 27 yards down, 5,054 health before and after; the
-- Black Stalker dead on that first try, in 61 s.)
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

-- The floor under a place past the edge: the first below that we live to
-- stand on. Looked for from the top down, not at the goal's height: the fight
-- over, the others may be at the door by then, a storey lower than the floor
-- beneath us. (16:07:04: "no place to jump from", the tank at -3, the floor
-- under the cap at 27.)
local LOOK = 8    -- wb.walkable's own reach, up and down
local function floor(obs, a, x, y)
  local z = a.z - STEP - LOOK
  while true do
    if not jump.safe({ z = a.z, health = obs.max_health, max_health = obs.max_health }, { z = z }) then return nil end
    local fx, fy, fz = wb.walkable(x, y, z, LOOK)
    if fx and a.z - fz > STEP then return { x = fx, y = fy, z = fz } end
    z = z - LOOK
  end
end

-- The jumps from `a` with clear air, the shortest each way, put on the list
-- (`first`: at its head, we stand there). True: there is one.
local function from_here(obs, d, a, first)
  local speed, put = (obs.run_speed or 0) > 0 and obs.run_speed or 7, 0
  for k = 0, AIM - 1 do
    local t, ground, far = k * 2 * math.pi / AIM, a.z, STEP
    while true do
      local x, y = a.x + far * math.cos(t), a.y + far * math.sin(t)
      if wb.sight(a.x, a.y, a.z, x, y, a.z) ~= true then break end   -- a wall, and nothing beyond it
      local gx, gy, gz = wb.walkable(x, y, ground, STEP)
      if gx and flat({ x = gx, y = gy }, { x = x, y = y }) <= 1 then
        ground = gz                       -- what we stand on goes on here
      else
        local b = floor(obs, a, x, y)
        if not b or flat(a, b) >= carry(a.z - b.z, speed) then break end
        if flat(a, b) >= 0.5 and clear(a, b) then
          put = put + 1
          table.insert(d.ways, first and put or #d.ways + 1, { from = a, to = b, here = first })
          break
        end
      end
      far = far + STEP
      if far > d.reach then break end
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
  if not d.reach then   -- as far as any jump carries that we live through: the ground under one place need be known no farther
    local drop = STEP
    while jump.safe({ z = drop, health = obs.max_health, max_health = obs.max_health }, { z = 0 }) do drop = drop + STEP end
    d.reach = carry(drop, (obs.run_speed or 0) > 0 and obs.run_speed or 7)
  end
  if not d.ring then d.n, d.i, d.found, d.ring, d.high = 0, 0, false, ring(d, 0), d.at.z end
  d.i = d.i + 1
  local p = d.ring[d.i]
  if not p then
    if not d.found then return false end   -- a whole ring without ground: past the edge on every side
    d.n = d.n + 1
    d.i, d.found, d.ring = 0, false, ring(d, d.n)
    return true
  end
  local x, y, z = wb.walkable(p.x, p.y, d.high, math.min(LOOK, STEP + d.n * STEP / 2))   -- it may slope as we go out, but no storey below is ours
  if x and flat({ x = x, y = y }, p) <= STEP / 2 then
    d.found = true
    from_here(obs, d, { x = x, y = y, z = z - OVER })
  end
  return true
end

-- Thrown: the height changed faster than a jump's own start.
local function look(obs)
  local was = memory.height
  memory.height = { x = obs.x, y = obs.y, z = obs.z, time = obs.time, map = obs.map }
  if type(was) ~= "table" or was.map ~= obs.map or type(was.z) ~= "number" or type(was.time) ~= "number" then return false end
  local dt = obs.time - was.time
  return dt > 0 and math.abs(obs.z - was.z) > LAUNCH * dt
end

-- In the air: no ground at our feet, and a floor below. That floor, or nil.
local FEET = 2    -- yards: the walking map lies 0.6 over the ground, and wb.walkable asks for whole yards
local function aloft(obs)
  if wb.walkable(obs.x, obs.y, obs.z, FEET) then return nil end
  -- Nor rock the walking map leaves out: a look straight down, from a yard over
  -- our feet to as far under them (wb.sight raises both ends by two yards).
  -- (The bank of a pool in the Underbog, 189 -485 54, 2026-12-26 17:10:20: the
  -- healer, on it in a fight, was "left in the air"; only the pool's edge kept
  -- the jump from being made. There the look is stopped; at the two places the
  -- Black Stalker's Levitate left one of ours, 141 -4 52 and 85 -20 45, it is free.)
  if not wb.sight(obs.x, obs.y, obs.z - 1, obs.x, obs.y, obs.z - 1 - FEET) then return nil end
  return floor(obs, obs, obs.x, obs.y)
end

-- A straight walk over an arch goes in under its crown: the map's ground is then
-- over our feet, and under them is nothing down to the storey below. The nearer of
-- the two is ours. (Razorfen Kraul's bridge, 2080 1575, 2026-12-28 04:05:31: feet at
-- 79.6, the bridge at 83.3, the floor at 45.6; the warlock was let down 34 yards and
-- died alone. Stratholme, 3567 -3048, the day before: 131, 135.8 and 85.)
-- `b`: the floor below. True: there is ground over our feet, nearer than that.
local function under_crown(obs, b)
  local up = STEP
  while up < obs.z - b.z do
    local x, y, z = wb.walkable(obs.x, obs.y, obs.z + up, STEP)
    if x and flat({ x = x, y = y }, obs) <= 1 and z > obs.z and z - obs.z < obs.z - b.z then return z end
    up = up + STEP
  end
end

local FLIGHT = 201
local function hovers(obs)
  for _, a in ipairs(wb.auras(obs.guid) or {}) do
    local ok, f = pcall(wb.spell, a.spell)
    if ok and type(f) == "table" then for _, kind in ipairs(f.auras or {}) do if kind == FLIGHT then return true end end end
  end
  return false
end

local FAR = 24    -- yards: wb.step takes 25 at most
local function sink(obs, b, use)
  local s = memory.sinking
  if type(s) ~= "table" or type(s.z) ~= "number" or type(s.tick) ~= "number" or obs.tick < s.tick then s = nil end
  if s and obs.moving and obs.z < s.z then s.z = obs.z return true end   -- on the way down
  local flat_to, drop = flat(obs, b), obs.z - b.z
  local ok, why
  if hovers(obs) then
    local far = math.sqrt(flat_to * flat_to + drop * drop)
    local part = math.min(1, FAR / far)
    ok, why = wb.step(obs.x + (b.x - obs.x) * part, obs.y + (b.y - obs.y) * part, obs.z - drop * part)
  elseif jump.safe(obs, b) then
    -- A jump wants half a yard to the side.
    local to = b
    if flat_to < 0.5 then
      local x, y, z = wb.walkable(b.x + 1, b.y, b.z, FEET)
      to = x and { x = x, y = y, z = z } or b
    end
    ok, why = jump.leap(obs, to)
  else return false end
  if not s then
    use.say(obs, string.format("left in the air at %.0f %.0f %.0f, %.0f yards over the floor: down at once%s", obs.x, obs.y, obs.z, drop,
                               ok and "" or ", refused: " .. tostring(why)))
  end
  memory.sinking = { z = obs.z, tick = obs.tick }
  return ok and true or false
end

function M.told() memory.perched, memory.thrown_from = "thrown", nil end

local function sound(d, obs)
  return type(d) == "table" and d.map == obs.map and type(d.goal) == "table" and type(d.at) == "table" and type(d.ways) == "table" and
         type(d.since) == "number" and obs.tick >= d.since
end

function M.step(obs, use)
  local d = memory.perched
  local was = memory.height
  if look(obs) and (obs.in_combat or d ~= nil) and not (type(d) == "table" and d.jumped) then
    if d == nil then memory.thrown_from = was end   -- the ground under us the tick before
    d = "thrown"
    memory.perched = d
  end
  if d ~= nil and d ~= "thrown" and not sound(d, obs) then d, memory.perched = nil, nil end
  if obs.dead or obs.ghost or not wb.jump or not wb.sight or not wb.walkable or not wb.path_from then memory.perched = nil return false end
  if rawget(wb, "riding") and wb.riding() then return false end
  if d == nil then return false end
  if jump.falling(obs) then return true end

  if d == "thrown" then
    local b = aloft(obs)
    if b then
      local crown = not hovers(obs) and under_crown(obs, b)
      if crown then
        use.say(obs, string.format("ground %.0f yards over our feet at %.0f %.0f %.0f, the floor below %.0f: on an arch, we stand", crown - obs.z, obs.x, obs.y, obs.z, obs.z - b.z))
        memory.perched, memory.thrown_from, memory.sinking = nil, nil, nil
        return false
      end
      -- The walking map has holes in good floor, and wb.sight looks through them:
      -- there we stand, and do not hang. So first: does a way lead from the floor
      -- below back to where we stood before, and if not, from here? (Stratholme,
      -- 3567 -3048 131, 2026-12-27 10:43:00: mage and hunter pressed down 46 yards
      -- through a stair; no way up again, the party stood six minutes.)
      local f = memory.thrown_from
      if type(f) == "table" and f.map == obs.map and type(f.x) == "number" and type(f.y) == "number" and type(f.z) == "number" and not hovers(obs) then
        local up = answer(wb.path_from(b.x, b.y, b.z, f.x, f.y, f.z))
        if up == nil then return true end
        if up == "none" then
          local here = answer(wb.path(f.x, f.y, f.z))
          if here == nil then return true end
          if here == "way" then
            use.say(obs, string.format("no ground on the map at %.0f %.0f %.0f, but a way from here, and none from the floor %.0f yards below: we stand", obs.x, obs.y, obs.z, obs.z - b.z))
            memory.perched, memory.thrown_from, memory.sinking = nil, nil, nil
            return false
          end
        end
      end
      return sink(obs, b, use)
    end
    memory.sinking = nil
    if obs.moving or obs.tick % 4 ~= 0 then return false end
    local to
    for _, u in ipairs(obs.units) do   -- not field.engaged: one that cannot come to us is set aside there, and it is she
      if u.hostile and not u.dead and field.in_fight(u) and type(u.z) == "number" and obs.z - u.z > STEP and (use.hands or wb.sight(u.guid) == false) then to = u break end
    end
    if not to and not obs.in_combat then
      -- The fight is over: down to where we were thrown from, else to the
      -- nearest of the others. Not to any of them: from the Black Stalker's
      -- room no way leads back to the door, over a leap that goes one way.
      local f = memory.thrown_from
      if type(f) == "table" and f.map == obs.map and type(f.z) == "number" and obs.z - f.z > STEP then to = { x = f.x, y = f.y, z = f.z, name = "where we stood" } end
      for _, m in ipairs(to and {} or obs.party) do
        if m.guid ~= obs.guid and m.in_view and type(m.z) == "number" and obs.z - m.z > STEP and (not to or field.gap(m, obs) < field.gap(to, obs)) then to = m end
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
    if flat(d.at, obs) > STEP then memory.perched = "thrown" end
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
