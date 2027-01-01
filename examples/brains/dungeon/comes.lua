-- A boss who comes to us once his waves are dead (a stop with `comes`): the
-- place is held between them, the healer and the casters drink, and nobody goes
-- to seek him. Only when nothing at all has come for a while is he sought as any
-- other. (Rend Blackhand, the upper Spire: without this "waiting: no Warchief
-- Rend Blackhand" and, 22 seconds later, "seeking: 7 places", Vendan's five,
-- 2026-12-27 23:17:39.)
local M = {}

-- The longest quiet of that fight was 60 seconds, the last wave's end to Gyth
-- upon us (23:22:42 to 23:23:42, the leader's log); twice that.
local QUIET = 480   -- ticks

function M.hold(obs, stop, run, say)
  if type(run) ~= "table" or type(run.down) == "table" and run.down[stop.boss] then return false end
  local h = run.comes
  if type(h) ~= "table" or h.boss ~= stop.boss or type(h.since) ~= "number" or type(h.last) ~= "number" or obs.tick < h.last then
    h = { boss = stop.boss, since = obs.tick, last = obs.tick }
    run.comes = h
    say(obs, string.format("%s comes to us after his waves: we hold here", stop.name or tostring(stop.boss)))
  end
  -- Not asked for two seconds: a fight, or the rest after it. The quiet begins anew.
  if obs.tick - h.last > 8 then h.since, h.over = obs.tick, nil end
  h.last = obs.tick
  if h.over then return false end
  if obs.tick - h.since < QUIET then return true end
  h.over = true
  say(obs, string.format("nothing has come for two minutes: %s is sought", stop.name or tostring(stop.boss)))
  return false
end

-- The place held, while he is still to come and we are about it: each wave is fought there and rested from there.
-- A wave's casters hang back, the tank goes to them, and ends the first one 34 to 43 yards nearer the way they come
-- by (28 December 2026: Paxdan, Sevdan, Vendan, Hoxdan, Maldan). The next was then fought where he stood: Paxdan's
-- fighting places 150, 185 and on to 213 -415, among the eggs of the hall beside it, 23 on them at once, all five
-- dead at 12:07:48; Sevdan's 150, 187, 205, dead at 07:58:59. Going back to rest hung on three others in view: Maldan's
-- had them after most waves, fought at 149 to 159 and lost nobody.
-- Farther than sixty yards we are somewhere else (party.lua, settle): beaten and on our way in again.
local NEAR, ABOUT = 9, 60   -- yards; within nine of it the leader holds (party.lua)
local function gap(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end
function M.place(obs, stop, run)
  if type(stop) ~= "table" or not stop.comes or type(run) ~= "table" or type(run.down) == "table" and run.down[stop.boss] then return nil end
  local h = run.comes
  if type(h) ~= "table" or h.boss ~= stop.boss or h.over or gap(obs, stop) > ABOUT or math.abs((stop.z or obs.z) - obs.z) >= 12 then return nil end
  return { x = stop.x, y = stop.y, z = stop.z }
end

-- Where one of the place fights beside us while his waves come (the stop's `by`), the place held is where that one stands,
-- and it goes with them. (Zul'Farrak's stair, Ragdan's five, 30 December 2026, 01:53 to 01:58: we held at the cages, 1887
-- 1290, the captives met the trolls by 1886 1268, twenty yards below. We went back up after each wave, 39 and 46 seconds of
-- rest and as many waiting for a troop to go by, and they fought on alone: none of them was there at the end, no boss came,
-- and nobody blew the door.)
-- Called for the leader each tick; the row's stop itself is moved, its own place kept in `home`, ours in the run.
function M.stand(obs, stop, run, with, say)
  if type(stop) ~= "table" or type(run) ~= "table" then return end
  if type(with) == "table" then
    if type(run.beside) ~= "table" then run.beside = {} end
    for _, u in ipairs(obs.units or {}) do
      if with[u.entry] and not u.hostile and u.guid then
        local dead = u.dead or (u.health or 0) <= 0
        if dead and run.beside[u.guid] == "up" then
          say(obs, string.format("%s has fallen beside us, at %.0f %.0f", u.name or tostring(u.entry), u.x or 0, u.y or 0))
        end
        run.beside[u.guid] = dead and "dead" or "up"
      end
    end
  end
  if not stop.by then return end
  stop.home = stop.home or { x = stop.x, y = stop.y, z = stop.z }
  local s = run.stand
  if type(s) ~= "table" or s.by ~= stop.by then s = { by = stop.by } run.stand = s end
  for _, u in ipairs(obs.units or {}) do
    if u.entry == stop.by and not u.hostile and not u.dead and (u.health or 0) > 0 and type(u.x) == "number" and type(u.z) == "number" then
      s.from = type(s.from) == "table" and s.from or { x = u.x, y = u.y }   -- his cage: he is followed once he is out of it
      if gap(u, s.from) > NEAR and gap(u, type(s.at) == "table" and s.at or stop.home) > NEAR then
        s.at = { x = u.x, y = u.y, z = u.z }
        say(obs, string.format("%s stands at %.0f %.0f: we hold beside him", u.name or tostring(u.entry), u.x, u.y))
      end
    end
  end
  local at = type(s.at) == "table" and type(s.at.x) == "number" and s.at or stop.home
  stop.x, stop.y, stop.z = at.x, at.y, at.z
end

-- That place, when `at` is not at it already.
function M.off(obs, stop, run, at)
  local place = M.place(obs, stop, run)
  return place and (type(at) ~= "table" or type(at.x) ~= "number" or gap(at, place) > NEAR) and place or nil
end

return M
