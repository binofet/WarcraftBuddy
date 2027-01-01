-- Whether the party is whole enough to pull. The Horde 61s (Hellfire
-- Ramparts, 2026-12-25 13:18:23): the tank, a third of his health gone with
-- Resurrection Sickness, pulled two casters with his healer in Thrallmar, 737
-- yards off; three dead. One on another map and not by the door is on no list
-- of those waited for.
local camp = include("camp")
local M = {}

local MOST = 600   -- seconds: the sickness' own length; no wait is longer

-- The healer is out there and has not come in all that time: then we come out
-- to it, the run ended, and no boss is tried or gone back for without it.
-- (Thrall, 2026-12-26 10:29, on Guxdan's four in Blackfathom, their healer a
-- ghost outside for twenty-five minutes.) Before, "on as we are": pulls of
-- four with nobody to heal them.
local function come_out(here, who, say, after)
  local r = memory.run
  if type(here) ~= "table" or type(here.stops) ~= "table" or type(r) ~= "table" then return false end
  r.unhealed = true   -- party.lua leaves by it
  say(who and string.format("%s and our healer %s is still outside: no pull without it, we come out", after, who) or
      after .. " and still nobody of ours is here: no pull alone, we come out")
  return true
end

-- In no group, and nobody of ours heard.
local function alone(obs, party, me)
  if #party <= 1 or #(obs.party or {}) > 0 then return false end
  for _, name in ipairs(party) do
    local h = name ~= me and type(memory.heard) == "table" and memory.heard[name]
    if type(h) == "table" and type(h.time) == "number" and obs.time - h.time < 15 then return false end
  end
  return true
end

-- Coming out alone (come_out): nothing is pulled on that way either; what strikes us is fought. (Jixdan, Zul'Farrak,
-- 30 December 2026, 13:19:30: "no pull alone, we come out", the door 24 yards off, and three pulled in the next look; dead at 13:19:57.)
function M.slips(obs, party, me)
  local r = memory.run
  return type(r) == "table" and r.unhealed ~= nil and alone(obs, party, me)
end

-- Why the leader does not pull yet, or nil: the healer heard on another map
-- and no other healer here, or the sickness on the tank or on the healer. Ten
-- minutes at most in all, said; then as before, until the party is whole again.
function M.lacks(obs, party, me, say, here)
  local why
  local here_one, away
  for _, name in ipairs(party) do
    local h = name ~= me and type(memory.heard) == "table" and memory.heard[name]
    if type(h) == "table" and h.role == "healer" and type(h.time) == "number" and obs.time - h.time < 15 then
      if h.map == obs.map then here_one = name else away = away or name end
    end
  end
  -- After a restart nobody has been heard, and one who is not back says nothing. In no group and nobody heard: alone. And
  -- the healer the five was given with, in the group but neither seen nor heard: elsewhere. (Jixdan, Zul'Farrak, 30 December
  -- 2026: back inside at 12:58:16 in no group, a pull of three at 12:58:19, dead at 12:58:41; the groups came back one after
  -- another, over most of an hour.)
  local single = alone(obs, party, me)
  local healer = party.healer
  if type(healer) == "string" and healer ~= me and not here_one and not away then
    for _, m in ipairs(obs.party or {}) do if string.lower(m.name or "") == healer and not m.in_view then away = healer end end
  end
  if single then why = "nobody with us" end
  if not why and away and not here_one then why = away .. " elsewhere" end
  if not why and camp.aura(obs.guid, "Resurrection Sickness") then why = "tank sick" end
  if not why and here_one then
    for _, m in ipairs(obs.party or {}) do
      if string.lower(m.name or "") == here_one and m.guid and camp.aura(m.guid, "Resurrection Sickness") then why = here_one .. " sick" end
    end
  end
  local w = memory.whole
  if not why then memory.whole = nil return nil end
  if type(w) ~= "table" or type(w.since) ~= "number" or obs.time < w.since then
    w = { since = obs.time }
    memory.whole = w
    say(obs, string.format("no pull yet: %s; ten minutes at most", why))
  end
  if obs.time - w.since < MOST then return why end
  if not w.over then
    w.over = true
    if away and not here_one and come_out(here, away, function(t) say(obs, t) end, "ten minutes") then return away .. " elsewhere" end
    if single and come_out(here, nil, function(t) say(obs, t) end, "ten minutes") then return why end
    say(obs, string.format("ten minutes and still %s: on as we are", why))
  end
  return nil
