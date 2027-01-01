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
-- A craft whose teacher is only over there goes the same way (trades.lua: "trade jewelcrafting"): m.far.craft is its skill line.
-- By name and by order only; the first lesson, all else he has that the purse bears, and home. Where no one ride leads there,
-- by two: from the Eastern Kingdoms, where all the Alliance's residents live, to Auberdine and on (m.far.by: the map of the
-- change; every stretch has its own two tries and forty minutes; what goes wrong at the change goes home from there).
-- For that craft's next rank the same way, without an order: once its skill and level allow the rank, our recipes teach no more,
-- nobody on this map teaches it, and the money is there beyond what we save. The price is put by till it is learnt.
-- The ride itself is life.lua's (memory.life.ride), as for a mount (mount.lua); so are the two rides and two deaths.
local M = {}
local ride, travel = include("ride"), include("travel")

-- Every trainer of a class, by side: class_trainers/<side>.lua (tools/class_trainers.py, from the published world data).
local lists = {}
function M.trainers(side, class)
  local key = side .. class
  if not lists[key] then
    lists[key] = {}
    for c, map, x, y, z, entry, top in string.gmatch(include("class_trainers/" .. side), "(%d+) (%d+) (%-?%d+) (%-?%d+) (%-?%d+) (%d+) (%d+)") do
      if tonumber(c) == class then
        table.insert(lists[key], { map = tonumber(map), x = tonumber(x), y = tonumber(y), z = tonumber(z), entry = tonumber(entry), top = tonumber(top) })
      end
    end
  end
  return lists[key]
end
-- Teachers of a craft none of ours on Kalimdor or in the Eastern Kingdoms teaches, by skill line and side; the spot from our
-- own index (tools/services.py), who teaches what from the published creature table.
local AUBERDINE = { map = 1, x = 6544.7, y = 924.3, z = 6.2 }          -- its pier to the Draenei's islands (ride.lua); 160 yd from the other
-- ranks: by the skill's ceiling now, what the next asks for (trainer 113 of the published trainer_spell, list prices). Each asks
-- for a skill 25 under the ceiling; without that one would sail for a single point more.
M.CRAFT_TEACHERS = { [755] = { alliance = { entry = 19778, map = 530, x = -3781.6, y = -11541.8, z = -134.7, by = AUBERDINE,      -- Farii, the Exodar
  ranks = { [75] = { level = 10, cost = 500 }, [150] = { level = 20, cost = 5000 }, [225] = { level = 35, cost = 50000 } } } } }
local UNDER = 25
local FARES = 420             -- two flights to the pier: what Wyndan paid from Lakeshire (27 Dec)
function M.price(m)
  local f = type(m.far) == "table" and m.far
  return f and not f.home and type(f.price) == "number" and f.price or 0
end
local RIDES, DEATHS, TRIES = 2, 2, 3        -- as mount.lua's trip; three trainers, as errands.lua's quick trips

