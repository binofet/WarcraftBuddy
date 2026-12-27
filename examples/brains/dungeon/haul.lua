-- The tank walks back from a pull with all of it at his heels. Two things for
-- when that walk is long. (The Horde 61s at Watchkeeper Gargolmar, 2026-12-25
-- 16:33:02 to 16:33:10, by the film: fifty yards back to a corner, three on
-- him, 5,300 health gone in eight seconds. The healer stood out of reach and
-- sight for the first half of it and stepped up only when a heal had failed;
-- he himself pressed nothing.)
local M = {}

local CLOSE = 8        -- yards between the tank and what strikes him
local HURT = 0.85      -- of his health: under it the healer comes to where it can reach him
local REACH = 36       -- yards a heal goes, with some to spare
local LOW = 0.4        -- of his health: under it he presses what he keeps
local KEPT = { "Shield Wall", "Last Stand", "Divine Protection", "Barkskin", "Frenzied Regeneration" }

local function share(u) return type(u.health) == "number" and type(u.max_health) == "number" and u.max_health > 0 and u.health / u.max_health or 1 end

-- How many strike him now. A place of his own for the healer's view of him.
local function on_him(foes, guid, x, y)
  local n = 0
  for _, u in ipairs(foes or {}) do
    if not u.dead and type(u.target) == "string" and string.lower(u.target) == string.lower(guid) and type(u.x) == "number" and type(u.y) == "number" and
       (u.x - x) ^ 2 + (u.y - y) ^ 2 <= CLOSE * CLOSE then n = n + 1 end
  end
  return n
end

-- For the healer: is the tank struck on his way back where no heal of ours
-- gets to him? However far off: past 65 yards it was "no walk back to us", a
-- number nobody measured, and a tank with three on him died 69 yards away, 13
-- seconds without a heal, coming from 107 (dg5a, the Slave Pens, 2026-12-26
-- 14:00:54 to 14:01:07).
function M.cut_off(obs, foes, phase, lead)
  if phase ~= "pull" or type(lead) ~= "table" or lead.dead or type(lead.guid) ~= "string" or type(lead.x) ~= "number" or type(lead.y) ~= "number" or
     type(lead.distance) ~= "number" or share(lead) >= HURT then return false end
  if lead.distance <= REACH and not (wb.sight and wb.sight(lead.guid) == false) then return false end
  return on_him(foes, lead.guid, lead.x, lead.y) > 0
end

-- Then up to him, the way party.lua steps up (memory.sight_until), and the
-- step is over the moment a heal can reach him.
function M.step_up(obs, foes, phase, lead, say)
  local h = memory.haul
  if type(h) ~= "table" or type(h.at) ~= "number" or type(h.from) ~= "number" or obs.tick < h.at or obs.tick - h.at > 40 then h = nil end
  if M.cut_off(obs, foes, phase, lead) then
    if not h then
      h = { from = obs.tick }
      say(obs, string.format("the tank struck on his way back, %.0f yards off, out of our heals: stepping up", lead.distance))
    end
    h.at = obs.tick
    memory.sight_until = obs.tick + 4
  elseif h and h.at == obs.tick - 1 then
    memory.sight_until = nil
    if obs.moving then wb.stop() end
  end
  memory.haul = h
end

-- Stepped up a moment ago: we stay where we reach him.
function M.stay(obs, phase)
  local h = memory.haul
  return phase == "pull" and type(h) == "table" and type(h.at) == "number" and obs.tick >= h.at and obs.tick - h.at < 24
end

