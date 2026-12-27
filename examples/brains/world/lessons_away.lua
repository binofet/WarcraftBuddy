-- Lessons over the sea: one whose class has no trainer within a trip's reach on this map rides to where one is, learns
-- all it can pay for, and goes home. The 18 hunters and shamans among the Horde's residents live in the Eastern
-- Kingdoms and had never seen a trainer, one of them with 27 gold at level 42 (26 Dec): the nearest is about 9,500 yd off.
--
--   away.step(obs, m, d, start)    -- errands.lua, with no errand on: true while it uses the tick; start: may one begin
--   away.waits(m, d)               -- errands.lua, with one on: that is said, once
--   away.see(obs, m, d)            -- every tick: landed, died, home again
--   away.ended(obs, m, job)        -- a visit to a trainer is over
--
-- m is memory.errands, d what errands.lua lends. While it lasts m.far is a table (resident.lua keeps out of the way for
-- it, company.lua calls nobody who has it), kept over a restart: from, x, y, z (where it set out), to, since (obs.time),
-- there (has landed), home (on the way back), rides, back, deaths, tries. Off unless errands.far_gate says yes.
-- The ride itself is life.lua's (memory.life.ride), as for a mount (mount.lua); so are the two rides and two deaths.
local M = {}
local ride = include("ride")

-- By class, the Horde's: the first of its trainers in Orgrimmar (published creature table), both walked to from the
-- zeppelin's tower by the navigation data, 1,402 and 1,109 yd.
M.PLACES = { [3] = { map = 1, x = 2100.6, y = -4607, z = 59, at = "Orgrimmar" }, [7] = { map = 1, x = 1933.7, y = -4224.9, z = 42.4, at = "Orgrimmar" } }
local HORDE = { [2] = true, [5] = true, [6] = true, [8] = true, [10] = true }
local RIDES, DEATHS, TRIES = 2, 2, 3        -- as mount.lua's trip; three trainers, as errands.lua's quick trips

local function aboard() return wb.riding and wb.riding() end
local function route(obs, place) return ride.allowed() and not ride.resting(obs) and ride.route(obs, place) or nil end
local function board(obs, way)
  memory.life = memory.life or {}
  memory.life.ride = way
  return true
end
local function over(obs, m, d, why, failed)
  local f, life = m.far, memory.life or {}
  wb.log(string.format("lessons away: over after %.0f min: %s", (obs.time - f.since) / 60, why))
  if failed then
    m.trip_failed = obs.tick
    if type(life.ride) == "table" and type(life.ride.to) == "table" and life.ride.to.map == f.to and not aboard() then life.ride, memory.ride = nil, nil end
  end
  m.far = nil
  d.keep(obs, m)
end

-- What keeps one that is switched on (far_lessons.lua) from setting out: each reason said once, and again after a load.
-- Zulgor's first trip stood half an hour with no line to tell why (26 Dec, 23:31).
local told = {}
local function held(why)
  if memory.far_lessons and not told[why] then
    told[why] = true
    wb.log("lessons away: not yet: " .. why)
  end
  return false
end

-- An errand is on: Zulgor was free at 23:41:44, and on a walk of 2,800 yd for food and drink till it was killed there.
function M.waits(m, d) if type(m.far) ~= "table" and d.gated() then held("an errand first") end end

local function begin(obs, m, d)
  local place = HORDE[obs.race] and M.PLACES[obs.class]
  if not d.gated() or obs.tick % 20 ~= 0 then return false end
  if not place then return held("no place known for our class") end
  if place.map == obs.map then return held("on the trainer's own map") end
  if not m.looked then return held("the trainers of this map not looked up yet") end
  local due, why = d.due(obs, m)
  if not due then return held(why or "not due") end
  local by = d.near(obs, m)
  if by then return held(string.format("a trainer on this map, %s", wb.creature_name(by.entry) or by.entry or "?")) end
  local life, quest, mount = memory.life or {}, memory.quest or {}, memory.mount or {}
  for _, k in ipairs({ "ride", "landed", "leave", "leaving", "retreat" }) do if life[k] then return held("life." .. k) end end      -- as mount.lua sets out
  if quest.trip or mount.trip then return held(quest.trip and "quest.trip" or "mount.trip") end
  if aboard() then return held("aboard") end
  if obs.health < 0.8 * math.max(obs.max_health or 1, 1) then return held("health under four fifths") end
  if not d.gate(obs) then return false end                 -- last of all: its yes opens the rides (far_lessons.lua)
  local way = route(obs, place)
  if not way then
    if not (m.far_said and obs.tick >= m.far_said and obs.tick - m.far_said < 7200) then
      m.far_said = obs.tick
      wb.log("lessons away: due, but no ride to " .. place.at .. " from here")
    end
    return false
  end
  m.far = { from = obs.map, x = obs.x, y = obs.y, z = obs.z, to = place.map, since = obs.time, rides = 1, back = 0, deaths = 0, tries = 0 }
  m.trip_level, m.trip_for = obs.level, {}
  d.lacking(obs, m, m.trip_for)
  wb.log(string.format("lessons away: no trainer of ours within reach on this map: to %s by the %s, level %d, money %d", place.at, way.name, obs.level, obs.money))
  d.keep(obs, m)
  return board(obs, way)
