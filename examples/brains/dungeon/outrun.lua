-- A pack on another floor wakes, and its way up to us leads through all that
-- still stands there: they come with it. Whoever is nearer the way out than they
-- are to us goes out by the portal, all five, and in again.
-- (Hoxdan's five, Scholomance, 28 Dec 2026, 00:40:15 to 00:41:25, from the
-- recording: a Dark Summoner at height 110 called a Risen Lackey, which came into
-- being on the floor below, at 98, and woke six undead there within seven seconds.
-- Their way to us, 309 yards, led past the whole hall: a pull of 4 became 28, all
-- dead. The way out was 154 yards, on the other side, and nobody of them on it.)
-- MANY: in 27 recordings of our leaders to that night (Scholomance, both Spires,
-- Gnomeregan, Uldaman and others) one or two woke on another floor eleven times,
-- and nobody died of it; that once it was nine. FLOOR is field.lua's own.
-- Not from a boss. A row whose way out is the hearthstone has none in a fight.
-- Once begun it is walked to its end, seen or not seen, by all of us. (Nordan's five, Scholomance,
-- 28 Dec 2026, 21:23:14: "all of us out by the portal". Three of the four others were out of
-- combat themselves and stayed; the leader, twenty yards short of the exit, saw none of them any more,
-- took the fight for over and stood there. Six minutes later two were dead among 47. Vendan's five,
-- 21:12:19, the same: turned round on the way, 33 at once, two dead.)
local field = include("field")
local M = {}
local MANY, FLOOR = 3, 10
local SAY = 4      -- the word to the others: once a second
local STUCK = 12   -- ticks without a step: as party.lua's walk back with a pull
local HOLDS = 15   -- seconds the leader's word holds: as long as any word of ours (far_body.lua)

local function boss(here, foes)
  for _, u in ipairs(foes) do
    for _, s in ipairs(here.stops or {}) do if s.boss == u.entry then return true end end
  end
  return false
end

-- The nearest of those on another floor than every living one of us, and how many.
local function below(obs, foes)
  local n, near = 0, nil
  for _, u in ipairs(foes) do
    if not u.dead and type(u.z) == "number" and type(u.x) == "number" then
      local off = math.abs(u.z - obs.z) >= FLOOR
      for _, m in ipairs(obs.party or {}) do
        if off and not m.dead and type(m.z) == "number" and math.abs(u.z - m.z) < FLOOR then off = false end
      end
      if off then
        n = n + 1
        if not near or (u.distance or 99) < (near.distance or 99) then near = u end
      end
    end
  end
  return n, near
end

-- Asked until it is answered, from and to the same points: "planning" is no answer.
local function way(ask, key, call)
  if ask[key] ~= nil then return ask[key] end
  local ok, w, why = pcall(call)
  if ok and not w and type(why) == "string" and string.find(why, "planning", 1, true) then return nil end
  ask[key] = ok and type(w) == "table" and type(w.length) == "number" and type(w.points) == "table" and w or false
  return ask[key]
end

-- The leader's judgement, once for each fight in which so many woke there.
local function judge(obs, here, foes, o, say)
  local n, u = below(obs, foes)
  if n < MANY or boss(here, foes) then return false end
  if type(o.ask) ~= "table" then o.ask = { ux = u.x, uy = u.y, uz = u.z, x = obs.x, y = obs.y, z = obs.z } end
  local a = o.ask
  local theirs = way(a, "theirs", function() return wb.path_from(a.ux, a.uy, a.uz, a.x, a.y, a.z) end)
  if theirs == nil then return false end
  local ours = theirs and way(a, "ours", function() return wb.path(here.exit.x, here.exit.y, here.exit.z) end)
  if ours == nil then return false end
  o.judged = true
  if not theirs or not ours or theirs.partial then return false end
  local others, past = field.others(obs, foes), false
  for _, p in ipairs(theirs.points) do
    if not past and field.to_spare(obs, others, { x = p[1], y = p[2], z = p[3] }) <= 0 then past = true end
  end
  -- Only when it is free: nobody not in the fight notices us on it, and every living one
  -- of us, from where they stand, is still out before those are here (Thrall).
  local free, all = true, true
  for i, p in ipairs(ours.points) do
    if i > 1 and field.to_spare(obs, others, { x = p[1], y = p[2], z = p[3] }) <= 0 then free = false end
  end
  for _, m in ipairs(obs.party or {}) do
    if not m.dead and (type(m.x) ~= "number" or field.gap(obs, m) >= theirs.length - ours.length) then all = false end
  end
  -- Once for a stop in a run: no going in and out without end (Thrall).
  local run = type(memory.run) == "table" and memory.run or {}
  if type(run.outran) ~= "table" then run.outran = {} end
  local at = tostring(memory.stop or 0)
  local again = run.outran[at]
  local go = past and theirs.length > ours.length and free and all and not again
  say(obs, string.format("%d awake on another floor, %s first: their way to us %.0f yards%s, ours out %.0f: %s", n, u.name or tostring(u.entry), theirs.length,
                         past and " past others" or "", ours.length, go and "all of us out by the portal" or
                         "we fight on" .. (again and ", out once already at this stop" or not free and ", others stand on it" or not all and ", one of us is too far off" or "")))
  if go then run.outran[at], run.outruns = true, (tonumber(run.outruns) or 0) + 1 end
  return go
