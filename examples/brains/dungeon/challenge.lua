-- One who fights us only when challenged, and sends others first (a stop with `challenge`):
-- Doom'rel and the Seven in the Summoners' Tomb, Blackrock Depths. The tomb's far door
-- (170577) lies across the only way to the Lyceum and has no key; it opens when all seven
-- are dead. They are let go one after another by a clock, each at the first of us it sees,
-- whether the last one is dead or not. (warcraft.wiki.gg, The Seven and Summoners' Tomb.)
-- So: everyone full first, then the word, then we hold by him until the door is open.
--
--   { challenge = <entry>, opens = <door>, name, x, y, z }
local M = {}

local REACH = 4     -- yards: the server answers a word within five
local LONG = 360    -- ticks to reach him, and for a menu to be gone through: a `talk` stop's patience (party.lua)
local QUIET = 480   -- ticks with nobody coming before he is asked again: as for a boss after his waves (comes.lua)
local ROUNDS = 2    -- so often asked for nothing; a fight that came of it is not nothing, whoever lost it
local LATE = 1920   -- ticks we wait for one who is not here: eight minutes, as for one out of reach on the way (party.lua)

-- One of ours who is not at hand, by the party's frames: also one still outside, who tells us so and is waited for
-- nowhere else. The clock does not stop for him once the word is given. (Found by Uther, reading.)
local function away(obs)
  for _, m in ipairs(obs.party or {}) do
    if m.online ~= false and (m.dead or m.in_view == false or (m.distance or 99) > 30) then return m.name or "?" end
  end
end

local function fresh(stop, run, rounds)
  return { name = stop.name, challenge = "ask", rounds = rounds or 0, wipes = tonumber(run.wipes) or 0, walk = 0, hellos = 0 }
end

-- Is what we last sent him still under way?
local function waiting(obs, id)
  for _, e in ipairs(type(id) == "number" and obs.errands or {}) do if e.id == id then return e.stage == "sent" or e.stage == "not_sent" end end
  return false
end

-- The leader's, out of a fight. True while at it; false when the door is open or it came to nothing (said).
function M.step(obs, stop, run, use)
  local t = memory.chore
  local ours = type(t) == "table" and t.name == stop.name and type(t.challenge) == "string" and type(t.walk) == "number" and type(t.hellos) == "number"
  for _, o in ipairs(obs.objects or {}) do
    if o.entry == stop.opens and not o.ready then
      use.say(obs, string.format("done: %s%s", stop.name, ours and type(t.said) == "number" and string.format(", %.0f seconds after the word", (obs.tick - t.said) / 4) or ""))
      return false
    end
  end
  if not ours then t = fresh(stop, run) memory.chore = t end
  if (tonumber(run.wipes) or 0) > (tonumber(t.wipes) or 0) then t = fresh(stop, run) memory.chore = t end
  local function fail(why) use.say(obs, string.format("cannot do %s: %s", stop.name, why)) return false end
  local function hold(why)
    use.busy(why)
    use.phase(obs, "ready")
    if obs.moving then wb.stop() end
    use.upkeep(obs)
    return true
  end
  memory.waited = obs.tick

  if t.challenge == "hold" then
    -- Not asked for two seconds: a fight, or the rest after it. The quiet begins anew.
    if type(t.last) ~= "number" or type(t.since) ~= "number" or obs.tick < t.last or obs.tick - t.last > 8 then t.since = obs.tick end
    t.last = obs.tick
    if obs.tick - t.since < QUIET then return hold("for the next to come") end
    -- Somebody came, and one of us lived to raise the rest: no wipe in the count, and no word for nothing. (Uther.)
    local empty = (tonumber(run.pulls) or 0) == t.pulls and (tonumber(t.rounds) or 0) + 1 or 0
    if empty >= ROUNDS then return fail("nobody has come for two minutes, and the door is shut") end
    use.say(obs, stop.name .. ": nobody has come for two minutes, asked again")
    t = fresh(stop, run, empty)
    memory.chore = t
  end

  local him
  for _, u in ipairs(obs.units or {}) do if u.entry == stop.challenge and not u.dead and not u.hostile then him = u end end
  -- Everyone full, and by us: no rest once the clock runs.
  if not t.hello and (use.unready(obs, 30, nil, true) or use.consume(obs, true)) then return hold("until all are full") end
  local who = not t.hello and away(obs)
  if who then
    t.late = (tonumber(t.late) or 0) + 1
    if t.late == 1 then use.say(obs, string.format("%s: not without %s", stop.name, who)) end
    if t.late <= LATE then return hold("for " .. who) end
    if t.late == LATE + 1 then use.say(obs, string.format("%s: %s has not come in eight minutes, begun all the same", stop.name, who)) end
  end
  t.walk = t.walk + 1
  if t.walk > LONG then return fail(him and "he does not answer" or "he is not here") end
  if not him then
    if (obs.x - stop.x) ^ 2 + (obs.y - stop.y) ^ 2 <= 9 then return fail("he is not here") end
    use.go(obs, stop, "to the one we challenge")
    return true
  end
  if (him.distance or 99) > REACH then
    if not obs.moving then wb.approach(him.guid, 3) end
    return true
  end
  if obs.moving then wb.stop() return true end
  if waiting(obs, t.hello) then return true end
  if type(t.at) == "number" and obs.tick >= t.at and obs.tick - t.at < 4 then return true end
  -- Only a menu shown at our own hello: the client keeps the last one of another copy (party.lua, talk).
  local d = t.hello and wb.dialog and wb.dialog()
  local pick
  if type(d) == "table" and d.npc == him.guid and not d.closed then
    for _, o in ipairs(d.options or {}) do if not o.coded and not pick then pick = o end end
  end
  t.at = obs.tick
  if pick then   -- one menu leads to the next; the last choice closes it
    t.picked = true
    use.say(obs, string.format("said to %s: %s", him.name or stop.challenge, pick.text or pick.index))
    local _, id = wb.gossip_select(him.guid, pick.index)
    t.hello = type(id) == "number" and id or t.hello
    return true
  end
  if t.picked then
    t.challenge, t.said, t.since, t.last, t.pulls = "hold", obs.tick, obs.tick, obs.tick, tonumber(run.pulls) or 0
    return hold("for the first to come")
  end
  if t.hellos >= 3 then return fail("he has nothing to say to us") end
  t.hellos = t.hellos + 1
  local _, id = wb.quest_hello(him.guid)
  t.hello = type(id) == "number" and id or 0
  return true
end

return M