end

-- How far the leader is from us on foot, for a member outside: across a
-- dungeon's door the two maps' places say nothing about each other, so the
-- yards to the door. (13:17:01: the leader through the door, the healer 30
-- yards from it, "the leader 1745 yards off", home by the stone.) Nil: not known.
function M.lead_yards(obs, here, name, frame)
  local map
  local st, h = memory.orders, type(memory.heard) == "table" and memory.heard[name]
  if type(h) == "table" and type(h.time) == "number" and obs.time - h.time < 15 then map = h.map end
  if type(st) == "table" and type(st.time) == "number" and obs.time >= st.time and obs.time - st.time < 15 and type(st.map) == "number" then map = st.map end
  if map ~= nil and map ~= obs.map then
    local out = here and here.outside
    local door = out and out.map == obs.map and (out.door or out.meet)
    if here and map == here.map and door and type(door.x) == "number" and type(door.y) == "number" then
      return math.sqrt((door.x - obs.x) ^ 2 + (door.y - obs.y) ^ 2)
    end
    return nil
  end
  return frame and type(frame.distance) == "number" and frame.distance or nil
end

-- Inside, most of us outside and alive: waited for. (The Alliance 61s in the
-- Blood Furnace, 2026-12-25 17:55: the tank stood inside for two ghosts in
-- Honor Hold, "waiting: oultok elsewhere"; the moment they lived again they
-- were neither near nor dead, nobody was waited for any more, and he walked
-- off to the next stop by himself, 238 yards, all four in the town.) So with
-- the healer out there, or fewer than two of ours in here, it is a wait:
-- fifteen minutes, the sickness and the way back, then as before, said once.
local OUTSIDE = 900   -- seconds
function M.outside(obs, party, me, here, say)
  if type(obs.map) ~= "number" or not here or obs.map ~= here.map or not here.outside then memory.outside_wait = nil return nil end
  local inside, who, healer = 0, nil, nil
  for _, name in ipairs(party) do
    local h = type(memory.heard) == "table" and memory.heard[name]
    if name ~= me and type(h) == "table" and type(h.time) == "number" and obs.time - h.time < 15 then
      if h.map == here.map then inside = inside + 1
      elseif h.map == here.outside.map then
        who = who or name
        if h.role == "healer" then healer = name end
      end
    end
  end
  who = healer or (inside < 2 and who) or nil
  if not who then memory.outside_wait = nil return nil end
  local w = memory.outside_wait
  if type(w) ~= "table" or type(w.since) ~= "number" or type(w.last) ~= "number" or obs.time < w.last or obs.time - w.last > 60 then
    w = { since = obs.time }
    memory.outside_wait = w
    say(obs, string.format("%s is outside, %d of the others in here with us: we wait for them, fifteen minutes at most", who, inside))
  end
  w.last = obs.time
  -- Not counted as "no progress": the second such alarm gives up the stop, and
  -- with it its boss (the same party, 18:08:25: Broggok's lever given up).
  if obs.time - w.since < OUTSIDE then memory.progress = nil return who .. " elsewhere" end
  if not w.said and healer and come_out(here, healer, function(t) say(obs, t) end, "fifteen minutes") then
    w.said = true
    return who .. " elsewhere"
  end
  if not w.said then w.said = true say(obs, "fifteen minutes and " .. who .. " is still outside: on as we are") end
  return nil
end

-- A shopping walk begun outside with our healer far off: not walked. (The Horde
-- 62s, 2026-12-25 23:15:48: all back at the Blood Furnace's door, healer and
-- hunter in a town 500 yards off with the sickness; the tank set out for the
-- smith, 604 yards among the Shattered Hand, and was dead at 23:17:52.) The
-- healer's name and yards, or nil; ten minutes at most, then as before.
-- `ready`: a hearthstone of ours can be used, so there is no waiting to be said.
local BACK = 200    -- yards: nearer is on its way with us

-- We were set down somewhere: over sixty yards in a second at most, on one
-- map. The others may come a moment later, one by one, and for twenty seconds
-- nobody's distance is taken for the truth in what sends the party away.
-- (dg4a at Gnomeregan's door, 2026-12-26 00:10:10: the leader set down, the
-- healer half a second behind, "nusbel is 748 yards off: home by the
-- hearthstone to shop, all five"; four in Ratchet, and the leader alone at
-- the door and dead.)
function M.watch(obs)
  local w = memory.spot_was
  if type(w) == "table" and type(w.x) == "number" and type(w.time) == "number" and w.map == obs.map and obs.time >= w.time and obs.time - w.time <= 1 and
     (w.x - obs.x) ^ 2 + (w.y - obs.y) ^ 2 > 3600 then memory.set_down = obs.time end
  memory.spot_was = { map = obs.map, x = obs.x, y = obs.y, time = obs.time }
end
function M.just_placed(now)
  local t = memory.set_down
  return type(t) == "number" and type(now) == "number" and now >= t and now - t < 20
end

function M.healer_far(obs, party, me, ready, say)
  local who, yards
  for _, name in ipairs(party) do
    local h = name ~= me and type(memory.heard) == "table" and memory.heard[name]
    if type(h) == "table" and h.role == "healer" and type(h.time) == "number" and obs.time - h.time < 15 and h.map == obs.map then
      for _, m in ipairs(obs.party or {}) do
        if string.lower(m.name or "") == name and m.online ~= false and type(m.distance) == "number" then
          if m.distance <= BACK then memory.healer_wait = nil return nil end
          who, yards = name, m.distance
        end
      end
    end
  end
  if not who then return nil end
  local w = memory.healer_wait
  if type(w) ~= "table" or type(w.since) ~= "number" or obs.time < w.since or obs.time - w.since > 2 * MOST then
    w = { since = obs.time }
    memory.healer_wait = w
  end
  if obs.time - w.since >= MOST then
    if not w.over then w.over = true say(obs, string.format("ten minutes and %s is still %.0f yards off: to the shops as we are", who, yards)) end
    return nil
  end
  if not ready and not w.said then
    w.said = true
    say(obs, string.format("no walk to the shops yet: %s is %.0f yards off; ten minutes at most", who, yards))
  end
  return who, yards
end

-- What still eats at the tank from the last fight, before the next: waited
-- out. (The Alliance 61s, the Blood Furnace, 2026-12-25 18:43:02, by the film:
-- two rogues' Poison, six and sixteen doses, 750 every three seconds for
-- half a minute; he pulled two enforcers seven seconds after their fight and
-- was dead fourteen seconds later, healed for 6,000 meanwhile.) Forty seconds
-- at most, said once.
local PERIODIC = 3        -- the aura that does damage by the tick
local EATS = 0.08         -- of our health, still to come: worth the wait
local POISON = 40         -- seconds
-- How often it strikes while we would wait: what comes after the wait no waiting spares us. Three
-- seconds between two where nobody tells it, as before. (Maldan, the Lower Spire, 28 Dec 2026,
-- 01:57:11: Curse of the Firebrand, one strike a minute, "about 49022 damage still to come".)
local function strikes(a, f, i)
  local every = include("field").every(a.spell, f, i)
  if not every then return a.remaining / 3 end
  return math.floor(math.min(a.remaining, POISON) / every)
end
function M.poisoned(obs, say)
  if obs.in_combat or type(obs.guid) ~= "string" then memory.poison_wait = nil return nil end
  local due, name = 0, nil
  for _, a in ipairs(wb.auras(obs.guid) or {}) do
    if a.harmful and type(a.remaining) == "number" and a.remaining > 1 then
      local f = wb.spell(a.spell)
      for i, kind in ipairs(type(f) == "table" and type(f.auras) == "table" and f.auras or {}) do
        local hit = kind == PERIODIC and type(f.points) == "table" and tonumber(f.points[i]) or 0
        if hit > 0 then due, name = due + hit * math.max(1, a.stacks or 1) * strikes(a, f, i), name or f.name end
      end
    end
  end
  if due < obs.max_health * EATS then memory.poison_wait = nil return nil end
  local w = memory.poison_wait
  if type(w) ~= "table" or type(w.since) ~= "number" or obs.time < w.since then
    w = { since = obs.time }
    memory.poison_wait = w
    say(obs, string.format("no pull yet: %s on us, about %.0f damage still to come; forty seconds at most", name or "a poison", due))
  end
  return obs.time - w.since < POISON and "tank poisoned" or nil
end

return M
