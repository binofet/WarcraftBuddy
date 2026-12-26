-- A fight in which nothing happens. No plan of ours is kept that brings no
-- blow: when for fifteen seconds nobody of ours and none of theirs has lost
-- health, and none of them has come nearer to where we fight, the plan is
-- given up and another taken (Thrall, 2026-12-25). Eight seconds when they
-- are of the kind that stands and shoots (los.lua).
--
-- The Deadmines, five residents, 2026-12-25 21:21:09, by the film: a Defias
-- Taskmaster shot twice from thirty yards, we fell back to fifty, and for
-- 124 seconds there was neither shot nor step. Its script on the server
-- (published smart_scripts) shoots from 5 to 30 yards and stops its walking
-- with each shot; out of range nothing starts it again, only being in range
-- without sight of us does. So the other plan is a place on our own way,
-- within thirty yards of it: out of its sight if there is one (it walks to
-- us), else in sight (we shoot it from there); far from those not yet in the
-- fight. With no such place, we go to it if few stand by it.
local field = include("field")
local M = {}
local SHOT, LEAST = 26, 12          -- yards from it: in its range though we stop up to four short, and not in its arms
local LONG, SHORT = 15, 8           -- seconds without anything
local CLEAR = { 20, 14 }            -- yards from others: the first try, the second

local function placed(u) return type(u.x) == "number" and type(u.y) == "number" end

-- Those not in the fight.
local function idle(obs, foes)
  local on, out = {}, {}
  for _, f in ipairs(foes) do on[f.guid] = true end
  for _, u in ipairs(obs.units or {}) do
    if field.real(u) and placed(u) and not on[u.guid] then out[#out + 1] = u end
  end
  return out
end

-- The nearest such place along our way; one it does not see before one it does.
function M.place(obs, foe, others, clear, used)
  local seen
  local trail = type(memory.trail) == "table" and memory.trail or {}
  for i = #trail, 1, -1 do
    local c = trail[i]
    local d = field.gap(c, foe)
    -- On our side of it: nearer to us than it is, and not past it.
    if d <= SHOT and d >= LEAST and field.gap(c, obs) < field.gap(foe, obs) and math.abs((c.z or 0) - (foe.z or 0)) < 12 and not field.reached(c, others, clear) and
       not (used and field.gap(c, used) < 6) then
      if wb.sight and wb.sight(c.x, c.y, c.z, foe.x, foe.y, foe.z or c.z) == false then return { x = c.x, y = c.y, z = c.z }, true end
      seen = seen or { x = c.x, y = c.y, z = c.z }
    end
  end
  return seen, false
end

local function state(obs)
  local q = memory.no_blow      -- not memory.quiet: party.lua keeps a time under that name
  if type(q) ~= "table" or type(q.hp) ~= "table" or type(q.since) ~= "number" or type(q.tries) ~= "number" or type(q.seen) ~= "number" or
     q.fight ~= memory.fighting or obs.time < q.seen or obs.time - q.seen > 10 then
    q = { fight = memory.fighting, since = obs.time, hp = {}, tries = 0 }
    memory.no_blow = q
  end
  q.seen = obs.time
  return q
end

-- Whether anything happened since the last look: health lost on either side,
-- one of them nearer to where we fight, or we ourselves nearer to it.
local function happened(obs, q, foes, anchor)
  local any = false
  local function health(guid, now)
    if guid and type(now) == "number" then
      if type(q.hp[guid]) ~= "number" or now < q.hp[guid] then any = true end
      q.hp[guid] = now
    end
  end
  health(obs.guid, obs.health)
  for _, m in ipairs(obs.party or {}) do health(m.guid, m.health) end
  local gap = math.huge
  for _, f in ipairs(foes) do
    health(f.guid, f.health)
    if placed(f) then gap = math.min(gap, field.gap(f, anchor)) end
  end
  if q.gap == nil or gap < q.gap - 2 then any, q.gap = true, gap end
  local own = field.gap(obs, anchor)
  if q.own == nil or own < q.own - 1 then any, q.own = true, own end
  return any
end

-- Every tick of the leader's fight. The place to fight at from now on, or
-- nil; second, true when we are to go to them instead.
function M.step(obs, foes, sleeper, leash, say)
  local anchor = memory.anchor
  if type(anchor) ~= "table" or not placed(anchor) or type(memory.fighting) ~= "number" then return nil end
  local q = state(obs)
  local awake, shooters, foe = {}, 0, nil
  for _, f in ipairs(foes) do
    if f.guid ~= sleeper and not f.dead and placed(f) then
      awake[#awake + 1] = f
      if include("los").known(f) and not f.moving then shooters = shooters + 1 end
      if not foe or (f.distance or 0) < (foe.distance or 0) then foe = f end
    end
  end
  if not foe or happened(obs, q, awake, anchor) then q.since = obs.time return nil end
  -- At a corner chosen for them the wait has its own end (los.lua, stay).
  local waits = type(leash.stay) == "number"
  if obs.time - q.since < (shooters == #awake and not waits and SHORT or LONG) then return nil end
  local stood = obs.time - q.since
  q.since, q.gap, q.own = obs.time, nil, nil
  q.tries = q.tries + 1
  local others = idle(obs, foes)
  local at, hidden
  if CLEAR[q.tries] then at, hidden = M.place(obs, foe, others, CLEAR[q.tries], q.used) end
  if at then
    q.used = at
    say(obs, string.format("%.0f seconds and no blow on either side, %s %.0f yards off: another place, %.0f yards from it, %s", stood, foe.name or "?",
                           foe.distance or 0, field.gap(at, foe), hidden and "out of its sight: it has to come" or "in sight of it: we shoot from there"))
    return at
  end
  local by, most = 0, type(leash.risky) == "number" and leash.risky or 0
  for _, u in ipairs(others) do if field.gap(u, foe) < 24 then by = by + 1 end end
  by = math.max(by, most)   -- one out of view from here counts too
  if by <= 2 then
    say(obs, string.format("%.0f seconds and no blow on either side, %s %.0f yards off, %d by it: to it", stood, foe.name or "?", foe.distance or 0, by))
    return nil, true
  end
  if q.tries <= 3 then
    say(obs, string.format("%.0f seconds and no blow on either side, %s %.0f yards off: %d others by it and no place to fight it from; to it after three minutes", stood,
                           foe.name or "?", foe.distance or 0, by))
  end
  return nil
end

return M
