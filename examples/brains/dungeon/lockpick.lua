-- A rogue practises Lockpicking on locked boxes that stand in the world.
--
--   brain = lua:examples/brains/dungeon/lockpick.lua
--   wb ctl <name> brain input "boxes 20"   pick twenty times, then stop
--   wb ctl <name> brain input "boxes on"   until the boxes of this place give no more points
--   wb ctl <name> brain input hold         stand; so it begins, too
--   wb ctl <name> brain input report       the numbers so far
--
-- Every opening is one line in the log, for the length of the whole road from
-- 1 to 280 (Scholomance's front door):
--   PICK 7 Practice Lockbox need=1 skill=6->7 press=launched reason=- loot=done took=5.3 wait=1.8
-- took: from the press to the end of the loot; wait: from the end of the last
-- one to this press, with the walk and the box's return in it.
--
-- The rules come from the server's published source (EffectOpenLock,
-- UpdateGatherSkill): below what the lock needs it is refused, from 100 above
-- it gives nothing more, and an object gives one chance until it comes back.
--
-- It works the place whose box is nearest when it is told, and walks from box
-- to box as they come back. Between places it does not travel: it says where the
-- next one is, and "PICK better" when another gives more points an hour.
--
-- Attacked, by a creature or by a player, it fights whoever is on it, and goes
-- back to the boxes after, when it is whole again. Dead, it lies still and says so: whoever sent it
-- decides (wb ctl <name> release).
memory = memory or {}      -- the client starts a policy without it; it survives a reload
local combat = include("combat")
local camp = include("camp")   -- food between fights; this file lies beside it because camp.lua asks for its neighbours

