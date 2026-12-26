-- A rogue practises Lockpicking on locked boxes that stand in the world.
--
--   brain = lua:examples/brains/lockpick.lua
--   wb ctl <name> brain input "boxes 20"   pick twenty times, then stop
--   wb ctl <name> brain input "boxes on"   until the boxes give no more points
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
-- Attacked, by a creature or by a player, it fights whoever is on it, and goes
-- back to the boxes after. Dead, it lies still and says so: whoever sent it
-- decides (wb ctl <name> release).
memory = memory or {}      -- the client starts a policy without it; it survives a reload
local combat = include("combat")

local PICK_LOCK, LOCKPICKING, LOCK_TYPE = 1804, 633, 1   -- the spell, the skill line, LockType.dbc
local GREY = 100                                         -- from this far above the need a lock gives nothing (UpdateGatherSkill)
local TRY_AGAIN = 132                                    -- the server's "try again": a hand not yet sure slips, less often with each point (Spell::CheckCast)
local REACH = 4                                          -- yards, as dungeon/camp.lua picks its locks
-- Where boxes stand (AzerothCore, gameobject.sql). Redridge: three that come
-- back after 5 s; two more beside them after two hours.
local PLACES = { { name = "Redridge", map = 0, x = -9225.42, y = -2694.12, z = 89.09, need = 1 } }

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
  s.pending, s.ended = nil, obs.time
  if s.want ~= "on" and s.want then
    s.want = s.want - 1
    if s.want <= 0 then halt(s, "as many as asked for") end
  end
  return true
end

function on_input(text)
  local s = store()
  local n = string.match(text or "", "^boxes (%w+)$")
  if n == "on" or tonumber(n) then
    s.want, s.ended, s.waiting = n == "on" and "on" or tonumber(n), nil, nil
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
    s.pending = nil
    combat.fight(obs, foe)
    return
  end
  if s.foe and not obs.in_combat then
    s.foe = nil
    wb.log(string.format("PICK fight over at %d%% health", math.floor(100 * obs.health / math.max(1, obs.max_health))))
  end
  if obs.in_combat or working(obs, s) or not s.want then return end

  local v, max = skill()
  if v == 0 then return halt(s, "no Lockpicking") end
  if v >= max then return halt(s, "at the most our level allows") end
  local place
  for _, p in ipairs(PLACES) do if p.map == obs.map and v >= p.need and v < p.need + GREY then place = p end end
  if not place then return halt(s, "no place listed on this map that still gives points at " .. v) end

  -- The nearest box that is there, that we can open and that still gives a point.
  local box, need
  for _, o in ipairs(obs.objects or {}) do
    if o.ready and (not box or o.distance < box.distance) then
      local n = need_of(o.entry)
      if n and v >= n and v < n + GREY then box, need = o, n end
    end
  end
  if box then
    s.waiting = nil
    if box.distance > REACH then
      if not obs.moving then wb.approach(box.guid, REACH - 1) end
      return
    end
    if obs.moving then wb.stop() return end
    if wb.mounted and wb.mounted() then wb.dismount() return end
    local sent, id = wb.use_object(box.guid)
    if not sent then
      if s.refused ~= id then s.refused = id wb.log("PICK not sent: " .. tostring(id)) end
      return
    end
    s.refused = nil
    s.pending = { id = id, guid = box.guid, name = box.name or tostring(box.entry), need = need, skill = v, time = obs.time, loot = obs.loot and obs.loot.id,
                  wait = s.ended and obs.time - s.ended }
    return
  end
  -- None there: to where they stand, and wait for them; how long is in the next line's `wait`.
  local away = math.sqrt((obs.x - place.x) ^ 2 + (obs.y - place.y) ^ 2)
  if away > REACH then
    if not obs.moving then
      local ok, why = wb.move_to(place.x, place.y, place.z)
      if not ok and s.blocked ~= why then s.blocked = why wb.log("PICK no way to " .. place.name .. ": " .. tostring(why)) end
    end
  elseif not s.waiting then
    s.waiting = true
    wb.log("PICK waiting at " .. place.name .. ": no box is there just now")
  end
end