-- Where the healer waits for a pull: `spot`, where we fight, as long as it
-- reaches the tank from there. Else no farther back than it still reaches and
-- sees him, and on as he comes. (Sevdan's five, Stratholme, 2026-12-27
-- 07:12:42 to 07:12:52: the fight laid 52 yards back, the healer gone ahead to
-- it, 60 yards from the tank and round a corner when seven were on him; it
-- turned back, had no sight of him at 31 yards, and he was dead 6.6 s after
-- the first blow without a heal begun. Of 1,568 pulls of our thirteen fives in
-- the logs to that day the tank died within 20 s in 2 of the 40 fought 45
-- yards back and more, in 2 of the others.)
function M.wait_at(obs, phase, lead, spot)
  if phase ~= "pull" or type(spot) ~= "table" or type(spot.x) ~= "number" or type(lead) ~= "table" or lead.dead or type(lead.guid) ~= "string" or
     type(lead.x) ~= "number" or type(lead.y) ~= "number" or type(lead.distance) ~= "number" then memory.haul_wait = nil return spot end
  local w = memory.haul_wait
  if type(w) ~= "table" or type(w.at) ~= "number" or obs.tick < w.at or obs.tick - w.at > 8 or w.sx ~= spot.x or w.sy ~= spot.y then w = { sx = spot.x, sy = spot.y } end
  w.at, memory.haul_wait = obs.tick, w
  local function reach(p)
    return (p.x - lead.x) ^ 2 + (p.y - lead.y) ^ 2 <= REACH * REACH and
           not (wb.sight and lead.z and p.z and wb.sight(p.x, p.y, p.z, lead.x, lead.y, lead.z) == false)
  end
  if reach(spot) then w.saw = nil return spot end
  if lead.distance <= REACH and not (wb.sight and wb.sight(lead.guid) == false) then
    -- Lost once from a step farther on: from here till he is nearer than then.
    if w.lost and w.saw and lead.distance > w.lost - 4 then
      if obs.moving then wb.stop() end
      return { x = obs.x, y = obs.y, z = obs.z }
    end
    w.lost, w.saw = nil, { x = obs.x, y = obs.y, z = obs.z }
    if lead.distance <= REACH - 4 then return spot end   -- a step of ours, four yards of room
    if obs.moving then wb.stop() end
    return w.saw
  end
  -- Out of reach from every place behind us: after him, till he is in it. (The same
  -- five at another pack of seven, 08:24:28 to 08:24:40: the healer stood at the fighting place already when
  -- the bear set out for them, 32 yards past where the pull began; 55 yards off as
  -- the first blow fell, no heal begun, dead in 6.5 s.)
  if type(w.saw) ~= "table" or not reach(w.saw) then return { x = lead.x, y = lead.y, z = lead.z or obs.z } end
  w.lost = w.lost or math.sqrt((w.saw.x - lead.x) ^ 2 + (w.saw.y - lead.y) ^ 2)
  return w.saw
end

-- For the tank: under four tenths with something on him, what he keeps for the
-- worst, one at a time, five seconds between. It costs no step.
function M.keep_alive(obs, foes, press, known, say)
  if share(obs) >= LOW or type(obs.guid) ~= "string" or on_him(foes, obs.guid, obs.x, obs.y) == 0 then return end
  local last = memory.haul_kept
  if type(last) == "number" and obs.tick >= last and obs.tick - last < 20 then return end
  for _, name in ipairs(KEPT) do
    local id = known(name)
    if id and wb.cooldown(id) == 0 and press(obs, name) then
      memory.haul_kept = obs.tick
      say(obs, string.format("struck on the way back, %.0f%% left: %s", 100 * share(obs), name))
      return
    end
  end
end

-- A volley. (The Alliance 61s in the Blood Furnace, 2026-12-25 17:24:52, by
-- the film: seven Hellfire Imps and a warlock, their fireballs landing
-- together; from 96% to 38% in three seconds, 22% three seconds on, dead with
-- the next one. The tank's own rule presses Shield Wall under 20%, a line he
-- crossed only by dying; Last Stand he has not learned.) So the fall is
-- measured and not only what is left: with three or more on him, a third of
-- his health gone in three seconds and under 60% of it left, one of what he
-- keeps, wherever he stands.
local SPAN = 12        -- ticks: three seconds
local FALL = 0.35      -- of his health, lost in that time
local UNDER = 0.6      -- of his health: above it he has time
local FEW = 3          -- on him: fewer are the healer's work

