-- A boss that lives under water and cannot leave it (a stop's `lure` in
-- instances.lua). Old Serra'kis, Blackfathom: he swims a round in the flooded
-- passage under Kelris's hall. The others stand dry on a shelf by the water
-- (`shore`); the tank alone swims in (`way`), waits where he comes by, and
-- the moment anything is on it swims back up to `fight`, at the surface
-- beside the shelf, with room to breathe and the healer in sight. From there
-- on it is a fight like any other. What else swims there comes first, by the
-- same road, and is killed there: then in again.
local M = {}

local AT = 3          -- yards: a point of the way reached
local WAIT = 240      -- ticks at the far end for him to come by: his round is 120 yards
local OUT = 600       -- ticks for one swim, there and back
local AIR = 90        -- seconds of breath left: back, whatever happens (the way up is fifteen)
local HURT = 0.5      -- of its health: back, whatever happens
local TRIES = 8       -- swims; what lives on the way costs some
local READY = 720     -- ticks for the others to be ready before a swim
local AGAIN = 8       -- ticks between two orders to swim

local function gap(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 + ((a.z or 0) - (b.z or 0)) ^ 2) end
local function flat(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end

local function state() return type(memory.lure) == "table" and type(memory.lure.stop) == "number" and memory.lure or nil end

-- A member's question: is this the place where we keep dry while the tank is in the water?
function M.dry(here, orders)
  local a = orders and orders.anchor
  if not here or type(a) ~= "table" or type(a.x) ~= "number" or orders.phase ~= "pull" and orders.phase ~= "fight" then return false end
  for _, s in ipairs(here.stops or {}) do
    if s.lure and (flat(a, s.lure.shore) < 3 or flat(a, s.lure.fight) < 3) then return true end
  end
  return false
end

-- Those that swim below are left to the swim: no pull of theirs from the shelf.
function M.below(stop, unit, obs)
  return stop.lure and flat(obs, stop.lure.shore) < 25 and unit and type(unit.z) == "number" and unit.z < stop.lure.shore.z - 1.5 or false
end

-- No swim from here: refused, asked once more from the same place for the
-- same one, and refused again. Rock does not move: a third would say the same.
local function no_way(l) return type(l.refused) == "table" and l.refused.twice == true end

-- He comes by, and does not notice us: called. (Guxdan's five, 2026-12-26 16:18
-- to 16:46, from the recording: he passed the end of the way every 24 seconds
-- at 16 yards; at level 24 he notices one of level 29 at 15. Sixteen swims for
-- nothing. A tank of level 26 he had noticed.) The Taunt's own reach says from
-- how far.
local function call(obs, stop, use)
  local camp = include("camp")
  local id = camp.known("Taunt")
  if not id or (wb.cooldown(id) or 0) > 0 then return end
  local ok, f = pcall(wb.spell, id)
  if not ok or type(f) ~= "table" or type(f.range) ~= "number" then return end
  for _, u in ipairs(obs.units or {}) do
    if u.entry == stop.boss and not u.dead and type(u.x) == "number" and gap(obs, u) <= f.range and wb.sight(obs.x, obs.y, obs.z, u.x, u.y, u.z) and
       camp.press(obs, "Taunt", u.guid) then
      use.say(obs, string.format("%s comes by at %.0f yards and does not notice us: called", stop.name, gap(obs, u)))
      return
    end
  end
end

-- The leader's, at the stop and out of a fight. True while at it; false when
-- he is down or it came to nothing: on to the next stop.
function M.step(obs, here, n, use)
  local stop = here.stops[n]
  local run = type(memory.run) == "table" and memory.run or {}
  if run.down and run.down[stop.boss] then memory.lure = nil return false end
  local l = state()
  -- Come back for him before we leave: a visit of its own, begun anew. (Guxdan's
  -- five, 2026-12-26 14:51:42: the clock of the first visit, 13:56, still ran;
  -- given up on the way to the shelf, "in 8 swims", after four.)
  local again = run.backing == n
  if not l or l.stop ~= n or l.run ~= run.n or (l.again == true) ~= again or type(l.tries) ~= "number" or type(l.since) ~= "number" or obs.tick < l.since then
    l = { stop = n, run = run.n, tries = 0, since = obs.tick, again = again }
    memory.lure = l
  end
  use.wait(obs)
  if l.tries >= TRIES or not rawget(wb, "swim_to") then
    use.say(obs, string.format("%s not brought up in %d swims: going on without it", stop.name, l.tries))
    memory.lure = nil
    return false
  end
  if flat(obs, stop.lure.shore) > 3 then
    use.phase(obs, "walk")
    use.go(obs, stop.lure.shore, "to the shelf")
    -- No clock of its own: one who gets no nearer has "stalled", and that gives
    -- the stop up (party.lua).
    return true
  end
  local why = use.unready(obs, 15, true)
  -- A swim begins on a full breath: while the timer still runs it is not back.
  -- (Guxdan's five, 2026-12-26 16:18 to 16:46: every second swim begun with some
  -- 97 of 180 seconds, and turned back within half a minute.)
  local breath = rawget(wb, "breath")
  local left, full = nil, nil
  if breath then left, full = breath() end
  if not why and type(left) == "number" and type(full) == "number" and left < full then why = "breath" end
  l.asked = type(l.asked) == "number" and obs.tick >= l.asked and l.asked or obs.tick
  if why and obs.tick - l.asked < READY then
    use.wait(obs, why)
    use.phase(obs, "ready")
    if obs.moving then wb.stop() end
    if not use.consume(obs, true) then use.upkeep(obs) end
    return true
  end
  l.tries, l.asked, l.out, l.leg, l.back, l.held, l.pressed, l.refused = l.tries + 1, nil, obs.tick, 1, nil, nil, nil, nil
  use.hold(stop.lure.shore)
  use.phase(obs, "pull")
  use.say(obs, string.format("%s: the tank swims in alone (%d), the others stay on the shelf", stop.name, l.tries))
  return true
end

-- The swim itself, asked before anything else each tick. True while under way.
function M.swim(obs, here, foes, use)
  local l = state()
  if not l or type(l.out) ~= "number" then return false end
  local stop = here and here.stops and here.stops[l.stop]
  local w = stop and stop.lure
  if not w or obs.map ~= here.map or obs.dead or obs.ghost or type(l.leg) ~= "number" or obs.tick < l.out then l.out = nil return false end
  use.wait(obs)
  local breath = rawget(wb, "breath")
  local left = breath and breath()
  if not l.back then
    local why
    if #foes > 0 then why = string.format("%s is on us", foes[1].name or "something")
    elseif type(obs.health) == "number" and (obs.max_health or 0) > 0 and obs.health < obs.max_health * HURT then
      why = string.format("%.0f%% health", 100 * obs.health / obs.max_health)
    elseif type(left) == "number" and left < AIR then why = string.format("%.0f s of breath left", left)
    elseif no_way(l) then why = "no swim from here"
    elseif obs.tick - l.out > OUT / 2 + WAIT then why = "nothing came"
    elseif l.leg > #w.way then
      l.held = type(l.held) == "number" and l.held or obs.tick
      if obs.tick - l.held > WAIT then why = "nothing came by" end
    end
    if why then
      l.refused = nil
      l.back, l.leg, l.pressed = true, math.min(l.leg, #w.way) - 1, nil
      use.say(obs, string.format("%s: back up to the shelf, %.0f yards from it", why, flat(obs, w.fight)))
    end
  end
  local to
  if l.back then
    to = l.leg >= 1 and w.way[l.leg] or w.fight
    if gap(obs, to) < AT then
      if l.leg < 1 then to = nil else l.leg = l.leg - 1 to = l.leg >= 1 and w.way[l.leg] or w.fight end
      l.pressed = nil
    end
    if not to or obs.tick - l.out > OUT + WAIT or no_way(l) then
      -- Up: the fight, or the next swim, is the ordinary way's.
      l.out = nil
      if obs.moving then wb.stop() end
      -- The place we hold is the shelf: nobody steps into the water after it.
      use.hold(w.shore)
      use.phase(obs, #foes > 0 and "fight" or "ready")
      return false
    end
  else
    to = w.way[l.leg]
    if to and gap(obs, to) < AT then l.leg, l.pressed = l.leg + 1, nil to = w.way[l.leg] end
    if not to then
      if obs.moving then wb.stop() end
      call(obs, stop, use)
      return true
    end
  end
  if not obs.moving or type(l.pressed) ~= "number" or obs.tick < l.pressed or obs.tick - l.pressed >= AGAIN * 4 then
    if type(l.pressed) ~= "number" or obs.tick < l.pressed or obs.tick - l.pressed >= AGAIN then
      l.pressed = obs.tick
      local ok, no = wb.swim_to(to.x, to.y, to.z)
      if ok then l.refused = nil
      else
        local r = l.refused
        l.refused = { x = obs.x, y = obs.y, z = obs.z, tx = to.x, ty = to.y, tz = to.z,
                      twice = type(r) == "table" and r.tx == to.x and r.ty == to.y and r.tz == to.z and type(r.x) == "number" and gap(obs, r) < AT }
      end
      if not ok and l.no ~= to then
        l.no = to
        use.say(obs, string.format("swim: not to %.0f %.0f %.0f: %s", to.x, to.y, to.z, tostring(no)))
      end
    end
  end
  return true
end

return M