local function aboard() return wb.riding and wb.riding() end
local function route(obs, place) return ride.allowed() and not ride.resting(obs) and ride.route(obs, place) or nil end
local function apart(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end
-- The trainer the least walking leads to, to the pier and from it, and the ride there; only: on that map. Of those who
-- teach up to our level, may be gone to (d.open: no lift, no ground over us, not the enemy's) and stand within a trip of the
-- pier: the same is asked of them once we are there. Third: whether one on this map, on our side of it, is no further.
local function choose(obs, d, only)
  local best, by, least, own
  for _, p in ipairs(M.trainers(d.side(obs), obs.class)) do
    if p.top >= obs.level and d.open(obs, p) then
      if p.map == obs.map then
        if not ride.other_land(obs, p) then own = math.min(own or math.huge, apart(obs, p)) end
      elseif not only or p.map == only then
        local way = route(obs, p)
        local walk = way and apart(p, way.to) <= d.far and apart(obs, way.from) + apart(p, way.to)
        if walk and (not least or walk < least) then best, by, least = p, way, walk end
      end
    end
  end
  return best, by, least ~= nil and own ~= nil and own <= least
end
-- One ride to p, or the first of two that change at p.by. A dock beyond the Burning Steppes serves too when a flight we know
-- leads there, or the Deeprun tunnel with its door no further than a trip: travel.to takes either by itself. On 27 Dec 60 of the
-- 63 Alliance residents out in the world stood north of there, and the boat to Auberdine leaves from Stormwind.
local function leg(obs, d, p)
  local function sail(at) return ride.route(at, p) or p.home and ride.route(at, p.map) or nil end      -- (home: any dock of that map)
  local way = sail(obs)
  if way or not p.by or p.by.map == obs.map then return way end
  local function first(at)
    local w = ride.route(at, p.by)
    return w and apart(w.to, p.by) <= d.far and sail(w.to) and w or nil
  end
  way = first(obs)
  if way then return way end
  for _, e in pairs(travel.tunnel_ends) do
    local into = travel.by_tunnel(obs, e.door)
    local w = into and first(e.door)
    if w and (travel.by_air(obs, w.from) or apart(obs, travel.tunnel_ends[into].door) <= d.far and travel.flies(obs, w.from)) then return w end
  end
end
-- The ride to a craft's teacher. No new home over there (hand_in: life.lua), or the stone would not bring us back.
local function craft_way(obs, d, line)
  local p = (M.CRAFT_TEACHERS[line] or {})[d.side(obs)]
  if not p or p.map == obs.map then return nil end         -- nobody to sail for, or here already: trades.lua walks
  if ride.side == nil then ride.side = d.side(obs) end
  return not ride.resting(obs) and leg(obs, d, p) or nil, p
end
local function board(obs, way, craft)
  if craft then way.hand_in = true end
  memory.life = memory.life or {}
  memory.life.ride = way
  return true
end
local function over(obs, m, d, why, failed)
  local f, life = m.far, memory.life or {}
  wb.log(string.format("lessons away: over after %.0f min: %s", (obs.time - f.since) / 60, why))
  if failed then
    m.trip_failed = obs.tick
    if type(life.ride) == "table" and type(life.ride.to) == "table" and (life.ride.to.map == f.to or life.ride.to.map == f.by) and not aboard() then life.ride, memory.ride = nil, nil end
  end
  m.far = nil
  d.keep(obs, m)
end

-- It cannot go on: over, where we set out; from the change home, as after a lesson.
local function give_up(obs, m, d, why)
  local f = m.far
  if not f.by or obs.map ~= f.by then return over(obs, m, d, why, true) end
  f.home, f.there, f.changed = true, true, "back"
  m.trip_failed = obs.tick
  if not aboard() then (memory.life or {}).ride, memory.ride = nil, nil end
  wb.log("lessons away: " .. why .. ", half way: home")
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

-- What else is on, or nil.
local function taken(obs)
  local life, quest, mount = memory.life or {}, memory.quest or {}, memory.mount or {}
  for _, k in ipairs({ "ride", "landed", "leave", "leaving", "retreat" }) do if life[k] then return "life." .. k end end      -- as mount.lua sets out
  if quest.trip or mount.trip then return quest.trip and "quest.trip" or "mount.trip" end
  if aboard() then return "aboard" end
  if obs.health < 0.8 * math.max(obs.max_health or 1, 1) then return "health under four fifths" end
end

-- The craft whose next rank only a teacher over the sea has: its line, the rank and the ceiling now; third, what it waits for.
local function next_rank(obs, d)
  local own = d.onward and d.onward(obs)
  local p = own and (M.CRAFT_TEACHERS[own.line] or {})[d.side(obs)]
  -- The one recipe a prize ordered of us waits for: no rank to be paid, only the way.
  if p and p.map ~= obs.map and own.lesson then
    return own.line, { lesson = own.lesson }, not d.affords(obs, FARES) and "too little money for the way to the lesson" or nil
  end
  local r = p and p.map ~= obs.map and p.ranks and p.ranks[own.max]
  if not r or own.value < own.max - UNDER or obs.level < r.level then return nil end
  return own.line, { cost = r.cost, max = own.max }, not d.affords(obs, r.cost + FARES) and "too little money for the next rank" or nil
end

-- A craft's first lesson: ordered by name, so every reason is said, once. Then its next ranks.
local said = {}
local function for_craft(obs, m, d)
  if not d.craft then return false end
  local line, why = d.craft(obs)
  local rank
  if not line and not why then line, rank, why = next_rank(obs, d) end
  local teacher = line and (M.CRAFT_TEACHERS[line] or {})[d.side(obs)]
  if line and not (teacher and teacher.map ~= obs.map) or not line and not why then return false end
  local failed = m.trip_failed and obs.tick >= m.trip_failed and obs.tick - m.trip_failed < d.again
  local free, busy = d.free(obs)
  why = why or failed and "a trip failed within the hour" or not free and (busy or "not free for a long way") or taken(obs)
  local way, p
  if not why then
    way, p = craft_way(obs, d, line)
    why = not way and "no ride to a teacher from here"
  end
  if rank and not why and not d.nobody(obs, line) then return false end      -- one on this map: trades.lua walks
  if why then
    if not said[why] then said[why] = true wb.log("lessons away: the craft waits: " .. why) end
    return false
  end
  m.far = { from = obs.map, x = obs.x, y = obs.y, z = obs.z, to = p.map, since = obs.time, rides = 1, back = 0, deaths = 0, tries = 0, craft = line,
            price = rank and rank.cost, max = rank and rank.max, lesson = rank and rank.lesson,
            by = way.to.map ~= p.map and way.to.map or nil }
  wb.log(string.format("lessons away: for a craft%s to %s by the %s%s, level %d, money %d", rank and (rank.lesson and ", a prize's recipe," or "'s next rank") or "", wb.creature_name(p.entry) or p.entry, way.name, m.far.by and " and another" or "", obs.level, obs.money))
  d.keep(obs, m)
  return board(obs, way, true)
end

local function begin(obs, m, d)
  if obs.tick % 20 ~= 0 then return false end
  if for_craft(obs, m, d) then return true end
  if not d.gated() then return false end
  if not m.looked then return held("the trainers of this map not looked up yet") end
  local due, why = d.due(obs, m)
  if not due then return held(why or "not due") end
  local by = d.near(obs, m)
  if by then return held(string.format("a trainer on this map, %s", wb.creature_name(by.entry) or by.entry or "?")) end
  local on = taken(obs)
  if on then return held(on) end
  if not d.gate(obs) then return false end                 -- last of all: its yes opens the rides (far_lessons.lua)
  local place, way, nearer = choose(obs, d)
  if nearer then return held("a trainer on this map is no further than one over the sea") end
  if not way then
    if not (m.far_said and obs.tick >= m.far_said and obs.tick - m.far_said < 7200) then
      m.far_said = obs.tick
      wb.log("lessons away: due, but no ride to a trainer of ours from here")
    end
    return false
  end
  m.far = { from = obs.map, x = obs.x, y = obs.y, z = obs.z, to = place.map, since = obs.time, rides = 1, back = 0, deaths = 0, tries = 0 }
  m.trip_level, m.trip_for = obs.level, {}
  d.lacking(obs, m, m.trip_for)
  wb.log(string.format("lessons away: no trainer of ours within reach on this map: to %s by the %s, level %d, money %d", wb.creature_name(place.entry) or place.entry, way.name, obs.level, obs.money))
  d.keep(obs, m)
  return board(obs, way)
end

-- The hearthstone when it is ready and bound on the map we came from; else the ride back; else the stone when it is ready.
local function go_home(obs, m, d)
  local f = m.far
  if f.stone and obs.tick >= f.stone and obs.tick - f.stone < 48 then return true end       -- as long as travel.homing holds
  if wb.home and wb.home() == f.from and d.home(obs, "home from the lessons") then f.stone = obs.tick return true end
  local way
  if f.back < RIDES and not f.by then way = route(obs, { map = f.from, x = f.x, y = f.y, z = f.z })
  elseif f.back < RIDES and ride.allowed() and not ride.resting(obs) then
    way = leg(obs, d, { map = f.from, x = f.x, y = f.y, z = f.z, home = true, by = AUBERDINE })
  end
  if not way then return false end
  f.back = f.back + 1
  wb.log("lessons away: home by the " .. way.name)
  d.keep(obs, m)
  return board(obs, way, f.craft)
end

function M.step(obs, m, d, start)
  local f = m.far
  if type(f) ~= "table" then return start and begin(obs, m, d) or not start and d.gated() and held("room to be made in the bags first") end
  if (memory.life or {}).ride or aboard() then return false end               -- under way: life.lua
  if not f.there then
    if obs.map ~= f.from and obs.map ~= f.by then return false end
    local _, way
    if f.craft then way = craft_way(obs, d, f.craft) else _, way = choose(obs, d, f.to) end
    if f.rides >= RIDES then way = nil end
    if not way then give_up(obs, m, d, "no ride") return false end
    f.rides = f.rides + 1
    d.keep(obs, m)
    return board(obs, way, f.craft)
  end
  if obs.map ~= f.to and not (f.home and f.by and obs.map == f.by) then return false end
  if not f.home and f.craft then
    local p = (M.CRAFT_TEACHERS[f.craft] or {})[d.side(obs)]
    local how = p and d.visit(obs, f.craft, p, f.tries < TRIES, f.max, f.tries == 0, f.lesson)
    if how == "busy" then return false end                -- trades.lua's way: errands.lua goes on with it
    if how == "going" then f.tries = f.tries + 1 d.keep(obs, m) return true end
    f.home, f.learned = true, how == "learnt" and 1 or 0
    if how ~= "learnt" then m.trip_failed = obs.tick end    -- not again within the hour
    local what = f.lesson and "the recipe" or f.max and "the next rank" or "the craft"
    wb.log("lessons away: " .. what .. (how == "learnt" and " is learnt: home" or " was not to be had: home"))
    d.keep(obs, m)
  end
  if not f.home then
    local npc = f.tries < TRIES and d.teacher(obs, m)
    if npc then
      m.job = { entry = npc.entry, since = obs.tick, wanted = { train = "trip" }, name = wb.creature_name(npc.entry),
                trip = { at = obs.tick, level = obs.level, role = m.trip_for, flew = true } }
      -- (flew: set down here by the ship, so what can be walked in the trip's time is worth it. Valgor, landed at Menethil,
      -- dropped the trainer in Ironforge for "7645 yards on foot" and walked past him to Stormwind, 27 Dec.)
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
  if f.by and obs.map == f.by and not aboard() and f.changed ~= (f.home and "back" or "out") then
    f.changed, f.rides, f.back, f.leg = f.home and "back" or "out", 0, 0, obs.time
    wb.log("lessons away: half way, on by the next ride")
    d.keep(obs, m)
  end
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
    if f.deaths >= DEATHS then give_up(obs, m, d, "died twice on the way")
    elseif obs.time - (f.leg or f.since) > d.long / 4 then give_up(obs, m, d, "forty minutes on the way") end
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
  if t.craft ~= nil and not M.CRAFT_TEACHERS[t.craft] then return nil end
  if t.by ~= nil and type(t.by) ~= "number" or t.leg ~= nil and type(t.leg) ~= "number" then return nil end
  if type(t.price) ~= "number" then t.price = nil end
  if type(t.max) ~= "number" then t.max = nil end
  if type(t.lesson) ~= "number" then t.lesson = nil end
  t.stone, t.dead = nil, nil
  return t
end

return M