-- And one still being cast is seen coming. (The Alliance 62s at the same
-- imps, 2026-12-25 20:54:44, by the combat record: all eight round the corner
-- together, six bolts of some 1,000 in two seconds on 4,509 health; Shield
-- Wall pressed at 20%, dead the same second.) Four or more bolts under way at
-- him at once: he presses it before they land. The spell's own numbers say a
-- fifth of what such a creature's bolt does, so they are counted, not summed.
local BOLTS = 4
local function under_way(obs, foes)
  local n = 0
  for _, u in ipairs(foes or {}) do
    if not u.dead and type(u.casting_spell) == "number" and u.casting_spell > 0 and type(u.cast_remaining) == "number" and u.cast_remaining > 0 and
       type(u.target) == "string" and string.lower(u.target) == string.lower(obs.guid) then
      local f = wb.spell(u.casting_spell)
      for i = 1, 3 do if type(f) == "table" and type(f.effects) == "table" and f.effects[i] == 2 then n = n + 1 break end end
    end
  end
  return n
end

-- Seven or more are not pulled while none of it is ready, if it will be within
-- two minutes. (The same eight before Keli'dan, the Alliance 62s, 2026-12-25:
-- Shield Wall as the first bolts flew, 22:04:55, and they were beaten; pulled
-- 23:11:20, four minutes after it was last pressed, and tank and mage were
-- dead in 31 seconds.) Two minutes in all for one pack. True while we wait.
local MANY = 7         -- expected in the pull
local WAIT = 120       -- seconds
-- Before a boss with others about him, however few and however long: the wait ends no
-- later than the cooldown said when it began. (The Alliance 65s at Nexus-Prince
-- Shaffar, 2026-12-26 23:48:09, from the recording: three Beacons' bolts together, some
-- 1,600 each, took 65% of the tank's health in 0.6 seconds; dead 5 seconds after the
-- first. Shield Wall had gone in the fight before, and was 110 seconds from ready.)
function M.await(obs, expect, guid, known, say, boss)
  if expect < MANY and not boss then return false end
  local least
  for _, name in ipairs(KEPT) do
    local id = known(name)
    local left = id and wb.cooldown(id)
    if type(left) == "number" and (not least or left < least.left) then least = { left = left, name = name } end
  end
  if not least or least.left <= 0 then return false end
  local w = memory.wall_wait
  if type(w) ~= "table" or w.guid ~= guid or type(w.at) ~= "number" or obs.tick < w.at then w = nil end
  if w and obs.tick - w.at > (boss and type(w.left) == "number" and w.left + 1 or WAIT) * 4 then return false end
  if not w then
    if least.left > WAIT and not boss then return false end
    memory.wall_wait = { guid = guid, at = obs.tick, left = least.left }
    say(obs, string.format("waiting before a pull of %d%s: %s ready in %.0f s", expect, boss and ", a boss among them" or "", least.name, least.left))
  end
  return true
end

function M.volley(obs, foes, press, known, say)
  local log = memory.volley
  if type(log) ~= "table" then log = {} memory.volley = log end
  local now, most, kept = share(obs), 0, {}
  for _, h in ipairs(log) do
    if type(h) == "table" and type(h.tick) == "number" and type(h.hp) == "number" and h.tick < obs.tick and obs.tick - h.tick <= SPAN then
      kept[#kept + 1] = h
      most = math.max(most, h.hp)
    end
  end
  kept[#kept + 1] = { tick = obs.tick, hp = now }
  memory.volley = kept
  if type(obs.guid) ~= "string" then return false end
  local bolts = under_way(obs, foes)
  if bolts < BOLTS and (now >= UNDER or most - now < FALL) then return false end
  local n = 0
  for _, u in ipairs(foes or {}) do
    if not u.dead and type(u.target) == "string" and string.lower(u.target) == string.lower(obs.guid) then n = n + 1 end
  end
  if n < FEW then return false end
  local last = memory.haul_kept
  if type(last) == "number" and obs.tick >= last and obs.tick - last < 20 then return false end
  for _, name in ipairs(KEPT) do
    local id = known(name)
    if id and wb.cooldown(id) == 0 and press(obs, name) then
      memory.haul_kept = obs.tick
      if bolts >= BOLTS then say(obs, string.format("%d bolts on their way to us at %.0f%%: %s", bolts, 100 * now, name)) return true end
      say(obs, string.format("falling fast, %.0f%% to %.0f%% in three seconds with %d on us: %s", 100 * most, 100 * now, n, name))
      return true
    end
  end
  return false
end

return M