local PICK_LOCK, LOCKPICKING, LOCK_TYPE = 1804, 633, 1   -- the spell, the skill line, LockType.dbc
local GREY = 100                                         -- from this far above the need a lock gives nothing (UpdateGatherSkill)
local TRY_AGAIN = 132                                    -- the server's "try again": a hand not yet sure slips, less often with each point (Spell::CheckCast)
local REACH = 4                                          -- yards, as dungeon/camp.lua picks its locks
-- Where boxes stand: x, y, z, what the lock needs, seconds until it is back
-- (AzerothCore, gameobject.sql, and the client's Lock.dbc; read 26 Dec 2026).
-- Each can be walked to from the one before it (wb route, the same day). Left
-- out: two in Searing Gorge and one in Azshara with no way or 3,000 yards to
-- them, those under water (Swamp of Sorrows, most of Azshara), and Tyr's Hand,
-- where elites stand around every box.
local PLACES = {
  { name = "Redridge", map = 0,
    { -9231.58, -2698.62, 89.09, 1, 5 }, { -9227.89, -2696.93, 89.09, 1, 5 }, { -9225.42, -2694.12, 89.09, 1, 5 },
    { -9233.62, -2701.74, 89.09, 1, 7200 }, { -9232.72, -2705.10, 89.09, 1, 7200 } },
  { name = "Durnholde", map = 0,   -- 20 to 22, by creature_template.sql
    { -584.3, -1474.2, 53.3, 70, 900 }, { -580.4, -1460.7, 52.4, 70, 900 }, { -549.9, -1460.3, 52.7, 70, 900 },
    { -545.4, -1413.1, 53.5, 70, 900 }, { -541.1, -1515.6, 53.3, 70, 900 }, { -507.9, -1585.0, 52.8, 70, 900 },
    { -489.8, -1554.2, 53.2, 70, 900 }, { -475.5, -1576.4, 53.7, 70, 900 }, { -535.3, -1338.8, 64.8, 110, 900 },
    { -529.0, -1438.8, 65.8, 110, 900 }, { -464.6, -1510.6, 89.6, 110, 900 }, { -452.4, -1591.4, 64.9, 110, 900 },
    { -434.0, -1425.3, 99.7, 110, 900 }, { -432.8, -1412.5, 98.9, 110, 900 } },
  { name = "Angor Fortress", map = 0,   -- 38 to 40, four elites of 40 and one of 42
    { -6403.8, -3127.6, 302.5, 150, 900 }, { -6386.6, -3110.1, 310.8, 150, 900 }, { -6382.8, -3168.6, 301.1, 150, 900 },
    { -6375.3, -3106.6, 310.8, 150, 900 }, { -6353.9, -3086.6, 310.8, 150, 900 }, { -6323.4, -3108.5, 310.8, 150, 900 },
    { -6365.1, -3094.3, 293.1, 175, 7200 }, { -6360.7, -3131.6, 283.9, 175, 7200 }, { -6355.1, -3092.1, 293.1, 175, 7200 },
    { -6344.0, -3100.8, 293.1, 175, 7200 } },
  { name = "Searing Gorge", map = 0,   -- 45 to 48, one elite of 50
    { -6856.1, -1180.4, 185.2, 200, 600 }, { -6782.2, -1170.7, 190.9, 200, 600 }, { -6667.9, -1224.4, 179.8, 200, 600 },
    { -6563.6, -1231.7, 186.1, 200, 600 }, { -6538.5, -1266.4, 180.9, 200, 600 }, { -6463.4, -1194.6, 182.0, 200, 600 },
    { -6752.1, -1368.3, 194.7, 225, 7200 }, { -6563.6, -1280.3, 208.7, 225, 7200 }, { -6559.4, -1303.2, 208.7, 225, 7200 },
    { -6521.5, -1343.8, 208.7, 225, 7200 }, { -6482.2, -1369.1, 212.1, 225, 7200 } },
  { name = "Azshara", map = 1,   -- 50 to 55
    { 3193.5, -5806.1, 3.6, 225, 180 }, { 3709.0, -6072.4, 1.4, 225, 180 }, { 3907.0, -5632.1, 23.7, 225, 180 },
    { 3932.8, -5789.9, 15.6, 225, 180 } },
}
-- A point's chance by how far the skill is above the need: the server's
-- defaults. Measured at Redridge, 26 Dec 2026: 100, 71 and 29 in a hundred.
local function chance(skill, need)
  local over = skill - need
  return (over < 0 or over >= GREY) and 0 or over < 25 and 1 or over < 50 and 0.75 or 0.25
end
-- Points an hour if every box is taken the moment it is back, by the table: to compare places, not to foretell.
local function worth(place, skill)
  local sum = 0
  for _, b in ipairs(place) do sum = sum + chance(skill, b[4]) * 3600 / b[5] end
  return sum
end
local function best(skill)
  local one, most
  for _, p in ipairs(PLACES) do
    local w = worth(p, skill)
    if w > 0 and (not most or w > most) then one, most = p, w end
  end
  return one, most
end
local function apart(a, x, y, z) return math.sqrt((a.x - x) ^ 2 + (a.y - y) ^ 2 + (a.z - z) ^ 2) end
local A_TICK = 7 / 4   -- yards run in one tick: 7 a second, four ticks a second

local function skill()
  for _, s in ipairs(wb.skills and wb.skills() or {}) do
    if s.id == LOCKPICKING then return s.value or 0, s.max or 0 end
  end
  return 0, 0
end

-- What the lock of this object asks of Lockpicking; nil when picking does not open it.
local function need_of(entry)
  local lock = wb.lock and wb.lock(entry)
  for _, w in ipairs(type(lock) == "table" and lock.ways or {}) do
    if w.lock_type == LOCK_TYPE then return w.skill or 0 end
  end
end

local function store()
  if type(memory.pick) ~= "table" then memory.pick = { n = 0, points = 0, fights = 0 } end
  local s = memory.pick
  s.back, s.shut = s.back or {}, s.shut or {}   -- a memory from before the tour has neither
  return memory.pick
end

local function report(s)
  local v, m = skill()
  wb.log(string.format("PICK sum: %d openings, %d points, %d fights, Lockpicking %d of %d", s.n, s.points, s.fights, v, m))
end

local function halt(s, why)
  s.want = nil
  wb.log("PICK stop: " .. why)
  report(s)
end

-- Whoever is on us, once we are in a fight: the nearest first, a creature or a player.
local function attacker(obs)
  if not obs.in_combat then return end
  local best
  for _, u in ipairs(obs.units or {}) do
    if u.targeting_me and not u.dead and (u.hostile or u.is_player) and not u.in_party and (not best or u.distance < best.distance) then best = u end
  end
  return best
end

-- The press under way and what became of it. True while it is not over.
local function working(obs, s)
  local p = s.pending
  if not p then return false end
  local press
  for _, q in ipairs(obs.presses or {}) do if q.id == p.id then press = q end end
  -- A press that failed opens nothing, though the client goes on waiting for loot (10 s a slip, 26 Dec 2026).
  local loot = not (press and press.stage == "failed") and obs.loot and obs.loot.guid == p.guid and obs.loot.id ~= p.loot and obs.loot or nil
  if obs.casting_spell or press and (press.stage == "sent" or press.stage == "started") or loot and (loot.stage == "opening" or loot.stage == "taking") then
    p.over = nil
    return true
  end
  -- The point arrives in a message of its own: one tick more before the skill is read.
  if not p.over then p.over = obs.tick return true end
  if obs.tick == p.over then return true end
  local v = skill()
  s.n, s.points = s.n + 1, s.points + math.max(0, v - p.skill)
  wb.log(string.format("PICK %d %s need=%d skill=%d->%d press=%s reason=%s loot=%s took=%.1f wait=%s", s.n, p.name, p.need, p.skill, v,
    press and press.stage or "gone", press and press.stage == "failed" and (press.reason == TRY_AGAIN and "slipped" or string.format("%s %s", tostring(press.reason), press.reason_name or "")) or "-",
    loot and loot.stage or "none", obs.time - p.time, p.wait and string.format("%.1f", p.wait) or "-"))
  -- Opened: it is back after its time. Refused or slipped: it stands there still.
  if p.spot and not (press and press.stage == "failed") then s.back[p.spot] = obs.time + p.respawn end
  s.pending, s.ended = nil, obs.time
  if s.want ~= "on" and s.want then
    s.want = s.want - 1
    if s.want <= 0 then halt(s, "as many as asked for") end
  end
  return true
end

-- To this box. False once there is no way: refused, or the walk ended no nearer than it began.
local function walk(obs, s, key, b)
  local far, went = apart(obs, b[1], b[2], b[3]), s.went
  if went and went.key ~= key then went = nil end
  if obs.moving then
    if went then went.begun = true return true end
    wb.stop()
    return true
  end
  if went and went.begun and far > went.far - A_TICK then return false, string.format("the walk ended %.0f yd short", far) end
  local ok, why = wb.move_to(b[1], b[2], b[3])
  if not ok then return false, tostring(why) end
  s.went = { key = key, far = went and not went.begun and went.far or far }
  return true
end

-- What stands at this box's place: an object in view there, and whether it is ours to open now.
-- The list is rounded to a tenth of a yard, and at Redridge they stand four apart: within one yard it is this one.
local function there(obs, b, v)
  for _, o in ipairs(obs.objects or {}) do
    if o.x and apart(o, b[1], b[2], b[3]) <= 1 then
      local n = need_of(o.entry)
      if n and o.ready and v >= n and v < n + GREY then return o, n end
    end
  end
end


function on_input(text)
  local s = store()
  local n = string.match(text or "", "^boxes (%w+)$")
  if n == "on" or tonumber(n) then
    s.want, s.ended, s.waiting = n == "on" and "on" or tonumber(n), nil, nil
    s.place, s.shut, s.went, s.better = nil, {}, nil, nil
    wb.log("PICK start: " .. n)
    report(s)
  elseif text == "hold" then
    halt(s, "told to hold")
    wb.stop()
  elseif text == "report" then
    report(s)
  end
end

function decide(obs)
  local s = store()
  if obs.dead or obs.ghost then
    if not s.dead then
      s.dead, s.pending = true, nil
      wb.log(string.format("PICK DEAD at %.0f %.0f %.0f, map %d: lying still until told", obs.x, obs.y, obs.z, obs.map))
    end
    return
  end
  s.dead = nil
  local foe = attacker(obs)
  if foe then
    if s.foe ~= foe.guid then
      s.foe, s.fights = foe.guid, s.fights + 1
      wb.log(string.format("PICK attacked by %s %s, level %s, at %d%% health", foe.is_player and "the player" or "a creature", foe.name or tostring(foe.entry), tostring(foe.level), math.floor(100 * obs.health / math.max(1, obs.max_health))))
    end
    s.pending, s.went = nil, nil
    combat.fight(obs, foe)
    return
  end
  if s.foe and not obs.in_combat then
    s.foe, s.hurt = nil, obs.time
    wb.log(string.format("PICK fight over at %d%% health", math.floor(100 * obs.health / math.max(1, obs.max_health))))
  end
  if obs.in_combat or working(obs, s) or not s.want then return end

  local v, max = skill()
  if v == 0 then return halt(s, "no Lockpicking") end
  if v >= max then return halt(s, "at the most our level allows") end

  -- After a fight: whole again first. Food if we carry any, else we stand.
  if s.hurt then
    if obs.health < obs.max_health then
      if not camp.consume(obs, true) and obs.moving then wb.stop() end
      return
    end
    wb.log(string.format("PICK whole again after %.0f s", obs.time - s.hurt))
    s.hurt = nil
  end

  local place, next_one, most = nil, best(v)
  for _, p in ipairs(PLACES) do if p.name == s.place then place = p end end
  if not place then   -- told just now: the place with the nearest box, whether it teaches us or not; no other is walked to
    local near
    for _, p in ipairs(PLACES) do
      if p.map == obs.map then
        for _, b in ipairs(p) do
          local d = apart(obs, b[1], b[2], b[3])
          if not near or d < near then place, near = p, d end
        end
      end
    end
    if place then
      s.place = place.name
      wb.log(string.format("PICK place: %s, the nearest box %.0f yd away", place.name, near))
    end
  end
  if not place or place.map ~= obs.map or worth(place, v) == 0 then
    return halt(s, string.format("%s gives no points at %d%s", place and place.map == obs.map and place.name or "this map", v,
      next_one and string.format("; best now %s, map %d, %.0f %.0f %.0f", next_one.name, next_one.map, next_one[1][1], next_one[1][2], next_one[1][3]) or ""))
  end
  if next_one ~= place and s.better ~= next_one.name then
    s.better = next_one.name
    wb.log(string.format("PICK better: at %d %s gives %.0f points an hour by the table, %s %.0f", v, next_one.name, most, place.name, worth(place, v)))
  end

  -- The nearest box that stands there or is due; none, the one due first, and we wait beside it.
  local goal, key, dist, soon, soon_key
  for i, b in ipairs(place) do
    local k = place.name .. i
    if chance(v, b[4]) > 0 and not s.shut[k] then
      if there(obs, b, v) then s.back[k] = nil end
      local due = s.back[k] or 0
      if due <= obs.time then
        local d = apart(obs, b[1], b[2], b[3])
        if not goal or d < dist then goal, key, dist = b, k, d end
      elseif not soon or due < s.back[soon_key] then
        soon, soon_key = b, k
      end
    end
  end
  local waiting = not goal
  if waiting then goal, key = soon, soon_key end
  if not goal then return halt(s, "no way to any box of " .. place.name) end

  if apart(obs, goal[1], goal[2], goal[3]) > REACH then
    local ok, why = walk(obs, s, key, goal)
    if not ok then
      s.shut[key], s.went = true, nil
      wb.log(string.format("PICK no way to a box of %s at %.0f %.0f %.0f: %s", place.name, goal[1], goal[2], goal[3], why))
    end
    return
  end
  s.went = nil
  if obs.moving then wb.stop() return end
  if waiting then
    if s.waiting ~= key then
      s.waiting = key
      wb.log(string.format("PICK waiting at %s: the next box is due in %.0f s", place.name, s.back[key] - obs.time))
    end
    return
  end
  local box, need = there(obs, goal, v)
  if not box then   -- somebody was here before us: back within its time, and in view we see it sooner
    s.back[key] = obs.time + goal[5]
    wb.log(string.format("PICK empty: no box of %s at %.0f %.0f %.0f", place.name, goal[1], goal[2], goal[3]))
    return
  end
  s.waiting = nil
  if wb.mounted and wb.mounted() then wb.dismount() return end
  local sent, id = wb.use_object(box.guid)
  if not sent then
    if s.refused ~= id then s.refused = id wb.log("PICK not sent: " .. tostring(id)) end
    return
  end
  s.refused = nil
  s.pending = { id = id, guid = box.guid, name = box.name or tostring(box.entry), need = need, skill = v, time = obs.time, loot = obs.loot and obs.loot.id,
                spot = key, respawn = goal[5], wait = s.ended and obs.time - s.ended }
end
