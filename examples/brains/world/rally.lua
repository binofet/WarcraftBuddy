-- A call for help (world/rally.lua): a character ganked by enemy players calls
-- its own faction, and defenders near enough and of the right level ride to it.
-- Joel, 22 Dec: "when a weak player gets ganked in the world, they call in
-- allies ... silly pvp battles", and "PVP is a good skill to defend your
-- artisans and everyone else". See tirion-community-roles.md.
--
--   local rally = include("rally")
--   rally.defends = true                -- this character answers calls (default false: it only calls)
--   rally.shun = { map, x, y } or nil    -- a town we are told to stay away from: no call nearer it than us is answered
--   rally.aloft = true                  -- while a flight carries us (travel.flying): no call is answered
--   if rally.step(obs) then return end  -- every tick, before the day's work: true while answering
--   rally.heard(peer, text)             -- from on_message (returns true when the message was rally's)
--   rally.refuge = function(obs) return place end   -- where to run to (its guards, its inn); optional
--
-- How it travels: the peer bus (wb.tell), our own characters only, same faction
-- only. A directory of who is who comes from each one's kept table (k.rally:
-- faction, map, level, whether it defends), read once every ten minutes.
--
-- The protocol, one call:
--   1. the caller:   "rally help <id> <map> <x> <y> <attackers> <highest> <level>"   to every defender of its faction
--   2. a defender:   "rally coming <id> <yards> <level> <seconds>"                   if it may and can
--                    (seconds: how long it needs to get there, at its own speed)
--   3. the caller, after two seconds of offers, one plan:
--        fight: the nearest few with the caller at least match the attackers (count and levels), and
--               the nearest gets there before the caller, losing health as it is, would fall
--               (with no loss measured yet: within 150 yd):
--                    "rally you <id>" to each
--               or: all who can be there in time (four at most), weighed together, outweigh the
--               attackers by a quarter (weight below: a level counts less the further under them)
--        run:   they do not, or none offered: the caller runs to its refuge (memory.rally.run, for
--               life.lua's flee) and those few meet it there: "rally meet <id> <map> <x> <y>"
--   4. a chosen one rides there, fights the enemy players round the place, and:
--                    "rally where <id> <map> <x> <y>" from the caller every 20 s while still attacked (it may be running)
--                    "rally there <id>" on arrival, "rally done <id> <won|left|dead>" at the end
--   5. the caller, once per call, when it dies, or when no enemy player is on it for 20 s, or after
--      three minutes: "rally end <id>" to those coming, and the log line
--      "rally: outcome <id> plan=<fight|run|alone> attackers=N coming=N arrived=N arrived_alive=N defenders_dead=N caller=<lived|died>"
--      and, for each attacker of the call seen dead: "rally: player <name> (level N) died at x y, with us: <names>"
--
-- A call goes out early: two enemy players on us, one 3 levels over, half health gone, their levels
-- together 1.5 times ours, or health falling fast (4% a second, or gone within 12 s at this rate).
--
-- Caps, so the world does not empty and nothing is abandoned:
--   a call:     at most once a minute; asks for attackers + 1, at most 4
--   an answer:  within 800 yd; never against an attacker 10 or more levels over the defender,
--               nor from more than 10 levels over the caller;
--               at most once in five minutes; never from a battleground, a dungeon
--               or a party with a person in it; never in a fight or under 60% health;
--               no chase beyond 150 yd of the place; three minutes at most.
--
-- State is in memory.rally.
local M = {}

local combat = include("combat")
local travel = include("travel")

local CALL_EVERY = 240          -- ticks between calls from one character
local OFFERS = 8                -- ticks of offers before choosing
local MOST = 4                  -- the most defenders asked for
local REACH = 800               -- yards a defender rides to a call
local ANSWER_EVERY = 1200       -- ticks between answers from one defender
local LEASH = 150               -- yards from the place a defender fights within
local LONGEST = 720             -- ticks (three minutes) an answer lasts
local MOVED = 80                -- ticks between "where" from a caller still attacked (20 s)
local MARGIN = 0.6              -- share of the measured time left that help must arrive within: callers fell at a median 0.67-0.78 of it (2026-12-23)
local NEAR_ENOUGH = 150         -- yards a defender may be from a caller whose loss of health is not measured yet
local SAMPLE = 8                -- ticks of health history for the rate of loss (2 s)
local QUIET = 80                -- ticks with no enemy player near the place: done
local DIRECTORY = 2400          -- ticks between readings of the directory
local UNDER = 9                 -- levels under the highest attacker a defender may be and still offer
local OUTWEIGH = 1.25           -- the weighed side must outweigh the attackers' levels by this to fight
local WORLD = { [0] = true, [1] = true, [530] = true, [571] = true }
local ALLIANCE = { [1] = true, [3] = true, [4] = true, [7] = true, [11] = true }

M.defends = false
M.about = nil                   -- Published beside our entry, e.g. { town = "Innkeeper Shay", keen = true } (watch.lua reads it)
M.shun = nil                    -- A town left for the hour (resident.lua): see homeward
M.aloft = false                 -- On a flight path (the policy sets it each tick): no offer; what we last saw is where we took off
M.watching = false              -- On watch (watch.lua): offers past the five-minute rest, and counts as nearest
local last                      -- The latest observation, for messages between ticks.

local function store()
  memory.rally = memory.rally or { n = 0, offers = {}, said = {}, stat = { calls = 0, answered = 0, arrived = 0, lived = 0, offered = 0 } }
  memory.rally.stat.lived = memory.rally.stat.lived or 0
  return memory.rally
end

local function side(race) return ALLIANCE[race] and "alliance" or "horde" end
local function apart(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end
local function me() return string.lower(wb.name or "") end

-- Enemy players fighting us now.
-- What one of ours counts for against attackers whose highest is `high`: its level,
-- less a tenth for each level it is more than two under them, a quarter at the least
-- (three and more under, spells and blows miss more with every level). Five 30s on one
-- 38 weigh 60 against 38 x 1.25: fight. Two 30s on three 38s weigh 24 against 142: run.
local function weight(level, high)
  return level * math.max(0.25, 1 - 0.1 * math.max(0, high - level - 2))
end
M.weight = weight

local function attackers(obs)
  local list = {}
  for _, u in ipairs(obs.units or {}) do
    if u.is_player and u.hostile and u.targeting_me and not u.dead then list[#list + 1] = u end
  end
  return list
end

-- Who of ours is of our faction, and whether it defends: from the kept tables.
-- A kept file is about 26 KB; all 120 of them at once cost 78 ms of a tick
-- (measured 2026-12-22), so they are read one a tick, a pass every ten minutes.
local function directory(obs, s)
  return s.dir or {}
end

-- One kept name of a directory pass: whether it defends, and its town. A name
-- with nothing of ours in the small file or the big one is not looked up in the big
-- one again by this process: most names are such, at 2 ms each on every pass, 362 us
-- a tick over eleven residents (Rexxar's profile, 25 Dec). It is still looked for in
-- the small file, where whoever begins to publish is found.
local nothing = {}
local function read_one(p, name)
  if name ~= me() then
    -- The small shared file first (a few hundred bytes); the big one only for a
    -- character on an older harness that has none.
    local k = rawget(wb, "kept_shared") and wb.kept_shared(name)
    if not (type(k) == "table" and type(k.rally) == "table") and not nothing[name] then
      k = wb.kept(name)
      if not (type(k) == "table" and type(k.rally) == "table") then nothing[name] = true end
    end
    local r = type(k) == "table" and type(k.rally) == "table" and k.rally or nil
    if r and r.faction == p.mine and r.defends then p.dir[#p.dir + 1] = name end
    if r and r.faction == p.mine and r.town then
      p.roster[#p.roster + 1] = { name = name, town = r.town, keen = r.keen == true, map = r.map }
    end
  end
end

local function scan(obs, s)
  if not (rawget(wb, "kept_list") and rawget(wb, "kept")) then return end
  local p = s.scan
  if not p then
    -- A roster with towns (#208) is read only once everyone has had two minutes to publish
    -- theirs; until then there is none (watch.lua stands nobody on watch without one).
    if s.roster_v ~= 2 then s.roster_v, s.roster, s.read_at = 2, nil, obs.tick - DIRECTORY + 480 end
    local due = obs.tick - s.read_at > DIRECTORY or obs.tick < s.read_at
    if not due then return end
    s.read_at = obs.tick
    p = { names = wb.kept_list() or {}, i = 0, dir = {}, roster = {}, mine = side(obs.race) }
    s.scan = p
  end
  p.roster = p.roster or {}                      -- A pass begun before #208 has none.
  -- With no directory yet (after a restart) a pass reads eight names a tick, small
  -- files first: about 1,740 kept names at one a tick left every caller unheard
  -- for nine minutes after the 20:21 restart (23 Dec). Later passes stay one a tick.
  local n = s.dir and 1 or 8
  for _ = 1, n do
    p.i = p.i + 1
    local name = p.names[p.i]
    if name == nil then
      s.dir, s.roster, s.scan = p.dir, p.roster, nil
      return
    end
    read_one(p, name)
  end
end

-- Our own entry in the directory, kept with the others' keys left alone.
local function publish(obs, s)
  if not (rawget(wb, "keep") and rawget(wb, "kept")) then return end
  if s.published and obs.tick - s.published < 240 and obs.tick >= s.published then return end
  s.published = obs.tick
  local entry = { faction = side(obs.race), level = obs.level, map = obs.map, defends = M.defends == true }
  for k, v in pairs(M.about or {}) do entry[k] = v end
  if rawget(wb, "keep_shared") and rawget(wb, "kept_shared") then   -- What others read: the small file.
    local shared = wb.kept_shared() or {}
    shared.rally = entry
    wb.keep_shared(shared)
  end
  local k = wb.kept()                              -- And the big one, for readers on an older harness.
  k.rally = entry
  wb.keep(k)
end

local function tell_all(names, text)
  for _, n in ipairs(names) do wb.tell(n, text) end
end

-- How fast we are losing health: per second, over the last two seconds; and how long that leaves.
local function losing(obs, s)
  s.hp = s.hp or {}
  local h = s.hp
  h[#h + 1] = { obs.tick, obs.health }
  while #h > 0 and obs.tick - h[1][1] > SAMPLE do table.remove(h, 1) end
  if #h < 2 or obs.dead or obs.ghost then return 0, math.huge end
  local dt = (h[#h][1] - h[1][1]) / 4
  if dt <= 0 then return 0, math.huge end
  local rate = (h[1][2] - h[#h][2]) / dt
  if rate <= 0 then return 0, math.huge end
  return rate, obs.health / rate
end

-- 1 and 3: the caller.
local function call(obs, s)
  local c = s.call
  local rate, left = losing(obs, s)
  if c and c.picking and obs.tick - c.sent >= OFFERS then
    -- Who can be there in time comes first, a watcher before others; then the nearest.
    local function timely(o) return left < math.huge and (o.seconds or o.yards / 7) <= left * MARGIN or left == math.huge and o.yards <= NEAR_ENOUGH end
    local function rank(o) return timely(o) and (o.watch and 0 or 1) or 2 end
    table.sort(c.offers, function(a, b) if rank(a) ~= rank(b) then return rank(a) < rank(b) end return a.yards < b.yards end)
    -- First those who are a match alone (no more than two under the highest attacker), by
    -- the rule as it was: with them the plan is what it always was. (A call from before
    -- the weighing has no c.high: everyone counts as a match.)
    local high = c.high or 0
    local function match(o) return (o.level or 0) >= high - 2 end
    c.chosen = {}
    local count, levels, first = 1, obs.level, nil  -- The caller counts on its own side.
    for _, o in ipairs(c.offers) do
      if #c.chosen >= c.need then break end
      if match(o) then
        first = first or o
        c.chosen[#c.chosen + 1] = o.name
        count, levels = count + 1, levels + (o.level or 0)
      end
    end
    first = first or c.offers[1]
    local refuge = M.refuge and M.refuge(obs)
    -- In time? The nearest against the time the caller has left (measured), else against 150 yd.
    local in_time = first and timely(first)
    c.why = string.format("nearest %s, %s left", first and string.format("%.0f yd/%.0f s", first.yards, first.seconds or first.yards / 7) or "none",
      left < math.huge and string.format("%.0f s", left) or "no loss")
    -- Not enough that way: all who can be there in time, weighed together, the most of
    -- them, those under the attackers too (Thrall, 24 Dec: each judged alone, hw's 28 to
    -- 31s never stood against a 38, though five of them had him).
    local weighed
    if not (#c.chosen > 0 and count >= c.foes and levels >= c.total and in_time) then
      local names, ours = {}, weight(obs.level, high)
      for _, o in ipairs(c.offers) do
        if #names >= MOST then break end
        if timely(o) then names[#names + 1] = o.name ours = ours + weight(o.level or 0, high) end
      end
      if #names > 0 and #names + 1 > c.foes and ours >= OUTWEIGH * c.total then
        weighed = true
        c.chosen = names
        c.why = c.why .. string.format("; weighed %.0f against %d", ours, c.total)
      end
    end
    if weighed or (#c.chosen > 0 and count >= c.foes and levels >= c.total and in_time) then
      c.plan = "fight"
      tell_all(c.chosen, "rally you " .. c.id)
    elseif refuge and (not refuge.map or refuge.map == obs.map) then
      c.plan = "run"                               -- Not enough to win here: to the guards, and meet there.
      s.run = { x = refuge.x, y = refuge.y, z = refuge.z, map = obs.map, name = refuge.name }
      tell_all(c.chosen, string.format("rally meet %s %d %.0f %.0f", c.id, obs.map, refuge.x, refuge.y))
    else
      c.plan = #c.chosen > 0 and "fight" or "alone"
      tell_all(c.chosen, "rally you " .. c.id)
    end
    c.picking = nil
    wb.log(string.format("rally: call %s, %d offered, %d coming, plan %s (%s): %s", c.id, #c.offers, #c.chosen, c.plan,
      c.why, table.concat(c.chosen, ", ")))
  end
  -- An attacker of this call that lies dead: one line, from the caller's seat, with who
  -- had been chosen to come (Thrall, 24 Dec: the residents' logs named no player they
  -- had killed; hw's thirteen deaths in an hour could not be put to names).
  if c and not c.ended then
    c.seen = type(c.seen) == "table" and c.seen or {}          -- (a call from before this has none)
    for _, u in ipairs(obs.units or {}) do
      if u.is_player and u.hostile and u.guid then
        if u.targeting_me and not u.dead then
          c.seen[u.guid] = c.seen[u.guid] or "live"
        elseif u.dead and c.seen[u.guid] == "live" then
          c.seen[u.guid] = "dead"
          wb.log(string.format("rally: player %s (level %d) died at %.0f %.0f, with us: %s", wb.player_name and wb.player_name(u.guid) or "unnamed",
            u.level or 0, u.x or obs.x, u.y or obs.y, #(c.chosen or {}) > 0 and table.concat(c.chosen, ", ") or "nobody"))
        end
      end
    end
  end
  -- 5: the call's end, once, whatever came of it.
  if c and not c.picking and not c.ended then
    local over
    if obs.dead or obs.ghost then over = "died"
    elseif obs.tick - c.sent > LONGEST then over = "lived"
    elseif #attackers(obs) == 0 and not obs.in_combat then
      c.calm = c.calm or obs.tick
      if obs.tick - c.calm >= QUIET then over = "lived" end
    else
      c.calm = nil
    end
    if over then
      c.ended, s.run = obs.tick, nil
      if over == "lived" then s.stat.lived = s.stat.lived + 1 end
      tell_all(c.chosen, "rally end " .. c.id)
      wb.log(string.format("rally: outcome %s plan=%s attackers=%d coming=%d arrived=%d arrived_alive=%d defenders_dead=%d caller=%s",
        c.id, c.plan or "fight", c.foes or 0, #(c.chosen or {}), c.arrived or 0, c.arrived_alive or 0, c.dead or 0, over))   -- (a call from before #190 has no plan)
    end
  end
  -- Running (life.lua flees toward the guards): where we are now, every 20 s while attacked.
  if c and c.plan == "fight" and #c.chosen > 0 and not c.ended and not obs.dead and not obs.ghost and obs.tick - (c.moved or c.sent) >= MOVED
     and obs.tick - c.sent < LONGEST and #attackers(obs) > 0 then
    c.moved = obs.tick
    tell_all(c.chosen, string.format("rally where %s %d %.0f %.0f", c.id, obs.map, obs.x, obs.y))
  end
  if c and c.ended and obs.tick - c.ended > 240 then
    s.call = nil                                   -- Long over: late news of its defenders is in.
  end
  if obs.dead or obs.ghost or not WORLD[obs.map] then return end
  local foes = attackers(obs)
  if #foes == 0 then return end
  local high, total = 0, 0
  for _, f in ipairs(foes) do high, total = math.max(high, f.level), total + f.level end
  local falling = rate >= 0.04 * obs.max_health or left < 12
  local outmatched = #foes >= 2 or high >= obs.level + 3 or obs.health < 0.5 * obs.max_health or total >= 1.5 * obs.level
                     or falling
  if not outmatched then return end
  if s.called_at and obs.tick - s.called_at < CALL_EVERY and obs.tick >= s.called_at then return end
  if s.call and not s.call.ended then return end  -- One call at a time.
  local dir = directory(obs, s)
  if #dir == 0 then return end
  s.called_at, s.n = obs.tick, s.n + 1
  local id = me() .. ":" .. s.n
  s.call = { id = id, sent = obs.tick, need = math.min(#foes + 1, MOST), offers = {}, picking = true, arrived = 0,
             foes = #foes, total = total, high = high }
  s.stat.calls = s.stat.calls + 1
  tell_all(dir, string.format("rally help %s %d %.0f %.0f %d %d %d", id, obs.map, obs.x, obs.y, #foes, high, obs.level))
end

-- 2: whether this defender may answer a call now.
local function free(obs, s)
  if not M.defends or M.aloft or obs.dead or obs.ghost or obs.in_combat or not WORLD[obs.map] then return false end
  if obs.health < 0.6 * obs.max_health then return false end
  for _, a in ipairs(obs.auras or {}) do if a.spell == 15007 then return false end end   -- Resurrection Sickness
  if s.answer then return false end
  if not M.watching and s.answered_at and obs.tick - s.answered_at < ANSWER_EVERY and obs.tick >= s.answered_at then return false end
  for _, m in ipairs(obs.party or {}) do
    if m.name and wb.is_ours and not wb.is_ours(m.name) then return false end    -- a person's party: theirs
  end
  return true
end

-- Away from a town for the hour, we help those we travel with and are not drawn back:
-- a place counts only when it is nearer to us than that town is (Thrall, 25 Dec). Nor, once
-- we are out of it, when it lies in the 1,500 yd closed round that town: from Aerie Peak,
-- 1,934 yd off, Tolsyn answered a caller 1,375 yd away on the road back.
local SHUT = 1500
local function homeward(obs, x, y)
  local h = M.shun
  if not (h and h.map == obs.map) then return false end
  local place, off = { x = x, y = y }, apart(obs, h)
  return apart(obs, place) >= off or (off >= SHUT and apart(place, h) < SHUT)
end

function M.heard(peer, text)
  if string.sub(text, 1, 6) ~= "rally " then return false end
  local s = store()
  local obs = last
  local word, id = string.match(text, "^rally (%a+) (%S+)")
  if word == "help" and obs then
    local map, x, y, n, high, level = string.match(text, "^rally help %S+ (%d+) (%S+) (%S+) (%d+) (%d+) (%d+)")
    map, x, y, n, high, level = tonumber(map), tonumber(x), tonumber(y), tonumber(n), tonumber(high), tonumber(level)
    if not (map and x and y) or map ~= obs.map or not free(obs, s) then return true end
    -- Up to nine levels under the highest attacker we still offer: alone we would be no
    -- match, but the caller weighs all who come together (see weight below).
    if obs.level < high - UNDER or obs.level > level + 10 then return true end
    local yards = apart(obs, { x = x, y = y })
    if yards > REACH or homeward(obs, x, y) then return true end
    s.offer = { id = id, peer = peer, map = map, x = x, y = y, at = obs.tick }
    s.stat.offered = s.stat.offered + 1
    local speed = math.max(obs.run_speed or 7, 7)
    wb.tell(peer, string.format("rally coming %s %.0f %d %.0f%s", id, yards, obs.level, yards / speed + 2, M.watching and " w" or ""))
  elseif word == "coming" then
    local c = s.call
    if c and c.id == id and c.picking then
      local yards, level, seconds = string.match(text, "^rally coming %S+ (%S+) ?(%d*) ?([%d.]*)")
      c.offers[#c.offers + 1] = { name = peer, yards = tonumber(yards) or REACH, level = tonumber(level) or 0,
                                  seconds = tonumber(seconds), watch = string.match(text, " w$") ~= nil }
    end
  elseif (word == "you" or word == "meet") and obs then
    local o = s.offer
    if word == "meet" and o and o.id == id then    -- Its refuge may be the very inn we left.
      local _, x, y = string.match(text, "^rally meet %S+ (%d+) (%S+) (%S+)")
      if tonumber(x) and tonumber(y) and homeward(obs, tonumber(x), tonumber(y)) then s.offer = nil return true end
    end
    if o and o.id == id and free(obs, s) then
      s.answer = { id = id, peer = o.peer, map = o.map, x = o.x, y = o.y, z = obs.z, at = obs.tick }
      if word == "meet" then                       -- At the caller's refuge: wait there for it.
        local map, x, y = string.match(text, "^rally meet %S+ (%d+) (%S+) (%S+)")
        if tonumber(map) == o.map and tonumber(x) and tonumber(y) then
          s.answer.x, s.answer.y, s.answer.hold = tonumber(x), tonumber(y), true
        end
      end
      s.offer, s.answered_at = nil, obs.tick
      s.stat.answered = s.stat.answered + 1
      wb.log(string.format("rally: answering %s's call (%s), %.0f yd", o.peer, word == "meet" and "meet at its refuge" or "fight",
        apart(obs, s.answer)))
    end
  elseif word == "where" then
    local a = s.answer
    local map, x, y = string.match(text, "^rally where %S+ (%d+) (%S+) (%S+)")
    if a and a.id == id and tonumber(map) == a.map and tonumber(x) and tonumber(y) then
      local moved = math.sqrt((a.x - tonumber(x)) ^ 2 + (a.y - tonumber(y)) ^ 2)
      a.x, a.y = tonumber(x), tonumber(y)
      if moved > 30 then a.arrived = nil end       -- It ran: after it.
    end
  elseif word == "there" then
    local c = s.call
    if c and c.id == id then
      c.arrived = c.arrived + 1
      if obs and not obs.dead and not obs.ghost and not c.ended then c.arrived_alive = (c.arrived_alive or 0) + 1 end
    end
  elseif word == "done" then
    local c = s.call
    if c and c.id == id and string.match(text, "(%S+)$") == "dead" then c.dead = (c.dead or 0) + 1 end
  elseif word == "end" then
    local a = s.answer
    if a and a.id == id then a.ended = true end
  end
  return true
end

-- 4: riding to the place and fighting there.
local function answer(obs, s)
  local a = s.answer
  if not a then return false end
  local function finish(outcome)
    wb.tell(a.peer, "rally done " .. a.id .. " " .. outcome)
    wb.log(string.format("rally: %s's call over: %s", a.peer, outcome))
    s.answer = nil
  end
  if obs.dead or obs.ghost then finish("dead") return false end
  if s.run then finish("left") return false end   -- Our own call says run: our own life first (Rexxar, 23 Dec).
  if obs.map ~= a.map or obs.tick - a.at > LONGEST or obs.tick < a.at then finish("left") return false end
  -- Riding to it, and its place is now no nearer than the town we stay away from: it ran
  -- for that inn ("where"), or the leave began on the way (Rexxar). Beside it we stay.
  if not a.arrived and not obs.in_combat and homeward(obs, a.x, a.y) then finish("left") return false end
  if a.ended and not obs.in_combat then finish(a.arrived and "won" or "left") return false end   -- The caller's call is over.
  local enemy
  for _, u in ipairs(obs.units or {}) do
    if u.is_player and u.hostile and not u.dead and apart(u, a) < 60 and (not enemy or u.distance < enemy.distance) then enemy = u end
  end
  local near = apart(obs, a)
  if near > 60 and not a.arrived then
    if not obs.in_combat then
      local how = travel.to(obs, { map = a.map, x = a.x, y = a.y, z = a.z }, 40)
      if how == "stuck" then finish("left") return false end
      return true
    end
    return false                                   -- A fight on the way is the day's own to fight.
  end
  if not a.arrived then
    a.arrived = obs.tick
    if not a.told_there then a.told_there = true wb.tell(a.peer, "rally there " .. a.id) end
  end
  if enemy then
    a.quiet = nil
    if near > LEASH then finish("left") return false end
    combat.fight(obs, enemy)
    return true
  end
  if a.hold then                                   -- Waiting at the refuge till the caller's call ends.
    if obs.moving then wb.stop() end
    return true
  end
  a.quiet = a.quiet or obs.tick
  if obs.tick - a.quiet > QUIET then finish("won") end
  return false
end

-- Our faction's characters that published a town, ourselves included (from the last pass of the directory).
-- The same table until a pass, our town, our keenness or our map changes it: watch.lua
-- keeps its order by it. Read it, do not write to it.
local listed = {}
function M.roster(obs)
  local s, list = store(), {}
  if not s.roster then return nil end            -- Not read yet.
  local a, map = M.about or {}, obs and obs.map
  if listed.of == s.roster and listed.n == #s.roster and listed.town == a.town and listed.keen == (a.keen == true) and listed.map == map then return listed.list end
  listed = { of = s.roster, n = #s.roster, town = a.town, keen = a.keen == true, map = map, list = list }
  for _, r in ipairs(s.roster or {}) do list[#list + 1] = r end
  if M.about and M.about.town then
    list[#list + 1] = { name = me(), town = M.about.town, keen = M.about.keen == true, map = obs and obs.map }
  end
  return list
end

function M.step(obs)
  local s = store()
  s.defending = s.answer ~= nil and true or nil   -- Read by life.lua: a defender on a call does not flee.
  last = obs
  publish(obs, s)
  scan(obs, s)
  call(obs, s)
  if s.offer and obs.tick - s.offer.at > 40 then s.offer = nil end   -- Not chosen.
  local busy = answer(obs, s)
  s.defending = s.answer ~= nil and true or nil
  return busy
end

function M.report()
  local st = store().stat
  return string.format("calls=%d offered=%d answered=%d lived=%d", st.calls, st.offered, st.answered, st.lived)
end

return M