end

-- The hearthstone when it is ready and bound on the map we came from; else the ride back; else the stone when it is ready.
local function go_home(obs, m, d)
  local f = m.far
  if f.stone and obs.tick >= f.stone and obs.tick - f.stone < 48 then return true end       -- as long as travel.homing holds
  if wb.home and wb.home() == f.from and d.home(obs, "home from the lessons") then f.stone = obs.tick return true end
  local way = f.back < RIDES and route(obs, { map = f.from, x = f.x, y = f.y, z = f.z })
  if not way then return false end
  f.back = f.back + 1
  wb.log("lessons away: home by the " .. way.name)
  d.keep(obs, m)
  return board(obs, way)
end

function M.step(obs, m, d, start)
  local f = m.far
  if type(f) ~= "table" then return start and begin(obs, m, d) or not start and d.gated() and held("room to be made in the bags first") end
  if (memory.life or {}).ride or aboard() then return false end               -- under way: life.lua
  if not f.there then
    if obs.map ~= f.from then return false end
    local place = M.PLACES[obs.class]
    local way = f.rides < RIDES and place and route(obs, place)
    if not way then over(obs, m, d, "no ride", true) return false end
    f.rides = f.rides + 1
    d.keep(obs, m)
    return board(obs, way)
  end
  if obs.map ~= f.to then return false end
  if not f.home then
    local npc = f.tries < TRIES and d.teacher(obs, m)
    if npc then
      m.job = { entry = npc.entry, since = obs.tick, wanted = { train = "trip" }, name = wb.creature_name(npc.entry),
                trip = { at = obs.tick, level = obs.level, role = m.trip_for } }
      wb.log(string.format("lessons away: to %s, %.0f yd", m.job.name or npc.entry, math.sqrt((npc.x - obs.x) ^ 2 + (npc.y - obs.y) ^ 2)))
      return true
    end
    f.home = true
    wb.log("lessons away: no trainer to be had here: home")
    d.keep(obs, m)
  end
  return go_home(obs, m, d)
end

function M.see(obs, m, d)
  local f = m.far
  if type(f) ~= "table" then return end
  if obs.dead or obs.ghost then
    if not f.dead then f.dead, f.deaths = true, f.deaths + 1 d.keep(obs, m) end
    return
  end
  f.dead = nil
  if obs.map == f.from and f.there then return over(obs, m, d, string.format("home again, %d lessons", f.learned or 0)) end
  if obs.map == f.to then
    -- Not while aboard: as the zeppelin changes maps we stand at -1 -13 for a moment. The trainers nearest that were
    -- Thunder Bluff's, and Zulgor went off to one 5,435 yd away, with Orgrimmar's at 740 (27 Dec, 00:00:18).
    if not f.there and aboard() then return end
    if not f.there then
      f.there, m.looked = true, nil                       -- the trainers of this map are looked up at once
      wb.log("lessons away: landed")
      d.keep(obs, m)
    end
    local life = memory.life
    if life then life.landed, life.landed_said, life.landed_stuck = nil, nil, nil end       -- here first, not to a town
    if f.deaths >= DEATHS and not f.home then
      f.home = true
      wb.log("lessons away: died twice: home")
      d.keep(obs, m)
    end
  elseif not f.there and not aboard() then
    if f.deaths >= DEATHS then over(obs, m, d, "died twice on the way", true)
    elseif obs.time - f.since > d.long / 4 then over(obs, m, d, "forty minutes on the way", true) end
  end
end

function M.ended(obs, m, job)
  local f = m.far
  if type(f) ~= "table" or not (job.trip or job.offered) then return end
  f.tries = f.tries + 1
  f.learned = (f.learned or 0) + (job.learned_n or 0)
  if job.offered then f.home = true end                   -- a trainer has shown his list: what could be paid is learned
end

-- What was kept, its shape looked at (errands.lua, read_training).
function M.kept(t)
  if type(t) ~= "table" then return nil end
  for _, k in ipairs({ "from", "x", "y", "z", "to", "since", "rides", "back", "deaths", "tries" }) do
    if type(t[k]) ~= "number" then return nil end
  end
  t.stone, t.dead = nil, nil
  return t
end

return M