end

-- The leader sends us out for another reason (stand_off.lua). `clear(obs)`: whether the way is
-- still free, asked each second on it; `done(obs, say)`: once we are outside.
function M.begin(clear, done)
  memory.outrun = { on = true, judged = true, still = 0 }
  M.clear, M.done = clear, done
end

-- True while we are on the way out. `out()` takes the next step to the exit;
-- `tell(text)` speaks to the others.
function M.step(obs, here, foes, leading, say, tell, out)
  local o = memory.outrun
  if type(o) ~= "table" then o = {} memory.outrun = o end
  local gone = obs.map ~= here.map
  -- The others go at the word, in combat themselves or not: it holds while it is said, and
  -- to the end when the leader is outside already.
  local word = false
  if o.on and not leading and type(o.heard) == "number" then
    local l = type(memory.heard) == "table" and o.leader and memory.heard[o.leader]
    word = obs.time >= o.heard and obs.time - o.heard <= HOLDS or type(l) == "table" and type(l.map) == "number" and l.map ~= here.map and not l.dead
  end
  if gone or obs.dead or obs.ghost or not here.exit or here.hearth_out or
     leading and (not obs.in_combat or #foes == 0 and not o.on) or not leading and o.on and not word then
    if o.on and gone and not obs.dead and not obs.ghost then
      say(obs, "out before they came: no wipe, the run goes on")
      if leading and M.done then M.done(obs, say) end
    elseif o.on and leading and not obs.dead and not obs.ghost then
      say(obs, "out of combat on the way out: we stay")
      tell("no outrun")
    end
    memory.outrun, M.clear, M.done = nil, nil, nil
    return false
  end
  if not leading and not o.on then   -- given up: until the leader's word has ended
    if type(o.heard) ~= "number" or obs.time < o.heard or obs.time - o.heard > HOLDS then memory.outrun = nil end
    return false
  end
  if leading and not o.on and not o.judged and judge(obs, here, foes, o, say) then o.on, o.still = true, 0 end
  if not o.on then return false end
  if leading and M.clear and obs.tick % SAY == 0 then
    local ok, why = M.clear(obs)
    if not ok then
      o.on, o.gave_up, M.clear, M.done = nil, true, nil, nil
      say(obs, "not on to the exit: " .. tostring(why))
      tell("no outrun")
      if obs.moving then wb.stop() end
      return false
    end
  end
  if leading and obs.tick % SAY == 0 then tell("outrun") end
  local held = obs.rooted or include("class").helpless(obs) or obs.moving or field.gap(obs, here.exit) < 8
  o.still = held and 0 or (tonumber(o.still) or 0) + 1
  if o.still > STUCK then
    o.on, o.gave_up = nil, true
    say(obs, "no step on the way out: we fight here")
    if leading then M.clear, M.done = nil, nil tell("no outrun") end
    return false
  end
  out()
  return true
end

-- The leader's word. Whoever hears it goes, until outside or told otherwise.
function M.heard(peer, leader, text)
  if text ~= "outrun" and text ~= "no outrun" then return false end
  if peer ~= leader then return true end
  if text == "no outrun" then memory.outrun = nil return true end
  local o = memory.outrun
  if type(o) ~= "table" then o = {} memory.outrun = o end
  o.heard, o.leader = memory.now or 0, leader
  if not o.on and not o.gave_up then o.on, o.still = true, 0 end
  return true
end

return M
