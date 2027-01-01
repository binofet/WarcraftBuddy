-- A dungeon party. The same file runs on every member; the first name in
-- instances.lua leads and tanks, and tells the others over the peer bus what
-- the party is doing, where, and which enemy to kill.
--
--   wb ctl <name> brain use lua:/path/to/dungeon/party.lua
--   wb ctl <name> brain input rest | go
--   wb ctl <member> brain input bench         leave the party and stand by (go: come back)
--   wb ctl <each> brain input party <tank> <healer> <three more> <dungeon>   five of no list, one run (chance.lua)
--   wb ctl <leader> brain input guest <name>  invite one who plays by hand (guest none: no more)
--
-- What the party is doing (`phase`):
--   travel  everyone to the meeting place at the entrance
--   enter   through the portal
--   ready   gathering, mending and drinking before the next move
--   walk    on to the next stop
--   sap     before a pull: a rogue takes one enemy (`sleeper`) out of it; the others wait
--   pull    the leader fetches a pack; the others wait at `anchor`
--   shoot   one casts at us out of a full room: the ranged answer, tank and rogue stay
--   fight
--   down    the leader is dead; the others hold where they are
--   leave   out through the portal, then a new party for a new copy
memory = memory or {}
memory.heard = memory.heard or {}
memory.stop = memory.stop or 1
memory.run = memory.run or { n = 0 }

local data = include("instances")
local field = include("field")
local camp = include("camp")
camp.beside = function(obs, below) return include("ward_heal").rest(obs, below, camp.press) end   -- a dungeon's alone: the raid has no such file
local combat = include("combat")
local class = include("class")
local tank = include("raid/tank")
local raise = include("raid/raise")
local mend = include("raid/mend")
local talents = include("talents")
-- Potions from our own artisans (Malfurion's supply.lua): an order by word,
-- a sale by hand at a meeting place or a parcel by post. Without the file,
-- or with it broken, the party goes on as before.
local has_supply, supply = pcall(include, "supply")
if not has_supply or type(supply) ~= "table" then supply = nil end

local me = string.lower(wb.name)
local party = data.party_of(me) or include("chance").party(data, me)   -- or five who met by themselves (chance.lua)
local leading = party ~= nil and party[1] == me
-- The leader may be sent elsewhere by hand (input "instance <key>"); that holds across reloads,
-- and across a restart, which empties memory, through what is kept (dgh, 2026-12-23 17:10: a
-- restart sent the party back to its default, the Wailing Caverns on another continent).
if party and not memory.instance and wb.kept then
  local k = wb.kept()
  if type(k) == "table" and type(k.assigned) == "string" and data.instances[k.assigned] then memory.instance = k.assigned end
  -- and whether a lead's order named it (kept beside it): such an instance
  -- is never changed for another by an unanswered ask.
  if type(k) == "table" and type(k.ordered) == "string" and k.ordered == memory.instance then memory.ordered = k.ordered end
end
if party and memory.instance and data.instances[memory.instance] then party.instance = memory.instance end
local here = party and data.instances[party.instance]
-- A run's worth of drink for a mana user: more bosses, more rests.
if here then camp.run_drinks = include("places").drinks(here) end
camp.keep_all = party ~= nil and party.raid == true   -- the raid's fives: their gear and goods stay as the raid left them
camp.tank = leading   -- the leader is the tank: its best arms are not sold (arms.lua)
if camp.keep_all then memory.gear_kept = true end   -- and combat.lua's own dressing (raid/raid.lua sets the same)

-- The fixed head of every ask to be placed, for whoever watches the logs
-- (Thrall, 2026-12-24 09:50: "a party must not stand unseen").
-- "Shopped since the last run" outlives a restart through what is kept
-- (dga 2026-12-25 02:21:53: restarted four minutes after a full round, the
-- mark gone with memory, a town asked for again). Kept as the clock's time
-- of the round; good for an hour, and until a run starts.
local function keep_shopped(time)
  if not (wb.keep and wb.kept) then return end
  local k = wb.kept()
  if type(k) ~= "table" then k = {} end
  if k.shopped == time then return end
  k.shopped = time
  wb.keep(k)
end
if party and wb.kept then
  local k = wb.kept()
  if type(k) == "table" and type(k.shopped) == "number" then memory.shopped_kept = k.shopped end
end

local function place_us(what)
  memory.place_asked = memory.now   -- a wait, for the standstill alarm
  if party and party.single then return include("chance").ask() end
  return string.format("PLACE US %s %s: ", me, what or tostring(memory.instance or (party and party.instance) or "?"))
end

local function say(obs, text)
  wb.log(string.format("DG %.1f %s", obs.time, text))
end

-- How far from an instance's door a walk to it is the party's own: 1,500
-- yards, or 200 past the farthest inn the row names to bind at on the
-- door's map. Beyond it the party asks to be placed. An inn with a road of
-- its own (`by`, road.lua) does not widen it: from there the road is walked.
local function door_walk(here)
  local limit = 1500
  local out = type(here) == "table" and here.outside
  local inns = type(here) == "table" and type(here.hearth_out) == "table" and here.hearth_out.inn
  if type(inns) == "table" and type(out) == "table" and (out.meet or out.door) then
    local d = out.meet or out.door
    for _, p in pairs(inns) do
      if type(p) == "table" and p.map == out.map and not p.by and type(p.x) == "number" and type(p.y) == "number" then
        limit = math.max(limit, math.sqrt((p.x - d.x) ^ 2 + (p.y - d.y) ^ 2) + 200)
      end
    end
  end
  return limit
end

local function count(what, n)
  memory.run[what] = (memory.run[what] or 0) + (n or 1)
  -- A death in the fight a failed Sap began, whoever told us of it. (Paxbel,
  -- Stratholme, 2026-12-26 06:28:33, twelve seconds after one: told by the
  -- dead one's own word, and the run's line said sap_fail_deaths=0.)
  local sf = memory.sap_failed
  if what == "deaths" and type(sf) == "table" and sf.fight ~= nil and sf.fight == memory.run.pulls then
    memory.run.sap_fail_deaths = (memory.run.sap_fail_deaths or 0) + 1
  end
  if what == "deaths" and leading then include("hold").death() end
end

-- ------------------------------------------------------------ tank story
-- Each of us keeps its own last twenty presses with their times and what it
-- had targeted; the tank tells its last ten seconds of them, its rage and
-- whom each foe was on, when one of us dies or a foe joins on one of us not
-- the tank. "Taunt not pressed" and "Taunt not possible" look alike in a
-- run line (dga at Dextren Ward, 2026-12-23 17:05-17:06: five came in two
-- seconds, one on the healer, the tank dead; his presses were gone by the
-- time anyone looked). Kept in memory.run, so each run starts afresh.
local function note_presses(obs)
  local r = memory.run
  if type(r) ~= "table" then return end
  if type(r.pressed) ~= "table" then r.pressed = {} end
  local ring = r.pressed
  for i = #(obs.presses or {}), 1, -1 do
    local p = obs.presses[i]
    local known
    for _, k in ipairs(ring) do if k.id == p.id then known = k end end
    if known then
      known.stage, known.reason = p.stage, p.reason
    elseif p.id then
      local f = p.spell and wb.spell(p.spell)
      local on
      if obs.target then
        for _, u in ipairs(obs.units) do if u.guid == obs.target then on = u.name or tostring(u.entry) end end
      end
      ring[#ring + 1] = { id = p.id, name = f and f.name or tostring(p.spell), at = obs.time - (p.age or 0), on = on or "-",
                          stage = p.stage, reason = p.reason }
      if #ring > 20 then table.remove(ring, 1) end
    end
  end
end

local function tank_story(obs, why)
  local r = memory.run
  if type(r) ~= "table" or (type(r.story_at) == "number" and obs.time - r.story_at < 5 and obs.time >= r.story_at) then return end
  r.story_at = obs.time
  -- The whole fight, not its last ten seconds (Thrall, dgh SFK 22:48: "pressed
  -- in 10 s: Sunder" read as one press, where Bloodrage, Thunder Clap,
  -- Demoralizing Shout and Taunt had all gone earlier in it). Counted by
  -- spell and target; refused ones listed with their reason.
  local f = memory.fighting
  local since = (type(f) == "number" and f <= obs.time and obs.time - f < 180) and f or obs.time - 10
  local order, n, refused = {}, {}, {}
  for _, k in ipairs(type(r.pressed) == "table" and r.pressed or {}) do
    if k.at >= since then
      if (k.reason or 0) ~= 0 or k.stage == "failed" then
        refused[#refused + 1] = string.format("%s on %s r%s", k.name, k.on, tostring(k.reason or "?"))
      else
        local key = k.name .. " on " .. tostring(k.on)
        if not n[key] then order[#order + 1] = key end
        n[key] = (n[key] or 0) + 1
      end
    end
  end
  local pressed = {}
  for _, name in ipairs(order) do pressed[#pressed + 1] = n[name] > 1 and string.format("%s x%d", name, n[name]) or name end
  if #refused > 0 then pressed[#pressed + 1] = "refused: " .. table.concat(refused, ", ") end
  local span = string.format("in the fight's %.0f s", obs.time - since)
  local names = { [obs.guid] = "tank" }
  for _, m in ipairs(obs.party) do names[m.guid] = string.lower(m.name or "?") end
  local on = {}
  for _, u in ipairs(obs.units) do
    if field.real(u) and u.distance < 40 and u.target and names[u.target] then
      on[#on + 1] = string.format("%s->%s", u.name or tostring(u.entry), names[u.target])
    end
  end
  local rage = obs.power_type == 1 and string.format("rage %d", math.floor((obs.power or 0) / 10)) or
               string.format("power %d/%d", obs.power or 0, obs.max_power or 0)
  say(obs, string.format("tank story (%s): %s; pressed " .. span .. ": %s; foes: %s", why, rage,
                         #pressed > 0 and table.concat(pressed, ", ") or "nothing", #on > 0 and table.concat(on, ", ") or "none"))
end

local function role_of(obs)
  if leading then return "tank" end
  if party and party.healer == me then return "healer" end   -- by name, where the class says otherwise (a druid)
  if party and party.single then return "damage" end   -- one healer, the one agreed on
  local role = data.roles[obs.class]
  return role == "tank" and "damage" or role or "damage"
end

local function near(obs, place, yards)
  local dx, dy = place.x - obs.x, place.y - obs.y
  return dx * dx + dy * dy <= yards * yards and math.abs((place.z or obs.z) - obs.z) < 12
end

-- What we last asked to walk to, whoever asked: a long walk can then say
-- what it was (dgh 04:33: four members on 1100-yard walks, away from a
-- leader 90 yards off by path, and nothing said why).
if not rawget(wb, "raw_move_to") then wb.raw_move_to, wb.raw_approach = wb.move_to, wb.approach end
wb.move_to = function(x, y, z)
  memory.approach_to = nil
  if include("mines").hold(x, y, wb.raw_move_to, leading and memory.fighting) then return true end
  memory.asked = string.format("go to %.0f %.0f, by %s", x or 0, y or 0, memory.branch or "?")
  if here and not party.escort then   -- not out of the dungeon by the way (exit_reach.lua)
    local reach = include("exit_reach")
    local o, out = reach.obs, memory.out_at
    if type(o) == "table" and o.map == here.map and not (type(out) == "number" and o.tick >= out and o.tick - out < 8) then
      local p = reach.short(o, x, y, z)
      if p then
        if (p.x - o.x) ^ 2 + (p.y - o.y) ^ 2 < 1 then if o.moving then wb.stop() end return true end   -- there already
        x, y, z = p.x, p.y, p.z
      end
    end
  end
  local door, why = include("shut_doors").before({ x = x, y = y, z = z }, false, wb.raw_approach)
  if door ~= nil then return door, why end
  return wb.raw_move_to(x, y, z)
end
-- A thing (a body, an object, a vendor; not a player or a living enemy)
-- whose way there is over 1.8 times the straight line and 15 yards more, or
-- that two approaches in a row brought no nearer, is set aside for the run:
-- the approach is refused (false, as for a refused walk), and said once.
-- (dgh SFK courtyard, 2026-12-23 21:21-23:32, Thrall's client trace: every
-- six seconds a bare approach from the foot of the steps to something on the
-- walkway at -209 2242, 28 yards off and 58 by the way back up the steps,
-- then our walk to the next stop back down: the "orders taking turns" and
-- "stuck at" there.)
local aside   -- with `set_aside`, which only it uses, in a block of their own: Lua allows this file 200 local names
do
local function set_aside(guid, seen, why, far)
  memory.aside[guid] = far and { far = seen.distance } or "still"
  wb.log(string.format("DG %.1f set aside for the run: %s at %.0f %.0f, %s", memory.now or 0, seen.name or tostring(seen.entry or guid),
                       seen.x or 0, seen.y or 0, why))
end
function aside(guid, seen, broken)
  -- Never the spirit healer: a ghost has nobody else. (dg5a, 2026-12-25
  -- 17:46:51: the third death of the evening, each time a ghost on the same
  -- spot 26 yards from it; the three first steps counted as approaches that
  -- brought nothing, and two of the five stood there as ghosts.)
  if seen and seen.spirit_healer then return false end
  if type(memory.aside) ~= "table" then memory.aside = {} end
  local a = memory.aside[guid]
  if a == "still" then return true end
  -- For its long way from where we stood: asked again whenever we stand nearer to it
  -- than then. (Degdan's five, Shadowfang Keep, 2026-12-27 09:18:12: the lever of
  -- Ashcrombe's cell, 29 yards off through the wall and 149 by the way, was set aside
  -- for the run, and only that lever opens his cell.) `true`: an older version's.
  if a == true or type(a) == "table" and type(a.far) == "number" then
    if seen and type(seen.x) == "number" and (a == true or (seen.distance or 0) < a.far) and rawget(wb, "path") then
      local route = wb.path(seen.x, seen.y, seen.z)
      if type(route) == "table" then
        if not route.partial and not ((route.length or 0) > 1.8 * seen.distance and (route.length or 0) - seen.distance > 15) then
          memory.aside[guid] = nil
          wb.log(string.format("DG %.1f no longer set aside: %s, %.0f yards off, %.0f by the way there", memory.now or 0, seen.name or tostring(seen.entry or guid),
                               seen.distance, route.length or 0))
          return false
        end
        memory.aside[guid] = { far = seen.distance }
      end
    end
    return true
  end
  if not seen or seen.is_player or (seen.hostile and not seen.dead) or type(seen.x) ~= "number" or (seen.distance or 0) <= 8 then return false end
  if rawget(wb, "path") then
    local route = wb.path(seen.x, seen.y, seen.z)
    -- One who serves (a smith, a vendor, a trainer: npc flags) is not set
    -- aside for a long way round, only for none or no nearer: a town's ramps
    -- make one (dgh Orgrimmar 2026-12-24 14:51: Urtharo 38 yards off and
    -- 135 by the way, set aside by all four members, none traded, and the
    -- party left for Gnomeregan with full bags and 15 arrows).
    local serves = type(seen.npc_flags) == "number" and seen.npc_flags > 0
    if type(route) == "table" and (route.partial or not serves and (route.length or 0) > 1.8 * seen.distance and (route.length or 0) - seen.distance > 15) then
      set_aside(guid, seen, string.format("%.0f yards off, %s", seen.distance,
                                          route.partial and "no whole way" or string.format("%.0f by the way there", route.length)), true)
      return true
    end
  end
  -- Two in a row: within two minutes of one another, else counted afresh.
  local now = memory.now or 0
  local tick = type(memory.last_tick) == "number" and memory.last_tick or nil
  if type(a) ~= "table" or type(a.d) ~= "number" or type(a.at) ~= "number" or now < a.at or now - a.at > 120 then
    memory.aside[guid] = { d = seen.distance, n = 0, at = now, tick = tick, first = tick }
    return false
  end
  a.at = now
  -- Asked for on tick after tick and no step yet: one approach, still beginning
  -- (the way is worked out off the game loop), not one that brought nothing.
  -- (Degdan's five, Uldaman, 2026-12-27 06:15:25: the Keystone 13 yards off by a
  -- straight way, set aside within the second and before the tank had moved; its
  -- door was then opened by hand, and Ironaya, whom nothing of ours could be
  -- pressed on, killed all five.) Thirty seconds of it are one that failed
  -- (Thrall's word on a way that is "planning" for ever).
  local on = tick and type(a.tick) == "number" and type(a.first) == "number" and tick >= a.tick and tick - a.tick <= 1
  -- Broken off by a walk of ours to somewhere else before the time the way takes was
  -- over (at a run, seven yards a second): no approach yet. (Degdan's five, Shadowfang
  -- Keep, 2026-12-27 15:47:38 to 15:47:40: our own looks for a pull stopped the tank
  -- twice within two seconds, twelve yards from Ashcrombe; he was set aside for the
  -- run, nobody asked him for the door, and the Keep behind it stayed shut.)
  local cut = broken and not on and tick and type(a.first) == "number" and tick >= a.first and (tick - a.first) / 4 < seen.distance / 7
  a.tick = tick
  if cut then a.first = tick return false end
  if on and tick - a.first < 120 then return false end
  a.first = tick
  if seen.distance >= a.d - 1 then
    a.n = (a.n or 0) + 1
    if a.n >= 2 then
      set_aside(guid, seen, string.format("%.0f yards off, no nearer after two approaches", seen.distance))
      return true
    end
  else
    a.d, a.n = seen.distance, 0
  end
  return false
end
end
wb.approach = function(guid, yards)
  local broken = memory.approach_to ~= guid   -- our last walk was to somewhere else
  memory.approach_to = guid
  local seen
  for _, u in ipairs(memory.seen_units or {}) do if u.guid == guid then seen = u end end
  if not seen then for _, o in ipairs(memory.seen_objects or {}) do if o.guid == guid then seen = o end end end
  if seen and include("mines").hold(seen.x, seen.y, wb.raw_move_to, leading and memory.fighting) then return true end
  local who = memory.leader_guid == guid and "the leader" or tostring(guid)
  memory.asked = seen and string.format("approach %s, in view at %.0f %.0f, by %s", who, seen.x or 0, seen.y or 0, memory.branch or "?")
                 or string.format("approach %s, not in view, by %s", who, memory.branch or "?")
  if type(memory.trace_till) == "number" and type(memory.last_tick) == "number" and memory.last_tick <= memory.trace_till then
    wb.log(string.format("DG %.1f trace: approach %s%s, %s yards, by %s", memory.now or 0, seen and (seen.name or tostring(seen.entry)) or who,
                         seen and string.format(" at %.0f %.0f %.0f", seen.x or 0, seen.y or 0, seen.z or 0) or "",
                         seen and seen.distance and string.format("%.0f", seen.distance) or "?", memory.branch or "?"))
  end
  -- One of ours whom the list of units left out (it holds the nearest 24) is known from the party's frames.
  local place = seen
  if not place then for _, m in ipairs(memory.seen_party or {}) do if m.guid == guid and type(m.x) == "number" and (m.x ~= 0 or m.y ~= 0) then place = m end end end
  local door, shut = include("shut_doors").before(place, place and place.hostile and not place.dead, wb.raw_approach)
  if door ~= nil then return door, shut end
  if guid ~= memory.leader_guid and aside(guid, seen, broken) then return false end
  local ok, why = wb.raw_approach(guid, yards)
  if not ok and include("no_step").walk(seen, yards, why, wb.raw_move_to) then return true end   -- refused, and yet a whole way there
  return ok, why
end

-- Walks to a place. A refusal is reported, at most every ten seconds; the
-- third "no path" to the same place is said once and marks it unreachable
-- (memory.unreachable), for the leader to do something else.
-- Two orders taking turns: a destination more than 30 yards from the one
-- before, within fifteen seconds, said with both callers, once in thirty
-- seconds (dgh SFK run 3, 2026-12-23 21:24: Thrall saw the leader walk 17
-- yards down toward Razorclaw and be turned back toward a point 40 yards
-- behind every 8-10 seconds). `why` names the caller.
local function note_flip(obs, place, why)
  -- Plain follow orders are not named: one trailing a moving leader always
  -- takes a new place each few seconds (Thrall, 21:51).
  if not why then return end
  -- Inside only, and not in the ten seconds after a fight, when the anchor
  -- gives way to the walk; nor seeking from one place to the next (Thrall,
  -- 21:53: the line fired on every fight's end on the road to the smith).
  if not here or obs.map ~= here.map then return end
  if type(memory.fought_at) == "number" and obs.time - memory.fought_at < 10 and obs.time >= memory.fought_at then return end
  local last = memory.go_last
  if type(last) == "table" and last.why == why and string.sub(why, 1, 4) == "seek" then
    memory.go_last = { x = place.x, y = place.y, tick = obs.tick, why = why }
    return
  end
  -- Turns, not one turn: the place before the last one is gone back to
  -- (within 30 yards of it, half a minute). One change of order is how a
  -- walk becomes a withdrawal before a pull (dga Gnomeregan 2026-12-24
  -- 17:41-17:50: five such lines in nine minutes, "walk to stop 2, then
  -- withdraw from the next lot", each followed by the pull as meant).
  local prev = memory.go_prev
  local back = type(prev) == "table" and type(prev.x) == "number" and type(prev.tick) == "number" and obs.tick >= prev.tick and
               obs.tick - prev.tick < 120 and ((place.x - prev.x) ^ 2 + (place.y - prev.y) ^ 2) <= 900
  if back and type(last) == "table" and type(last.x) == "number" and type(last.tick) == "number" and obs.tick - last.tick < 60 and
     obs.tick >= last.tick and ((place.x - last.x) ^ 2 + (place.y - last.y) ^ 2) > 900 and
     (type(memory.flip_said) ~= "number" or obs.tick - memory.flip_said > 120 or obs.tick < memory.flip_said) then
    memory.flip_said = obs.tick
    count("flips")
    say(obs, string.format("orders taking turns: %s to %.0f %.0f, then %s to %.0f %.0f, %.0f s apart; at %.0f %.0f %.0f",
                           tostring(last.why), last.x, last.y, why or "?", place.x, place.y, (obs.tick - last.tick) / 4, obs.x, obs.y, obs.z))
  end
  if type(last) ~= "table" or last.x ~= place.x or last.y ~= place.y then
    memory.go_prev = type(last) == "table" and last or nil
    memory.go_last = { x = place.x, y = place.y, tick = obs.tick, why = why or "?" }
  end
end

-- A place in deep water: a straight swim to it
-- (client 441b460: wb.water and wb.swim_to; rawget so older builds run on).
-- Any mover goes this way, so the others follow the leader into the water
-- as they follow him on land; the breath rule above decides when to come up
-- (dgh BFD 2026-12-24 04:01: "no nearer to Lady Sarevess ... going on
-- without it", 147 yards off in the lake; the way on foot ended at its edge).
-- The water about us, flooded out a cell at a time (Thrall, 2026-12-24
-- 11:40: Blackfathom's lake by Lady Sarevess is a U, the straight line from
-- the west shore to her all dry; the way is round by water). Cells of 10
-- yards at the surface found by us, 40 asked a tick, 400 at most, once a
-- goal. Each wet cell keeps the one it was reached from.
local FLOOD_STEP, FLOOD_MAX, FLOOD_TICK = 10, 400, 40
local function flood_step(obs, key)
  local water = rawget(wb, "water")
  if not water then return nil end
  local f = memory.flood
  if type(f) ~= "table" or f.key ~= key or type(f.cells) ~= "table" or type(f.queue) ~= "table" or type(f.head) ~= "number" then
    f = { key = key, cells = {}, queue = {}, head = 1, n = 0, asked = 0, ox = obs.x, oy = obs.y }
    for di = -1, 1 do
      for dj = -1, 1 do
        local x, y = obs.x + di * FLOOD_STEP, obs.y + dj * FLOOD_STEP
        local down, depth, surface = 0, water(x, y, obs.z)
        while (type(depth) ~= "number" or depth < 1.4) and down < 15 do
          down = down + 1.5
          depth, surface = water(x, y, obs.z - down)
        end
        local id = di .. ":" .. dj
        if type(depth) == "number" and depth >= 1.4 then
          f.z = f.z or (type(surface) == "number" and surface or obs.z - down)
          f.cells[id] = { x = x, y = y, i = di, j = dj }
          f.queue[#f.queue + 1] = id
          f.n = f.n + 1
        end
      end
    end
    f.done = f.z == nil
    memory.flood = f
  end
  if f.done then return f end
  local budget = FLOOD_TICK
  while budget > 0 and f.head <= #f.queue and f.n < FLOOD_MAX do
    local c = f.cells[f.queue[f.head]]
    f.head = f.head + 1
    for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
      local ni, nj = c.i + d[1], c.j + d[2]
      local id = ni .. ":" .. nj
      if not f.cells[id] then
        local x, y = f.ox + ni * FLOOD_STEP, f.oy + nj * FLOOD_STEP
        local depth = water(x, y, f.z - 1)
        budget, f.asked = budget - 1, f.asked + 1
        if type(depth) == "number" and depth >= 1.4 then
          f.cells[id] = { x = x, y = y, i = ni, j = nj, from = c.i .. ":" .. c.j }
          f.queue[#f.queue + 1] = id
          f.n = f.n + 1
        else
          f.cells[id] = { dry = true }
        end
      end
    end
  end
  if f.head > #f.queue or f.n >= FLOOD_MAX then f.done = true end
  return f
end

-- The wet cell to land from. With wb.path_from (Thrall, 2026-12-24 11:45:
-- one question at a time, nil,"planning" until it answers): the eight cells
-- nearest the goal asked in turn, from each its shore's way on foot to the
-- goal; of those with a whole way, the least swim plus walk. Without it, or
-- no whole way from any: the nearest the goal in a straight line. Returns
-- "wait" while a question is out. The swim is the cells it was reached by.
local function flood_way(f, goal, tick)
  if not f.pick then
    local list = {}
    for id, c in pairs(f.cells) do
      if not c.dry and type(c.x) == "number" then list[#list + 1] = id end
    end
    table.sort(list, function(a, b)
      local ca, cb = f.cells[a], f.cells[b]
      return (ca.x - goal.x) ^ 2 + (ca.y - goal.y) ^ 2 < (cb.x - goal.x) ^ 2 + (cb.y - goal.y) ^ 2
    end)
    f.pick = { list = list, k = 1, asked = 0, whole = 0, since = tick }
  end
  local pk = f.pick
  local from = rawget(wb, "path_from")
  -- Some ten seconds in all, then the nearest as without it.
  if from and not pk.done and type(tick) == "number" and type(pk.since) == "number" and tick - pk.since > 40 then
    pk.done, pk.late = true, true
  end
  if from and not pk.done then
    local tries = 0
    while pk.k <= math.min(8, #pk.list) and tries < 4 do
      local c = f.cells[pk.list[pk.k]]
      local way, why = from(c.x, c.y, f.z, goal.x, goal.y, goal.z or f.z)
      tries = tries + 1
      if way == nil and why == "planning" then return "wait" end
      pk.asked = pk.asked + 1
      if type(way) == "table" and not way.partial then
        local swim, d = 0, c
        while d and d.from and swim < FLOOD_MAX do swim, d = swim + 1, f.cells[d.from] end
        local cost = swim * FLOOD_STEP + (type(way.length) == "number" and way.length or 0)
        pk.whole = pk.whole + 1
        if not pk.cost or cost < pk.cost then pk.cost, pk.best = cost, pk.list[pk.k] end
      end
      pk.k = pk.k + 1
    end
    if pk.k <= math.min(8, #pk.list) then return "wait" end
    pk.done = true
  end
  local best = f.cells[pk.best or pk.list[1] or ""]
  if not best then return nil end
  local route, c, n = {}, best, 0
  while c and n < FLOOD_MAX do
    table.insert(route, 1, { x = c.x, y = c.y, z = f.z - 0.5 })
    c, n = c.from and f.cells[c.from], n + 1
  end
  return best, route
end

local function swim_leg(obs, place)
  local water, swim_to = rawget(wb, "water"), rawget(wb, "swim_to")
  if not water or not swim_to or not wb.path or type(place.z) ~= "number" then return false end
  local depth = water(place.x, place.y, place.z)
  if type(depth) ~= "number" or depth < 1.4 then return false end
  -- Swim first, whatever the way on foot says: a whole route along the lake
  -- bed cannot be followed by one who floats (dgh BFD 2026-12-24 04:25:48:
  -- a whole route of 141 yards to Lady Sarevess, and the leader stood
  -- thirty seconds and went on without her). Refused, we walk.
  local ok, why = swim_to(place.x, place.y, place.z)
  -- Refused for a wall, the place well under the surface: in at the surface
  -- above it first, then down from there on the next try (dgh BFD 2026-12-24
  -- 05:55:24: "a wall is in the way" from the ledge to Ragdan's body 8 yards
  -- under; the straight line crossed the ledge itself).
  local _, surface = water(place.x, place.y, place.z)
  if not ok and type(surface) == "number" and surface - place.z > 2.5 and type(obs.z) == "number" and obs.z > surface - 2.5 then
    local ok2, why2 = swim_to(place.x, place.y, surface - 1.2)
    if ok2 then
      say(obs, string.format("swim: not straight to %.0f %.0f %.0f (%s): in at the surface above it first", place.x, place.y, place.z, tostring(why)))
      memory.swim = { key = "surface", x = place.x, y = place.y, z = surface - 1.2, map = obs.map, tick = obs.tick }
      return true
    end
    why = tostring(why) .. "; at the surface above it: " .. tostring(why2)
  end
  local key = string.format("%d:%d:%d", math.floor(place.x), math.floor(place.y), math.floor(place.z))
  if ok then
    if type(memory.swim) ~= "table" or memory.swim.key ~= key then
      memory.swim = { key = key, x = place.x, y = place.y, z = place.z, map = obs.map, tick = obs.tick }
      say(obs, string.format("swim: to %.0f %.0f %.0f, %.1f yards of water there, %.0f yards off", place.x, place.y, place.z, depth,
                             field.gap(obs, place)))
    end
    return true
  end
  -- Refused (begun too far from the water, a wall): walk on, toward its edge.
  if type(memory.swim_no) ~= "table" or memory.swim_no.key ~= key then
    memory.swim_no = { key = key }
    say(obs, string.format("swim: not to %.0f %.0f %.0f: %s", place.x, place.y, place.z, tostring(why)))
  end
  -- A wall, and we in the same water: under it, if the water goes there. The
  -- cells farther along our way round by the water will do as well.
  if string.find(tostring(why), "a wall is in the way", 1, true) then
    local ld, later = memory.landing, {}
    local route = type(ld) == "table" and type(ld.route) == "table" and type(ld.at) == "number" and ld.route or {}
    if route[ld and ld.at] == place then for k = ld.at + 1, #route do later[#later + 1] = route[k] end end
    if #later == 0 then later = include("ashore").later(place) end   -- on our way out by the water
    if include("dive").start(obs, place, later, say) then return true end
  end
  return false
end

-- One dead down in deep water whom the raise could not see: swim to the body
-- (dgh BFD 2026-12-24 05:46-06:00: Ragdan 8 yards under at -824 -86 -39,
-- Ragmir's Resurrection refused for want of sight from the ledge above,
-- again and again). Refused, the raise steps up on foot. True while swimming.
-- A body our raise has been refused for want of sight three minutes on end,
-- every way to it tried: told to release, and why (dgh BFD 2026-12-24
-- 05:46-06:07: Ragdan lay twenty minutes 8 yards under the ledge; Joel's
-- rule holds a release while a healer can raise, and this one could not).
local swim_to_hidden   -- with `give_up_raise`, which only it uses, in a block of their own: Lua allows this file 200 local names
do
local function give_up_raise(obs)
  if type(memory.hidden) ~= "table" then return end
  local stuck = type(memory.unraised) == "table" and memory.unraised or {}
  memory.unraised = stuck
  for _, p in ipairs(obs.party or {}) do
    local at, u = memory.hidden[p.guid], stuck[p.guid]
    if type(u) ~= "table" then u = nil end
    if p.dead and type(at) == "number" and obs.tick >= at and obs.tick - at < 240 then
      if not u or obs.tick < u.since then u = { since = at } stuck[p.guid] = u end
      if obs.tick - u.since >= 720 and not u.told and type(p.name) == "string" then
        u.told = true
        wb.tell(string.lower(p.name), "release")
        say(obs, string.format("cannot reach %s's body: the raise refused for want of sight three minutes, %.0f yards off, %.0f above or below: told to release",
                               p.name, p.distance or 0, math.abs((p.z or obs.z or 0) - (obs.z or 0))))
      end
    elseif not p.dead or (u and not (type(at) == "number" and obs.tick >= at and obs.tick - at < 240)) then
      stuck[p.guid] = nil
    end
  end
end

function swim_to_hidden(obs)
  if include("to_body").step(obs, say) then return true end
  if type(memory.hidden) ~= "table" or type(obs.z) ~= "number" then return false end
  give_up_raise(obs)
  if type(memory.swim_at) == "number" and obs.tick >= memory.swim_at and obs.tick - memory.swim_at < 8 then return obs.moving end
  for _, p in ipairs(obs.party or {}) do
    local at = memory.hidden[p.guid]
    if p.dead and type(at) == "number" and obs.tick >= at and obs.tick - at < 240 and type(p.z) == "number" and
       math.abs(p.z - obs.z) > 3 and (p.distance or 0) > 5 then
      memory.swim_at = obs.tick
      return swim_leg(obs, { x = p.x, y = p.y, z = p.z })
    end
  end
  return false
end
end

-- The swim's end, said once: where, and the breath there (for Thrall).
local function swim_end(obs)
  local w = memory.swim
  if type(w) ~= "table" or type(w.x) ~= "number" or w.done then return end
  if w.map ~= obs.map or type(w.tick) ~= "number" or obs.tick < w.tick or obs.tick - w.tick > 400 then memory.swim = nil return end
  if field.gap(obs, w) > 4 then return end
  w.done = true
  local breath, left, full = rawget(wb, "breath"), nil, nil
  if breath then left, full = breath() end
  say(obs, string.format("swim: arrived at %.0f %.0f %.0f after %.0f s; breath %s", obs.x, obs.y, obs.z, (obs.tick - w.tick) / 4,
                         type(left) == "number" and string.format("%.0f of %.0f s", left, full or 0) or "not running"))
end

-- No way on foot, outside, for the leader (Thrall, 2026-12-24 09:36: dga
-- walked a partial path from Ironforge to its end on the hill 139 yards
-- above Gnomeregan's door and stood there): a door marked cut off, between
-- it and anywhere 200 yards off; or a path whose end is more than 30 yards
-- from the goal, height counted, for a goal under 1,000 yards (past that
-- the search gives up on length alone). Not walked; said at once, asking to
-- be placed; looked at again each two minutes.
local go   -- with `no_way_on_foot`, which only it uses, in a block of their own: Lua allows this file 200 local names
do
local function no_way_on_foot(obs, place, why)
  if not leading or not here or obs.map == here.map or type(place.x) ~= "number" then return false end
  if include("by_lift").between(obs, { x = place.x, y = place.y, z = place.z or obs.z }) then memory.cutoff = nil return false end   -- a lift leads there
  local key = string.format("%d:%d", math.floor(place.x), math.floor(place.y))
  local c = memory.cutoff
  -- An answer holds where it was given: on another map, or 50 yards from
  -- there (placed), asked again (Thrall, 2026-12-24 10:01: Degdan, placed
  -- as a ghost 14 yards from Gnomeregan's portal, stood on the answer
  -- given in Kharanos).
  local tried = memory.far_ask
  if type(tried) == "table" and tried.key == key and tried.way == "none" and tried.stuck == nil and not party.single and   -- a chance five is not placed
     include("ask").stopped(obs, tried, field.gap(obs, place)) then c = nil end
  local moved = type(c) == "table" and (c.map ~= obs.map or type(c.at) ~= "table" or type(c.at.x) ~= "number" or field.gap(obs, c.at) > 50)
  if type(c) ~= "table" or moved or c.key ~= key or type(c.tick) ~= "number" or obs.tick - c.tick > 480 or obs.tick < c.tick then
    c = { key = key, tick = obs.tick, map = obs.map, at = { x = obs.x, y = obs.y, z = obs.z } }
    local out = here.outside
    local straight = field.gap(obs, { x = place.x, y = place.y, z = place.z or obs.z })
    if out and out.cut_off and out.map == obs.map and out.door then
      -- The door's side: within 200 yards, or within 600 and at its height
      -- (Gnomeregan's door: the level under the hill runs some 300 yards
      -- south of it at z 248, the door at 257; dga 09:44, 293 yards off).
      local function by_door(p)
        local d = field.gap(p, out.door)
        return d < 200 or d < 600 and type(p.z) == "number" and math.abs(p.z - out.door.z) < 30
      end
      local near_us, near_it = by_door(obs), by_door({ x = place.x, y = place.y, z = place.z or obs.z })
      if near_us ~= near_it and straight > 40 then c.no = out.cut_off end
    end
    -- The dungeon's own door over 1,500 yards off is asked for, not walked
    -- to (Thrall, 2026-12-25 02:21: the Alliance five, shopped in
    -- Ironforge, set off for the Scarlet Monastery across the other side's
    -- land). Ten minutes; then it is walked, said once.
    -- Where the row names an inn to bind at before the run, the walk from
    -- that inn is the party's own: the limit is 200 yards past the farthest
    -- such inn on the door's map (Thrall, 2026-12-25 03:14: a five placed
    -- at Ratchet's inn binds and walks the 1,480 yards to the Caverns).
    local far_limit = door_walk(here)
    if not c.no and out and out.map == obs.map and straight > far_limit and
       ((out.door and field.gap(place, out.door) < 3) or (out.meet and field.gap(place, out.meet) < 3)) then
      local fa = memory.far_ask
      if type(fa) ~= "table" or fa.key ~= key or type(fa.since) ~= "number" or obs.tick < fa.since or obs.tick - fa.since > 7200 then
        fa = { key = key, since = obs.tick }
        memory.far_ask = fa
      end
      -- Walked at once where the planner gives a whole way (Thrall,
      -- 2026-12-25 06:42, as for the shop round: the Horde five stood ten
      -- minutes in the Undercity, the Library's door 1,659 yards off).
      -- Asked off the loop, thirty seconds at most. No whole way: walked as
      -- far as it goes, said once, and asked for when that stops (ask.lua).
      if fa.way == nil and rawget(wb, "path") then
        local way, why = wb.path(place.x, place.y, place.z or obs.z)
        if way == nil and why == "planning" and obs.tick - fa.since < 120 then return false end
        fa.way = type(way) == "table" and not way.partial and "whole" or "none"
        -- From very far the planner can end on the ground over a door that lies
        -- under it: the way to there is known, and from there it finds the
        -- door. (A chance five, the Deadmines, 2026-12-25 18:39:18: the tank
        -- 3,533 yards off, "no whole way", stood and the run was given up; the
        -- way ended 26 yards from the door and 21 above it.)
        local e = fa.way == "none" and type(way) == "table" and type(way.points) == "table" and way.points[#way.points]
        if type(e) == "table" and type(e[1]) == "number" and field.gap({ x = e[1], y = e[2] }, place) < 60 then fa.way = "whole" end
        -- What stands on that way: ground eight levels or more above us is
        -- not walked over; a placement is asked for, ten minutes, then the
        -- walk all the same (nobody stands for ever), said.
        local top = fa.way == "whole" and field.way_top(obs, way) or nil
        -- No whole way and the door over 3,000 yards off: what the planner
        -- has of the way says nothing of the rest, and the rest is another
        -- land (dga, 2026-12-25 12:22:51: home in Northshire to shop, "not
        -- placed in a minute: walking the 12001 yards to Scarlet Monastery:
        -- Library", and all five dead among level 54 to 57 in the Burning
        -- Steppes by 12:28:11). Asked for ten minutes like deadly ground.
        if fa.way == "none" and straight > 3000 then
          fa.way, fa.top = "unknown", type(way) == "table" and field.way_top(obs, way) or nil
        end
        if top and top >= obs.level + 8 then
          fa.way, fa.top = "deadly", top
        elseif fa.way == "whole" then
          say(obs, string.format("%s is %.0f yards off and a whole way leads there%s: walked", tostring(here.name or party.instance), straight,
                                 top and string.format(", over ground up to level %d", top) or ""))
        end
      end
      fa.way = fa.way or "none"
      if fa.way == "whole" then
        -- walked
      elseif fa.way == "deadly" and obs.tick - fa.since < 2400 then
        c.no = string.format("%.0f yards off by a whole way over ground of level %s, far above our %d: a placement, not a walk; in ten minutes we walk it",
                             straight, tostring(fa.top), obs.level)
      elseif fa.way == "unknown" and obs.tick - fa.since < 2400 then
        c.no = string.format("%.0f yards off and no whole way, the ground between not known to us: a placement, not a walk; in ten minutes we walk it", straight)
      elseif fa.way == "none" and type(fa.stuck) == "number" and include("ask").stopped(obs, fa, straight) then
        c.no = string.format("%.0f yards off, no whole way, and the walk has got no nearer for a minute: a placement; in ten minutes we try it again", straight)
      elseif not fa.said then
        fa.said = true
        say(obs, fa.way == "none" and string.format("%s is %.0f yards off and no whole way is known: we try the walk", tostring(here.name or party.instance), straight) or
                 string.format("not placed in ten minutes: walking the %.0f yards to %s", straight, tostring(here.name or party.instance)))
      end
    end
    if not c.no and straight > 40 and straight < 1000 and rawget(wb, "path") then
      local way, refusal = wb.path(place.x, place.y, place.z or obs.z)
      -- Still planning (dgh 09:41, under the Blackfathom cliff): asked again
      -- next time, walking meanwhile.
      if not way and refusal == "planning" then return false end
      local e = way and way.partial and type(way.points) == "table" and way.points[#way.points]
      if type(e) == "table" and type(e[1]) == "number" then
        local short = math.sqrt((e[1] - place.x) ^ 2 + (e[2] - place.y) ^ 2 + (e[3] - (place.z or obs.z)) ^ 2)
        if short > 30 then c.no = string.format("the path ends at %.0f %.0f %.0f, %.0f yards short of it", e[1], e[2], e[3], short) end
      end
    end
    if c.no then
      -- A stop of the shopping list is named as such, not the dungeon
      -- (Thrall, 2026-12-24 11:50: dgh's ask at 11:46 named bfd and "stop 6"
      -- for a smith 1433 yards off).
      local what, sh, n = nil, memory.shop, 0
      -- A stop after the smith (a trainer, a seller) that nobody can walk to
      -- is left out, and the round goes on: the Alliance 23s stood in
      -- Stormwind for the mage trainer in the wizards' tower, behind a
      -- portal, asking to be placed at "the smith" (dg4a, 2026-12-25
      -- 13:49:48). Only the list's first stop is the smith, and says so.
      if type(sh) == "table" and type(sh.smith) ~= "table" and type(sh.x) == "number" and math.abs(sh.x - place.x) < 2 and
         math.abs(sh.y - place.y) < 2 then
        say(obs, string.format("no way on foot to a shop stop at %.0f %.0f %.0f: %s; left out%s", place.x, place.y, place.z or 0, c.no,
                               type(sh.after) == "table" and ", on to the next" or ", the round is done"))
        memory.shop, memory.cutoff = type(sh.after) == "table" and sh.after or false, nil
        if not memory.shop and memory.resupply then say(obs, "resupplied: back in") memory.resupply = nil end
        if obs.moving then wb.stop() end
        return true
      end
      while type(sh) == "table" and n < 12 do
        if type(sh.x) == "number" and math.abs(sh.x - place.x) < 2 and math.abs(sh.y - place.y) < 2 then
          what = string.format("%s at %.0f %.0f map %d (shopping)", n == 0 and "the smith" or "a shop stop", place.x, place.y, obs.map)
          why = n == 0 and "the smith" or "a shop stop"
          break
        end
        sh, n = sh.after, n + 1
      end
      local held = not what and type(memory.shop) ~= "table" and not_fit(obs)   -- the standstill alarm asks later
      if held == "town" then what, held = "a town (up at the spirit healer, the sickness on us)", nil end
      say(obs, (held and "short, so not asked yet: " or place_us(what)) .. string.format("no way on foot to %s at %.0f %.0f %.0f, %.0f yards: %s; not walking it: place us there, please",
                             tostring(why or "?"), place.x, place.y, place.z or 0, straight, c.no))
    end
    memory.cutoff = c
  end
  if not c.no then return false end
  if obs.moving then wb.stop() end
  return true
end

function go(obs, place, why)
  if here and obs.map ~= here.map and include("saddle").hold(obs) then memory.waited = obs.tick return end   -- not out of our own cast
  -- A place with no height (a member out of sight has none in the frames):
  -- our own, not an error every tick (dg4h Wailing Caverns 2026-12-24
  -- 23:41:01, "going to them": 76 errors from raw_move_to, the leader
  -- standing three minutes).
  if type(place.z) ~= "number" then place = { x = place.x, y = place.y, z = obs.z } end
  -- A place behind a gap in the walking map (a trainer below the mage tower
  -- of Stormwind): by the gap (gaps.lua).
  if here and obs.map ~= here.map then
    if include("by_lift").go(obs, place) then memory.waited, memory.going = obs.tick, nil return end
    local by, hold = include("gaps").by(obs, place, say)
    if hold then memory.waited = obs.tick return end
    if by then place, why = by, "by the gap" end
    -- To the door from a far inn: by the places its row names (road.lua).
    local inns = type(here.hearth_out) == "table" and here.hearth_out.inn
    local ship = include("crossing").way(obs, here)   -- or from where the ship sets us down
    if type(inns) == "table" or ship and ship.road then
      local side = ({ [2] = true, [5] = true, [6] = true, [8] = true, [10] = true })[obs.race] and "horde" or "alliance"
      local on, hold = include("road").by(obs, place, here.outside, ship and ship.road or inns[side], say, ship and ship.road and true)
      if hold then memory.waited = obs.tick return end
      if on then place, why = on, "by the road" end
    end
  end
  note_flip(obs, place, why)
  -- The last order anywhere, for the stall line (note_flip keeps only those
  -- inside; dga 09:22, a minute's stalls above Gnomeregan's door said "no
  -- goal known").
  memory.go_any = { x = place.x, y = place.y, z = place.z, why = why or "?" }
  if obs.moving and memory.going == place.x then return end
  if memory.gone and obs.tick >= memory.gone and obs.tick - memory.gone < 4 then return end
  memory.gone, memory.going = obs.tick, place.x
  -- Input "trace": for a minute every order is said with its caller ("?" for
  -- one not named) and where we stood (dgh SFK 22:12: the leader walked down
  -- the courtyard steps toward Razorclaw and back up, and no line said which
  -- order took it up).
  if type(memory.trace_till) == "number" and obs.tick <= memory.trace_till then
    say(obs, string.format("trace: %s to %.0f %.0f %.0f, %.0f yards; at %.0f %.0f %.0f", why or "?", place.x, place.y, place.z or 0,
                           field.gap(obs, place), obs.x, obs.y, obs.z))
  end
  -- A place found unreachable while we ask to be put at our instance's door
  -- (stranded(), below): not tried again every tick. We stand, and that is a
  -- wait, not a stall (dgh Orgrimmar 2026-12-24 22:01-22:06: the door asked
  -- of the planner over and over, "stalled: travel" three times, and each
  -- stall crossed the shopping off).
  local asking = memory.stranded
  if type(asking) == "table" and (asking.cut or asking.ask) and
     memory.unreachable == string.format("%d:%d", math.floor(place.x), math.floor(place.y)) then
    memory.waited, memory.going = obs.tick, nil
    if obs.moving then wb.stop() end
    return
  end
  if swim_leg(obs, place) then return end
  -- The instance's door on another map is never walked to as if its place
  -- were on ours (dgh 2026-12-25 02:20-02:27: sent to the Scarlet Monastery,
  -- map 0, from Orgrimmar on map 1; the planner found a way to those numbers
  -- on Kalimdor and the five walked 1,800 yards north into Ashenvale). It is
  -- unreachable from the first tick: the stranded ask takes it from there.
  if leading and here and here.outside and obs.map ~= here.map and here.outside.map ~= obs.map then
    local out = here.outside
    if (type(out.door) == "table" and field.gap(place, out.door) < 3) or (type(out.meet) == "table" and field.gap(place, out.meet) < 3) then
      local key = string.format("%d:%d", math.floor(place.x), math.floor(place.y))
      if memory.unreachable ~= key then
        memory.unreachable = key
        say(obs, string.format("no way to %.0f %.0f %.0f: it is on map %d, we are on map %d; not walked", place.x, place.y, place.z or 0, out.map, obs.map))
      end
      if obs.moving then wb.stop() end
      return
    end
  end
  if no_way_on_foot(obs, place, why) then return end
  if here and obs.map == here.map and include("afloat").step(obs, place, say) then return end
  local wall = why == "anchor" and leading and include("behind_wall").stop(obs, place, say)
  if wall then
    memory.going = nil
    if wall == "here" then
      if obs.moving then wb.stop() end
      memory.anchor, memory.changed = { x = obs.x, y = obs.y, z = obs.z }, true
    end
    return
  end
  local ok, why = wb.move_to(place.x, place.y, place.z)
  if not ok and why and string.find(why, "no path", 1, true) then
    local key = string.format("%d:%d", math.floor(place.x), math.floor(place.y))
    local np = memory.nopath
    if type(np) ~= "table" or np.key ~= key or type(np.n) ~= "number" then np = { key = key, n = 0 } memory.nopath = np end
    np.n = np.n + 1
    if np.n == 3 then
      memory.unreachable = key
      say(obs, string.format("no way to %.0f %.0f %.0f: three refusals (%s)", place.x, place.y, place.z, why))
    end
  elseif ok then
    memory.nopath = nil
  end
  if not ok and why and not string.find(why, "planning") and (not memory.moaned or obs.tick - memory.moaned > 40) then
    memory.moaned = obs.tick
    say(obs, string.format("cannot go to %.0f %.0f %.0f: %s", place.x, place.y, place.z, why))
  end
end
end

-- The party's instance, from the input or a fallback: kept, so that a
-- restart takes it up again.
local function set_instance(key, ordered)
  memory.ordered = ordered and key or nil
  memory.instance, party.instance, here = key, key, data.instances[key]
  camp.run_drinks = include("places").drinks(here)
  memory.stop, memory.door, memory.inside, memory.seek, memory.halt = 1, nil, nil, nil, nil
  memory.run.done, memory.phase = true, "travel"
  memory.unreachable, memory.nopath, memory.stranded = nil, nil, nil
  -- A shop picked for the old place is no shop for the new one: dga, sent
  -- to the Stockade, walked 1,700 yards back to Westfall for the drink
  -- seller queued behind its smith (2026-12-23 09:04). Asked again here.
  -- A round under way in the town we stand in is finished first (dgh
  -- Orgrimmar 2026-12-25 02:20: "instance smgy" five stops into nine dropped
  -- the four trainers left, and four went on untrained). Such a list knows
  -- its map and how far its stops were when made, and shopping() drops it
  -- by itself once we are placed elsewhere or 300 yards farther off.
  local sh = memory.shop
  if type(sh) == "table" and type(sh.map) == "number" and type(sh.made_gap) == "number" then
    wb.log("DG instance " .. tostring(key) .. ": the shop round under way is finished first")
  else
    memory.shop = nil
  end
  if wb.keep and wb.kept then
    local k = wb.kept()
    if type(k) ~= "table" then k = {} end
    k.assigned = key
    k.ordered = memory.ordered == key and key or nil
    wb.keep(k)
  end
end

-- Companions never stop: the instance's door on another continent, with no
-- way there from here (three "no path" refusals), the party goes to the
-- nearest instance on this continent its level suits, said once; with none,
-- it waits at the nearest inn and says so. The no-progress alarm is the
-- backstop, not the handler.
local function stranded(obs, u)
  if not here or party.escort then return false end   -- the owner's party: hands off
  if u then include("by_home").rest(obs, u) end
  -- Not placed after a short wait: the next dungeon we can reach, ordered or not (elsewhere.lua).
  -- A raid's five waits for its raid, a chance five gives up by itself, a run by order is that run.
  local function other()
    if not leading or party.raid or party.single or party.once then return false end
    return include("elsewhere").step(obs, party.instance, { instances = data.instances, way_top = field.way_top, say = say, take = set_instance,
                                                            busy = type(memory.shop) == "table", short = function() return not_fit(obs) end })
  end
  if obs.map ~= here.map and here.outside.map == obs.map then
    -- On its door's own map, and no way on foot to it (no_way_on_foot).
    local c, d, m = memory.cutoff, here.outside.door, here.outside.meet
    if type(c) == "table" and c.no and (d and c.key == string.format("%d:%d", math.floor(d.x), math.floor(d.y)) or
                                        m and c.key == string.format("%d:%d", math.floor(m.x), math.floor(m.y))) then
      if other() then return true end
    elseif type(memory.shop) ~= "table" then include("elsewhere").over() end
  elseif obs.map == here.map then include("elsewhere").over() end
  if obs.map == here.map or here.outside.map == obs.map then
    -- Placed: what was asked and what could not be reached are over.
    if type(memory.stranded) == "table" and (memory.stranded.cut or memory.stranded.ask) then
      memory.stranded, memory.unreachable, memory.nopath = nil, nil, nil
    end
    return false
  end
  local door, meet = here.outside.door, here.outside.meet
  local function key(p) return string.format("%d:%d", math.floor(p.x), math.floor(p.y)) end
  if memory.unreachable ~= key(door) and memory.unreachable ~= key(meet) then return false end
  -- An instance whose door cannot be walked to from anywhere (instances.lua,
  -- outside.cut_off) is reached by being placed: asked for once in five
  -- minutes, the shops meanwhile, and after the first five the next one we can
  -- reach (elsewhere.lua, which never takes another such door).
  if here.outside.cut_off then
    if other() then return true end
    local at = type(memory.stranded) == "table" and memory.stranded.cut == party.instance and memory.stranded.at
    if (type(at) ~= "number" or obs.time < at or obs.time - at >= 300) and not not_fit(obs) then
      memory.stranded = { cut = party.instance, at = obs.time }
      say(obs, place_us() .. string.format("no way on foot to %s from here (map %d, its door on map %d: %s): we keep it; place us at its door, please",
                                           here.name or party.instance, obs.map, here.outside.map, tostring(here.outside.cut_off)))
    end
    return false
  end
  -- Our home lies over there too: by the stone, then on foot (by_home.lua).
  local by = u and include("by_home").go(obs, u)
  if by then return by == "go" end
  -- A lead's order names this instance: asked for by that name, the shops
  -- meanwhile, and after the wait another all the same.
  if memory.ordered == party.instance then
    if other() then return true end
    local st = memory.stranded
    if (type(st) ~= "table" or st.ask ~= party.instance or type(st.at) ~= "number" or obs.time < st.at or obs.time - st.at >= 300) and not not_fit(obs) then
      memory.stranded = { ask = party.instance, at = obs.time }
      say(obs, place_us() .. string.format("no way on foot to %s from here (map %d, its door on map %d): a lead's order names it; place us at its door, please%s",
                                           here.name or party.instance, obs.map, here.outside.map, party.raid and "" or "; in five minutes the next one we can reach"))
    end
    return false
  end
  local best, far
  for k, inst in pairs(data.instances) do
    local lv = inst.levels
    -- The one we stand inside counts first (dgh, 2026-12-23 21:40: restarted
    -- inside Shadowfang Keep with Wailing Caverns kept, "no instance for
    -- level 26 on this map", off to the inn).
    local inside = inst.map == obs.map
    if k ~= party.instance and inst.outside and (inside or inst.outside.map == obs.map and include("elsewhere").open(obs, inst)) and type(lv) == "table" and
       obs.level >= (inside and lv[1] or include("next").from(k, inst)) and obs.level <= lv[2] then
      local d = inside and 0 or field.gap(obs, inst.outside.door)
      if not far or d < far then best, far = k, d end
    end
  end
  -- Another instance only after asking: five minutes to be placed at the
  -- one we were given, the shops meanwhile (dg4a Ironforge 2026-12-24
  -- 21:51:11: twenty seconds after the five were formed for the Wailing
  -- Caverns, "The Deadmines instead", and after the shops 2000 yards on
  -- foot toward it). The one we stand inside is taken at once, as before.
  if best and far > 0 then
    local st = memory.stranded
    if type(st) ~= "table" or st.ask ~= party.instance or type(st.at) ~= "number" or obs.time < st.at then
      if not_fit(obs) then return false end
      memory.stranded = { ask = party.instance, at = obs.time }
      say(obs, place_us() .. string.format("no way on foot to %s from here (map %d, its door on map %d): place us at its door, please; in five minutes %s instead, %.0f yards off",
                                           here.name or party.instance, obs.map, here.outside.map, data.instances[best].name or best, far))
      return false
    end
    if obs.time - st.at < 300 then return false end
    -- Not in the middle of a shop round: the change of instance waits for
    -- the list to end (dgh Orgrimmar 2026-12-25 02:41: asked at
    -- Splintertree, placed in a city to train, the five minutes running
    -- out three stops into the round).
    if type(memory.shop) == "table" then return false end
  end
  if best then
    say(obs, string.format("no way to %s from here (map %d, its door on map %d): %s instead, %.0f yards off", here.name or party.instance,
                           obs.map, here.outside.map, data.instances[best].name or best, far))
    set_instance(best)
    return true
  end
  local inn = (wb.services and wb.services(0x10000, 0, 1) or {})[1]
  if type(memory.stranded) ~= "table" then
    memory.stranded = {}
    say(obs, string.format("no way to %s from here and no instance for level %d on this map: waiting at the inn%s", here.name or party.instance,
                           obs.level, inn and string.format(", %.0f yards off", field.gap(obs, inn)) or " (none known here)"))
  end
  memory.waited = obs.tick
  if inn and not near(obs, inn, 5) then go(obs, inn) elseif obs.moving then wb.stop() end
  return true
end

-- A fight ends a walk: what is on us runs along otherwise.
local function engage(obs, target)
  if target and include("held_back").is(target.guid) then return end   -- not finished off where it stands
  if memory.going then
    memory.going = nil
    if obs.moving then wb.stop() end
  end
  if target then include("wake").pet(obs, target, say) end   -- the pet not into a camp that sleeps
  combat.fight(obs, target)
end

-- Through a portal. The trigger fires on stepping in, so if we stand in it
-- and nothing happened, step out and try again.
-- `why` names the caller; the first step toward a door is said, once in
-- twenty seconds a caller (dgh SFK 21:48:03: the leader walked 125 yards
-- out of the keep and no line said why).
-- On our way out: the leader leaving or for supplies; a member with word,
-- sent since we came in, of the leader leaving or on the other side.
local function going_out(obs)
  if leading then return memory.phase == "leave" or memory.resupply and true or false end
  local st = memory.orders
  if type(st) ~= "table" or type(st.time) ~= "number" or obs.time - st.time > 6 or obs.time < st.time then return false end
  if type(memory.arrived_time) == "number" and st.time < memory.arrived_time then return false end
  return st.phase == "leave" or (st.map ~= nil and st.map ~= obs.map)
end

-- Leaving by the hearthstone, where the instance's row says the exit cannot
-- be walked to from this height (instances.lua, hearth_out = { above = z }).
-- Out of a fight, standing: the stone is used, fifteen seconds allowed for
-- its cast, three tries; refused three times (its hour not over), the walk
-- to the exit is tried as before and the standstill alarm asks for us.
-- The stone is looked for in everything we hold: obs.items stops at 64.
-- (Vendan's five, Stratholme, 2026-12-26 02:25:52: 81 to 93 items each, the
-- stone the 65th to the 77th, "none", and out on foot through the dead side.)
-- True while it holds this tick.
local function hearth_out(obs)
  local h = here and here.hearth_out
  if type(h) ~= "table" or type(h.above) ~= "number" or obs.map ~= here.map or type(obs.z) ~= "number" or obs.z <= h.above then return false end
  if obs.in_combat or obs.dead or obs.ghost then return false end
  -- A row whose way out is only cut off further in: from where a whole way
  -- leads to the exit, we walk. (Oulsyn, the Slave Pens, 2026-12-26 08:10:00:
  -- 129 yards from the exit, the stone ready, home by it, and the four at the
  -- door without their hunter.) Looked at every five seconds.
  local pressed = type(memory.hearth) == "table" and memory.hearth.at
  pressed = type(pressed) == "number" and obs.tick >= pressed and obs.tick - pressed < 60   -- the cast runs: not broken off
  if h.walk and not pressed and wb.path and here.exit then
    local w = memory.walk_out
    if type(w) ~= "table" or type(w.at) ~= "number" or obs.tick < w.at or obs.tick - w.at >= 20 then
      local way, why = wb.path(here.exit.x, here.exit.y, here.exit.z)
      if not way and why == "planning" then return false end   -- not known yet: the walk till then
      w = { at = obs.tick, whole = type(way) == "table" and way.partial == false }
      memory.walk_out = w
    end
    if w.whole then return false end
  end
  local m = memory.hearth
  -- Its hour not over, by the server's own word: the walk meanwhile, and the
  -- stone as soon as it is ready. (dg5h, the Slave Pens, 2026-12-26 07:34:37:
  -- three tries refused, then given up for good; three of the five stood at
  -- the end of the walk ten minutes and more.)
  -- Given up before this rule was loaded: asked afresh. (`at` moves with every
  -- tick then and looked like a press under way: the same three, 07:50.)
  if type(m) == "table" and m.said and not m.ready then m = nil end
  local ok, left = pcall(wb.cooldown, 8690)
  left = ok and type(left) == "number" and left or 0
  if left > 1.5 and not (type(m) == "table" and type(m.at) == "number" and obs.tick >= m.at and obs.tick - m.at < 60) then   -- a second and a half: every spell's own pause
    if type(m) ~= "table" or not m.later then say(obs, string.format("the hearthstone is ready in %.0f minutes: the walk to the exit meanwhile", left / 60)) end
    memory.hearth = { at = -1000, n = 0, later = true }
    return false
  end
  if type(m) ~= "table" or type(m.at) ~= "number" or type(m.n) ~= "number" or obs.tick < m.at or obs.tick - m.at > 2400 then m = { at = -1000, n = 0 } end
  if m.n >= 3 then
    if not m.said then
      m.said, m.ready = true, true
      say(obs, "the hearthstone did not take us out in three tries (its hour not over?): the walk to the exit instead")
    end
    m.at = obs.tick   -- stays given up for this leaving
    memory.hearth = m
    return false
  end
  if obs.tick - m.at < 60 then   -- pressed: the cast runs
    memory.hearth = m
    memory.waited = obs.tick
    return true
  end
  local stone
  for _, item in ipairs(camp.holdings(obs)) do
    if item.entry == 6948 and item.guid then stone = item break end
  end
  if not stone then return false end
  if m.n == 0 then   -- five stones to one place? (homes.lua)
    local way = include("homes").way(obs, party, me, here.exit, memory.now or 0, say)
    if way == "walk" then return false end
    if way == "wait" then if obs.moving then wb.stop() end memory.waited = obs.tick return true end
  end
  if obs.moving then wb.stop() memory.hearth = m return true end
  if wb.mounted and wb.mounted() then wb.dismount() memory.hearth = m return true end   -- mounted, the server refuses it: 64
  if m.n == 0 then say(obs, string.format("no way on foot from here (z %.0f, above %.0f) to the exit: out by the hearthstone, then the walk back", obs.z, h.above)) end
  wb.use_item(stone.guid)
  memory.hearth = { at = obs.tick, n = m.n + 1 }
  memory.waited = obs.tick
  return true
end

-- Home by the hearthstone, to shop there: called by the leader when no way
-- on foot leads to a smith (shopping, below), and by each member that hears
-- the leader's "hs". Out of a fight, standing: the stone is used, fifteen
-- seconds for its cast, three tries. Over when we stand somewhere else
-- (another map, or 300 yards off), when there is no stone or its hour is
-- not over, or after the tries: `memory.home_by.failed` then says so to the
-- leader's round. True while it holds this tick.
local function stone_home(obs)
  local m = memory.home_by
  if type(m) == "table" and m.heard == true and m.x == nil then m.heard, m.map, m.x, m.y = nil, obs.map, obs.x, obs.y end
  if type(m) ~= "table" or type(m.since) ~= "number" or type(m.x) ~= "number" or type(m.y) ~= "number" or type(m.n) ~= "number" or
     obs.tick < m.since or obs.tick - m.since > 360 then
    if m ~= nil and not (type(m) == "table" and m.failed) then memory.home_by = nil end
    return false
  end
  if m.failed then return false end
  if m.map ~= obs.map or (m.x - obs.x) ^ 2 + (m.y - obs.y) ^ 2 > 90000 then
    -- Somewhere else and not at home: we were placed with the stone under
    -- way, and a placement does not stop its cast. The cast is cancelled.
    -- (The Alliance 33s' priest, 2026-12-25: the stone begun 10:44:18 in
    -- the Plaguelands, placed at the Monastery 10:44:19, "server placed us
    -- at (-8950.0, -132.5, 83.5)" 10:44:28: home, 3,000 yards from the
    -- four it had just been set beside.)
    local hm, hx, hy = wb.home()
    if type(hm) == "number" and type(hx) == "number" and type(hy) == "number" and
       not (hm == obs.map and (hx - obs.x) ^ 2 + (hy - obs.y) ^ 2 < 200 * 200) then
      if include("homes").by_door(obs, m, data.instances) then   -- our own feet, not a placement: the stone from here
        m.map, m.x, m.y = obs.map, obs.x, obs.y
        memory.waited = obs.tick
        return true
      end
      if obs.casting_spell == 8690 and rawget(wb, "cancel") then wb.cancel(8690) end
      say(obs, "placed elsewhere with the hearthstone under way: the stone is off")
    else
      say(obs, "home by the hearthstone: the shopping from here")
    end
    memory.home_by = nil
    return false
  end
  if obs.in_combat and not m.fight or obs.dead or obs.ghost then return false end
  if m.fight then   -- out of a fight without a blow (stand_off.lua): struck, we defend ourselves
    if type(m.health) == "number" and obs.health < m.health then
      if obs.casting_spell == 8690 and rawget(wb, "cancel") then wb.cancel(8690) end
      say(obs, "struck: not home by the hearthstone now")
      m.failed = true
      return false
    end
    m.health = obs.health
  end
  if type(m.at) == "number" and obs.tick >= m.at and obs.tick - m.at < 60 then memory.waited = obs.tick return true end
  local stone
  for _, item in ipairs(camp.holdings(obs)) do
    if item.entry == 6948 and item.guid then stone = item break end
  end
  local ok, cd = pcall(wb.cooldown, 8690)
  if not stone or m.n >= 3 or (ok and type(cd) == "number" and cd > 0) then
    say(obs, string.format("not home by the hearthstone: %s", not stone and "no stone" or m.n >= 3 and "three tries" or
                                                               string.format("its hour is not over (%.0f s)", cd)))
    m.failed = true
    return false
  end
  if obs.moving then wb.stop() return true end
  if wb.mounted and wb.mounted() then wb.dismount() return true end   -- refused with 64 (Hoxmir and two more, three tries each, 2026-12-26)
  wb.use_item(stone.guid)
  m.at, m.n = obs.tick, m.n + 1
  memory.waited = obs.tick
  return true
end

-- The inn this instance wants us bound at before a run (instances.lua,
-- hearth_out.inn, one a side), so that leaving by the stone lands the five
-- together. Nil where the row names none.
local run_inn   -- with `HORDE`, which only it uses, in a block of their own: Lua allows this file 200 local names
do
local HORDE = { [2] = true, [5] = true, [6] = true, [8] = true, [10] = true }
function run_inn(obs)
  local h = here and here.hearth_out
  local inns = type(h) == "table" and h.inn
  if type(inns) ~= "table" then return nil end
  local p = inns[HORDE[obs.race] and "horde" or "alliance"]
  if type(p) == "table" and type(p.x) == "number" and type(p.y) == "number" and type(p.map) == "number" then return p end
end
end
-- Whether our home is somewhere else. False where it cannot be read, and
-- for twenty minutes after a binding that did not take.
local function unbound(obs)
  local inn = run_inn(obs)
  if not inn or not (rawget(wb, "home") and rawget(wb, "bind")) then return false end
  local w = memory.bind_wait
  if type(w) == "number" and obs.tick >= w and obs.tick - w < 4800 then return false end
  local m, x, y = wb.home()
  if type(m) ~= "number" or type(x) ~= "number" or type(y) ~= "number" then return false end
  return not (m == inn.map and math.abs(x - inn.x) + math.abs(y - inn.y) < 300)
end
-- By that inn and not bound there: to the innkeeper, and bind. Ten seconds
-- for the server's answer, then home is read again. True while at it.
local function bind_here(obs)
  local job = memory.binding
  if type(job) == "table" and type(job.at) == "number" and obs.tick >= job.at then
    if obs.tick - job.at < 40 then return true end
    memory.binding = nil
    if unbound(obs) then
      memory.bind_wait = obs.tick
      say(obs, "could not make the inn home (no change after ten seconds): not asked again for twenty minutes")
    else
      say(obs, "home is now the inn by " .. tostring(here and here.name or "the instance"))
    end
    return false
  end
  memory.binding = nil
  if obs.in_combat or obs.dead or obs.ghost or not unbound(obs) then return false end
  local inn = run_inn(obs)
  if obs.map ~= inn.map or field.gap(obs, inn) > 60 then return false end
  local keeper
  for _, unit in ipairs(obs.units or {}) do
    if not unit.is_player and not unit.dead and math.floor((unit.npc_flags or 0) / 65536) % 2 == 1 and
       (not keeper or (unit.distance or 99) < (keeper.distance or 99)) then keeper = unit end
  end
  if not keeper then
    -- Said once a run of ours at the inn: the Alliance five stood two
    -- minutes at Ratchet's inn and none of the five began a bind, with no
    -- line to say why (2026-12-25 04:52 to 04:54).
    if memory.no_keeper ~= inn.x then
      memory.no_keeper = inn.x
      local near_one, n = nil, 0
      for _, unit in ipairs(obs.units or {}) do
        if not unit.is_player and not unit.dead and (unit.npc_flags or 0) > 0 then
          n = n + 1
          if not near_one or (unit.distance or 99) < (near_one.distance or 99) then near_one = unit end
        end
      end
      say(obs, string.format("at the inn, %.0f yards from its place, and no innkeeper in view to bind at: %d with a trade in view, the nearest %s (flags %d) at %.0f yards",
                             field.gap(obs, inn), n, tostring(near_one and near_one.name or "none"), near_one and near_one.npc_flags or 0,
                             near_one and near_one.distance or 0))
    end
    return false
  end
  memory.no_keeper = nil
  if (keeper.distance or 99) > 4 then
    if not obs.moving then wb.approach(keeper.guid, 3) end
    return true
  end
  if obs.moving then wb.stop() return true end
  local ok, why = wb.bind(keeper.guid)
  say(obs, "binding at " .. tostring(keeper.name or "the innkeeper") .. (ok and "" or (": refused, " .. tostring(why))))
  memory.binding = { at = obs.tick }
  return true
end

local function through(obs, door, back, why)
  why = why or "through a door"
  -- The exit is inside: outside already (the stone took us), there is no
  -- walk to its numbers on another map (dg4h 2026-12-25 02:51: three on the
  -- Eastern Kingdoms were refused the Caverns' exit, "not on walkable
  -- ground", over and over).
  if here and door == here.exit and obs.map ~= here.map then
    if memory.out_said ~= obs.map then
      memory.out_said = obs.map
      say(obs, string.format("out already, on map %d: no walk to the exit", obs.map))
    end
    return
  end
  memory.out_said = nil
  if here and door == here.exit and hearth_out(obs) then return end
  if here and door == here.exit then memory.out_at = obs.tick end
  if here and door == here.exit and include("ashore").step(obs, door, { go = go, say = say, flood = flood_step }) then return end
  local key = why .. string.format(" %.0f %.0f", door.x, door.y)
  -- Said when the caller or door changes, or after twenty seconds with no
  -- walk to a door.
  if memory.through_said ~= key or type(memory.through_at) ~= "number" or obs.tick - memory.through_at > 80 or obs.tick < memory.through_at then
    say(obs, string.format("to the door at %.0f %.0f: %s, %.0f yards", door.x, door.y, why, field.gap(obs, door)))
    memory.through_said = key
  end
  memory.through_at = obs.tick
  -- At the door: within three yards of it, or standing within eight (the
  -- walk to a door's own numbers can end short of them, and one standing
  -- there was never "at the door": the Alliance 61s' priest and warlock at
  -- the Ramparts' exit, 2026-12-25 09:00:30 to 09:05: 5.8 yards from it,
  -- not taken out, no step back, four and a half minutes).
  -- Not counted while we step back: where `back` is itself within eight yards
  -- of the door the step back renewed itself every tick, for good (dg4a, the
  -- Stockade's meeting place, four yards from its door, 2026-12-25 13:35:01).
  if type(memory.step_back) == "number" and obs.tick < memory.step_back then
    memory.in_door = 0
  elseif near(obs, door, 3) or (not obs.moving and near(obs, door, 8)) then
    memory.in_door = (type(memory.in_door) == "number" and memory.in_door or 0) + 1
    if memory.in_door > 20 then
      if type(memory.step_back) ~= "number" or memory.step_back < obs.tick then
        memory.knock_n = (type(memory.knock_n) == "number" and memory.knock_n or 0) + 1
      end
      memory.step_back = obs.tick + 24
    end
  else
    memory.in_door = 0
  end
  -- The step back from a door that does not take us is eight yards, toward
  -- `back`, not the whole way to it: from an instance's exit `back` is the
  -- first stop (dgh Gnomeregan 17:41-17:43: Ragsyn stepped back from the
  -- exit toward Viscous Fallout's place, 170 yards off, into what stood between).
  if type(memory.step_back) == "number" and obs.tick < memory.step_back and back and type(back.x) == "number" then
    local dx, dy = back.x - door.x, back.y - door.y
    local len = math.sqrt(dx * dx + dy * dy)
    -- A ghost steps back a different distance each time (8, 13, 18, 23
    -- yards): the server takes a door's crossing by where it last heard us,
    -- and the same run-up crossed it the same step late five times running.
    local step = 8
    if obs.ghost and type(memory.knock_n) == "number" then step = 8 + 5 * (memory.knock_n % 4) end
    if len > step then back = { x = door.x + dx / len * step, y = door.y + dy / len * step, z = obs.z } end
    return go(obs, back, why)
  end
  go(obs, door, why)
end

-- ------------------------------------------------------------------ dead

-- The healer's word to release: one dead on another map from ours for four
-- minutes is one we cannot come to and raise (dgh SFK 22:45-22:50: the
-- priest sent out by a trigger onto the wall above the door, the tank dead
-- inside). The leader's word is the same when it lives and the healer
-- does not.
local function release_word(obs)
  if not party then return end
  -- One of a class that raises who never learned the spell says so to each of
  -- the dead, every ten seconds: it is not waited for. (Jeldan's five, the
  -- Deadmines, 2026-12-26 04:47:01 to 05:02:12: the priest dead, the druid of
  -- 21 alive with no Revive, "dead: waiting to be raised, a raiser lives" for
  -- fifteen minutes, and the run given up. Muradin's finding.)
  local spells = { [2] = "Redemption", [5] = "Resurrection", [7] = "Ancestral Spirit", [11] = "Revive" }
  if spells[obs.class] and obs.tick % 40 == 0 and (wb.spell_count() or 0) > 0 and not camp.known(spells[obs.class]) then
    for _, m in ipairs(obs.party or {}) do
      if m.dead and m.online ~= false and type(m.name) == "string" then wb.tell(string.lower(m.name), "cannot raise") end
    end
  end
  local speaker = role_of(obs) == "healer" and raise.can(obs.class)
  if not speaker and leading then
    speaker = true
    for _, h in pairs(memory.heard or {}) do
      if type(h) == "table" and h.role == "healer" and not h.dead then speaker = false end
    end
  end
  -- Both dead: whoever else can raise answers for itself, that it cannot come (far_body.lua, stand_in);
  -- held in combat too, for nobody is left whose fight that would be.
  local word_of = "release"
  if not speaker and not leading and include("far_body").stand_in(obs, party) then speaker, word_of = true, "cannot raise" end
  if not speaker then return end
  -- A healer whose class raises but who knows no such spell says so, and
  -- gives each of the dead the word at once: nobody waits on a raise that
  -- cannot come. Not while another of ours alive is of a class that
  -- raises. (The Alliance 61s' priest, 2026-12-25 08:44:06 to 08:50:14:
  -- made at 61 with no rank of Resurrection, full of mana nine yards from
  -- the dead mage, "dead: waiting to be raised, a raiser lives"; the
  -- leader "waiting 4 minutes … dead: Oultok".)
  local raising = { [2] = "Redemption", [5] = "Resurrection", [7] = "Ancestral Spirit", [11] = "Revive" }
  if role_of(obs) == "healer" and raising[obs.class] and not camp.known(raising[obs.class]) then
    local other = false
    for _, m in ipairs(obs.party or {}) do
      local u = m.unit and obs.units[m.unit]
      if u and not m.dead and raising[u.class or 0] then other = true end
    end
    local told = type(memory.no_raise) == "table" and memory.no_raise or {}
    memory.no_raise = told
    for peer, h in pairs(memory.heard or {}) do
      if type(h) == "table" and h.dead and not other and not obs.in_combat then
        if told[peer] ~= true then
          told[peer] = true
          wb.tell(peer, "release")
          say(obs, string.format("release, %s: we know no %s to raise you with", peer, raising[obs.class]))
        end
      elseif not (type(h) == "table" and h.dead) then
        told[peer] = nil
      end
    end
    if not other then return end
  end
  -- One whose body refused our raise three times from on top of it: we try it
  -- no more (raise.lua), so the word goes now, and every ten seconds until it
  -- is heard. (A chance five's tank in the Deadmines, 2026-12-25 19:57:19:
  -- dead in a doorway, the Heavy Door in the line, "line of sight" from one
  -- yard; "it must release" went to our own log only, and four well ones
  -- stood by the body for ten minutes.)
  if not obs.in_combat and type(memory.raise_refused) == "table" then
    local word = type(memory.refused_word) == "table" and memory.refused_word or {}
    memory.refused_word = word
    for _, m in ipairs(obs.party or {}) do
      if m.dead and type(m.name) == "string" and m.guid and raise.refused(m.guid) then
        local at = word[m.guid]
        if type(at) ~= "number" or obs.tick < at or obs.tick - at >= 40 then
          if type(at) ~= "number" then say(obs, string.format("%s's body refused our raise three times: told to release", m.name)) end
          word[m.guid] = obs.tick
          wb.tell(string.lower(m.name), word_of)
        end
      elseif not m.dead then
        word[m.guid or 0] = nil
      end
    end
  end
  local apart = type(memory.apart) == "table" and memory.apart or {}
  memory.apart = apart
  -- The same for one dead more than 500 yards from us on our own map: too
  -- far to come to, and it walks back from the graveyard itself. (The
  -- Alliance five's rogue, 2026-12-25 08:28:32: dead alone in the Alterac
  -- Mountains, 1,435 yards from the priest at Southshore, "waiting to be
  -- raised, a raiser lives"; the leader "waiting 4 minutes … dead: Degbel".)
  -- Not the owner's party.
  local off, member = {}, {}
  for _, m in ipairs(obs.party or {}) do
    if type(m.name) == "string" and type(m.distance) == "number" then off[string.lower(m.name)], member[string.lower(m.name)] = m.distance, m end
  end
  for peer, h in pairs(memory.heard or {}) do
    local other = type(h) == "table" and h.dead and h.map and h.map ~= obs.map
    -- Inside, at any distance, by the shorter rule below (dg3h, Blackfathom,
    -- 2026-12-26 03:39:25 to 03:43:29: the mage dead 646 yards in, four well
    -- at the door, four minutes waited where 457 yards had been one).
    local far_off = type(h) == "table" and h.dead and not other and not party.escort and (off[peer] or 0) > 500 and not (here and h.map == here.map)
    -- Inside, beyond the raise's own reach (raid/raise.lua looks sixty yards) and
    -- one minute out of a fight: the leader waits for the dead one.
    -- (dg5h, the Blood Furnace, 2026-12-25 18:52:44: four well at the door,
    -- the mage dead 457 yards in, nobody going and no word for good.)
    -- It was a hundred yards, and between the two nobody did anything (dg4h,
    -- Blackfathom, 2026-12-26 07:27:59: the mage dead 71 yards off, the priest
    -- full of mana, all four standing there more than five minutes).
    local inside = type(h) == "table" and h.dead and not other and not far_off and not party.escort and here and h.map == here.map and
                   (not obs.in_combat or word_of ~= "release") and ((off[peer] or 0) > (raise.reach or 60) or member[peer] and (include("far_body").barred(obs, member[peer]) or raise.cut_off(obs, member[peer])))
    if other or far_off or inside then
      local a = type(apart[peer]) == "table" and apart[peer] or { since = obs.tick }
      apart[peer] = a
      if type(a.since) ~= "number" or obs.tick < a.since then a.since = obs.tick end
      -- On our way there (far_body.lua): the minute is one of coming no nearer.
      if inside and (type(a.least) ~= "number" or off[peer] < a.least - 1) then
        if a.least then a.since = obs.tick end
        a.least = off[peer]
      end
      if obs.tick - a.since > (inside and 240 or 960) and not a.told then
        a.told = true
        wb.tell(peer, word_of)
        if other then
          say(obs, string.format("%s dead on map %d, we on map %d for four minutes: told to release", peer, h.map, obs.map))
        else
          local why
          for _, m in ipairs(inside and obs.party or {}) do
            if type(m.name) == "string" and string.lower(m.name) == peer then why = include("far_body").no_way(obs, m) or "we came no nearer" end
          end
          say(obs, string.format("%s dead %.0f yards off for %s, %s: told to release", peer, off[peer], inside and "a minute" or "four minutes",
                                 why or "too far to come to"))
        end
      end
    else
      apart[peer] = nil
    end
    -- One who lies dead by a creature far above us (its own word, "by",
    -- within the last half minute): we cannot come, and say so.
    local lies = type(memory.lies_by) == "table" and memory.lies_by[peer]
    if type(h) == "table" and h.dead and type(lies) == "table" and type(lies.time) == "number" and obs.time >= lies.time and obs.time - lies.time < 30 and
       not lies.told then
      lies.told = true
      wb.tell(peer, word_of)
      say(obs, string.format("release, %s: your body lies by %s (level %s), far above us, I cannot come", peer, tostring(lies.name), tostring(lies.level)))
    end
  end
end

local function recover(obs)
  -- Moved while a body (placed by the lead's hand): we lie where we are now,
  -- not where we fell. And a ghost that rose over 3,000 yards from where it
  -- fell was moved before it was released: no graveyard is that far from a
  -- body. (The Alliance 33s' tank, 2026-12-25: dead at the Monastery
  -- 10:44:43, placed at Stormwind 10:45:55, released 10:50:43 and "we fell
  -- at 2881 -769 161: going by where we fell", 12,000 yards on foot.)
  local d0 = memory.died
  if type(d0) == "table" and type(d0.at) == "table" and type(d0.at.x) == "number" and type(d0.at.y) == "number" and
     type(obs.x) == "number" and type(obs.y) == "number" then
    -- Released, we are at the graveyard a moment before we are seen to be a
    -- ghost, which looks like a body moved: the place before it is kept, and is
    -- right after all when our body is shown there. (Oulbel, 2026-12-27: fell at
    -- -1628 3604, released 07:31:09, and at 07:31:10 "we fell at -803 2703", the
    -- graveyard: it stood there, its body 1,241 yards away.)
    local was, c0 = d0.was, obs.corpse
    if obs.ghost and was ~= nil and type(c0) == "table" and c0.same_map then
      if type(was) == "table" and type(was.x) == "number" and type(was.y) == "number" and was.map == obs.map and field.gap(c0, was) <= 60 then
        d0.at, d0.map = { x = was.x, y = was.y, z = was.z }, was.map
      end
      d0.was = nil
    end
    if not obs.ghost and (d0.at.x - obs.x) ^ 2 + (d0.at.y - obs.y) ^ 2 > 50 * 50 then
      d0.was = { x = d0.at.x, y = d0.at.y, z = d0.at.z, map = d0.map }
      d0.at = { x = obs.x, y = obs.y, z = obs.z }
      d0.map = obs.map
    elseif obs.ghost and (d0.at.x - (type(d0.rose) == "table" and tonumber(d0.rose.x) or obs.x)) ^ 2 +
                         (d0.at.y - (type(d0.rose) == "table" and tonumber(d0.rose.y) or obs.y)) ^ 2 > 3000 * 3000 then
      d0.at = nil
      say(obs, "risen over 3,000 yards from where we fell: we were moved as a body, going by the body shown")
    end
  end
  if not memory.died then
    memory.died = { tick = obs.tick, map = obs.map, from = memory.fell_from }
    -- Where we fell, seen while still a body: the body lies there, whatever
    -- is shown us later (below).
    if not obs.ghost and type(obs.x) == "number" and type(obs.y) == "number" and type(obs.z) == "number" then
      memory.died.at = { x = obs.x, y = obs.y, z = obs.z }
    end
    -- Already a ghost when we first look (we were restarted): a body by the
    -- door is most likely inside.
    local c, d = obs.corpse, here.outside.door
    if obs.ghost and c and c.same_map and obs.map ~= here.map and (c.x - d.x) ^ 2 + (c.y - d.y) ^ 2 < 45 ^ 2 then
      memory.died.inside = true
    end
    count("deaths")
    if memory.short_fight then count("short_rest_deaths") end
    -- Told at once: up again within the same tick it is in no "hi" and no frame. (Nusbel at
    -- Doan, the Library, 2026-12-27 03:20:20.267, dead and up by the soulstone: "run 3 end
    -- ... deaths=0", "cleared, nobody dead", and the five wanted to move on.)
    if not leading and party and party[1] then wb.tell(party[1], "fell " .. (memory.died.from or obs.map)) end
    if leading then tank_story(obs, "the tank died") include("worse").learn(obs.units or {}, here.stops, function(text) say(obs, text) end) end
    -- By what, and how far the leader: what was on us or within fifteen
    -- yards, three at most. (The Horde 61s' hunter died eight times on
    -- 2026-12-25, most of them alone outside, and its lines said "died"
    -- and nothing of what killed it.)
    local by, lead_gap, killer = {}, nil, nil
    if not obs.ghost then
      for _, u in ipairs(obs.units or {}) do
        if type(u) == "table" and u.is_player and u.hostile and not u.dead and type(u.distance) == "number" and (u.target == obs.guid or u.distance < 15) then
          memory.died.by_players = true   -- for rise.lua
        end
        if #by < 3 and type(u) == "table" and u.hostile and not u.dead and type(u.distance) == "number" and (u.target == obs.guid or u.distance < 15) then
          killer = killer or u.name
          by[#by + 1] = string.format("%s (level %s%s, %.0f yards)", tostring(u.name or u.entry), tostring(u.level or "?"), u.is_player and ", a player" or "", u.distance)
        end
      end
      if #by == 0 then
        local near_one
        for _, u in ipairs(obs.units or {}) do
          if type(u) == "table" and u.hostile and not u.dead and type(u.distance) == "number" and u.distance < 60 and (not near_one or u.distance < near_one.distance) then near_one = u end
        end
        if near_one then
          by[1] = string.format("nothing on us; the nearest that is hostile %s (level %s%s, %.0f yards)", tostring(near_one.name or near_one.entry),
                                tostring(near_one.level or "?"), near_one.is_player and ", a player" or "", near_one.distance)
        end
      end
      if not leading and party and party[1] then
        for _, m in ipairs(obs.party or {}) do
          if type(m) == "table" and type(m.name) == "string" and string.lower(m.name) == party[1] and type(m.distance) == "number" then lead_gap = m.distance end
        end
      end
    end
    say(obs, "died" .. (#by > 0 and (": by " .. table.concat(by, ", ")) or (obs.ghost and "" or ": nothing hostile seen within sixty yards")) ..
             (lead_gap and string.format("; the leader %.0f yards off", lead_gap) or ""))
    -- With whose party it was: a newcomer's is nowhere else in the line (the stats page counts deaths by it).
    local first = type(party) == "table" and type(party[1]) == "string" and party[1] ~= "" and party[1] or nil
    include("events").out("died", obs.time, { who = wb.name or me, by = killer, leader = first and string.upper(string.sub(first, 1, 1)) .. string.sub(first, 2) })
  end
  for _, errand in ipairs(obs.errands) do
    if errand.stage == "sent" and errand.age < 5 then return end
  end
  if not obs.ghost then
    -- Lie still while the others fight on; go when it is over either way.
    local standing, fighting, stand, foes = false, false, 0, 0
    for _, m in ipairs(obs.party) do
      if m.in_view and not m.dead then standing, stand = true, stand + 1 end
    end
    if standing then foes = #field.engaged(obs, field.ours(obs), true) fighting = foes > 0 end
    if raise.offered(obs) then return end
    do   -- up by ourselves (soulstone.lua)
      local tank = leading and obs.guid or nil
      for _, m in ipairs(obs.party) do
        if party and type(m.name) == "string" and string.lower(m.name) == party[1] and not m.dead and m.in_view ~= false then tank = m.guid end
      end
      if include("soulstone").step(obs, party, me, fighting, tank ~= nil and tank ~= obs.guid and foes <= stand, say) then return end
    end
    local waited = obs.tick - memory.died.tick
    -- One of ours who can raise stands: we wait for that, two minutes once it
    -- is quiet. No release while a living healer can bring us back (owner's
    -- rule), and from Blackrock Depths there is no walking back at all.
    local raiser = false
    for _, m in ipairs(obs.party) do
      local unit = m.unit and obs.units[m.unit]
      local h = memory.heard[string.lower(m.name or "")]
      local cannot = type(memory.died.cannot) == "table" and memory.died.cannot[string.lower(m.name or "")]
      if m.online ~= false and not m.dead and not (h and h.dead) and not cannot and (unit and raise.can(unit.class) or h and h.role == "healer") then raiser = true end
      -- Dead too, but a stone will raise that one (soulstone.lua).
      if m.online ~= false and not cannot and (unit and raise.can(unit.class) or h and h.role == "healer" or string.lower(m.name or "") == party.healer) and
         include("soulstone").of(string.lower(m.name or "")) then raiser = true end
    end
    if fighting then memory.died.quiet = nil else memory.died.quiet = memory.died.quiet or obs.tick end
    -- Owner's rule: no release while a living raiser can bring us back,
    -- unless the healer or the leader says so (dgh SFK 2026-12-23 22:50:
    -- the tank released after two quiet minutes with the priest alive).
    -- Outside, dead within 60 yards of a living creature far above us
    -- (eight levels or more): no raiser can come there, and a body walked
    -- back to stands up in its reach. The owner's rule stands: the dead one
    -- does not release by itself. After twenty seconds it tells the party
    -- who it lies by ("by <level> <name>", every ten seconds), and the
    -- healer (or, the healer dead, the leader) answers with the word to
    -- release (release_word); released by any way, the ghost takes the
    -- spirit healer and not the walk back. (The Alliance five's tank,
    -- 2026-12-25 08:08:13 to 08:15: dead in the Bulwark by High Executor
    -- Derrington, level 61, "waiting to be raised, a raiser lives", the
    -- priest 140 yards off and rightly not coming; seven minutes.) Not the
    -- owner's party.
    if here and obs.map ~= here.map and not party.escort and type(obs.level) == "number" and waited > 80 then
      local by
      for _, u in ipairs(obs.units) do
        if field.real(u) and type(u.level) == "number" and u.level >= obs.level + 8 and type(u.distance) == "number" and u.distance < 60 then by = u end
      end
      if by then
        if memory.died.by ~= true then
          memory.died.by = true
          say(obs, string.format("dead by %s (level %d), far above our %d: no raiser can come here; telling the party", by.name or tostring(by.entry), by.level, obs.level))
        end
        if obs.tick % 40 == 0 then
          for _, name in ipairs(party) do
            if name ~= me then wb.tell(name, string.format("by %d %s", by.level, by.name or tostring(by.entry))) end
          end
        end
        -- A leader dead with no healer alive to say it says it itself: the rule's own "or the leader".
        if leading and not raiser then memory.died.told = me end
      end
    end
    if raiser and not memory.died.told then
      if not memory.died.said then
        memory.died.said = true
        say(obs, "dead: waiting to be raised, a raiser lives")
      end
      return
    end
    if (not fighting and waited > 12) or waited > 240 or memory.died.told then wb.release() end
    return
  end
  -- The way to the body ends short (Blackrock Depths, 22:55: the ground maps
  -- do not join Blackrock Mountain's upper floor to the portal below, and the
  -- ghost stood 32 yards off and 76 above it, for good): the spirit healer.
  local died = memory.died
  -- Time held ("rest") is not time spent failing to reach the body: after a
  -- gap the walk starts afresh, a spirit healer chosen at its end included
  -- (dgh BFD 2026-12-24 04:13:30: four ghosts held at the door three
  -- minutes, then on "go" all four said "no nearer the body in three
  -- minutes" and set off for the spirit healer).
  if type(died.seen) ~= "number" or obs.tick - died.seen > 8 or obs.tick < died.seen then
    died.best, died.best_at, died.healer, died.asked = nil, nil, nil, nil
    died.still = nil   -- the standing clock too: left running, it called four ghosts stuck two seconds after "go" (Husdan's five, 2026-12-26 09:52:51)
  end
  died.seen = obs.tick
  if died.by == true then died.healer = true end   -- the body lies by one far above us: not walked back to
  -- The spirit healer chosen because the body lies far from our party stays
  -- chosen after a gap in the ticks (a hold, a reload): away from the party
  -- it was not chosen again, and the walk to the body began. (The Alliance
  -- 33s' mage, 2026-12-25: held a ghost 1,300 yards from its four, let go
  -- at 12:51:55, and off south for a body 9,669 yards away.)
  if died.far == true then died.healer = true end
  -- The body lies far from where the party now is (more than 500 yards
  -- from us, most of the living of ours within 150 of us): up at the spirit
  -- healer, not a walk back alone to where we died. (The Alliance five's
  -- priest, 2026-12-25 08:44:55: the party placed at the Monastery, her
  -- body 1,800 yards back in the Alterac Mountains among what killed her,
  -- and her ghost set off for it.) Outside an instance; not the owner's party.
  if not died.healer and here and obs.map ~= here.map and not party.escort and obs.corpse and obs.corpse.same_map and
     type(obs.corpse.distance) == "number" and obs.corpse.distance > 500 then
    local with_us, living = 0, 0
    for _, m in ipairs(obs.party) do
      -- A ghost is not marked dead: it has one health. (dg4a, Gnomeregan,
      -- 2026-12-26 04:11:32: all five down, three ghosts side by side each
      -- took the two others for living; up at the spirit healer, home over
      -- the sea to Ratchet, and the last two went in by the portal alone.)
      if m.online ~= false and not m.dead and (m.health or 2) > 1 then
        living = living + 1
        if type(m.distance) == "number" and m.distance < 150 then with_us = with_us + 1 end
      end
    end
    if living > 0 and with_us * 2 > living then
      died.healer, died.far = true, true
      say(obs, string.format("the body lies %.0f yards off and %d of ours stand here: up at the spirit healer, no walk back alone", obs.corpse.distance, with_us))
    end
  end
  -- Where the server put our ghost: our place on the first tick as one,
  -- when we were seen a body before (died.at).
  if obs.ghost and type(died.at) == "table" and died.rose == nil and type(obs.x) == "number" and type(obs.y) == "number" then
    died.rose = { x = obs.x, y = obs.y, z = obs.z, map = obs.map }
  end
  if died.healer then
    for _, unit in ipairs(obs.units) do
      if unit.spirit_healer then
        if unit.distance > 4 then
          if not obs.moving then wb.approach(unit.guid, 3) end
        elseif obs.tick - (died.asked or -99) > 20 then
          died.asked = obs.tick
          wb.spirit_healer(unit.guid)
        end
        return
      end
    end
    -- A spirit healer: the one nearest where the server put our ghost (our
    -- own side's graveyard), not the nearest to where we now stand. (The
    -- Horde 61s' hunter, 2026-12-25 10:01:40: up at the healer nearest it,
    -- Honor Hold's, and dead again there at 10:01:55.) Where that place is
    -- not known (we were restarted a ghost), the nearest as before.
    local rose = died.rose
    local by = type(rose) == "table" and type(rose.x) == "number" and type(rose.y) == "number" and rose.map == obs.map and rose or nil
    -- Placed since as a ghost, over 3,000 yards from where we rose: that
    -- graveyard is no longer ours to go to; the nearest to where we stand.
    -- (The Alliance 33s' mage, 2026-12-25: risen a ghost in the Burning
    -- Steppes 12:28:11, placed at the Monastery 12:28:19 and again 12:39:55,
    -- and each time off for the healer where it first rose, 11,000 yards
    -- south: 5,252 yards from its four at 12:39:30.)
    if by and (by.x - obs.x) ^ 2 + (by.y - obs.y) ^ 2 > 3000 * 3000 then
      if not died.rose_far then
        died.rose_far = true
        say(obs, string.format("a ghost %.0f yards from where we rose: we were moved, the spirit healer nearest us now", field.gap(obs, by)))
      end
      by = nil
    end
    local spot, best
    for _, p in ipairs(wb.spawns and wb.spawns(6491, by and 8 or 1) or {}) do
      if type(p) == "table" and type(p.x) == "number" and type(p.y) == "number" then
        local d = by and (p.x - by.x) ^ 2 + (p.y - by.y) ^ 2 or 0
        if not best or d < best then spot, best = p, d end
      end
    end
    if spot and include("unseen").step(obs, died, spot, function(text) say(obs, text) end) then return end
    if spot and not obs.moving then wb.move_to(spot.x, spot.y, spot.z) end
    return
  end
  -- Placed after asking (another map, or 50 yards from where we asked): the
  -- wait is over, the way looked at afresh from here (Thrall, 10:01).
  local asked = died.asked_at
  if type(asked) == "table" and type(asked.x) == "number" and (asked.map ~= obs.map or field.gap(obs, asked) > 50) then
    died.asked_at, died.best, died.best_at, died.still, died.placing = nil, nil, obs.tick, nil, nil
    say(obs, "placed: the way to the body looked at afresh")
  end
  -- A body shown us far from where we fell outside the instance is an old
  -- one's place: we go by where we fell (the Horde 61s' hunter, 2026-12-25:
  -- dead inside at 09:32:28 and raised; dead again outside at 09:40:24 at
  -- -879 2501; as a ghost it was shown its body at the Ramparts' door, 760
  -- yards from there, walked to the door, was not taken in, and asked to be
  -- placed five yards from that marker, "wait 0 s").
  local fell = died.at
  if type(fell) == "table" and type(fell.x) == "number" and type(fell.y) == "number" and type(fell.z) == "number" and died.map == obs.map and
     obs.map ~= here.map and (not (obs.corpse and obs.corpse.same_map) or field.gap(obs.corpse, fell) > 60) then
    if not died.fell_said then
      died.fell_said = true
      say(obs, string.format("the body is shown %s, we fell at %.0f %.0f %.0f: going by where we fell",
                             obs.corpse and obs.corpse.same_map and string.format("%.0f yards from where we fell", field.gap(obs.corpse, fell)) or "nowhere on this map",
                             fell.x, fell.y, fell.z))
    end
    obs.corpse = { x = fell.x, y = fell.y, z = fell.z, same_map = true, distance = field.gap(obs, fell),
                   wait = obs.corpse and type(obs.corpse.wait) == "number" and obs.corpse.wait or 0 }
    died.inside = nil
  else
    fell = nil
  end
  local aim = obs.corpse and obs.corpse.same_map and obs.corpse or here.outside.door
  local gap = field.gap(obs, aim)
  if not died.best or gap < died.best - 2 or obs.tick < (died.best_at or 0) then died.best, died.best_at = gap, obs.tick end
  -- The walk ended ("arrived") and we stand, the door still more than 30
  -- yards off counting height: the way there is not in the ground maps, and
  -- three minutes would add nothing (dgh BFD 2026-12-24 08:50-08:51: five
  -- ghosts stood on the cliff at 4189 789 80, the door 100 yards below, and
  -- were placed before the three minutes were up; Thrall). Twenty seconds
  -- standing so is taken as three minutes no nearer.
  local ours = #obs.party > 0 and (died.map == here.map or died.inside or field.gap(aim, here.outside.door) < 150)
  if obs.map ~= here.map and include("by_lift").waits(obs) then died.still, died.best_at = nil, obs.tick end   -- a ghost at a lift's landing
  if obs.moving or not ours then died.still = nil
  elseif field.gap(obs, here.outside.door) > 30 then
    if type(died.still) ~= "number" or obs.tick < died.still then died.still = obs.tick end
    if obs.tick - died.still >= 80 and obs.tick - died.best_at <= 720 then
      -- It was the spot to rise at that we could not get to: the body itself first.
      if died.spot and (died.walk or 0) < 1000 then died.walk, died.still = 1000, nil
      else died.best_at = obs.tick - 721 end
    end
  end
  -- No nearer, and the body near enough for the server all the same: 39 yards
  -- (AzerothCore, CORPSE_RECLAIM_RADIUS). We rise from where we stand.
  -- (Berbel at the Deadmines' mine, 2026-12-26 09:58:45: "no nearer in three
  -- minutes (25 yards)", asking to be placed, the four others up beside her.)
  died.reach = obs.tick - died.best_at > 720 and obs.corpse and obs.corpse.same_map and died.map == obs.map and obs.map ~= here.map and not died.inside and
               type(obs.corpse.distance) == "number" and obs.corpse.distance <= 39 or nil
  if obs.tick - died.best_at > 720 and not died.reach then
    -- A body in the instance, or at its door: the way there ends short (the
    -- ground maps miss a stair or a portal), and the spirit healer costs ten
    -- minutes of sickness and a walk from the graveyard that fails the same
    -- way. We wait where we are to be placed, and say so once (Thrall,
    -- 2026-12-24: dgh BFD 06:53, dga Gnomeregan 07:53, four ghosts each,
    -- 99 and 31 yards short). Half an hour with nobody to place us: the
    -- spirit healer after all. One alone (the warrior above Blackrock
    -- Mountain's portal, 22:55) has nobody to place it: as before.
    local inside = #obs.party > 0 and (died.map == here.map or died.inside or field.gap(aim, here.outside.door) < 150)
    if inside and obs.tick - died.best_at <= 720 + 7200 then
      if died.placing ~= died.best_at then
        died.placing = died.best_at
        died.asked_at = { x = obs.x, y = obs.y, z = obs.z, map = obs.map }
        say(obs, place_us() .. string.format("cannot reach the body: no nearer in three minutes (%.0f yards, %.0f from the door)%s; waiting here to be placed",
                               gap, field.gap(obs, here.outside.door),
                               died.map == here.map and type(died.knocks) == "number" and died.knocks >= 120 and obs.map ~= here.map
                                 and ": the door has not taken us, the body is inside, place us inside" or ""))
      end
      if obs.moving then wb.stop() end
      if obs.map ~= here.map and not party.escort then include("rise").tell(obs, "stuck", party, me) end
      return
    end
    died.healer = obs.tick
    say(obs, string.format("no nearer the body in %s (%.0f yards): to the spirit healer", inside and "half an hour, nobody placed us" or "three minutes", gap))
    return
  end
  -- A body inside is shown to us as lying at the door, sometimes on the ground
  -- above it. If one there cannot be taken back, it is inside.
  local tries = memory.died.tries or 0
  local door = here.outside.door
  if tries >= 3 and field.gap(obs, door) < 90 and not fell then memory.died.inside = true end
  if obs.map ~= here.map and (memory.died.map == here.map or memory.died.inside) then
    -- Half a minute in the doorway for nothing: then it is out here after all.
    if near(obs, door, 6) then memory.died.knocks = (memory.died.knocks or 0) + 1 end
    -- One who died on the instance's own map knows where the body is: it
    -- keeps to the door, whatever the knocks. (The Horde 61s' tank at the
    -- Ramparts, 2026-12-25 08:21:46 to 08:22:37: at the door five times and
    -- not taken, the server hearing each crossing a step late; then "out
    -- here after all", to the body's marker, which the ground maps put fifty
    -- yards under the wall; placed at the door, down again.)
    if (memory.died.knocks or 0) < 120 or memory.died.map == here.map then
      return through(obs, door, here.outside.meet, "out by the portal")   -- the portal gives the body back
    end
    memory.died.inside, memory.died.map, memory.died.knocks, memory.died.tries = nil, obs.map, 0, -20
  end
  local corpse = obs.corpse
  if not corpse or not corpse.same_map then return end
  -- We come back where we stand, up to thirty yards from the body: there,
  -- the spot within reach that is furthest from any enemy.
  if corpse.distance <= 34 and not memory.died.spot then
    local best, score = nil, -1
    for i = 0, 11 do
      local a = i * math.pi / 6
      local p = { x = corpse.x + 24 * math.cos(a), y = corpse.y + 24 * math.sin(a), z = corpse.z }
      local nearest = 99
      for _, u in ipairs(obs.units) do
        if field.real(u) or u.is_player and u.hostile and not u.dead then nearest = math.min(nearest, field.gap(u, p)) end
      end
      local way, why = nil, nil
      if wb.path then way, why = wb.path(p.x, p.y, p.z) end
      local reachable = way ~= nil or (why ~= nil and string.find(why, "planning", 1, true) ~= nil)
      if nearest > score and reachable then best, score = p, nearest end
    end
    memory.died.spot = best or { x = corpse.x, y = corpse.y, z = corpse.z }
  end
  local spot = memory.died.spot
  -- Out in the open we rise together (rise.lua).
  local rise = party and not party.escort and #obs.party > 0 and obs.map ~= here.map and include("rise")
  if not memory.died.reach and (corpse.distance > 30 or (spot and not near(obs, spot, 3) and (memory.died.walk or 0) < 80)) then
    if spot then memory.died.walk = (memory.died.walk or 0) + 1 end
    if rise then rise.tell(obs, "coming", party, me) end
    -- The spot tried for as long as that and the body still out of reach: to
    -- the body. (Berbel at the Deadmines' mine, 2026-12-26 09:44 to 09:58: the
    -- way to the spot ended 31.0 yards from the body, one more than the server
    -- allows, and the ghost stood there fourteen minutes.) And to the spot all
    -- the way, though it leads off from the body for a while: turning back at
    -- 34 yards, Berbel and Bertok went to and fro a minute and more before one
    -- bend (the same mine, 10:15).
    go(obs, spot and (memory.died.walk or 0) < 80 and spot or corpse)
  elseif corpse.wait > 0 then   -- the server's own wait, up to two minutes: no failing either
    memory.died.best_at, memory.died.still = obs.tick, nil
    if rise then rise.tell(obs, "coming", party, me) end
  else
    if rise and rise.players(obs, memory.died, function(s) say(obs, s) end) then
      rise.tell(obs, "coming", party, me)   -- so nobody stands up into them
      memory.died.best_at, memory.died.still = obs.tick, nil
      if obs.moving then wb.stop() end
      return
    end
    if rise then
      rise.tell(obs, "ready", party, me)
      local who = rise.coming(memory.now or 0)
      if who then
        if memory.died.with ~= who then
          memory.died.with = who
          say(obs, "at the body: rising together, waiting for " .. who)
        end
        memory.died.best_at, memory.died.still = obs.tick, nil   -- waiting is not failing to get there
        if obs.moving then wb.stop() end
        return
      end
    end
    memory.died.tries = tries + 1
    wb.stop()
    wb.reclaim()
  end
end

-- -------------------------------------------------------------- fighting

-- What sends enemies running. In a dungeon they come back with the next room,
-- so the class engine is told these are not to be had just now.
local calm   -- with `SCARES`, which only it uses, in a block of their own: Lua allows this file 200 local names
do
local SCARES = { "Psychic Scream", "Fear", "Howl of Terror", "Intimidating Shout" }

function calm(obs)
  -- A hunter without a pet does not go and tame one, be it in the next room or
  -- hundreds of yards away: the class engine does that after sixty ticks
  -- without one, so it never gets there.
  if memory.petless and obs.tick - memory.petless > 50 then memory.petless = obs.tick - 50 end
  if obs.map ~= here.map then return end
  memory.shy = memory.shy or {}
  for _, name in ipairs(SCARES) do
    local id = camp.known(name)
    if id then memory.shy[id] = { at = obs.tick, wait = 8 } end
  end
end
end

-- Whom to kill: what is casting or can, what is nearly dead, what is near;
-- the one we are on unless another is clearly better; a boss after its adds.
-- Units that bring others into a fight. Gnomeregan's alarm bot stood 50
-- yards from the tank and summoned a Leprous Assistant and Defender beside
-- itself every ten seconds for two minutes; nobody went to it (dga fight 29,
-- 2026-12-24 00:32-00:34: fifteen joiners, the healer dry, a wipe). Known from
-- what our parties have seen (callers.lua, dev/tools/gen_callers.py, made of
-- our recordings and logs), and learned in play: one that cast a summoning
-- before a joiner came, one that ran off at low health. A caller is
-- killed first, never put to sleep, gone to when it stays back, and stopped
-- when it starts its call if we have the button.
local callers_data   -- with `CALLERS`, which only it uses, in a block of their own: Lua allows this file 200 local names
do
local CALLERS
function callers_data()
  if CALLERS == nil then
    local ok, t = pcall(include, "callers")
    CALLERS = ok and type(t) == "table" and t or false
  end
  return CALLERS or nil
end
end

-- Learned in earlier runs: kept across restarts, by entry as a string.
local caller_kind   -- with `kept_callers`, which only it uses, in a block of their own: Lua allows this file 200 local names
do
local function kept_callers()
  local k = wb.kept and wb.kept()
  local c = type(k) == "table" and k.callers
  return type(c) == "table" and c or nil
end

-- "calls" (summons or calls for help: killed first, never slept, gone to),
-- "flees" (was seen to run off when low: finished first once low), or nil.
function caller_kind(unit)
  if not unit or not unit.entry or unit.entry == 0 or unit.is_player then return nil end
  -- One that calls once and is done (the row's `calls_once`), whatever was
  -- learned of it: a shooter like any other. (dg5a, the Blood Furnace,
  -- 2026-12-26 03:45:11: "caller staying back: going to Shadowmoon Summoner,
  -- 51 yards", into the room; two dead, and a wipe there at 03:33.)
  if here and type(here.calls_once) == "table" and here.calls_once[unit.entry] then return nil end
  local r = type(memory.run) == "table" and type(memory.run.callers) == "table" and memory.run.callers
  if r and r[unit.entry] then return "calls" end
  if memory.kept_callers == nil or (memory.kept_callers_at or 0) + 240 < (memory.last_tick or 0) then
    memory.kept_callers, memory.kept_callers_at = kept_callers() or false, memory.last_tick or 0
  end
  if type(memory.kept_callers) == "table" and memory.kept_callers[tostring(unit.entry)] then return "calls" end
  local d = callers_data()
  local c = d and d[unit.entry]
  if type(c) == "table" and c.how ~= "ran off" then return "calls" end
  if c or include("ran_off").known(unit.entry) then return "flees" end
  return nil
end
end

-- Who might be calling, seen in the fight: a summoning cast. Kept per fight.
local function mark_callers(obs, foes)
  if type(memory.call_marks) ~= "table" then memory.call_marks = {} end
  if type(memory.call_still) ~= "table" then memory.call_still = {} end
  local marks, still = memory.call_marks, memory.call_still
  for _, u in ipairs(foes) do
    if (u.casting_spell or 0) > 0 then
      local f = wb.spell(u.casting_spell)
      for _, e in ipairs(f and f.effects or {}) do
        if e == 28 or e == 56 then marks[u.guid] = { tick = obs.tick, how = "cast " .. tostring(f.name or u.casting_spell) } end
      end
    end
    still[u.guid] = not u.moving and (type(still[u.guid]) == "number" and still[u.guid] or 0) + 1 or 0
  end
end

-- A late joiner: which unit of the fight brought it: the one that cast a
-- summoning in the twenty seconds before. Nothing else is taken for a call.
-- (Until 2026-12-26 the one it appeared beside was, and one that had run off
-- at low health. Held against the published scripts then, what the leaders had
-- learned so was wrong in all but the few that callers.lua lists anyway:
-- cadavers, skeletons, a mech and a boss as creatures that flee for help.)
local function learn_caller(obs, joiner)
  -- A mine laid is nobody called. (dg4a, Gnomeregan, 2026-12-25 21:23: "learned
  -- caller: Dark Iron Agent: Dark Iron Land Mine cast Dark Iron Land Mine";
  -- from then on the tank left his place for each Agent that hung back, 20
  -- and 30 yards into the room, and the room came: wiped 21:47 and 00:04.)
  if here and type(here.not_foes) == "table" and here.not_foes[joiner.entry] then return end
  local by, how
  if type(memory.call_marks) == "table" then
    local best
    for guid, m in pairs(memory.call_marks) do
      if guid ~= joiner.guid and type(m) == "table" and type(m.tick) == "number" and obs.tick - m.tick <= 80 and
         string.sub(tostring(m.how), 1, 5) == "cast " and (not best or m.tick > best.tick) then
        local u
        for _, x in ipairs(obs.units) do if x.guid == guid then u = x end end
        if u then best, by, how = m, u, m.how end
      end
    end
  end
  if not by or caller_kind(by) == "calls" or here and type(here.calls_once) == "table" and here.calls_once[by.entry] then return end
  -- Learned on a second sighting, in another fight (Thrall, 2026-12-24:
  -- after a third false one, dga Gnomeregan 04:58, an Arcane Nullifier X-21
  -- learned when a Dark Iron Land Mine "ran off at low health").
  if type(memory.caller_seen) ~= "table" then memory.caller_seen = {} end
  local sk = "callers:" .. tostring(by.entry)
  local sight = memory.caller_seen[sk]
  if type(sight) ~= "table" or type(sight.n) ~= "number" then sight = { n = 0 } end
  if sight.fight ~= memory.fighting then sight.n, sight.fight = sight.n + 1, memory.fighting end
  memory.caller_seen[sk] = sight
  if sight.n < 2 then
    if not sight.said then
      sight.said = true
      say(obs, string.format("caller seen once: %s (entry %d): %s %s, %.0f yards off; learned if seen in another fight", by.name or "?", by.entry,
                             joiner.name or "?", how, by.distance or -1))
    end
    return
  end
  if type(memory.run.callers) ~= "table" then memory.run.callers = {} end
  memory.run.callers[by.entry] = by.name or tostring(by.entry)
  local k = wb.kept and wb.kept()
  if type(k) ~= "table" then k = {} end
  if type(k.callers) ~= "table" then k.callers = {} end
  k.callers[tostring(by.entry)] = by.name or tostring(by.entry)
  if wb.keep then wb.keep(k) end
  memory.kept_callers = nil
  count("callers_learned")
  say(obs, string.format("learned caller: %s (entry %d): %s %s, %.0f yards off", by.name or "?", by.entry, joiner.name or "?", how, by.distance))
end

-- A caller standing still for two seconds, three seconds into the fight, ten
-- yards or more from us: the fight goes to it. Not by how far it has moved
-- since first seen: the Mobile Alert System patrols, then stands once in
-- combat (dga Gnomeregan fight 2, 2026-12-24 01:12: it stood 48 yards off,
-- 70 health, while the leash waited for it and fell back).
local function staying_caller(obs, foes)
  if not memory.fighting or obs.time - memory.fighting < 3 then return nil end
  local best
  -- One that summons is gone to whether it stands or walks about: it does
  -- not come to us, and what it calls does (dga Gnomeregan 2026-12-24
  -- 21:12:16-21:13:29, fight 102: a Mobile Alert System 42 yards off in the
  -- fight from its second second, never still for two seconds, never gone
  -- to; a Guardian, an Agent, a Nullifier and two Leprous pairs in 31 s;
  -- four died. dgh 20:36 the same, a wipe). Before any that only calls.
  local sd = callers_data()
  for _, u in ipairs(foes) do
    local c = sd and u.entry and sd[u.entry]
    -- Once gone to, it is ours until it is down, near as well as far. (dg4h,
    -- Gnomeregan, 2026-12-26 01:00:56: the tank came within ten yards of a
    -- Mobile Alert System, this let go of it, and seventeen yards from the
    -- anchor it "hung back": whole, it called five more; a wipe.)
    if type(c) == "table" and c.how == "summons" and (u.distance >= 10 or memory.caller_went == u.guid) and u.guid ~= memory.sleeper and not u.dead and
       (not best or u.distance < best.distance) then
      best = u
    end
  end
  -- The one we opened on from range is the shooters'. While anything is on
  -- one of them the tank takes that first, and goes to the summoner only
  -- once all that came is on him (the owner's rule: the tank takes every
  -- hit. dga Gnomeregan 2026-12-24 22:57:43, the first opening: two Agents
  -- and a Nullifier on the warlock at two seconds, the tank's Taunt spent on
  -- the Alert System and he 38 yards off to it; won, the healer at 22%).
  if best and best.guid == memory.opened_on then
    local loose
    for _, u in ipairs(foes) do
      if u.guid ~= best.guid and not u.dead and u.guid ~= memory.sleeper and u.target and u.target ~= "0000000000000000" and
         string.lower(u.target) ~= string.lower(obs.guid) then
        loose = u
      end
    end
    if loose then
      if memory.opened_said ~= best.guid then
        memory.opened_said = best.guid
        say(obs, string.format("opened on %s: the shooters have it; the tank takes what comes first (%s is on another of us)", best.name or "?", loose.name or "?"))
      end
      return nil
    end
  end
  for _, u in ipairs(best and {} or foes) do
    local still = type(memory.call_still) == "table" and memory.call_still[u.guid]
    if caller_kind(u) == "calls" and u.distance >= 10 and not u.moving and type(still) == "number" and still >= 8 and
       u.guid ~= memory.sleeper and (not best or u.distance < best.distance) then
      best = u
    end
  end
  -- Not among others not yet in the fight: going to it takes the party into
  -- them (dga Gnomeregan 2026-12-24 09:55-09:59: to a Mobile Alert System 42
  -- yards off, among the Leprous ones; fifteen joined in three minutes, all
  -- but one died). We hold where we chose; what it calls comes to us.
  if best then
    local fighting = {}
    for _, u in ipairs(foes) do fighting[u.guid] = true end
    local others = 0
    -- Those beyond a full list too: from far off the ones beside it are the last to be shown. (Ragdan's five, the Sunken
    -- Temple, 1 January 2027, 16:06:45, from the recording: a High Priest 49 yards off, a Deathwalker idle ten yards from
    -- him, and seventeen creatures nearer to us. "Going to him", our place moved there, 65 yards forward; nine on us, four dead.)
    for _, u in ipairs(field.idle(obs)) do
      if u.hostile and not u.dead and not fighting[u.guid] and u.guid ~= best.guid and
         type(u.x) == "number" and field.gap(u, best) < 25 then others = others + 1 end
    end
    -- One that summons is held only the fight's first twelve seconds: its
    -- calls keep coming while it lives, and holding is a standoff we lose
    -- (dga Gnomeregan 2026-12-24 13:16:37-13:17:59: held 77 s at a Mobile
    -- Alert System 31 yards off, a Leprous pair at it every ~10 s, the
    -- healer dry, four died). Gone to at once, it fell in seconds (03:43, 05:49).
    local d = callers_data()
    local summons = d and type(d[best.entry]) == "table" and d[best.entry].how == "summons"
    -- What it called is dead and at most one other is in the fight: all go
    -- for it at once; while it lives it calls again (Thrall, 13:25).
    if memory.caller_corner == best.guid then memory.caller_peak = math.max(memory.caller_peak or 0, #foes) end
    -- One asleep is not down: it is out of `foes`, and in combat still.
    -- (dg5a, the Blood Furnace, 2026-12-25 18:51:25: nothing dead, two of
    -- four asleep, "what it called is down"; the tank 49 yards off to a
    -- Shadowmoon Summoner, the healer 35 yards behind with two on it, five
    -- more awake there; a wipe.)
    local held = #foes
    for _, u in ipairs(obs.units or {}) do
      if u.hostile and field.in_fight(u) and not u.dead and not u.is_player and not fighting[u.guid] and u.guid ~= best.guid and
         type(u.distance) == "number" and u.distance < 60 then held = held + 1 end
    end
    if others > 0 and held <= 2 and memory.caller_corner == best.guid and (memory.caller_peak or 0) > held then
      if memory.caller_summoner ~= best.guid then
        memory.caller_summoner = best.guid
        say(obs, string.format("%s: what it called is down, %d other in the fight: going to it, %.0f yards", best.name or "?", #foes - 1, best.distance))
      end
      others = 0
    end
    -- Not held at all (Thrall, 2026-12-24 18:40, after dgh Gnomeregan
    -- 18:28:42-18:28:56: held 13 s at one 34-46 yards off, three Mechanized
    -- Sentries and a Leprous pair on us by then; ten joined in all, a wipe).
    if others > 0 and summons and include("frail").leave(obs, best, others, say) then return nil end
    if others > 0 and summons then
      if memory.caller_summoner ~= best.guid then
        memory.caller_summoner = best.guid
        say(obs, string.format("%s summons while it lives: going to it, %.0f yards, among %d not in the fight", best.name or "?", best.distance, others))
      end
      others = 0
    end
    if others > 0 then
      -- Held round a corner, out of its sight and of those by it: what it
      -- calls shoots from where it stands and does not come while it sees
      -- us (dga Gnomeregan 13:16:51-13:17:59: Leprous Defenders, Shoot
      -- 40-50 a hit, 25-32 yards off for 77 s; Thrall).
      -- Not for one that summons: a corner only prolongs it, it is gone to
      -- (Thrall, 13:28; dga 13:24:10, gone to after 12 s: down, no deaths).
      if memory.caller_corner ~= best.guid and not summons then
        memory.caller_corner = best.guid
        memory.caller_peak = #foes
        local corner = field.corner(obs, 12, 40, best)
        -- Not one nearer it than we stand: the trail ends with our walk out.
        if corner and field.gap(corner, best) + 2 < field.gap(obs, best) then corner = nil end
        if corner then
          memory.anchor, memory.changed = { x = corner.x, y = corner.y, z = corner.z }, true
          say(obs, string.format("holding out of %s's sight: round a corner %.0f yards back", best.name or "?", field.gap(obs, corner)))
        end
      end
      if memory.caller_held ~= best.guid then
        memory.caller_held = best.guid
        say(obs, string.format("caller staying back among %d not in the fight: not going to %s, %.0f yards; holding here", others,
                               best.name or "?", best.distance))
      end
      return nil
    end
    -- Nor while two or more others are on us: they were its neighbours a
    -- moment ago, and the tank gone to it leaves them to the healer (dg5a,
    -- the Blood Furnace, 2026-12-25 17:03:34: three guards two seconds on us,
    -- the tank 40 yards off to a Shadowmoon Summoner; the healer dead twelve
    -- seconds on, then all). Forty seconds of it at most. One that summons
    -- while it lives is gone to, as above.
    if not summons and best.distance > 15 then
      local on_us = 0
      for _, u in ipairs(foes) do
        -- The one marked for sleep is out of it once the spell is on it, not
        -- while it is cast. (dg5h, the Blood Furnace, 2026-12-25 22:22:33:
        -- "2 others on us", a second later the Polymorph begun on one of
        -- them, "going to Shadowmoon Summoner, 52 yards"; that one on the
        -- healer, five more on us, all five dead by 22:23:31.)
        local out = u.guid == memory.sleeper and include("hold").aura(u.guid)
        if u.guid ~= best.guid and not out and not u.dead and u.distance < 40 then on_us = on_us + 1 end
      end
      local w = memory.caller_wait
      if type(w) ~= "table" or w.guid ~= best.guid or type(w.since) ~= "number" or obs.tick < w.since or obs.tick - w.since > 1200 then w = nil end   -- old: of a fight before
      if on_us >= 2 and memory.caller_went ~= best.guid and not (w and obs.tick - w.since >= 160) then
        if not w then
          memory.caller_wait = { guid = best.guid, since = obs.tick }
          say(obs, string.format("%d others on us: not going to %s, %.0f yards, before they are fewer", on_us, best.name or "?", best.distance))
        end
        return nil
      end
    end
  end
  return best
end

-- A caller starting its call: interrupted if it casts, stunned or slowed if
-- it runs, with the first button we have. True when it used the tick.
-- What stops is found in our own book by what it does (bolt.lua), not named here.
local stop_caller   -- with `SLOWS`, which only it uses, in a block of their own: Lua allows this file 200 local names
do
local SLOWS = { "Hamstring", "Wing Clip", "Concussive Shot" }   -- after the stuns, for one that runs
function stop_caller(obs, foes)
  local bolt = include("bolt")
  local stops, stuns = bolt.own()
  local not_here = bolt.wrong(obs)
  local slows = {}
  for _, name in ipairs(stuns) do slows[#slows + 1] = name end
  for _, name in ipairs(SLOWS) do slows[#slows + 1] = name end
  for _, u in ipairs(foes) do
    local kind = caller_kind(u)
    local calling = kind == "calls" and (u.casting_spell or 0) > 0 and (u.cast_remaining or 0) > 0.3
    if here and type(here.calls_once) == "table" and here.calls_once[u.entry] and (u.casting_spell or 0) > 0 and (u.cast_remaining or 0) > 0.3 then
      local c = wb.spell(u.casting_spell)   -- its call only, not each Fireball
      for _, e in ipairs(c and c.effects or {}) do if e == 28 or e == 56 then calling = true end end
    end
    local fleeing = kind and u.moving and u.max_health > 0 and u.health < u.max_health * 0.3 and u.target ~= obs.guid
    -- And a cast that mends them or burns our mana (menders.lua): the tank's too, which
    -- no class file presses. (Ourdan, the Mana-Tombs, 2026-12-26: Shield Bash known,
    -- fourteen Mana Burns beside us, not pressed once.)
    local what = (u.cast_remaining or 0) > 0.3 and include("menders").casting(u)
    if what and not calling then
      for _, name in ipairs(stops) do
        local id = camp.known(name)
        local f = id and wb.spell(id)
        if id and not not_here[id] and wb.cooldown(id) == 0 and u.distance <= (f and (f.range or 0) > 0 and f.range or 5) and
           bolt.ends(name, u.casting_spell) and camp.press(obs, name, u.guid) then
          bolt.pressed(obs, u, name, id)
          say(obs, string.format("%s on %s, %s", name, u.name or "?", what == 2 and "which mends" or "which burns our mana"))
          return true
        end
      end
    end
    if calling or fleeing then
      for _, name in ipairs(calling and stops or slows) do
        local id = camp.known(name)
        local f = id and wb.spell(id)
        local reach = f and (f.range or 0) > 0 and f.range or 5
        if id and not not_here[id] and wb.cooldown(id) == 0 and u.distance <= reach and (not calling or bolt.ends(name, u.casting_spell)) and
           camp.press(obs, name, u.guid) then
          count("caller_stops")
          if calling then bolt.pressed(obs, u, name, id) end
          say(obs, string.format("%s on caller %s, %s", name, u.name or "?", calling and "calling" or "running"))
          return true
        end
      end
    end
  end
  return false
end
end

-- One target until it is dead. The head of the order changes only for a
-- reason, which is returned and said: a caller in the fight when ours is
-- none, a fleer at the end of its life, ours over 25 yards off with another
-- within 10. Without this the score flipped on distance and health alone
-- (dga Gnomeregan 2026-12-24 18:36:47-18:37:23, fight 97: the tank and the
-- rogue went from an Arcane Nullifier to a Dark Iron Agent and back within
-- 15 s, the damage on two elites; the healer dry at 54 s. Thrall).
local function kill_order(obs, foes)
  local now
  for _, unit in ipairs(foes) do
    if unit.guid == memory.target and not unit.dead and not class.avoided(obs, unit.guid) then now = unit end
  end
  local menders = include("menders")
  for _, unit in ipairs(foes) do menders.see(unit) end
  -- One that becomes something bigger if it lives (turns.lua).
  do
    local it, why = include("turns").first(here, foes, now, function(u) return class.avoided(obs, u.guid) end)
    if it then return it, why, now end
  end
  -- One whose death takes the others along (last_blow.lua). Not where ours is
  -- beside us and that one is beyond the 25 yards of the rule below.
  local last, reason = include("last_blow").first(foes, now, here and here.last_blow)
  if last and not class.avoided(obs, last.guid) and not (now and last.distance > 25 and now.distance < 10) then
    if now and now.guid == last.guid then return now end
    return last, reason, now
  end
  if now then
    local now_kind = caller_kind(now)
    local other, why
    -- One that summons is the head over anything that does not, whatever
    -- ours is, at any health, hung back or not: its calls keep coming while
    -- it lives (dga Gnomeregan 2026-12-24 19:52:31-19:54:02, a counting run
    -- lost: a Mobile Alert System in the fight from its first second, never
    -- the head in 90 s behind a Mechanized Sentry kept as a caller; a
    -- Leprous pair came every ten seconds, eight pairs; three died. Thrall:
    -- it dies first and fast).
    local d = callers_data()
    local function summons(u) return here and type(here.lays) == "table" and here.lays[u.entry] or d and type(d[u.entry]) == "table" and d[u.entry].how == "summons" end
    -- What is beside us keeps the head from one beyond 25 yards: the rule
    -- below hands it straight back (dg5a, the Blood Furnace, 2026-12-26
    -- 02:13:58 to 02:14:02: a Shadowmoon Summoner 26-38 yards off and the
    -- Enforcer beside the tank took the head from each other ten times in
    -- four seconds, six on us, no blow struck, dead with no rage).
    local function back_again(u) return u.distance > 25 and now.distance < 10 end
    local function boss_here(entry)
      for _, s in ipairs(here and here.stops or {}) do if s.boss == entry then return true end end
      return false
    end
    if not summons(now) then
      for _, unit in ipairs(foes) do
        if unit.guid ~= now.guid and summons(unit) and not back_again(unit) and not class.avoided(obs, unit.guid) and (not other or unit.distance < other.distance) then
          other, why = unit, "it summons while it lives"
        end
      end
      if other then return other, why, now end
    end
    for _, unit in ipairs(foes) do
      if unit.guid ~= now.guid and not class.avoided(obs, unit.guid) then
        local kind = caller_kind(unit)
        local r
        -- Not for one that hung back from us in this fight, and not off one
        -- under half its health (dga Gnomeregan 2026-12-24 18:53:20-18:53:37,
        -- fight 106: to a Dark Iron Agent three times in 17 s, the Mechanized
        -- Guardian we were on at 91%, 72% and 32%; the Agent stepped out of
        -- our ground each time and the head fell back).
        local hung = type(memory.hung_back) == "table" and memory.hung_back[unit.guid]
        if kind == "calls" and now_kind ~= "calls" and not hung and not back_again(unit) and now.health >= now.max_health * 0.5 then r = "it calls for help"
        elseif menders.rank(unit.entry) > menders.rank(now.entry) and now_kind ~= "calls" and not hung and not back_again(unit) and
               now.health >= now.max_health * 0.5 then r = menders.rank(unit.entry) == 2 and "it mends the others" or "it burns our mana"
        -- Only one within 20 yards: further off it is the ranged members',
        -- and the rule below would hand the head straight back (dgh
        -- Gnomeregan 2026-12-24 19:13:25.9-19:13:26.9: a Holdout Technician
        -- at 8%, 27-31 yards off, and a Holdout Medic took the head from each
        -- other four times in one second).
        -- Nor off another such, as near its end and as near us: the one we are
        -- on dies first (dg3h, Blackfathom 2026-12-26 03:35:15-03:35:24: a
        -- Reaver at 36% and an Aquamancer at 19% took the head from each
        -- other every quarter of a second; neither fell, the tank did).
        elseif kind == "flees" and now_kind ~= "calls" and unit.health < unit.max_health * 0.35 and unit.distance <= 20 and
               not (now_kind == "flees" and now.health < now.max_health * 0.35 and now.distance <= 20) then
          r = "it runs for help at low health"
        elseif now.distance > 25 and unit.distance < 10 then r = string.format("ours is %.0f yards off", now.distance)
        -- Not off a caller or a mender: those rules would take it straight back.
        elseif not now_kind and not hung and menders.rank(now.entry) == 0 and not back_again(unit) then
          r = include("came_later").first(unit, now, boss_here(now.entry))
        end
        if r and (not other or unit.distance < other.distance) then other, why = unit, r end
      end
    end
    if not other then return now end
    return other, why, now
  end
  local best, top
  for _, unit in ipairs(foes) do
    if not class.avoided(obs, unit.guid) then
      local score = (1 - unit.health / math.max(unit.max_health, 1)) * 30 - unit.distance
      local kind = caller_kind(unit)
      if kind == "calls" then score = score + 80
      elseif menders.known(unit.entry) then score = score + 58 + menders.rank(unit.entry)
      elseif kind == "flees" and unit.health < unit.max_health * 0.35 then score = score + 25 end
      if unit.power_type == 0 and unit.max_power > 0 then score = score + 12 end
      if unit.guid == memory.target then score = score + 15 end
      if unit.max_health > obs.max_health * 6 and #foes > 1 then score = score - 25 end
      if not best or score > top then best, top = unit, score end
    end
  end
  return best or foes[1]
end

local function find(list, guid)
  for _, unit in ipairs(list) do if unit.guid == guid then return unit end end
end

-- Crowd control: with three or more on us, one is put to sleep by whoever can.
local CONTROL = include("hold").SPELLS

-- The one our rogue sapped before the pull, while the Sap holds.
local function sapped_now()
  local g = memory.sapped
  if type(g) ~= "string" or not camp.aura(g, "Sap") then return nil end
  return g
end

-- The enemies to fight: all but the sleeper and the sapped, unless nothing else is left.
local function awake(foes, sleeper)
  local sapped = sapped_now()
  if (not sleeper and not sapped) or #foes < 2 then return foes end
  local list = {}
  for _, unit in ipairs(foes) do if unit.guid ~= sleeper and unit.guid ~= sapped then list[#list + 1] = unit end end
  if #list == 0 then return foes end
  return list
end

-- Before a big pull, the one to put to sleep: among the pack (not the one we
-- pull) and those near it, a kind the spell works on, never a boss; a caster
-- first, else the one furthest from us. Nil without a controller among us.
local mark_sleeper
function mark_sleeper(obs, pack, others)
  local kinds = include("hold").kinds(obs)
  if not kinds then return nil end
  local best
  local function consider(unit)
    if unit.guid == pack[1].guid or unit.dead or unit.guid == memory.sapped or (memory.sleepless and memory.sleepless[unit.guid]) or include("wakeful").known(unit.entry) then return end
    local kind = wb.creature(unit.entry)
    if not kind or not kinds[kind.type] or not include("hold").worth(obs, unit, kind) or (kind.rank or 0) >= 3 or unit.max_health >= obs.max_health * 4 then return end
    for _, stop in ipairs(here.stops) do if stop.boss == unit.entry then return end end
    local caster = unit.power_type == 0 and (unit.max_power or 0) > 0
    local was = best and best.power_type == 0 and (best.max_power or 0) > 0
    if not best or (caster and not was) or (caster == was and unit.distance > best.distance) then best = unit end
  end
  for i = 2, #pack do consider(pack[i]) end
  for _, unit in ipairs(others) do
    for _, p in ipairs(pack) do
      if field.gap(unit, p) <= field.ASSIST then consider(unit) break end
    end
  end
  return best
end

-- Late joiners came in on a pull here, or next to here, before.
local function late_here(obs, unit)
  local spots = memory.late_spots
  if not spots or not unit then return false end
  local gx, gy = math.floor(unit.x / 15), math.floor(unit.y / 15)
  for dx = -1, 1 do
    for dy = -1, 1 do
      if spots[string.format("%d:%d:%d", obs.map, gx + dx, gy + dy)] then return true end
    end
  end
  return false
end

-- The leader's choice of sleeper: a caster if there is one, never a boss,
-- never the kill target, only a kind the spell works on.
local choose_sleeper, choose_charmed
do
local function may_hold(obs, unit, kind)
  local fine = unit.health > unit.max_health * 0.8 and unit.max_health < obs.max_health * 4 and include("hold").worth(obs, unit, kind) and
               (kind.rank or 0) < 3 and not (memory.sleepless and memory.sleepless[unit.guid]) and unit.guid ~= sapped_now()
  for _, stop in ipairs(here.stops) do if stop.boss == unit.entry then fine = false end end
  if caller_kind(unit) == "calls" then fine = false end
  return fine and not include("swarm").weak(obs, unit)   -- a blow or two kills it, and a sleeper holds back every wide one
end
-- The second one, for a warlock's Succubus (hold.lua). Returns the foes without it.
function choose_charmed(obs, foes)
  local hold = include("hold")
  local guid = hold.charm(obs, foes, function(unit, kind) return may_hold(obs, unit, kind) and not include("uncharmed").known(unit.entry) end) or nil
  if guid ~= memory.charmed then
    memory.charmed, memory.changed = guid, true
    if guid then
      local u = find(obs.units, guid)
      say(obs, (u and hold.banishable(u) and "to banish: " or "to charm: ") .. tostring(u and (u.name or u.entry) or guid))
    end
  end
  return hold.without(foes, guid)
end
function choose_sleeper(obs, foes)
  local kinds = include("hold").kinds(obs)
  if not kinds then return nil end
  -- A sheep has no target, so it drops out of the fight's list the moment it
  -- lands: kept while it stands alive in view. Lost from the list, a new one
  -- was chosen, and the mage's next Polymorph woke the first: Degzan in the
  -- Stockade (2026-12-23 09:27) turned two Defias back and forth eight times
  -- until the party died.
  local now = find(foes, memory.sleeper)
  if not now and memory.sleeper then
    local u = find(obs.units, memory.sleeper)
    if u and not u.dead and u.health > 1 then now = u end
  end
  if now and include("wakeful").known(now.entry) then now = nil end
  if now then
    -- Not asleep after eight seconds: it cannot be done to this one.
    local spelled = false
    for _, spell in pairs(CONTROL) do if camp.aura(now.guid, spell) then spelled = true end end
    memory.sleepless = memory.sleepless or {}
    -- Marked before the pull and not come yet: the eight seconds start when it
    -- does, or when it stands off and shoots at us: such a one never comes.
    if spelled then memory.slept_at = obs.tick
    elseif not find(foes, now.guid) then
      if include("asleep").shoots(obs, now, say) then memory.sleepless[now.guid] = true now = nil else memory.slept_at = obs.tick end
    elseif obs.tick - (memory.slept_at or obs.tick) > 32 then
      say(obs, string.format("given up putting %s to sleep: eight seconds without the spell on it", now.name or tostring(now.entry)))
      memory.sleepless[now.guid] = true now = nil
    end
    -- A harm on it that strikes on would wake it at once: another, or none, till that is over. (110 recordings
    -- of five mages to 27 Dec 2026: 293 of 2,077 sheep landed on such a one, most under our own Corruption,
    -- Shadow Word: Pain or Serpent Sting; the middle one held 0.9 s and none six. The other 1,784: 19.8 s.)
    if now and not spelled and include("hold").bleeds(now.guid) then now = nil end
  end
  if now and memory.sleeper ~= memory.target then return memory.sleeper end
  if #foes < 2 then return nil end
  -- On a big pull the second to arrive is put to sleep: waiting for a third let
  -- the joiners in first (dga, Kam Deepfury's block, 2026-12-23 11:26: one of
  -- five pulled, four more over forty seconds, the healer dry, a wipe).
  if #foes < (memory.big and 2 or 3) then return nil end
  local best, burns
  for _, unit in ipairs(foes) do
    local kind = wb.creature(unit.entry)
    local fine = unit.guid ~= memory.target and kind ~= nil and kinds[kind.type] == true and may_hold(obs, unit, kind) and not include("wakeful").known(unit.entry)
    if fine and include("hold").bleeds(unit.guid) then fine, burns = false, burns or unit end
    if fine and (not best or (unit.power_type == 0 and unit.max_power > 0 and best.power_type ~= 0)) then best = unit end
  end
  if best then memory.slept_at = obs.tick end
  -- Said once a fight, to count what leaving those alone costs (Thrall, 27 Dec 2026).
  if burns and not best and memory.sleep_none ~= memory.fighting then
    memory.sleep_none = memory.fighting
    say(obs, string.format("nobody to sleep: a harm still strikes on %s, %d on us", tostring(burns.name or burns.entry), #foes))
  end
  return best and best.guid
end
end

-- A blow at everything around wakes the one we put to sleep: within fifteen
-- yards of the sheep none of these, whoever we are. A sheep has no target and
-- is not among the foes, so it is looked for among all units. (dga, Stockade
-- 2026-12-23 10:03: Degzan's Frost Nova a second after its own Polymorph woke
-- the sheep, which joined again, and the tank died under three.)
-- Named for sleep is not asleep: only while it truly is, or one of ours is
-- casting it on it this moment. (dg5h, the Slave Pens, 2026-12-26 05:52:46 to
-- 05:52:55: a Greater Bogstrok named, immune to it twice; Thunder Clap and
-- Cleave kept back for it with up to ten on us, the tank dead with 61 rage.
-- Varian's finding.)
local gently, sleeping   -- with `WIDE`, which only it uses, in a block of their own: Lua allows this file 200 local names
do
local WIDE = { "Thunder Clap", "Frost Nova", "Arcane Explosion", "Blast Wave", "Cone of Cold", "Holy Nova",
               "Consecration", "Multi-Shot", "Volley", "Cleave", "Whirlwind", "Blade Flurry", "Swipe",
               "Hellfire", "Rain of Fire", "Demoralizing Roar", "Explosive Trap", "Flamestrike", "Blizzard" }
function sleeping(obs, guid)
  if class.held(guid) then return true end
  local function casts(u)
    if (u.casting_spell or 0) <= 0 or (u.cast_remaining or 0) <= 0 then return false end
    local f = wb.spell(u.casting_spell)
    for _, name in pairs(CONTROL) do if f and f.name == name then return true end end
    return false
  end
  if casts(obs) then return true end   -- our own, on its way: the moment between its end and the sheep is held too
  for _, u in ipairs(obs.units) do
    if not u.hostile and u.target == guid and casts(u) then return true end   -- a player, or our Succubus
  end
  return false
end
function gently(obs, foes, guid)
  local unit = guid and find(obs.units, guid)
  if not unit or unit.dead or unit.distance >= 15 or not sleeping(obs, guid) then return end
  memory.shy = memory.shy or {}
  for _, name in ipairs(WIDE) do
    local id = camp.known(name)
    if id then memory.shy[id] = { at = obs.tick, wait = 8 } end
  end
end
end

-- The controller's part. Returns true when it used the tick.
local function put_to_sleep(obs, foes, guid, anchor, spell)
  spell = spell or CONTROL[obs.class]
  local unit = spell and find(foes, guid)
  if not unit or not camp.known(spell) then return false end
  if camp.aura(unit.guid, spell) then return false end
  -- Nor one with a harm on it that outlasts our cast (choose_sleeper): we fight instead. A Banish nothing breaks.
  if spell ~= "Banish" and include("hold").bleeds(unit.guid, (wb.spell(camp.known(spell)) or {}).cast_time or 0) then return false end
  if unit.distance > 28 then   -- it stands and shoots from there: some steps nearer
    local to = include("asleep").nearer(obs, unit, anchor)
    if not to then return false end
    go(obs, to, "nearer to put it to sleep")
    return true
  end
  if spell == "Banish" then return camp.press(obs, spell, unit.guid) end   -- wakeful.lua is the sheep's
  local wakeful = include("wakeful")   -- its kind immune: we fight instead
  if wakeful.watch(obs, camp.known(spell), unit, party and party[1] ~= me and party[1] or nil, say) then return false end
  if not camp.press(obs, spell, unit.guid) then return false end
  wakeful.pressed(unit)
  return true
end

local healer_mana   -- below
-- The warlock's part for the one his leader named: his Succubus, told each tick, or a Banish of
-- his own. `alone`: nobody else is left; then only while the healer is dry (hold.keep). True: the tick is used.
local function put_away(obs, guid, anchor, alone)
  if obs.class ~= 9 then return false end
  local unit = find(obs.units, guid)
  if not unit or not include("hold").banishable(unit) then class.pet_hold(obs, guid) return false end
  if alone and not include("asleep").dry(healer_mana(obs)) then return false end
  return put_to_sleep(obs, obs.units, guid, anchor, "Banish")
end

-- Where a ranged member or the healer waits for a pull: on the near side of
-- the anchor, six yards from it, away from what is not yet fighting us within
-- 45 yards of it; spread a little, each its own. The melee keep the old spot
-- (they go to the target anyway). Kept per anchor for five seconds, so the
-- walk is not asked anew every tick. (dga in the Stockade, 09:28 and 10:15:
-- the tank fought at the mouth of Kam Deepfury's block, and Kam's room came
-- in on Degzan, the mage, 20 to 36 s into each fight. Both wipes.)
local MELEE = { [1] = true, [4] = true }
-- One who fights from range: not a warrior or rogue, and not a hunter with
-- nothing to shoot, who fights in melee (dgh Gnomeregan 2026-12-24 17:14:
-- Ragsyn, no arrows, "shooting Mechanized Guardian from our ground").
-- Looked up every five seconds.
local function shooter(obs)
  if obs.class == 1 or obs.class == 4 then return false end
  if obs.class ~= 3 then return true end
  local k = memory.no_ammo
  if type(k) ~= "table" or type(k.tick) ~= "number" or obs.tick < k.tick or obs.tick - k.tick >= 20 then
    k = { tick = obs.tick, none = string.find(camp.unfit(obs), "a", 1, true) ~= nil }
    memory.no_ammo = k
  end
  return not k.none
end

local function stand_spot(obs, anchor, role)
  if MELEE[obs.class] and role ~= "healer" then return combat.spot(obs, anchor, 4) end
  local s = memory.stand
  if s and s.ax == anchor.x and s.ay == anchor.y and obs.tick - s.tick < 20 then return s.spot end
  local ours = field.ours(obs)
  local sx, sy, n = 0, 0, 0
  for _, unit in ipairs(obs.units) do
    if field.real(unit) and not (unit.target and ours[unit.target]) and
       field.gap(unit, anchor) < 45 and math.abs((unit.z or anchor.z) - anchor.z) < 12 then
      sx, sy, n = sx + unit.x, sy + unit.y, n + 1
    end
  end
  local spot
  if n > 0 then
    local dx, dy = anchor.x - sx / n, anchor.y - sy / n
    local len = math.sqrt(dx * dx + dy * dy)
    if len > 0.5 then
      local ux, uy = dx / len, dy / len
      local side = ((tonumber(string.sub(obs.guid, -2), 16) or 0) % 5 - 2) * 1.5   -- -3 .. 3 yards across
      spot = { x = anchor.x + ux * 6 - uy * side, y = anchor.y + uy * 6 + ux * side, z = anchor.z }
      -- Only ground we can walk to straight: no spot behind a wall.
      local way = wb.path and wb.path(spot.x, spot.y, spot.z)
      if not way or way.partial or way.length > 2 * field.gap(obs, spot) + 5 then spot = nil end
    end
  end
  spot = spot or combat.spot(obs, anchor, 4)
  memory.stand = { ax = anchor.x, ay = anchor.y, tick = obs.tick, spot = spot }
  return spot
end

-- Something is on one of the others: the tank goes and takes it.
local function loose(obs, foes)
  local best
  for _, unit in ipairs(foes) do
    if unit.target ~= obs.guid and include("taunts").first(here and here.stops, unit, best) and not include("taunts").holds(obs, unit.guid) then best = unit end
  end
  return best
end

-- Something of theirs that comes into being beside one of us and stays put
-- (a land mine, a totem, a trap): first seen within 6 yards of one of the
-- party, not moving. One that walks in is first seen far off. dga
-- Gnomeregan 2026-12-24 06:03:31-42: three Dark Iron Land Mines "joined" 2-3
-- yards off Degmir, and she, Degvar and Degbel died in the same quarter
-- second. 07:46-07:47: the Agents planted theirs at the tank's feet; the
-- tank and the healer stood on them (she had been 8 yards back when they
-- came) and the Detonations, 270-480 each, killed four of five. Those within
-- 10 yards of us, nearest first.
local PLANTED_REACH = 10
-- How far one of them reaches, where its row knows it (`planted`; 0: harms
-- nobody). dg5h, the Slave Pens, 2026-12-26 06:17:12: Mennu's Corrupted Nova
-- Totem reaches 15 yards; all five had stepped 12 yards off, and all five were
-- struck, 2,006 to 2,660 each.
local function planted_reach(u)
  local p = here and type(here.planted) == "table" and here.planted[u.entry or 0]
  if not p and include("mends").WARDS[u.entry or 0] then p = 0 end
  return p or PLANTED_REACH, p ~= nil and p ~= false
end
-- `after`: the fight is over; then only what was planted in it, not what else
-- comes into view on the way.
local function planted_near(obs, after)
  local seen = type(memory.first_seen) == "table" and memory.first_seen or {}
  memory.first_seen = seen
  -- Only what comes into being while we have watched two seconds on end: just
  -- after a load or a door, all about us is new and was not planted.
  local w = type(memory.watching) == "table" and memory.watching or {}
  memory.watching = w
  if type(w.last) ~= "number" or obs.tick < w.last or obs.tick - w.last > 8 then w.since = obs.tick end
  w.last = obs.tick
  local watched = type(w.since) == "number" and obs.tick - w.since >= 8
  local nf = here and type(here.not_foes) == "table" and here.not_foes or {}   -- a mine is one wherever it was laid
  local found, list = {}, {}
  -- One that can walk and strike by its flags (a land mine's say neither:
  -- 0x4, 0x20000) and is no totem, bomb or trap (types 11 and 10 in the game's
  -- data) is an enemy, not a planted thing, whomever it looks at: it was called,
  -- or stepped out of something, and has not walked yet. (All our logs to
  -- 2026-12-26 11:50: of 3,950 steps off what was "planted" 1,650 were off
  -- such; the tank let go of them for it. Asked only of those with one of us as
  -- target, 120 were left in half an hour, all wrong: one that casts looks at
  -- whom it casts on. Archaedas, 11:46 to 11:47, nine times.)
  -- One is what it does not look: a Broken Cadaver explodes after a few
  -- seconds, 600 to 700 to all near (Allakhazam's Stratholme page).
  local BLOWS = { [10383] = true }
  local function ordinary(u)
    if nf[u.entry] or BLOWS[u.entry or 0] or select(2, planted_reach(u)) then return false end
    local flags = u.unit_flags or 0
    if math.floor(flags / 0x4) % 2 == 1 or math.floor(flags / 0x20000) % 2 == 1 then return false end
    local fact = u.entry and rawget(wb, "creature") and wb.creature(u.entry)
    return type(fact) == "table" and type(fact.type) == "number" and fact.type ~= 11 and fact.type ~= 10
  end
  for _, u in ipairs(obs.units or {}) do
    if u.hostile and not u.dead and not u.is_player and not include("mends").is(here, u) and not ordinary(u) then list[#list + 1] = u end   -- one that mends them harms nobody
  end
  -- A trap among the objects (type 6) is one too, a hunter's own not. (The
  -- Blood Furnace, the Horde 61s, 2026-12-25 18:49:09 to 18:49:15, by the
  -- film: two Proximity Bombs thrown among us, five seconds each, then 1,800
  -- on all within ten yards; healer and warlock dead, the tank after them.)
  for _, g in ipairs(obs.objects or {}) do
    if g.type == 6 and not string.find(g.name or "", "Trap", 1, true) and not include("mines").harmless(here, g) then list[#list + 1] = g end
  end
  for _, u in ipairs(list) do
    if type(u.distance) == "number" and u.guid and type(u.x) == "number" then
      local f = seen[u.guid]
      if after and (type(f) ~= "table" or type(f.tick) ~= "number") then f = { moved = true }
      elseif type(f) ~= "table" or type(f.tick) ~= "number" or obs.tick < f.tick then
        local close = u.distance <= 6
        for _, m in ipairs(obs.party or {}) do
          if not close and type(m.x) == "number" and type(m.y) == "number" and m.in_view ~= false and
             (m.x - u.x) ^ 2 + (m.y - u.y) ^ 2 <= 36 then close = true end
        end
        f = { tick = obs.tick, at = obs.time, near = watched and close, fresh = watched and u.distance <= 25 }
        seen[u.guid] = f
      end
      if f.moved == nil and u.moving then f.moved = true end
      local reach, known = planted_reach(u)
      if (f.near or nf[u.entry] or known) and not f.moved and not u.moving and not (after and not include("mines").mind(obs, u, f.at)) and u.distance < reach + (u.type == 6 and 2 or 0) and
         not include("mines").leave(obs, here, u, f.near or f.fresh) then found[#found + 1] = u end
    end
  end
  local clouds = field.clouds(obs)
  for _, u in ipairs(clouds) do
    if type(u.distance) == "number" and u.distance < PLANTED_REACH then found[#found + 1] = u end
  end
  for _, u in ipairs(include("mines").laid(obs, clouds)) do
    if u.distance < PLANTED_REACH then found[#found + 1] = u end
  end
  table.sort(found, function(a, b) return a.distance < b.distance end)
  -- Forget what is long gone: a hundred at most.
  local n = 0
  for g, f in pairs(seen) do n = n + 1 if n > 100 or type(f) ~= "table" or type(f.tick) ~= "number" or obs.tick - f.tick > 2400 then seen[g] = nil end end
  return found
end

-- What the instance's data names as no enemy to fight (instances.lua,
-- not_foes: a mine, a trap) is in no list of them: ground to step off, not a
-- target or one to taunt (dga Gnomeregan 2026-12-24 18:37:13: the tank on a
-- Dark Iron Land Mine, and Taunt pressed on mines 11 times in 70 presses;
-- Thrall). With nothing else in the fight the list stays as it is.
-- The beast one of us is taming is no foe of ours: a tameable beast whose
-- target is a member that said "taming" within fifteen seconds and stands
-- above half its health. Anything else on that member is fought as ever.
local function spare_tamed(obs, foes)
  local tamers
  for _, m in ipairs(obs.party or {}) do
    local h = type(memory.heard) == "table" and memory.heard[string.lower(m.name or "")]
    if type(h) == "table" and h.taming and type(h.time) == "number" and obs.time - h.time < 15 and m.guid and
       not m.dead and (m.max_health or 0) > 0 and (m.health or 0) / m.max_health > 0.5 then
      tamers = tamers or {}
      tamers[m.guid] = true
    end
  end
  if not tamers then return foes end
  local kept = {}
  for _, u in ipairs(foes) do
    local kind = tamers[u.target] and type(u.entry) == "number" and u.entry > 0 and rawget(wb, "creature") and wb.creature(u.entry)
    if not (type(kind) == "table" and kind.tameable and kind.type == 1) then kept[#kept + 1] = u end
  end
  return kept
end

local function unplanted(obs, foes)
  local nf = here and here.not_foes
  if type(nf) ~= "table" or #foes == 0 then return foes end
  local list = {}
  for _, u in ipairs(foes) do if not nf[u.entry] then list[#list + 1] = u end end
  -- Nothing but mines left: for those of us who shoot one within their reach
  -- it is still a target; for nobody else, and none farther off, is it a
  -- fight. (dg4a, Gnomeregan, 2026-12-26 03:59:16: the Agent dead, a mine 31
  -- yards off "in the fight"; "shoots at us: killed first", the pets sent,
  -- the tank seventeen yards out to it, 375 on him when it burst.)
  if #list == 0 then
    for _, u in ipairs(foes) do if include("mines").shoots(obs, u) then list[#list + 1] = u end end
  end
  return list
end

-- Somebody we walk with after a word (a stop with `follow`): what attacks
-- them is our fight too, though none of us is its target (the Disciple of
-- Naralex's walk: the cavern's beasts come for him, and he must live).
local function escorted(obs, foes)
  local t = memory.chore
  local who = leading and type(t) == "table" and type(t.following) == "string" and t.following
  if not who then return foes end
  local have, added = {}, nil
  for _, u in ipairs(foes) do have[u.guid] = true end
  for _, u in ipairs(obs.units or {}) do
    if u.target == who and u.hostile and not u.dead and (u.health or 0) > 0 and not have[u.guid] and type(u.distance) == "number" and u.distance <= 60 then
      if not added then
        added = {}
        for _, f in ipairs(foes) do added[#added + 1] = f end
      end
      added[#added + 1] = u
    end
  end
  return added or foes
end

-- One that summons and is in combat within 60 yards while we fight is one of
-- the fight's enemies, whether or not it has any of us as its target: it
-- attacks nobody and calls the room (dgh Gnomeregan 2026-12-24
-- 20:36:01-20:37:09, a counting run lost with three bosses down: a Mobile
-- Alert System "joined" in the fight's first second and was in no list of
-- enemies 19 s later; a Guardian, an Agent, a Nullifier and three Leprous
-- pairs came in 35 s, a wipe. dga 19:52-19:54 was the same).
local function with_summoners(obs, foes)
  if #foes == 0 then return foes end
  local d = callers_data()
  if not d then return foes end
  local have, added = {}, nil
  for _, u in ipairs(foes) do have[u.guid] = true end
  for _, u in ipairs(obs.units or {}) do
    local c = u.entry and d[u.entry]
    if type(c) == "table" and c.how == "summons" and not have[u.guid] and u.hostile and not u.dead and (u.health or 0) > 0 and
       field.in_fight(u) and type(u.distance) == "number" and u.distance <= 60 then
      if not added then
        added = {}
        for _, f in ipairs(foes) do added[#added + 1] = f end
      end
      added[#added + 1] = u
      if memory.summoner_said ~= u.guid then
        memory.summoner_said = u.guid
        say(obs, string.format("%s is in combat %.0f yards off with none of us its target: one of the fight's enemies all the same", u.name or "?", u.distance))
      end
    end
  end
  return added or foes
end

-- Off all of them at once, to a place out of reach of each: away from where
-- they stand together. The tank too: what is at us follows him off them.
-- Said once for each new nearest.
local function off_planted(obs, after)
  local found = planted_near(obs, after)
  -- Rooted, no order to walk gets us off: we fight on where we are. (The same
  -- fight: the tank ten seconds with nothing pressed before his death, the
  -- Earthgrab Totem nine yards off.)
  if obs.rooted then return false end
  local first = found[1]
  if not first then return false end
  include("anchor_off").saw(found, planted_reach)
  local ax, ay = 0, 0
  for _, u in ipairs(found) do
    local dx, dy = obs.x - u.x, obs.y - u.y
    local d = math.max(math.sqrt(dx * dx + dy * dy), 0.5)
    ax, ay = ax + dx / d / d, ay + dy / d / d
  end
  local a = math.sqrt(ax * ax + ay * ay)
  if a < 1e-6 then ax, ay, a = obs.x - first.x + 0.01, obs.y - first.y, 1 end
  if type(memory.off_planted) ~= "table" or memory.off_planted.guid ~= first.guid then
    memory.off_planted = { guid = first.guid }
    say(obs, string.format("off %s%s, planted %.0f yards from us: out of their reach", first.name or tostring(first.entry),
                           #found > 1 and string.format(" and %d more", #found - 1) or "", first.distance))
  end
  local far = 0
  for _, u in ipairs(found) do far = math.max(far, (planted_reach(u))) end
  local step = far + 2
  if first.type == 6 and first.distance < 2 then step = step + 2 end   -- as far out as from any
  -- Not toward those we have not woken: straight away from the mines took
  -- the healer and the tank into the next packs' reach (dga Gnomeregan
  -- 2026-12-24 16:07:49-16:09:10: five steps off mines in ten seconds, then
  -- a Mechanized Guardian, an Agent, an Arcane Nullifier and two Leprous
  -- from 34-48 yards on the healer; a wipe). Of eight bearings out of the
  -- mines' reach, the one nearest the straight way off that ends no nearer
  -- (by 2 yards) to one not fighting us within 30 yards of it; with none,
  -- the straight way as before.
  local mine = {}
  for _, u in ipairs(found) do mine[u.guid] = true end
  local ours = field.ours(obs)
  local idle = {}
  for _, u in ipairs(obs.units or {}) do
    if field.real(u) and not mine[u.guid] and not u.is_player and type(u.x) == "number" and not (u.target and ours[u.target]) then
      idle[#idle + 1] = u
    end
  end
  local ux, uy = ax / a, ay / a
  local best, best_dot
  -- The tank stays where his healer sees him, and the healer on the tank's side of it (step_off.lua).
  local mends = not leading and role_of(obs) == "healer"
  local healer, spots = (leading or mends) and not after and include("step_off").healer(obs, mends and "tank" or nil) or nil, {}
  if #idle > 0 or healer then
    for i = 0, 7 do
      local t = i * math.pi / 4
      local cx, cy = ux * math.cos(t) - uy * math.sin(t), ux * math.sin(t) + uy * math.cos(t)
      local spot = { x = obs.x + cx * step, y = obs.y + cy * step, z = obs.z }
      local ok = true
      for _, u in ipairs(found) do if field.gap(spot, u) < planted_reach(u) then ok = false end end
      for _, u in ipairs(idle) do
        local d = field.gap(spot, u)
        if d < 30 and d < field.gap(obs, u) - 2 then ok = false end
      end
      local dot = cx * ux + cy * uy
      if ok and (not best_dot or dot > best_dot) then best, best_dot = spot, dot end
      if ok then spot.dot = dot spots[#spots + 1] = spot end
    end
    best = healer and include("step_off").pick(obs, spots, healer, step, mends and found or nil, planted_reach) or best
  end
  include("mines").free = true
  go(obs, best or { x = obs.x + ux * step, y = obs.y + uy * step, z = obs.z }, "off the planted")
  include("mines").free = false
  return true
end

-- A foe's long cast that will burst about it: out of its reach until it is
-- over. From the spell's own facts, for any foe anywhere: a cast of three
-- seconds or more, an effect that deals damage over fifteen yards or more,
-- its most at least three tenths of our own health, and we within three
-- yards of that reach with more than a third of a second of the cast left.
-- (Arcanist Doan's Detonation: five seconds, 638 to 862 within 30 yards;
-- the Horde five at 30, 2026-12-25 05:51:54: the priest and the hunter dead
-- on the same tick 27 seconds into the fight, the mage 17 seconds on, a
-- wipe.) Straight away from the caster, five yards past the reach.
local function off_blast(obs, foes, member)
  -- A foe spinning (field.spinning: an aura that strikes all within a few
  -- yards every second or two): everyone but the tank steps out past its
  -- reach and stays out until the aura is gone; the ranged go on from
  -- there, the melee wait. The tank stays on it: nobody else is to be
  -- looked at when it stops. (Herod's Whirlwind, the Armory, 2026-12-25
  -- 07:32:05 to 07:32:09: priest, mage, warlock and rogue dead in four
  -- seconds beside him.) Here and not in a function of its own: this
  -- file's main part is at Lua's 200 local names.
  -- One of ours cursed to strike its own side (field.bane): the cursed one
  -- walks away from the others, and the others from it, until none of ours
  -- stands within its reach; then each fights on from where it stands. The
  -- tank stays on what it holds: cursed itself, the others leave it.
  -- (Omor the Unscarred's Treacherous Aura, 2026-12-25 08:39:15.)
  if role_of(obs) ~= "tank" and include("bane").apart(obs, go, say) then return true end
  if include("burst").off(obs, foes, here, MELEE[obs.class], go, say) then return true end
  local spinner, spin = nil, nil
  if member then spinner, spin = field.spinning(obs, foes) end
  if spinner then
    local gap = field.gap(obs, spinner)
    if gap < spin.reach + 4 then
      if memory.spin_said ~= spinner.guid or type(memory.spin_at) ~= "number" or obs.tick - memory.spin_at > 60 or obs.tick < memory.spin_at then
        say(obs, string.format("out of %s's %s: it strikes all within %.0f yards, we are %.0f off", spinner.name or "?", tostring(spin.name or "spin"), spin.reach, gap))
      end
      memory.spin_said, memory.spin_at = spinner.guid, obs.tick
      go(obs, include("circle").place(obs, spinner, spin.reach + 6, party and party[1]), "out of a spin")   -- round it, not off with it
      return true
    end
    if MELEE[obs.class] then memory.waited = obs.tick return true end   -- out of it: the melee wait for its end
  end
  if type(obs.max_health) ~= "number" or obs.max_health <= 0 then return false end
  local from, fact, most
  for _, u in ipairs(foes or {}) do
    if (u.casting_spell or 0) > 0 and (u.cast_remaining or 0) > 0.3 and type(u.x) == "number" and type(u.y) == "number" then
      local ok, f = pcall(wb.spell, u.casting_spell)
      if ok and type(f) == "table" and (f.cast_time or 0) >= 3 and type(f.radius) == "number" and f.radius >= 15 and f.radius <= 60 and
         type(f.effects) == "table" and type(f.points) == "table" then
        local hit = 0
        for i = 1, 3 do
          if f.effects[i] == 2 and type(f.points[i]) == "number" then hit = math.max(hit, f.points[i]) end
        end
        if hit >= 0.3 * obs.max_health and field.gap(obs, u) < f.radius + 3 and (not most or hit > most) then from, fact, most = u, f, hit end
      end
    end
  end
  if not from then return false end
  if memory.blast_said ~= from.guid .. ":" .. tostring(from.casting_spell) or type(memory.blast_at) ~= "number" or obs.tick - memory.blast_at > 40 or
     obs.tick < memory.blast_at then
    say(obs, string.format("out of %s's %s: %.0f within %.0f yards in %.1f s, we are %.0f off with %d health", from.name or "?", tostring(fact.name or from.casting_spell),
                           most, fact.radius, from.cast_remaining or 0, field.gap(obs, from), obs.health or 0))
  end
  memory.blast_said, memory.blast_at = from.guid .. ":" .. tostring(from.casting_spell), obs.tick
  local dx, dy = obs.x - from.x, obs.y - from.y
  local d = math.sqrt(dx * dx + dy * dy)
  if d < 0.5 then dx, dy, d = 1, 0, 1 end
  local reach = fact.radius + 5
  go(obs, { x = from.x + dx / d * reach, y = from.y + dy / d * reach, z = obs.z }, "out of a blast")
  return true
end

local function tank_fight(obs, foes)
  if off_planted(obs) then return end
  if off_blast(obs, foes) then return end
  if include("cone").step(obs, foes, go, say) then return end   -- sprayed at another, the tank between
  local target = loose(obs, foes) or find(foes, memory.target) or foes[1]
  if include("held_back").is(target.guid) then return end   -- no blow or throw at it now (held_back.lua)
  -- A walk begun to another one ends when what we are on now is in reach: the class file
  -- orders nothing there, and the walk ran on. (Ourdan, the Mana-Tombs, 2026-12-26
  -- 23:35:17, from the recording: for one tick to a Sorcerer 37 yards off, then on the
  -- Darkcaster beside him again; he ran the whole way there with it at his back, and
  -- back, out of the healer's sight, and died.) In reach is the server's own rule
  -- (Unit::GetMeleeRange): both reaches and 4/3, five yards at least; a player's is 1.5.
  local to = memory.closing_on
  if type(to) == "table" and to.guid ~= target.guid and target.distance <= math.max(5, (target.reach or 0) + 1.5 + 4 / 3) and memory.walk_ended ~= to.asked then
    memory.walk_ended = to.asked   -- once for each walk
    wb.stop()
  end
  if camp.known("Defensive Stance") and not camp.aura(obs.guid, "Defensive Stance") and
     camp.press(obs, "Defensive Stance") then return end
  -- A warrior's Taunt is the class file's (30 yards, any facing, #349); this
  -- close one stays for the others' kits.
  if obs.class ~= 1 and target.target ~= obs.guid and target.distance < 5 and not include("taunts").holds(obs, target.guid) and not include("taunts").vain(obs, target.guid) and
     camp.press(obs, "Taunt", target.guid) then return end
  -- A level-60 warrior tank has a kit of its own: the class file fights in
  -- Battle Stance, for damage.
  if party.raid and tank.raid(obs, target) then memory.going = nil return end
  -- Threat is the class file's (classes/warrior.lua tank(): Taunt within 30
  -- yards, the shouts, Shield Block and Revenge, then Sunder and Heroic
  -- Strike with the rage). A Sunder pressed here at 25 rage took those ticks
  -- (Varian, dga run 11, 2026-12-23: Sunder and Heroic Strike 0.2 s apart in
  -- both tank deaths, no Taunt and no shout).
  if tank.fight(obs, target) then memory.going = nil return end
  engage(obs, target)
end

-- A runner at the end of its life is left to the ranged: chasing it finds its friends.
local function running_away(unit)
  return unit.moving and unit.health < unit.max_health * 0.3 and unit.distance > 12
end

-- The healer running low in a fight: at 35% a mana potion if she carries one,
-- and she says so and the tank is told ("oom"): he uses what he keeps for
-- the worst. (dga, Kam Deepfury's block, 2026-12-23 11:27: Degmir at 15 of
-- 1537 mana, the tank dead a moment later, then all five.) True when it used
-- the tick.
-- What a level 25 has for itself in a retreat fight: a healthstone under 35%,
-- a bandage under 50% with nothing on us. True when it used the tick.
local function self_mend(obs)
  if not obs.in_combat or obs.max_health <= 0 then return false end
  local hp = obs.health / obs.max_health
  if hp >= 0.5 or (memory.mended_at and obs.tick - memory.mended_at < 40) then return false end
  local on_me = false
  for _, u in ipairs(obs.units) do if field.real(u) and u.target == obs.guid then on_me = true end end
  local items = wb.items and wb.items() or obs.items or {}
  for _, item in ipairs(items) do
    local kind = not item.worn and item.entry and wb.item(item.entry)
    if kind and kind.use_spell and (kind.required_level or 0) <= obs.level and wb.cooldown(kind.use_spell) == 0 then
      local stone = hp < 0.35 and string.find(item.name or kind.name or "", "Healthstone", 1, true)
      local bandage = not on_me and not obs.moving and kind.class == 0 and kind.subclass == 7 and not camp.aura(obs.guid, "Recently Bandaged")
      if stone or bandage then
        memory.mended_at = obs.tick
        say(obs, string.format("%s at %.0f%%", stone and "healthstone" or "bandage", hp * 100))
        if bandage then wb.use_item(item.guid, obs.guid) else wb.use_item(item.guid) end
        return true
      end
    end
  end
  return false
end

-- The tank in a retreat fight: with two or more on him, Demoralizing Shout
-- where it is missing and Thunder Clap (never within fifteen yards of the
-- sheep), as a level 25 warrior has them.
local function retreat_tank(obs, foes, sleeper)
  if self_mend(obs) then return true end
  local close, shouted = 0, 0
  for _, u in ipairs(foes) do
    if u.distance < 8 and u.guid ~= sleeper then
      close = close + 1
      if camp.aura(u.guid, "Demoralizing Shout") then shouted = shouted + 1 end
    end
  end
  if close < 2 then return false end
  if shouted * 2 < close and camp.known("Demoralizing Shout") and camp.press(obs, "Demoralizing Shout") then return true end
  local sheep = sleeper and find(obs.units, sleeper)
  local id = camp.known("Thunder Clap")
  if id and wb.cooldown(id) == 0 and not (sheep and not sheep.dead and sheep.distance < 15 and sleeping(obs, sleeper)) and camp.press(obs, "Thunder Clap") then return true end
  return false
end

-- The tank walking back or standing to draw them (the pull phase: no fight
-- code runs, so the warrior's own Taunt never does): an enemy within 30 yards
-- on one of us, not the sheep, is taunted back, the nearest; instant, so the
-- walk goes on. dga Stockade run 11, 2026-12-23: Taunt in 0 of 7 tank
-- stories; 19:14:48 a Convict on Degbel while the tank walked back, rage 32,
-- nothing pressed in ten seconds, then the wipe.
-- Whether Taunt is held by our own presses: within 8 seconds of one that
-- went out, while one is still on its way, and for 2 seconds after one
-- refused as not ready (67). wb.cooldown read 0 inside Taunt's 8 seconds
-- (dgh SFK fight 10, 2026-12-24 00:12:59-00:13:15: our walk-taunt 6.3 s after
-- the last, and three refused r67 in 16 s; Varian's finding, #394).
-- obs.presses holds only the newest four: a tank pressing on every global
-- cooldown pushes a Taunt out of it in four or five seconds. The tick of the
-- newest that went out is kept (memory.dg_taunt_at, a number) and held on for
-- 32 ticks (Varian, 2026-12-24).
local function taunt_held(obs)
  local at = memory.dg_taunt_at
  if type(at) ~= "number" or at > obs.tick then at = nil memory.dg_taunt_at = nil end
  local held = at ~= nil and obs.tick - at < 32
  for _, p in ipairs(obs.presses or {}) do
    local f = p.spell and wb.spell(p.spell)
    if f and include("taunts").names[f.name] then
      local age = p.age or 99
      if p.stage == "launched" then
        local went = obs.tick - math.floor(age * 4)
        if not memory.dg_taunt_at or went > memory.dg_taunt_at then memory.dg_taunt_at = went end
      end
      if p.stage == "launched" and age < 8 then held = true end
      if (p.stage == "sent" or p.stage == "started") and age < 2 then held = true end
      if p.stage == "failed" and p.reason == 67 and age < 2 then held = true end
    end
  end
  return held
end

local taunt_back   -- with `best_on`, which only it uses, in a block of their own: Lua allows this file 200 local names
do
local best_on
function taunt_back(obs, foes, sleeper)
  local name, id, reach = include("taunts").ours()
  if not id or wb.cooldown(id) > 0 or taunt_held(obs) then return false end
  local ours = {}
  for _, m in ipairs(obs.party or {}) do if m.guid then ours[string.lower(m.guid)] = m.name or "?" end end
  local with = type(memory.chore) == "table" and memory.chore.following   -- and the one we walk with
  if type(with) == "string" then ours[string.lower(with)] = "the one we walk with" end
  for _, u in ipairs(type(field.beside) == "table" and obs.units or {}) do   -- and those of the place who fight beside us
    if field.beside[u.entry] and not u.hostile and not u.dead and u.guid then ours[string.lower(u.guid)] = u.name or tostring(u.entry) end
  end
  local best
  local sd = callers_data()
  for _, u in ipairs(foes or {}) do
    local on = u.target and ours[string.lower(u.target)]
    -- Not on one that summons: it stands off and strikes nobody, and the
    -- Taunt is wanted for what runs at a caster (dga 22:57:45, the same fight).
    local c = sd and u.entry and sd[u.entry]
    local summons = type(c) == "table" and c.how == "summons"
    if on and not summons and not u.dead and u.guid ~= sleeper and u.distance <= reach and include("taunts").first(here and here.stops, u, best) and
       include("taunts").seen(u) and not include("taunts").holds(obs, u.guid) and not include("taunts").vain(obs, u.guid) then best, best_on = u, on end
  end
  if not best then return false end
  if not camp.press(obs, name, best.guid) then return false end
  count("walk_taunts")
  say(obs, string.format("taunt on the way: %s off %s, %.0f yards", best.name or best.entry, best_on, best.distance))
  return true
end
end

-- A member in a retreat fight: mends itself; the mage novas a second wave
-- on it (never by the sheep); a pet taunts what is on one of us not the tank.
local retreat_member   -- with `TAUNTS`, which only it uses, in a block of their own: Lua allows this file 200 local names
do
local TAUNTS = { Growl = true, Torment = true, Suffering = true }
function retreat_member(obs, foes, role, orders)
  if self_mend(obs) then return true end
  local sheep = orders.sleeper and find(obs.units, orders.sleeper)
  local near_sheep = sheep and not sheep.dead and sheep.distance < 15
  if obs.class == 8 and not near_sheep then
    local close = 0
    for _, u in ipairs(foes) do if u.distance < 9 and u.guid ~= orders.sleeper then close = close + 1 end end
    local id = camp.known("Frost Nova")
    if close >= 2 and id and wb.cooldown(id) == 0 and camp.press(obs, "Frost Nova") then
      say(obs, string.format("frost nova: %d on us", close))
      return true
    end
  end
  if (obs.class == 3 or obs.class == 9) and wb.pet and wb.pet() and wb.pet_spells and
     (not memory.taunt_at or obs.tick - memory.taunt_at > 20) then
    local lead = orders.unit
    for _, u in ipairs(foes) do
      if u.target and lead and u.target ~= lead.guid and u.guid ~= orders.sleeper and not include("wake").wakes(obs, u) then
        for _, sp in ipairs(wb.pet_spells() or {}) do
          if TAUNTS[sp.name or ""] and wb.cooldown(sp.id) == 0 then
            memory.taunt_at = obs.tick
            wb.pet_attack(u.guid)
            wb.pet_cast(sp.id, u.guid)
            say(obs, string.format("pet: %s on %s", sp.name, u.name or u.entry))
            return false   -- the pet's errand; we go on with our own
          end
        end
        break
      end
    end
  end
  return false
end
end

local function mana_potion(obs)
  local items = wb.items and wb.items() or obs.items or {}
  local best, most
  for _, item in ipairs(items) do
    local kind = not item.worn and item.entry and wb.item(item.entry)
    if kind and kind.class == 0 and kind.subclass == 1 and kind.use_spell and (kind.required_level or 0) <= obs.level then
      local f = wb.spell(kind.use_spell)
      local gives = 0
      for i = 1, 3 do if f and f.effects[i] == 30 then gives = gives + math.max(f.points[i], 1) end end
      if gives > 0 and (not best or gives > most) then best, most = { guid = item.guid, spell = kind.use_spell }, gives end
    end
  end
  return best
end
-- What the server said to the last potion: drunk, it is said; refused as not
-- ready (reason 67: all potions share one cooldown, held until the fight is
-- over, and wb.cooldown does not show it) we do not ask again this fight.
-- (dga, Stockade 12:18-12:19: one drunk at 19%, then a refused press every
-- three seconds, each said as drunk.)
-- Where the last one was drunk in an earlier fight, its minute runs from that fight's end: asked for again when it is
-- over, in this fight. (Our five parties' logs to 30 December 2026, from the end of the fight it was drunk in: 37 of 39
-- refusals as not ready within two minutes came by 57 s, 32 of 35 drunk within two minutes from 61 s on. Zul'Farrak's
-- stair, the second wave a quarter of a minute after the first: Finnus refused at 03:45:13 with 31% mana, ready at
-- 03:45:37, at 1% by 03:45:43 and never asked again; Degmir the same, 04:47:47. Both fives died there.)
local MINUTE = 240   -- ticks
local function potion_answer(obs)
  -- Memory outlives a reload: #279 kept a tick number here, this keeps a table.
  if type(memory.mana_pot) ~= "table" then memory.mana_pot = nil end
  local p = memory.mana_pot
  if not p then return end
  if not p.sent then return end
  for _, press in ipairs(obs.presses) do
    if press.spell == p.sent and press.id ~= p.before and (press.stage == "launched" or press.stage == "failed") then
      if press.stage == "launched" then
        say(obs, string.format("mana potion drunk at %.0f%%", p.share * 100))
        p.next = obs.tick + 240
        p.drunk, p.ended = true, nil
      else
        local runs = press.reason == 67 and not p.drunk and type(p.ended) == "number" and obs.tick >= p.ended and p.ended + MINUTE - obs.tick or 0
        p.held = press.reason == 67 and runs <= 0 and p.late ~= p.sent or nil
        p.next = obs.tick + math.max(8, runs)
        say(obs, string.format("mana potion refused at %.0f%% (reason %s)%s", p.share * 100, tostring(press.reason or "?"),
                               p.held and ": not again this fight" or runs > 0 and string.format(": the last one's minute runs, again in %.0f s", runs / 4) or ""))
      end
      p.sent, p.late = nil, nil
      return
    end
  end
  if obs.tick - p.tick > 12 then p.sent, p.late = nil, nil end
end
local member_fight   -- with `dry_in_fight`, which only it uses, in a block of their own: Lua allows this file 200 local names
do
local function dry_in_fight(obs)
  potion_answer(obs)
  if not obs.in_combat or obs.power_type ~= 0 or (obs.max_power or 0) <= 0 then return false end
  local share = obs.power / obs.max_power
  -- At 35%, both: a tank under three dies in thirty seconds, and at 15% the
  -- call came after he was dead (Kam's block, 12:18). One potion a fight anyway.
  if share < 0.35 and (not memory.oom_said or obs.tick - memory.oom_said > 120) then
    memory.oom_said = obs.tick
    say(obs, string.format("low on mana: %.0f%%", share * 100))
    if party and party[1] then wb.tell(party[1], "oom") end
  end
  local p = memory.mana_pot or {}
  memory.mana_pot = p
  if share >= 0.35 or p.sent or p.held or (p.next and obs.tick < p.next) then return false end
  local best = mana_potion(obs)
  if not best then
    if not memory.no_pot_said or obs.tick - memory.no_pot_said > 2400 then
      memory.no_pot_said = obs.tick
      say(obs, string.format("no mana potion to drink at %.0f%%", share * 100))
    end
    p.next = obs.tick + 40
    return false
  end
  if wb.cooldown(best.spell) > 0 then p.next = obs.tick + 8 return false end
  p.sent, p.tick, p.share, p.before = best.spell, obs.tick, share, nil
  for _, press in ipairs(obs.presses) do if press.spell == best.spell then p.before = press.id break end end
  wb.use_item(best.guid)
  return true
end

function member_fight(obs, foes, role, orders)
  if off_planted(obs) then return end
  if off_blast(obs, foes, true) then return end
  -- Our rogue, seen going in to Sap: back to the tank at once, who comes to
  -- meet us (Thrall, after dga run 13: four on Degbel 27-38 yards from the
  -- tank, twice). Twenty seconds at most; not when the Sap held.
  local try = memory.sap_try
  local lead0 = orders.unit
  if obs.class == 4 and type(try) == "table" and type(try.tick) == "number" and obs.tick >= try.tick and obs.tick - try.tick < 80 and
     orders.phase ~= "sap" and lead0 and not lead0.dead and lead0.distance > 8 then
    if try.guid and camp.aura(try.guid, "Sap") then try.held = true end
    if not try.held then
      if not try.said then
        try.said = true
        say(obs, string.format("sap failed: back to the tank, %.0f yards", lead0.distance))
      end
      if not obs.moving or obs.tick % 4 == 0 then wb.approach(lead0.guid, 4) end
      return
    end
  end
  local shot = role ~= "healer" and orders.phase ~= "down" and not orders.retreat and include("mines").shoot(obs, here)
  if shot then
    if obs.moving and shot.distance > 10 then wb.stop() end
    combat.fight(obs, shot)
    return
  end
  if type(orders.charmed) == "string" and #foes > 0 then
    foes = include("hold").without(foes, orders.charmed)
    if foes[1].guid ~= orders.charmed then
      gently(obs, foes, orders.charmed)
      if put_away(obs, orders.charmed, orders.anchor) then return end
    end
  end
  if include("swarm").fight(obs, foes, party.healer, go, say) then return end
  if include("asleep").over(obs, foes, orders.sleeper, orders.phase == "down", say) then orders.sleeper = nil end
  gently(obs, foes, orders.sleeper)
  include("los").watch(obs, foes, orders.sleeper, say)
  -- The healer's turn for it comes after the heals, below.
  if role ~= "healer" and put_to_sleep(obs, foes, orders.sleeper, orders.anchor) then return end
  local all = foes
  if role ~= "healer" and stop_caller(obs, foes) then return end
  if orders.retreat and retreat_member(obs, foes, role, orders) then return end
  foes = awake(foes, orders.sleeper)
  if type(memory.held_back) == "table" then foes = include("hold").without(foes, memory.held_back.spare) end   -- the others first
  local on_me
  for _, unit in ipairs(foes) do if unit.targeting_me then on_me = on_me or unit end end
  local lead = orders.unit
  -- On our way to a tank who comes back by the entrance (fetch.lua, together) we
  -- fight as with none: he is far, though he may be in sight. (The Alliance 36s,
  -- the Cathedral, 2026-12-26 06:52:17: "not following Scarlet Sorcerer: 112
  -- yards from the tank; back to him", the healer dead sixteen seconds later.)
  if lead and (lead.dead or type(memory.go_together) == "table") then lead = nil end
  -- Nobody calls the targets: everyone takes the nearest until that changes.
  local phase = orders.phase
  if phase == "down" or not lead then phase = nil end
  if phase ~= "pull" and include("cone").step(obs, foes, go, say) then return end   -- aside, out of what one sprays before him
  -- Beyond the reach of one that strikes all round him (aloof.lua): healer
  -- and shooters, unless something is on them.
  local aloof = lead and not on_me and phase ~= "pull" and (role == "healer" or shooter(obs)) and
                include("aloof").step(obs, here, foes, lead, go, say) or nil
  if aloof == "go" then return end
  if aloof == "wait" and role ~= "healer" then return end
  if memory.going and phase ~= "pull" then
    memory.going = nil
    if obs.moving then wb.stop() end
  end
  include("breakers").learn(obs, foes, say)   -- the fives from the raid too: it was their tanks who died
  if role == "healer" then
    -- Our heal just kicked: its school is shut, and we walk out of reach (breakers.lua).
    local kicked = lead and not on_me and not aloof and phase ~= "pull"
    if kicked and include("breakers").shut(obs) and include("breakers").out(obs, foes, lead, go, say) then return end
    -- The tank is out of sight: step up to him, four seconds of it before the
    -- next heal. A window of one and a half seconds let the next heal stop the
    -- walk and fail again: Degmir in the Stockade (2026-12-23 10:43), four
    -- heals into a cell wall, and the tank died alone.
    local last = obs.presses[1]
    if lead and phase ~= "pull" and include("heal_for").step(obs, last, lead, say) then return end   -- it was for another of us
    if last and last.stage == "failed" and last.reason == 47 and last.age < 1.5 and lead and include("heal_for").tank(obs, last, lead) then
      if not (memory.sight_until and obs.tick < memory.sight_until) then say(obs, string.format("out of sight of the tank, %.0f yards: stepping up", lead.distance)) end
      memory.sight_at, memory.sight_until = obs.tick, obs.tick + 16
    end
    -- From the fight's first second, not after two heals into a wall: no
    -- sight of the tank by the server's geometry and we step up the same way
    -- (dga, Kam's block, 12:18: "out of sight" twice, the tank dead 30 s on).
    if lead and phase == "fight" and obs.tick % 4 == 0 and wb.sight and lead.distance > 5 and
       not (memory.sight_until and obs.tick < memory.sight_until) and wb.sight(lead.guid) == false then
      say(obs, string.format("no sight of the tank, %.0f yards: stepping up", lead.distance))
      memory.sight_until = obs.tick + 16
    end
    -- And on his way back with a pack that strikes him (haul.lua).
    include("haul").step_up(obs, foes, phase, lead, say)
    -- Beside him and still refused for sight: a corner or a ledge stands between,
    -- and only at his own place is there none. (The Library, before Houndmaster
    -- Loksey, 2026-12-27 03:50:51 to 03:51:20, recording dg4a-smlib-pk2: the
    -- healer 3.9 yards from the tank and a yard lower, each heal refused for
    -- half a minute, "stepping up" said and no step made, for it ended at five
    -- yards; the tank dead with the healer at full mana. In the seven parties'
    -- logs to then the stepping up was said 105 times within five yards.)
    if memory.sight_until and obs.tick < memory.sight_until and memory.sight_at and lead and lead.distance <= 5 and lead.distance > 1 and
       last and last.stage == "failed" and last.reason == 47 and include("heal_for").tank(obs, last, lead) and
       type(lead.x) == "number" and type(lead.y) == "number" then
      if obs.moving or wb.move_to(lead.x, lead.y, type(lead.z) == "number" and lead.z or obs.z) then return end
    end
    if memory.sight_until and obs.tick < memory.sight_until and lead and lead.distance > 5 then
      -- The tank down in deep water below us: swim to him, not a walk along
      -- the bank above (dgh BFD 2026-12-24 05:45: Ragdan 8 yards under at
      -- -824 -86 -39 against a Threshfin, Ragmir "stepping up" a minute on
      -- the ledge at -31, and he died). Refused, we walk as before.
      if include("lure").dry(here, orders) then return end   -- he comes up to us
      if type(lead.z) == "number" and type(obs.z) == "number" and math.abs(lead.z - obs.z) > 3 and
         (type(memory.swim_at) ~= "number" or obs.tick - memory.swim_at >= 8 or obs.tick < memory.swim_at) then
        memory.swim_at = obs.tick
        if swim_leg(obs, { x = lead.x, y = lead.y, z = lead.z }) then return end
      end
      if not obs.moving then wb.approach(lead.guid, 4) end
      return
    end
    local hid = phase == "fight" and include("hide").step(obs, foes, lead, say, go)
    if hid == "go" then return end
    if dry_in_fight(obs) then return end
    -- One of the place who fights beside us, or the one we walk with, worse off than any of us: before our scratches (ward_heal.lua).
    local function ward(first)
      return not on_me and here and not include("bring").heals_wait(obs, foes, phase, lead) and
             include("ward_heal").mend(obs, here.stops, lead, camp.press, say, first)
    end
    if obs.class == 11 then
      if mend.shape(obs) or ward(true) or mend.run(obs, lead and lead.guid, phase == "pull" or phase == "shoot") then return end
    elseif ward(true) then return
    elseif not include("bring").heals_wait(obs, foes, phase, lead) and combat.support(obs) then return end
    -- Nobody needs a heal this moment: out of reach of those who kick casts, before the next.
    if kicked and include("breakers").out(obs, foes, lead, go, say) then return end
    -- Nobody needs a heal this moment: the undead one named for it is shackled
    -- (hold.lua). A thirty seconds' blow at the tank saved for one cast.
    if include("hold").others(all, orders.sleeper) and include("hold").free(obs) and put_to_sleep(obs, all, orders.sleeper, orders.anchor) then return end
    -- Shot at from afar by what stands: the tank cannot be brought to it nor
    -- it to him, so out of its sight (hide.lua).
    if hid then on_me = nil end
    -- With mana to spare, the tank is mended early: that is less rest afterwards.
    -- Greater Heal first: at 64, rank 5 gives 1,966 and Heal rank 4 gives 712, for the
    -- same mana and time (Spell.dbc; Jaina, from Quagmirran's fight, 2026-12-26 07:32:43).
    if lead and lead.distance < 36 and not on_me and not include("bring").heals_wait(obs, foes, phase, lead) and
       lead.health < lead.max_health * 0.75 and obs.power > obs.max_power * 0.5 and
       (camp.press(obs, "Greater Heal", lead.guid) or camp.press(obs, "Heal", lead.guid) or camp.press(obs, "Lesser Heal", lead.guid)) then return end
    -- The one we walk with, once the party is safe (ward_heal.lua).
    if ward() then return end
    -- Not while the tank is still on its way back to us with the pack.
    local coming = false
    if phase == "pull" and lead and (on_me or lead.distance > 28) and type(orders.anchor) == "table" then
      local place = include("bring").to_place(obs, phase, orders.anchor)
      if place and not on_me and include("haul").stay(obs, phase) then place = nil end   -- not back out of his sight
      if place and not on_me then
        place = include("haul").wait_at(obs, phase, lead, place)
        if near(obs, place, 3) then place = nil end
      end
      if place then
        if not obs.moving or obs.tick % 4 == 0 then go(obs, place, "to where we fight") end
        return
      end
      coming = true
    end
    -- A walk begun up to an enemy ends once one is on us: we strike nothing now, and both
    -- lines below let a walk go on. (Hoxmir, Scholomance, 28 Dec 2026, 00:40:15 to 00:40:20,
    -- from the recording: judged a Necrolyte forty yards off, it aimed back, and the class
    -- file's walk to it ran on for five seconds, 32 yards, twenty-two of them beyond the
    -- tank; three of the five were dead soon after.)
    local to = memory.closing_on
    if lead and on_me and obs.moving and type(to) == "table" and to.asked and memory.walk_ended ~= to.asked and memory.approach_to == to.guid then
      memory.walk_ended = to.asked   -- once for each walk
      wb.stop()
    end
    if lead and not coming and (lead.distance > (aloof and 39 or 28) or (on_me and lead.distance > 6)) then
      if not obs.moving then wb.approach(lead.guid, on_me and 3 or 20) end   -- never lose the tank; bring him what bites us
      return
    end
    if lead and (aloof or hid or on_me or obs.class == 11 or memory.healing or obs.power < obs.max_power * 0.7) then return end   -- a druid at the heals stays at them, and who heals for want of a priest (chance.lua)
  end
  local target = find(foes, orders.target)
  if not target and orders.target then   -- asleep it has no target of its own, and is in no list of foes
    local u = find(obs.units, orders.target)
    if include("turns").is(here, u) and not u.dead then target = u end
  end
  if phase == "shoot" then
    if target and not on_me and shooter(obs) then return engage(obs, target) end
    phase = "pull"   -- the others hold, and defend themselves
  end
  -- What mends them, planted among us, before all else (mends.lua).
  if phase == "fight" and role ~= "healer" and shooter(obs) and not (on_me and on_me.distance <= 10) then
    local ward = include("mends").first(obs, here)
    if ward then
      if memory.mends_said ~= ward.guid then
        memory.mends_said = ward.guid
        say(obs, string.format("%s %s, %.0f yards off: killed first", ward.name or tostring(ward.entry), include("mends").why(here, ward), ward.distance))
      end
      return engage(obs, ward)
    end
    -- And a totem that holds one of us where we stand.
    local totem, held
    totem, held = include("mends").holds(obs, here)
    if totem and not class.avoided(obs, totem.guid) then
      if memory.holds_said ~= totem.guid then
        memory.holds_said = totem.guid
        say(obs, string.format("%s holds %s, %.0f yards off us: killed first", totem.name or tostring(totem.entry), string.lower(held or "?"), totem.distance))
      end
      return engage(obs, totem)
    end
  end
  -- One that stands off and shoots us is killed first by those of us with
  -- range (los.lua), unless something is at our throat; a pet on the second.
  if phase == "fight" and role ~= "healer" and shooter(obs) and not (on_me and on_me.distance <= 10) then
    local far, next_far = include("los").first(obs, foes, orders.anchor, orders.sleeper)
    if far then
      if memory.far_first ~= far.guid then
        memory.far_first = far.guid
        say(obs, string.format("%s shoots at us from %.0f yards: killed first", far.name or far.entry, far.distance))
      end
      engage(obs, far)
      if next_far and wb.pet and wb.pet() and wb.pet_attack and (memory.far_pet ~= next_far.guid or obs.tick % 8 == 0) and not include("wake").wakes(obs, next_far) then
        memory.far_pet = next_far.guid
        wb.pet_attack(next_far.guid)
      end
      return
    end
  end
  -- One that calls or summons, too far from the tank to be his: ours who
  -- shoot, from where we stand, while he holds what is beside him. (Thrall,
  -- 2026-12-26: else it is never killed before its helpers.)
  if phase == "fight" and role ~= "healer" and shooter(obs) and lead and type(lead.x) == "number" and not (on_me and on_me.distance <= 10) and
     not (orders.anchor and field.gap(obs, orders.anchor) > 20) then
    local far
    for _, u in ipairs(foes) do
      local kind = caller_kind(u)
      if (kind == "calls" or here and type(here.lays) == "table" and here.lays[u.entry]) and u.guid ~= orders.target and not class.avoided(obs, u.guid) and type(u.x) == "number" and
         (field.gap(u, lead) > 25 or kind == "calls" and field.gap(u, lead) > 8 and include("frail").is(obs, u)) and u.distance <= 30 and (not far or u.distance < far.distance) and
         include("los").from_here(obs, u, orders.anchor or lead) then far = u end
    end
    if far then
      if memory.far_caller ~= far.guid then
        memory.far_caller = far.guid
        say(obs, string.format("%s calls from %.0f yards off the tank: we who shoot take it", far.name or far.entry, field.gap(far, lead)))
      end
      return engage(obs, far)
    end
  end
  if not target then target = on_me or (phase ~= "pull" and foes[1]) or nil end
  if not target then return true end
  -- Mage and warlock stay on the one who wakes the others (last_blow.lua).
  if phase == "fight" and role ~= "healer" and (obs.class == 8 or obs.class == 9) and not on_me then
    local lord = include("last_blow").for_casters(foes, target, here and here.last_blow, 30)
    if lord and not class.avoided(obs, lord.guid) then target = lord end
  end
  -- Let the tank have it first.
  local fresh = target.target ~= obs.guid and lead and target.target ~= lead.guid and target.health > target.max_health * 0.95
  if (phase == "pull" and not on_me) or (fresh and phase) then
    -- A cast on its way at the one before goes first: our place waits, and is no way out of anything. (Oultok, the Blood
    -- Furnace, 27 Dec 2026, 05:34:13: the leader named another, and half a second into a Frostbolt the mage
    -- walked back twelve yards.) In a pull we go as before: the enemy is on its way there.
    if orders.anchor and not (phase ~= "pull" and obs.casting_spell) then
      local spot = stand_spot(obs, orders.anchor, role)
      if role == "healer" then spot = include("haul").wait_at(obs, phase, lead, spot) end
      if not near(obs, spot, 3) then go(obs, spot) end
    end
    return
  end
  if running_away(target) and (obs.class == 1 or obs.class == 4) then return end
  -- What bites us comes before the leash: a far target with one on us means
  -- we fight the one on us (dgh, Shadowfang Keep, 2026-12-23 12:15: Ragsyn's
  -- target was a Moonwalker 31 yards from the tank, a Slavering Worg was on
  -- him, and the leash had him do nothing until he died, 65 yards out).
  if on_me and on_me ~= target and lead and lead.x and target.x and field.gap(target, lead) > 25 then target = on_me end
  -- Not after one more than 20 yards from where we fight (the anchor), as
  -- the leader holds too (#510; dga Gnomeregan 2026-12-24 09:55-09:59: most
  -- of fifteen joiners came on Degbel and Degmir, out by the Mobile Alert
  -- System among the Leprous ones; Thrall). Another within it is taken, or
  -- we keep to our place. A ranged one, standing within it, shoots one in
  -- the fight it can reach from there.
  -- With the tank dead there is no such place: what is on us is finished
  -- where it stands. (The Horde 33s at Herod, 2026-12-25 21:11:14: the tank
  -- dead 24 yards from the anchor, Herod at 10%; the rogue, whole but for
  -- some twenty health, "keeping to our place" for most of half a minute, and
  -- hunter and priest died with 154 of his 10,688 left.)
  -- Nor with the tank out of view, on the way back in: "where we fight" is where
  -- it fell. (The Alliance 36s, the Cathedral, 2026-12-26 06:51:41 to 06:53:10:
  -- four on their way to meet it struck by a lot of four, "not after Scarlet
  -- Wizard: 170 yards from where we fight; keeping to our place", all dead.)
  local anchor = lead and orders.anchor or nil
  -- What the tank is in melee with is always ours to fight: the leash there
  -- is his (#510) (Thrall: a boss, or one that will not come, 21 yards out).
  local tank_on = lead and type(lead.x) == "number" and type(target.x) == "number" and
                  (field.gap(target, lead) <= 8 or target.target == lead.guid and field.gap(target, lead) <= 10)
  -- One that has us for its target is ours only where it can strike us by hand (the
  -- game's own reach: both bodies and 4/3 yards, five at least). One that shoots at us
  -- from afar is no reason to walk out to it.
  local bites = target == on_me and target.distance <= math.max(5, (type(target.reach) == "number" and target.reach or 1.5) + 1.5 + 4 / 3)
  if anchor and type(anchor.x) == "number" and type(target.x) == "number" and not bites and not tank_on and field.gap(target, anchor) > 20 then
    -- A ranged one shoots it from our ground (within 20 yards of the anchor,
    -- 30 yards' reach): what we must not do is walk out, not shoot out.
    local ranged = shooter(obs)
    if ranged and target.distance <= 30 and field.gap(obs, anchor) <= 20 and include("los").from_here(obs, target, anchor) then
      if memory.finishing ~= target.guid then
        memory.finishing = target.guid
        say(obs, string.format("shooting %s from our ground: %.0f%%, %.0f yards from the anchor", target.name or target.entry,
                               target.health / target.max_health * 100, field.gap(target, anchor)))
      end
      return engage(obs, target)
    end
    local other
    for _, u in ipairs(foes) do
      if type(u.x) == "number" and field.gap(u, anchor) <= 20 and (not other or u.distance < other.distance) then other = u end
    end
    if not memory.held_off or obs.tick - memory.held_off > 40 or obs.tick < memory.held_off then
      say(obs, string.format("not after %s: %.0f yards from where we fight; %s", target.name or target.entry, field.gap(target, anchor),
                             other and ("on " .. (other.name or other.entry) .. " instead") or "keeping to our place"))
    end
    memory.held_off = obs.tick
    if not other then
      if wb.pet and wb.pet() and memory.pet_on then wb.pet_follow() memory.pet_on = nil end   -- nor our pet
      local spot = stand_spot(obs, anchor, role)
      if not obs.casting_spell and not near(obs, spot, 3) then go(obs, spot) end
      return
    end
    target = other
  end
  -- A melee member does not follow its enemy more than 25 yards from the tank:
  -- a Defias that runs keeps us as its target, at any health, and leads us into
  -- the next room. Back to the tank's side, and the enemy comes back with us.
  -- (Degbel in the Stockade, 2026-12-23 11:08: 30 yards ahead after a Prisoner,
  -- three more joined on him and the healer, the tank ran 49 yards after them
  -- and died.)
  -- Not off a summoner the leader has named: all go for it at once, while it
  -- lives it calls (Thrall, 2026-12-24 13:28; dga 13:24:10: "not following
  -- Mobile Alert System: 32 yards from the tank").
  local d = callers_data()
  -- Not the healer: she keeps her own range (Thrall, 13:40).
  local summoner = role ~= "healer" and orders.target == target.guid and d and type(d[target.entry]) == "table" and d[target.entry].how == "summons"
  if summoner and target.distance > 5 then
    if not obs.moving then wb.approach(target.guid, (obs.class == 1 or obs.class == 4) and 3 or 25) end
    if obs.class == 1 or obs.class == 4 or target.distance > 30 then return end
  end
  if not summoner and (obs.class == 1 or obs.class == 4) and lead and lead.x and target.x and field.gap(target, lead) > 25 then
    if not memory.leashed or obs.tick - memory.leashed > 40 then
      say(obs, string.format("not following %s: %.0f yards from the tank; back to him", target.name or target.entry, field.gap(target, lead)))
    end
    memory.leashed = obs.tick
    if lead.distance > 6 and not obs.moving then wb.approach(lead.guid, 4) end
    return
  end
  -- A hunter's or warlock's pet goes where its master's target is, and chases
  -- a runner the same way: nothing more than 25 yards from the tank is opened
  -- on by them, and the pet is called back to us.
  -- One hitting us at arm's length is fought where it stands.
  if not summoner and (obs.class == 3 or obs.class == 9) and lead and lead.x and target.x and target.distance > 8 and field.gap(target, lead) > 25 then
    if wb.pet and wb.pet() and memory.pet_on then wb.pet_follow() memory.pet_on = nil end
    if lead.distance > 12 and not obs.moving then wb.approach(lead.guid, 8) end
    if not memory.leashed or obs.tick - memory.leashed > 40 then
      say(obs, string.format("not after %s: %.0f yards from the tank; the pet comes back", target.name or target.entry, field.gap(target, lead)))
    end
    memory.leashed = obs.tick
    return
  end
  -- Behind a boss the tank holds, not before him (behind.lua).
  if role ~= "healer" and MELEE[obs.class] and not on_me and here and
     include("behind").step(obs, target, lead, here.stops, foes, go, say) then return end
  engage(obs, target)
end
end

-- --------------------------------------------------------------- leading

local function tell_all(text)
  for _, name in ipairs(party) do
    if name ~= me then wb.tell(name, text) end
  end
end

local function set_phase(obs, phase)
  if memory.phase ~= phase then
    memory.phase, memory.since = phase, obs.tick
    memory.changed = true
  end
end

-- Before a pull of two or more: one of them, not the first, that a rogue of
-- ours could reach without passing others. True while the leader waits for it;
-- half a minute at most, once a pull. Nothing happens where the class file
-- cannot do it.
-- On for the dungeon parties' pulls of four or more and those with a boss in
-- them (Thrall, 2026-12-23, after three deaths with the healer dry): the sheep
-- holds one, the sap another. Joel's rule (21 Dec): only from stealth, only on
-- one not yet fighting, before the pull or not at all; a sap that fails is
-- said and the pull goes on with the sheep alone. Never with Joel's party.
-- Off since 2026-12-27 until it works (Thrall): of 264 pulls begun with one, the
-- raid's fives, dgh and dga, it held in 67, in Stratholme in 10 of 118, and those
-- fights were no shorter. "sap on" to the leader has one party try it, kept over a
-- restart and a change of policy, for the mending to be measured on; "sap off".
local function sap_on()
  if type(memory.sap_on) ~= "boolean" then
    local k = rawget(wb, "kept") and wb.kept()
    memory.sap_on = type(k) == "table" and k.sap == true
  end
  return memory.sap_on
end

-- How near a creature notices us: twenty yards at our level, a yard less
-- for each level we stand above it and more for each below (the server's
-- rule), five at least.
local function aggro_reach(obs, unit)
  return field.notice(unit, obs.level or 0)
end

-- The spot `yards` behind a unit, by the way it faces.
local function behind(unit, yards)
  local f = unit.facing or 0
  return { x = unit.x - yards * math.cos(f), y = unit.y - yards * math.sin(f), z = unit.z }
end

-- Whether `from` stands before a unit: within sixty degrees of its facing.
local function faces(unit, from)
  local a = math.atan2(from.y - unit.y, from.x - unit.x) - (unit.facing or 0)
  a = (a + math.pi) % (2 * math.pi) - math.pi
  return math.abs(a) < math.pi / 3
end

-- Our rogue, as a unit in sight.
local function our_rogue(obs)
  for _, m in ipairs(obs.units) do if m.is_player and not m.hostile and m.class == 4 then return m end end
end

-- Where the tank waits while the rogue goes in: within 22 yards of the Sap
-- point, so that a failed Sap is a Taunt away and not a run, and beyond the
-- reach at which any of them would notice him. Where he stands, if that
-- will do; else the nearest such spot round from the target toward him that
-- he can walk to. None: he waits where he is. (dga Stockade run 13,
-- 2026-12-23 22:35 and 22:44: two failed Saps, four on the rogue 27-38
-- yards from the tank, beyond everything he has; Thrall.)
local function sap_wait_spot(obs, unit, foes)
  local back = behind(unit, 3.5)
  local function clear(p)
    if field.gap(p, back) > 22 then return false end
    for _, f in ipairs(foes) do
      if not f.dead and field.gap(f, p) < aggro_reach(obs, f) + 2 then return false end
    end
    return true
  end
  if clear(obs) then return { x = obs.x, y = obs.y, z = obs.z, here = true } end
  local spots = {}
  local base = math.atan2(obs.y - unit.y, obs.x - unit.x)
  for _, turn in ipairs({ 0, 0.5, -0.5, 1, -1, 1.5, -1.5 }) do
    for d = 16, 26, 2 do
      local p = { x = unit.x + d * math.cos(base + turn), y = unit.y + d * math.sin(base + turn), z = unit.z }
      if clear(p) then spots[#spots + 1] = { x = p.x, y = p.y, z = p.z, d = field.gap(p, obs) } break end
    end
  end
  table.sort(spots, function(a, b) return a.d < b.d end)
  for i = 1, math.min(#spots, 3) do
    local p = spots[i]
    local route, why
    if rawget(wb, "path") then route, why = wb.path(p.x, p.y, p.z) end
    local whole = route ~= nil and not route.partial or route == nil and not (why and string.find(why, "no path", 1, true))
    if whole and p.d <= 40 then return p end
  end
  return nil
end

-- Holds against tries this run, for the hold and failure lines.
local function sap_tally()
  local r = type(memory.run) == "table" and memory.run or {}
  local held, failed = tonumber(r.sap_held) or 0, tonumber(r.sap_failed) or 0
  return string.format("%d of %d held this run", held, held + failed)
end

-- Why a Sap came to nothing, for the log: seen on the way in (and by whom),
-- target already fighting, or the rogue not hidden.
local function sap_spoiled(obs, foes)
  local s = memory.sap
  if type(s) ~= "table" or s.done then return end
  s.done = true
  -- The sheep's mark back in the slot the sap borrowed; the pull goes on with it alone.
  if memory.sleeper == s.guid then memory.sleeper, memory.changed = s.mark, true end
  local rogue, unit = nil, find(obs.units, s.guid)
  for _, m in ipairs(obs.units) do if m.is_player and not m.hostile and m.class == 4 then rogue = m end end
  local hidden = rogue and (camp.aura(rogue.guid, "Stealth") or camp.aura(rogue.guid, "Vanish"))
  local why = hidden and "hidden, but no Sap" or "rogue not stealthed"
  if unit and unit.target and (tonumber(unit.target, 16) or 0) ~= 0 then why = "target in combat" end
  for _, foe in ipairs(foes) do
    if rogue and foe.target == rogue.guid then why = "rogue seen by " .. (foe.name or foe.entry) end
  end
  -- The nearest other of them to the rogue, and whether it faced him.
  local near, nd
  for _, u in ipairs(obs.units) do
    if rogue and u.hostile and not u.dead and u.guid ~= s.guid and type(u.x) == "number" then
      local d = field.gap(u, rogue)
      if not nd or d < nd then near, nd = u, d end
    end
  end
  say(obs, string.format("sap failed after %.1f s: %s; rogue %.0f yards from target%s", (obs.tick - s.tick) / 4, why,
                         rogue and unit and field.gap(rogue, unit) or -1,
                         near and string.format("; nearest other %s at %.0f yards%s", near.name or near.entry, nd, faces(near, rogue) and ", facing him" or "") or ""))
  include("events").out("sap", obs.time, { ok = false })
  count("sap_failed")
  say(obs, sap_tally())
  -- `live`: they are fighting already; a Sap given up with nobody woken needs no rescue.
  -- `fight`: the number of the fight it began, which is counted after this.
  local live = #foes > 0 or why == "target in combat" or nil
  memory.sap_failed = { tick = obs.tick, rogue = rogue and rogue.guid, live = live,
                        fight = live and (memory.run.pulls or 0) + (memory.fighting and 0 or 1) or nil }
end

-- A Sap that failed puts what was there on the rogue, away from us. The rogue
-- runs to us at once (member_fight); we stand where we are, the party beside
-- us, and that is where this fight is: decided once. Until none is on the
-- rogue we taunt what is within reach of it. (Thrall, 2026-12-23, after dga run
-- 13's two failed Saps: the tank was to go to meet the rogue. Walking there,
-- and back to the anchor whenever none was on him that moment, the tank went
-- to and fro: Paxdan, Stratholme, 2026-12-26 06:02:12 and 06:07:37, "orders
-- taking turns: anchor …, then to the rogue"; the owner saw it.)
local function sap_rescue(obs, foes)
  local f = memory.sap_failed
  if type(f) ~= "table" or f.live ~= true or type(f.rogue) ~= "string" then return end
  local rogue = find(obs.units, f.rogue)
  local on, close = {}, 0
  for _, u in ipairs(rogue and not rogue.dead and foes or {}) do
    if u.target and string.lower(u.target) == string.lower(f.rogue) and not u.dead and u.guid ~= memory.sleeper then
      on[#on + 1] = u
      if u.distance <= 10 then close = close + 1 end   -- ten yards: the radius of the shout
    end
  end
  if #on == 0 then f.live = nil return end
  table.sort(on, function(a, b) return a.distance < b.distance end)
  if not f.said then
    f.said = true
    say(obs, string.format("sap failed: we fight here, the rogue comes to us; %d on him, %.0f yards off", #on, rogue.distance))
    memory.anchor, memory.plan, memory.walk_on, memory.stuck, memory.going = { x = obs.x, y = obs.y, z = obs.z }, "hold", nil, nil, nil
    memory.leash, memory.changed = { ticks = 9999 }, true
  end
  local taunts = include("taunts")
  -- The nearest we see of them. We see none: to where we do, and the fight is
  -- there; the anchor comes with us, so nothing draws us back.
  local first
  for _, u in ipairs(on) do if not first and taunts.seen(u) then first = u end end
  if not first and not obs.rooted and type(rogue.x) == "number" then
    if not f.stepped then
      f.stepped = true
      say(obs, string.format("sap failed: none of the %d on the rogue in our sight: to where we see them", #on))
    end
    f.walking, memory.anchor = true, { x = obs.x, y = obs.y, z = obs.z }
    set_phase(obs, "fight")
    go(obs, rogue, "to where we see what is on our rogue")
    return true
  end
  if first and f.walking then
    f.walking = nil
    memory.anchor, memory.going, memory.changed = { x = obs.x, y = obs.y, z = obs.z }, nil, true
    wb.stop()
  end
  if first then on[1] = first end
  local name, id, reach = taunts.ours()
  if name and on[1].distance <= reach and wb.cooldown(id) == 0 and not taunt_held(obs) and camp.press(obs, name, on[1].guid) then
    count("sap_taunts")
    say(obs, string.format("sap failed: %s on %s, %.0f yards", name, on[1].name or on[1].entry, on[1].distance))
    return
  end
  local all = taunts.many(obs, rogue, close, #on)
  if all then say(obs, string.format("sap failed: %s, %d on the rogue, %d within ten yards", all, #on, close)) end
end

local function sap(obs, pack, others)
  if not sap_on() or party.escort or not memory.big or not class.can_control then return false end
  local s = memory.sap
  if s ~= nil and (type(s) ~= "table" or s.pulls ~= (memory.run.pulls or 0)) then s = nil memory.sap = nil end
  if s and s.done then return false end
  if not s then
    local someone, distracts = false, false
    for _, h in pairs(memory.heard) do
      if h.sap and obs.time - h.time < 15 and not h.dead then someone, distracts = true, distracts or h.distract == true end
    end
    if not someone or #pack < 2 then return false end
    -- A Sap seen brings the whole pack onto the rogue, away from the tank.
    -- In a pack of six or more that is the run (dgh Gnomeregan 2026-12-24
    -- 21:49:49-21:51:34: a pack of eleven, the rogue seen, six on him 30
    -- yards from the tank, four more in five seconds; a wipe, 56 fights
    -- into a clean run). No Sap there: said once a pull.
    if #pack >= 6 then
      memory.sap = { pulls = memory.run.pulls or 0, tick = obs.tick, done = true, mark = memory.sleeper }
      say(obs, string.format("no sap: a pack of %d; one seen there brings them all onto the rogue", #pack))
      return false
    end
    local best, no
    -- From where our rogue stands (Thrall, after dga run 13): not on one
    -- above the rogue's level; not where the way in, to the spot behind it,
    -- passes another of them that sees it (22:44, seen by a Prisoner on
    -- the way); not on one that faces the rogue with no way round behind it
    -- (22:35, seen by the Insurgent itself, walked into from the front).
    local rogue = our_rogue(obs)
    for i = 2, #pack do
      local unit, kind = pack[i], wb.creature(pack[i].entry)
      local fine = kind ~= nil and kind.type == 7 and (kind.rank or 0) < 3 and unit.distance < 38 and
                   not unit.moving and not field.patrols(unit)
      for _, stop in ipairs(here.stops) do if stop.boss == unit.entry then fine = false end end
      for _, other in ipairs(others) do if field.gap(other, unit) < 14 then fine = false end end
      if unit.guid == memory.sleeper then fine = false end   -- the sheep's: the sap takes another
      if fine and rogue and rogue.x then
        local back = behind(unit, 3.5)
        if (unit.level or 0) > (rogue.level or 99) then fine, no = false, (unit.name or unit.entry) .. " above the rogue's level" end
        -- Nobody may see it on the way, the target itself nor any other, by the
        -- server's own rule for stealth (stealth_sight.lua), the one marked for
        -- the sheep too: it is not asleep yet (dgh Gnomeregan 2026-12-24
        -- 21:49:49). Before, sixty degrees to each side and nine yards were
        -- looked at: Paxbel, Stratholme, 2026-12-26 05:56 to 06:07, three
        -- Saps, three times seen, the nearest other 1 to 5 yards off.
        local walk = include("sap_walk")
        if fine then
          local level = rogue.level or obs.level or 1
          local all = {}
          for _, list in ipairs({ pack, others }) do for _, u in ipairs(list) do all[#all + 1] = u end end
          local way, who, at = walk.lane(unit, rogue, level, all)
          if not way and distracts then way = select(2, walk.throw(unit, rogue, level, all)) end   -- a Distract opens one
          if not way then
            fine, no = false, string.format("%s would see the rogue on the way to %s, %.0f yards from it", who.guid == unit.guid and "it" or who.name or who.entry,
                                            unit.name or unit.entry, field.gap(who, at))
          end
        end
        if fine and faces(unit, rogue) and rawget(wb, "path") then
          local route, why = wb.path(back.x, back.y, back.z)
          if route and route.partial or route == nil and why and string.find(why, "no path", 1, true) then
            fine, no = false, (unit.name or unit.entry) .. " faces the rogue, no way round"
          end
        end
      end
      if fine and (not best or unit.power_type == 0 and unit.max_power > 0 and best.power_type ~= 0) then best = unit end
    end
    s = { pulls = memory.run.pulls or 0, tick = obs.tick, guid = best and best.guid, name = best and (best.name or best.entry), done = not best,
          mark = memory.sleeper }
    memory.sap = s
    if not best then
      if no then say(obs, "no sap: " .. no) end
      return false
    end
    say(obs, "sap: " .. s.name)
  end
  local waited = obs.tick - s.tick
  local held = camp.aura(s.guid, "Sap") ~= nil   -- class.held may answer from an earlier tick
  if held then
    s.done, s.held = true, true
    memory.sapped, memory.sleeper, memory.changed = s.guid, s.mark, true   -- the sheep's mark back in its slot
    count("sap_held")
    -- How far the rogue stood, and holds against tries this run (Thrall:
    -- "so one success is not taken for the rate").
    local rogue, unit = nil, find(obs.units, s.guid)
    for _, m in ipairs(obs.units) do if m.is_player and not m.hostile and m.class == 4 then rogue = m end end
    include("events").out("sap", obs.time, { ok = true })
    local nd   -- the nearest other of them, as the failure line has it: to compare the two
    for _, u in ipairs(obs.units) do
      if rogue and u.hostile and not u.dead and u.guid ~= s.guid and type(u.x) == "number" then nd = math.min(nd or 1e9, field.gap(u, rogue)) end
    end
    say(obs, string.format("sap holds after %.1f s, rogue %.0f yards from target%s; %s", waited / 4,
                           rogue and unit and field.gap(rogue, unit) or -1, nd and string.format(", nearest other at %.0f yards", nd) or "", sap_tally()))
    return false
  end
  local unit = find(obs.units, s.guid)
  -- It gives it up itself (sap_walk.lua) and says so; the clock is for one that says nothing.
  -- (A minute: 38 yards at a stealthed pace 8 s, one turned to it 5 s and that way again, Distract's ten, the
  -- five it waits for a way: 36 s; and Stealth itself may be cooling for ten.)
  if type(memory.sap_no) == "table" and memory.sap_no.guid == s.guid and type(memory.sap_no.time) == "number" and obs.time - memory.sap_no.time < 5 then
    say(obs, "sap given up by the rogue: " .. tostring(memory.sap_no.why))
    s.done, memory.sap_no = true, nil
    if memory.sleeper == s.guid then memory.sleeper, memory.changed = s.mark, true end
    count("sap_given_up")
    return false
  end
  if waited > 240 or waited < 0 or not unit or unit.target and (tonumber(unit.target, 16) or 0) ~= 0 then
    sap_spoiled(obs, {})
    return false
  end
  memory.sleeper = s.guid
  set_phase(obs, "sap")
  -- Near enough that a failed Sap is a Taunt away (sap_wait_spot).
  if s.wait == nil then
    local all = {}
    for _, list in ipairs({ pack, others }) do for _, u in ipairs(list) do if u.guid ~= s.guid then all[#all + 1] = u end end end
    all[#all + 1] = unit
    local spot = sap_wait_spot(obs, unit, all)
    s.wait = spot or false
    if spot and not spot.here then
      say(obs, string.format("waiting near the sap at %.0f %.0f, %.0f yards from %s", spot.x, spot.y, field.gap(spot, unit), s.name))
    elseif not spot then
      say(obs, "no spot near the sap out of their reach: waiting here")
    end
  end
  if type(s.wait) == "table" and not near(obs, s.wait, 3) then
    go(obs, s.wait, "near the sap")
  elseif obs.moving and type(s.wait) == "table" then
    wb.stop()
  end
  return true
end

local function broadcast(obs)
  memory.spoke = obs.tick
  -- Which instance we are on, at an order and every ten seconds: a member that kept another
  -- over a restart takes ours (dgh 2026-12-25 04:40: sent to the Library
  -- by an order to the leader alone, the four stood at the Graveyard's door
  -- three minutes with the leader inside the Library). Its own clock: below,
  -- only each third tick is spoken on, and "every fortieth" came twice a
  -- minute (Maldan's five, 2026-12-26 02:37:20: 25 seconds on the way to
  -- Blackrock, 10,821 yards, the leader inside Stratholme).
  local told = memory.in_told
  if party.instance and not (type(told) == "table" and told.key == party.instance and type(told.tick) == "number" and
                             obs.tick >= told.tick and obs.tick - told.tick < 40) then
    memory.in_told = { key = party.instance, tick = obs.tick }
    tell_all("in " .. tostring(party.instance))
  end
  if not memory.changed and obs.tick % 3 ~= 0 then return end
  memory.changed = nil
  -- Where we fight: never a place left over from a fight elsewhere. The others
  -- keep within twenty yards of it, and none would help. (Southshore, dga,
  -- 2026-12-25 14:50:16: two naga on the tank beside them, "not after
  -- Daggerspine Shorehunter: 1142 yards from where we fight", the place one
  -- in the Library; dgh outside the Library 14:23:30, 2737 yards.)
  local a = memory.anchor
  if type(a) ~= "table" or type(a.x) ~= "number" or type(a.y) ~= "number" or type(a.z) ~= "number" or field.gap(obs, a) > 150 then a = obs end
  tell_all(string.format("st %s %d %.1f %.1f %.1f %s %.1f %.1f %.1f %s %d %d %d %s", memory.phase or "travel", obs.map,
                         obs.x, obs.y, obs.z, memory.target or "none", a.x, a.y, a.z, memory.sleeper or "none", memory.shop and 1 or 0,
                         memory.big_wait and 1 or 0, memory.retreat and 1 or 0, type(memory.charmed) == "string" and memory.charmed or "none"))
end

-- Members who can be here: heard from lately, on one of our two maps. Once
-- we are inside, one who is still far from the door is not waited for; they
-- come in when they get there, and are waited for from then on. The dead
-- run back quickly and are always waited for.
-- `gather`: everyone heard lately, wherever they are (the run's first pull).
local function expected(obs, all, gather)
  local list = {}
  for _, name in ipairs(party) do
    local h = memory.heard[name]
    if name ~= me and h and obs.time - h.time < 15 and
       (gather or (h.map == here.map or h.map == here.outside.map) and (all or h.close or h.dead or obs.map ~= here.map)) then
      list[#list + 1] = name
    end
  end
  return list
end

-- Companions on dungeon/escort.lua say nothing over the bus: their party
-- frames stand in for it. Who is in view is on our map; one out of view keeps
-- the map last known. Role by class, while they are in sight.
local function hear_frames(obs)
  for _, m in ipairs(obs.party) do
    local name = string.lower(m.name or "")
    local h = memory.heard[name] or {}
    local unit = m.unit and obs.units[m.unit]
    if m.online and name ~= "" then
      if leading and not h.dead and m.dead and h.map == here.map then
        count("deaths")
        if memory.short_fight then count("short_rest_deaths") end
      end
      -- Their bags are not ours to see: one short of mana who has not drunk
      -- for a minute counts as having no water (Arlen in Blackrock Depths).
      local drinking = m.guid and camp.aura(m.guid, "Drink") and true or false
      local short = (m.max_power or 0) > 0 and m.power_type == 0 and m.power < m.max_power * 0.9
      local thirst = (not drinking and short) and (h.thirst or 0) + 1 or 0
      memory.heard[name] = { time = obs.time, map = (m.in_view or not h.map) and obs.map or h.map,
                             role = party and party.single and (name == party.healer and "healer" or h.role ~= "healer" and h.role or "damage") or unit and unit.class and (data.roles[unit.class] == "tank" and "damage" or data.roles[unit.class]) or h.role or "damage",
                             dead = m.dead, busy = drinking, close = true, frames = true, thirst = thirst,
                             dry = thirst > 240 or (h.dry and short and not drinking) or false }
    end
  end
end

local function member(obs, name)
  for _, m in ipairs(obs.party) do if string.lower(m.name) == name then return m end end
end

-- The healer's share of mana, from her party frame; nil with no healer heard.
function healer_mana(obs)
  for name, h in pairs(memory.heard or {}) do
    if h.role == "healer" and not h.dead then
      local m = member(obs, name)
      if m and m.power_type == 0 and (m.max_power or 0) > 0 then return m.power / m.max_power end
    end
  end
end

-- nil when everyone expected is grouped, else who is missing.
local function form(obs)
  for _, name in ipairs(expected(obs, true)) do
    if not member(obs, name) then
      if obs.tick % 20 == 0 then wb.invite((string.gsub(name, "^%l", string.upper))) end
      return name
    end
  end
  -- And one of ours heard on the map we stand on, wherever the instance is:
  -- a party gone in a town far from it was never formed again (dg4a in
  -- Ironforge 2026-12-25 01:03, bound for the Wailing Caverns on Kalimdor).
  for _, name in ipairs(party) do
    local h = memory.heard[name]
    if name ~= me and type(h) == "table" and type(h.time) == "number" and obs.time - h.time < 15 and h.map == obs.map and not member(obs, name) then
      if obs.tick % 20 == 0 then wb.invite((string.gsub(name, "^%l", string.upper))) end
      return name
    end
  end
end

-- Why the party cannot move on, or nil. `yards`: how close all must be.
-- Whether the next fight may be a hard one: a boss near enough to walk into
-- it, or a room full of enemies.
-- Why we rest to full here: a boss within 70 yards, or a crowd (five or
-- more within 45 yards) inside; nil if neither.
local function full_why(obs)
  for _, unit in ipairs(obs.units) do
    if field.real(unit) and unit.distance < 70 then
      for _, stop in ipairs(here.stops) do
        if stop.boss == unit.entry then return "boss" end
      end
    end
  end
  if obs.map == here.map and field.crowd(obs, 45) >= 5 then return "crowd" end
  return nil
end

local function boss_near(obs) return full_why(obs) ~= nil end

-- Out of reach (beyond the yards asked, out of sight, or on another map)
-- eight minutes on end: left behind ten minutes, said once; true while left
-- behind. Within reach again (`back`), the clock and the leave are cleared.
-- dgh at the SFK gate, 2026-12-23: Ragsyn on a ledge 21 yards above us with
-- no way down, 18:45-19:05; Ragsyn and Ragtok out of the instance and cut
-- off on map 0 from 20:59, the leader "waiting: ragtok elsewhere".
local function out_long(obs, name, how)
  if type(memory.far_since) ~= "table" then memory.far_since = {} end
  if type(memory.left_behind) ~= "table" then memory.left_behind = {} end
  if type(memory.far_last) ~= "table" then memory.far_last = {} end
  local since, till, last = memory.far_since[name], memory.left_behind[name], memory.far_last[name]
  -- Eight minutes on end: a clock not looked at for ten seconds (no wait in
  -- between) starts again.
  if type(since) ~= "number" or since > obs.time or type(last) ~= "number" or obs.time - last > 10 then
    since = obs.time
    memory.far_since[name] = since
  end
  memory.far_last[name] = obs.time
  if type(till) == "number" and obs.time < till then return true end
  if obs.time - since > 480 then
    memory.left_behind[name], memory.far_since[name] = obs.time + 600, nil
    count("left_behind")
    say(obs, string.format("%s: out of reach for eight minutes, %s, no way there; going on without them for ten minutes", name, how))
    return true
  end
  return false
end
local unready   -- with `back_in_reach`, which only it uses, in a block of their own: Lua allows this file 200 local names
do
local function back_in_reach(name)
  if type(memory.far_since) == "table" then memory.far_since[name] = nil end
  if type(memory.left_behind) == "table" then memory.left_behind[name] = nil end
end

function unready(obs, yards, all, big)
  local full = big or boss_near(obs)   -- then rest until there is nothing left to gain
  -- Beside a crowd (no boss, no big pull) only the healer rests to full; the
  -- rest keep the everyday bar. dga Deadmines run 4: crowd90 was 487 s of
  -- mana waits against boss90's 350. Whether a cut rest costs a life is kept
  -- (short_rests, short_rest_deaths on the run line).
  local crowd = full and not big and full_why(obs) == "crowd"
  memory.rest_cut = nil
  if obs.health < obs.max_health * (full and camp.FULL or 0.75) then return "tank hurt" end
  -- The run's first pull waits for everyone in the party who is heard, on
  -- whatever map: one who is neither inside nor near the door is otherwise not
  -- waited for (dgh, SFK 2026-12-23 17:44: the four stood outside, bound for
  -- another instance after a restart; Ragdan started "with 5", pulled alone
  -- and died). After three minutes one who has not come is left behind, said
  -- once, when the healer and two more stand here; never the tank alone.
  local r = memory.run
  local gather = obs.map == here.map and type(r) == "table" and (r.pulls or 0) == 0 and r.at ~= nil
  if type(r) == "table" and r.at ~= nil and (r.pulls or 0) > 0 and not party.escort and not party.once then
    local out = include("whole").outside(obs, party, me, here, say)
    if out then return out end
  end
  for _, name in ipairs(expected(obs, nil, gather)) do
    local m, h = member(obs, name), memory.heard[name]
    -- On the last stretch to the door one who is still far behind is not waited for.
    local behind = not all and obs.map ~= here.map and (not m or h.map ~= obs.map or (m.distance or 999) > 250)
    -- A full party (a guest who left is still in it) cannot take them: not waited for.
    if not m and #obs.party >= 4 then behind = true end
    if gather and not behind and not (h.close or h.dead) then
      if type(r.gather) ~= "number" then r.gather = obs.time end
      if obs.time - r.gather > 180 then
        local healer, others = false, 0
        for peer, p in pairs(memory.heard) do
          if p.map == obs.map and not p.dead and obs.time - p.time < 15 and member(obs, peer) then
            if p.role == "healer" then healer = true else others = others + 1 end
          end
        end
        if healer and others >= 2 then
          behind = true
          if type(r.left) ~= "table" then r.left = {} end
          if not r.left[name] then
            r.left[name] = true
            say(obs, string.format("first pull without %s: not here after three minutes", name))
          end
        end
      end
    end
    -- One already inside while we stand outside is not waited for out here:
    -- we go in to them (dgh Gnomeregan 2026-12-24 17:40:44-17:44:04: four
    -- placed at the outer door, Ragsyn inside; "at the door, waiting: ragsyn
    -- elsewhere" three minutes while he walked for the exit among the
    -- Irradiated ones, 607 of 1255).
    local ahead = here and here.outside and obs.map == here.outside.map and h.map == here.map and obs.map ~= here.map
    if ahead then behind = true end
    if not behind and m and h.map ~= obs.map then
      if out_long(obs, name, "on another map") then behind = true else return name .. " elsewhere" end
    end
    if not behind then
    if not m then return name .. " not grouped" end
    if h.map ~= obs.map then return name .. " elsewhere" end
    -- One dead out of sight, outside the instance: nobody raises what it
    -- cannot see, so it is one who is far, and we go to it (the Horde 17s
    -- before the Wailing Caverns, 2026-12-25 09:59:16 to 10:05: the hunter
    -- dead 150 yards up the cave passage, "waiting: bertok dead", the
    -- shaman standing by the leader).
    -- In the party's frames or not: a raiser walks only to a body among the
    -- units it sees, and one 92 yards off in the frames is not among them
    -- (the same party, 10:09:55 to 10:12: "waiting: bertok dead" again, the
    -- body 97 yards off and shown).
    if (m.dead or h.dead) and here and obs.map ~= here.map and type(m.distance) == "number" and m.distance > 40 and m.x then
      return name .. " far"
    end
    if m.dead or h.dead then return name .. " dead" end
    if not m.in_view or m.distance > yards then
      if not out_long(obs, name, string.format("%.0f yards off", m.distance or -1)) then return name .. " far" end
    else
      back_in_reach(name)
    end
    if m.health < m.max_health * (full and 0.85 or 0.7) then return name .. " hurt" end
    -- The healer's mana is waited for; anyone else's for half a minute per
    -- fight, since one without water left would hold us up for good.
    -- With a guest along who heals (one far above us), our healer's mana is not waited for.
    local covered = memory.guest and h.role == "healer" and member(obs, memory.guest)
    -- Before a big pull everyone's mana is waited for (within the big wait's
    -- two minutes), save a caster with no water at all, which is said.
    -- A healer with no water waits on bare regeneration: before a boss, 80%.
    local bar = full and (h.role == "healer" and (h.dry and 0.8 or 0.9) or crowd and 0.35 or 0.9) or h.role == "healer" and 0.7 or 0.35
    if crowd and h.role ~= "healer" and m.power_type == 0 and (m.max_power or 0) > 0 and m.power < m.max_power * 0.9 then
      memory.rest_cut = true
    end
    local low = m.power_type == 0 and m.max_power > 0 and not covered and m.power < m.max_power * bar
    if low and big and h.role ~= "healer" and h.dry then
      memory.dry_said = memory.dry_said or {}
      if memory.dry_said[name] ~= memory.big_said then
        memory.dry_said[name] = memory.big_said
        say(obs, "not waiting for " .. name .. "'s mana before a big pull: no water")
      end
      low = false
    end
    if low and (h.role == "healer" or big or (memory.thirst or 0) < 120) then
      if h.role ~= "healer" then memory.thirst = (memory.thirst or 0) + 1 end
      -- Who, and to which bar: the run's end says where the waiting went.
      memory.mana_why = string.format("%s:%s%.0f", name, big and "big" or full and (full_why(obs) or "boss") or h.role == "healer" and "heal" or "",
                                      bar * 100)
      return name .. " out of mana"
    end
    -- One drinking who already stands at the bar we would hold them to is not
    -- waited for: they drink on to 98% and stand when the pull reaches them.
    -- (dga, Deadmines 02:28: 720 s of a run, 24%, went to waiting on drinkers,
    -- most of them sat down at 72% and above the 35% asked of them.)
    if h.busy then
      local topped = not low and m.guid and camp.aura(m.guid, "Drink") and
                     (m.power_type ~= 0 or (m.max_power or 0) == 0 or m.power >= m.max_power * bar)
      if not topped then return name .. " busy" end
    end
    end
  end
  -- A guest plays by hand and tells us nothing: wait for them within reason,
  -- a quarter of an hour at the door and half a minute before each fight.
  if memory.guest then
    local m = member(obs, memory.guest)
    local limit = all and 3600 or 120
    if (all and not m) or (m and m.online and (not m.in_view or m.dead or m.distance > 40)) then
      memory.guest_wait = (memory.guest_wait or 0) + 1
      if memory.guest_wait < limit then return memory.guest .. " (guest)" end
    end
  end
end
end

-- Whether a shut door lies between us and a place, straight as the crow flies.
local function behind_door(obs, place)
  local dx, dy = place.x - obs.x, place.y - obs.y
  local length = dx * dx + dy * dy
  if length < 1 then return false end
  for _, o in ipairs(obs.objects) do
    if o.type == 0 and o.ready and math.abs(o.z - obs.z) < 12 then
      local t = ((o.x - obs.x) * dx + (o.y - obs.y) * dy) / length
      if t > 0 and t < 1 and (obs.x + t * dx - o.x) ^ 2 + (obs.y + t * dy - o.y) ^ 2 < 36 then return o end
    end
  end
  return false
end

-- Units not to be pulled now: behind a shut door, or not to be walked to in a
-- sensible distance (another floor, a wall).
-- Places that fill again as fast as we empty them: not pulled within 40 yards.
local function refilled(unit)
  for _, c in ipairs(memory.run and memory.run.refill or {}) do
    if c.v == 2 and (unit.x - c.x) ^ 2 + (unit.y - c.y) ^ 2 < 1600 then return true end
  end
  return false
end

-- At a fight's end: each place where this fight killed, if nothing hostile
-- stands within ten yards of it now, was emptied once more. Only a place
-- emptied in two fights and stood in again fills again: a pack pulled one at
-- a time (dga, Deadmines 01:09: 2 of 11, 1 of 2, 1 of 3 at the same spot)
-- has its others still standing there, and is not.
local function emptied(obs)
  local pull = memory.run.pulls or 0
  for key, fights in pairs(memory.run.fell or {}) do
    if fights[pull] then
      local kx, ky = string.match(key, "^(-?%d+):(-?%d+)$")
      local cx, cy = tonumber(kx) * 5 + 2.5, tonumber(ky) * 5 + 2.5
      local busy = false
      for _, u in ipairs(obs.units) do
        if field.real(u) and (u.x - cx) ^ 2 + (u.y - cy) ^ 2 < 100 then busy = true end
      end
      if not busy then
        memory.run.emptied = memory.run.emptied or {}
        memory.run.emptied[key] = (memory.run.emptied[key] or 0) + 1
      end
    end
  end
end

-- A caller that brings many, not pulled while others stand within the
-- instance's yards of it (instances.lua, clear_first): those are cleared
-- first, a lot at a time, and it last (Thrall, 2026-12-24 11:45; dga
-- Gnomeregan 11:39:29: fight 11 opened on the Mobile Alert System, the
-- first joiners came 14 s after the pull, four Leprous in 30 s with two
-- land mines, the healer dry at 50 s and a wipe at 11:41; at 09:55 the
-- first came after 10 s). Those with no full way to us do not count. Those
-- with a long way round do, up to three times the yards: what it calls
-- runs the whole way (dgh Gnomeregan 2026-12-24 17:21:06, fight 102: the
-- Alert System pulled 45 yards from the anchor with nothing said of others,
-- and eight came from 53-60 yards in 23 s; four died). What is left out is
-- said once, with the shortest way among it.
local skipped   -- with `clear_around_first`, which only it uses, in a block of their own: Lua allows this file 200 local names
do
local function clear_around_first(obs, unit)
  local r = here and type(here.clear_first) == "table" and here.clear_first[unit.entry]
  local calls   -- one whose script names the kinds that come (the Cathedral's Mograine): only those count
  if type(r) == "table" then r, calls = r.yards, r.calls end
  if type(r) ~= "number" or type(unit.x) ~= "number" then return false end
  local n, out, short = 0, 0, nil
  for _, u in ipairs(obs.units) do
    -- Its own pack (within assist reach of it) is not "others": that comes
    -- with it whatever we do.
    if u.guid ~= unit.guid and u.hostile and not u.dead and (u.health or 0) > 0 and not u.is_player and u.entry ~= unit.entry and
       (not calls or calls[u.entry]) and type(u.x) == "number" and field.gap(u, unit) < r and field.gap(u, unit) >= field.ASSIST then
      local far = field.walled(obs, u)
      local len = far and field.way(u) or nil
      if not far or (len and len <= 3 * r) then n = n + 1
      else
        out = out + 1
        if len and (not short or len < short) then short = len end
      end
    end
  end
  if type(memory.clear_first_said) ~= "table" then memory.clear_first_said = {} end
  if n == 0 then
    if out > 0 and not memory.clear_first_said[unit.guid .. ":out"] then
      memory.clear_first_said[unit.guid .. ":out"] = true
      say(obs, string.format("%s: %d others within %d yards of it not counted: %s", unit.name or tostring(unit.entry), out, r,
                             short and string.format("the shortest way to one is %.0f yards", short) or "no full way to any"))
    end
    return false
  end
  if not memory.clear_first_said[unit.guid] then
    memory.clear_first_said[unit.guid] = true
    say(obs, string.format("not pulling %s yet: %d others within %d yards of it, cleared first", unit.name or tostring(unit.entry), n, r))
  end
  return true
end

function skipped(obs)
  -- One of such a caller's own pack is not pulled either while others stand
  -- about it: pulling it brings the caller (dgh Gnomeregan 2026-12-24
  -- 18:28-18:32: the Alert System skipped, the Sentry beside it pulled, "big
  -- pull: 6", the Alert System first in the fight; ten joined, a wipe.
  -- Thrall: not pulled at all until the packs in its reach are dead).
  local alerts, held = nil, {}
  local function with_caller(unit)
    local cf = here and here.clear_first
    if type(cf) ~= "table" or type(unit.x) ~= "number" then return false end
    if not alerts then
      alerts = {}
      for _, a in ipairs(obs.units) do
        if cf[a.entry] and a.hostile and not a.dead and (a.health or 0) > 0 and type(a.x) == "number" then alerts[#alerts + 1] = a end
      end
    end
    for _, a in ipairs(alerts) do
      if a.guid ~= unit.guid and field.gap(a, unit) < field.ASSIST then
        if held[a.guid] == nil then held[a.guid] = clear_around_first(obs, a) end
        if held[a.guid] then return true end
      end
    end
    return false
  end
  return function(unit)
    if refilled(unit) then return true end
    if include("let_go").leave(obs, unit) or include("held_by").evades(unit) then return true end
    if include("came_with").holds(unit) then return true end
    if clear_around_first(obs, unit) then return true end
    if with_caller(unit) then return true end
    local s = memory.skip and memory.skip[unit.guid]
    -- Left for a shut door that is open now: no longer. (Ragdan's five, the Cathedral,
    -- 2026-12-27 13:22:58: Fairbanks "left alone ten minutes", his door opened eleven
    -- seconds later, and the five stood beside him.)
    -- (That door itself: seen from a step farther on another way leads round it, and
    -- the count began anew at every step. Degdan's five, Shadowfang Keep, the same day
    -- 15:47:27 and on: a Whitescalp in a shut cell "not pulled, 1 time" over and over,
    -- the tank called back to it from every walk it began.)
    if type(s) == "table" and type(s.door) == "string" then
      for _, o in ipairs(obs.objects or {}) do if o.guid == s.door and not o.ready then memory.skip[unit.guid], s = nil, nil break end end
    elseif type(s) == "table" and s.door and not behind_door(obs, unit) then
      local shut, planning = include("shut_doors").between(unit)
      if not shut and not planning then memory.skip[unit.guid], s = nil, nil end
    end
    local sapped = memory.sap
    if sapped and sapped.held and sapped.guid == unit.guid and sapped.pulls == (memory.run.pulls or 0) and camp.aura(unit.guid, "Sap") then return true end
    if type(s) == "table" and s.long and obs.tick >= s.tick and obs.tick - s.tick < 2400 then return true end
    return type(s) == "table" and obs.tick >= s.tick and obs.tick - s.tick < 120 and unit.distance > s.distance * 0.6 or behind_door(obs, unit)
  end
end
end

-- One we set out to pull and could not reach is left half a minute; the
-- third time, ten minutes, and each time it is said. (dgh in Shadowfang Keep,
-- 2026-12-23 12:36-13:30: two Shadowfang Moonwalkers in turn, 25 seconds'
-- walk at each, 30 seconds left alone, for fifty-four minutes, not a line.)
-- An entry kept before this (no count) counts as none.
local function skip(obs, unit, why)
  memory.skip = memory.skip or {}
  local was = memory.skip[unit.guid]
  local n = (type(was) == "table" and tonumber(was.n) or 0) + 1
  memory.skip[unit.guid] = { tick = obs.tick, distance = unit.distance, n = n, long = n >= 3 }
  count("skips")
  say(obs, string.format("not pulling %s (%s), %d time%s%s", unit.name or unit.entry, why or "?", n, n == 1 and "" or "s",
                         n >= 3 and ": left alone ten minutes" or ""))
end

-- Kept across a restart, which `memory` is not: the stop we are at and the
-- bosses down, for the instance we stand in. Merged into what else is kept
-- (wb.keep replaces the whole table; a person's own_bars lives there too).
-- Without it a restart inside searched again for every boss already dead or
-- not found (Blackrock Depths, 21:10: Grebmar, Roccor and Gerstahn again).
local function keep_run(obs)
  if not (wb.keep and wb.kept) or not memory.run.at then return end
  local down = {}
  for entry in pairs(memory.run.down or {}) do down[#down + 1] = entry end
  table.sort(down)
  local k = wb.kept() or {}
  local old = k.dungeon
  -- Marked as out from the moment the trip is decided, still inside: the file
  -- is written some seconds after we ask, and a restart just after the step
  -- out found no mark (the Deadmines, 2026-12-26 05:10:21 to 05:12:25: out at
  -- 05:10:41, the process gone within 12 to 41 seconds, "the kept run is
  -- dropped"; Muradin's finding).
  local out = (memory.resupply or obs.map ~= here.map) and true or nil
  if old and old.instance == party.instance and old.stop == memory.stop and old.n == memory.run.n and #(old.down or {}) == #down and
     old.out == out and old.used == (memory.run.used == true or nil) and type(old.tally) == "table" and
     old.tally.pulls == memory.run.pulls and old.tally.deaths == memory.run.deaths and old.tally.wipes == memory.run.wipes then return end
  -- What the run has counted so far too. (Newcomers' Caverns and Deadmines,
  -- 2026-12-26: 57 runs taken up after a restart began their count anew, and
  -- full clears stood in the run's line, and on the stats page, with three or
  -- four bosses, and with no death from before the restart.)
  local tally = {}
  for what, v in pairs(memory.run) do
    if type(v) == "number" and what ~= "n" and what ~= "last_fight" and what ~= "boss_at" then tally[what] = v end
  end
  local slain = {}
  for entry in pairs(type(memory.run.slain) == "table" and memory.run.slain or {}) do slain[#slain + 1] = entry end
  k.dungeon = { instance = party.instance, map = here.map, stop = memory.stop, n = memory.run.n, down = down, out = out, slain = slain,
                used = memory.run.used == true or nil, tally = tally }
  wb.keep(k)
end

-- The first run after a restart that found us already inside: take up the
-- kept stop and bosses, if they are this instance's. True when it did.
local function resume(obs)
  local d = wb.kept and (wb.kept() or {}).dungeon
  -- Out on a supply trip when the process went (kept with out = true): the
  -- run is taken up on the way back in, though we woke outside (dga
  -- Gnomeregan 2026-12-24 09:00: out to mend at stop 4 of 4; a restart in
  -- town would have begun again at stop 1, the bosses before it long dead).
  local trip = memory.woke == "outside" and type(d) == "table" and d.out == true
  if memory.woke ~= "inside" and not trip then return false end
  memory.woke = "used"
  if type(d) ~= "table" or d.instance ~= party.instance or d.map ~= obs.map or type(d.stop) ~= "number" or d.stop < 1 then return false end
  -- At the first stop too: nineteen minutes and 23 fights of the Deadmines lay
  -- behind that one (same run), and the copy still stood.
  if d.stop > #here.stops then return false end   -- a run that was finished: nothing to take up
  memory.run.n, memory.stop = d.n or memory.run.n, d.stop
  local names = {}
  for _, entry in ipairs(d.down or {}) do
    memory.run.down[entry] = true
    for _, stop in ipairs(here.stops) do if stop.boss == entry then names[#names + 1] = stop.name end end
  end
  for _, entry in ipairs(type(d.slain) == "table" and d.slain or {}) do
    if type(memory.run.slain) ~= "table" then memory.run.slain = {} end
    memory.run.slain[entry] = true
  end
  for what, v in pairs(type(d.tally) == "table" and d.tally or {}) do
    if type(v) == "number" and what ~= "at" then memory.run[what] = v end
  end
  -- Our clock goes on over a restart of ours, not over one of the machine.
  local at = type(d.tally) == "table" and d.tally.at
  if type(at) == "number" and at <= obs.time then memory.run.at = at end
  memory.run.resumed = true
  memory.run.used = d.used == true or nil
  say(obs, string.format("run %d taken up after a restart at stop %d of %d; down before it: %s", memory.run.n, d.stop, #here.stops,
                         #names > 0 and table.concat(names, ", ") or "none"))
  include("events").out("run_start", obs.time, { run = memory.run.n or 0, instance = party.instance, fresh = false })
  return true
end

local function start_run(obs)
  memory.run = { n = (memory.run.n or 0) + 1, at = obs.time, last_fight = obs.time, down = {} }
  memory.stop, memory.skip, memory.seen, memory.trail, memory.door, memory.shop = 1, {}, {}, nil, nil, nil
  memory.sap, memory.shut = nil, nil
  memory.gave_up_at, memory.unstick = nil, nil
  -- Only a reset at the door proves a new copy. Without one its bosses may be
  -- dead already: the Horde 19s, restarted inside the Caverns with nothing
  -- kept to take up, began "run 1" in the copy where they had killed Lady
  -- Anacondra an hour before (dg3h, 2026-12-25 11:05 and 12:05): five bosses
  -- of seven, a full clear that could not be. Such a run is played, and does
  -- not count. (A row that wants the copy kept is as it should be.)
  local r = memory.reset_run
  local used = rawget(wb, "reset_instances") and not here.keep_copy and not (type(r) == "table" and r.key == party.instance) or nil
  memory.reset_run = nil   -- the next run's reset is its own
  if resume(obs) then return end
  memory.run.used = used
  say(obs, string.format("run %d start %s with %d", memory.run.n, party.instance, #obs.party + 1))
  include("events").out("run_start", obs.time, { run = memory.run.n, instance = party.instance, fresh = true })
  if used then say(obs, string.format("run %d does not count: no reset before it, some bosses may be dead already in this copy; it does if every one falls in this run", memory.run.n)) end
  keep_shopped(nil)   -- the next run's round is its own
  memory.aside = nil   -- what was set aside, for the run
end

-- A tick of waiting on someone's mana, by who and to what bar (unready).
local function mana_by(obs)
  local why = memory.mana_why
  if not why then return end
  local by = memory.run.mana_by or {}
  memory.run.mana_by = by
  by[why] = (by[why] or 0) + 1
end

-- The kept run dropped, what else is kept (own_bars) left as it is.
local function drop_kept()
  local k = wb.kept and wb.kept()
  if type(k) == "table" and k.dungeon then k.dungeon = nil wb.keep(k) end
end

-- There is no instance id or wall clock to tell this instance from the one a
-- kept run was in; the world tells. A boss we took up as down, standing alive,
-- means a new instance: start the run afresh. (Joel's warrior keeps tonight's
-- Blackrock Depths run; a restart inside a reset instance must not skip it.)
local function new_instance(obs)
  if not memory.run.resumed then return false end
  for _, u in ipairs(obs.units) do
    if memory.run.down[u.entry] and not u.dead and u.hostile then
      say(obs, string.format("%s stands alive: a new instance, not the run kept; starting it afresh", u.name or tostring(u.entry)))
      drop_kept()
      memory.run = { n = memory.run.n, at = obs.time, last_fight = obs.time, used = memory.run.used, down = {} }   -- and nothing counted yet
      memory.stop, memory.skip, memory.seen, memory.shut = 1, {}, {}, nil
      return true
    end
  end
  return false
end

-- What we wait on, for the time budget: a straggler, mana, health, someone busy.
local function wait_kind(why)
  if string.find(why, "out of mana", 1, true) then return "wait mana" end
  if string.find(why, " far$") then return "wait far" end
  if string.find(why, "hurt", 1, true) then return "wait hurt" end
  if string.find(why, " busy$") then return "wait busy" end
  return "wait other"
end

-- Where a run's time goes, by what the leader did with each tick: kept by
-- kind and said at the run's end (dgh, Wailing Caverns: 82 minutes a run,
-- 47 of them between fights, of which the log could account for 7).
local function budget(obs)
  local r = memory.run
  if not (r and r.at) or r.done or not here then memory.budget_t = nil return end
  local dt = memory.budget_t and math.min(obs.time - memory.budget_t, 2) or 0
  memory.budget_t = obs.time
  if dt <= 0 then return end
  local k = memory.tick_kind
  if not k then
    if obs.dead or obs.ghost then k = "dead"
    elseif obs.in_combat or memory.fighting then k = "fight"
    elseif obs.map ~= here.map then k = "outside"
    elseif obs.loot and (obs.loot.stage == "opening" or obs.loot.stage == "taking") then k = "loot"
    elseif memory.door then k = "door"
    elseif memory.seek then k = "seek"
    elseif memory.phase == "pull" then k = "pull walk"
    elseif obs.moving then k = "walk"
    else k = "still " .. tostring(memory.phase or "-") end
  end
  r.budget = r.budget or {}
  r.budget[k] = (r.budget[k] or 0) + dt
end

local function finish_run(obs)
  local r = memory.run
  -- Its kept stop and bosses are done with: a later restart starts afresh.
  drop_kept()
  local parts = {}
  for why, n in pairs(r.mana_by or {}) do parts[#parts + 1] = { why = why, s = n / 4 } end
  table.sort(parts, function(a, b) return a.s > b.s end)
  local text = {}
  for i, p in ipairs(parts) do if i <= 8 then text[#text + 1] = string.format("%s=%.0f", p.why, p.s) end end
  if #text > 0 then say(obs, "mana waits (who:bar%=seconds): " .. table.concat(text, " ")) end
  local dry = {}      -- whose they were: read as the healer's, and it was the hunter (Sevdan, 2026-12-27, 302 s)
  for who, n in pairs(type(r.dry_by) == "table" and r.dry_by or {}) do dry[#dry + 1] = string.format("%s=%.0f", who, n / 4) end
  table.sort(dry)
  if #dry > 0 then say(obs, "without water (who=seconds): " .. table.concat(dry, " ")) end
  local total, kinds = 0, {}
  for k, sec in pairs(r.budget or {}) do total = total + sec kinds[#kinds + 1] = { k = k, s = sec } end
  table.sort(kinds, function(a, b) return a.s > b.s end)
  local out = {}
  for _, e in ipairs(kinds) do out[#out + 1] = string.format("%s=%.0f(%.0f%%)", e.k, e.s, 100 * e.s / math.max(total, 1)) end
  if #out > 0 then say(obs, string.format("time budget %.0f s: %s", total, table.concat(out, " "))) end
  say(obs, string.format("run %d end %s seconds=%.0f pulls=%d kills=%d bosses=%d gap=%.1f deaths=%d wipes=%d mana_wait=%.0f dry=%.0f late_joins=%d late_fights=%d alone_fights=%d far_s=%.0f short_rests=%d short_rest_deaths=%d sleepers=%d tank_deaths=%d oom_calls=%d healer_start=%.0f dry_starts=%d retreats=%d tails=%d settles=%d stuck=%d walk_taunts=%d sap_held=%d sap_failed=%d sap_fail_deaths=%d callers_learned=%d caller_goes=%d caller_stops=%d", r.n, party.instance,
                         obs.time - (r.at or obs.time), r.pulls or 0, r.kills or 0, r.bosses or 0,
                         (r.gaps or 0) / math.max(r.pulls or 0, 1), r.deaths or 0, r.wipes or 0, (r.mana_ticks or 0) / 4, (r.dry_ticks or 0) / 4, r.late_joins or 0, r.late_fights or 0,
                         r.alone_fights or 0, ((r.budget or {})["wait far"] or 0) + ((r.budget or {})["big wait far"] or 0),
                         r.short_rests or 0, r.short_rest_deaths or 0, r.sleepers or 0, r.tank_deaths or 0, r.oom_calls or 0,
                         100 * (r.start_mana or 0) / math.max(r.start_fights or 0, 1), r.dry_starts or 0, r.retreats or 0, r.tails or 0, r.settles or 0, r.stuck or 0, r.walk_taunts or 0,
                         r.sap_held or 0, r.sap_failed or 0, r.sap_fail_deaths or 0,
                         r.callers_learned or 0, r.caller_goes or 0, r.caller_stops or 0) .. include("hold").run_word(r) .. (r.outruns and string.format(" outruns=%d", r.outruns) or ""))
  local build = talents.line(obs, true)
  if build then wb.log(string.format("TALENTS run %d %s: %s", r.n or 0, party.instance, build)) end
  include("events").out("run_end", obs.time, { run = r.n or 0, instance = party.instance, seconds = math.floor(obs.time - (r.at or obs.time) + 0.5), pulls = r.pulls or 0,
                                               kills = r.kills or 0, bosses = r.bosses or 0, deaths = r.deaths or 0, wipes = r.wipes or 0 })
  if r.used == true then
    say(obs, string.format(include("next").whole(r, here) and "run %d was begun in a copy not reset, and every boss fell in it: the copy was whole"
                           or "run %d does not count: it was begun in a copy not reset", r.n or 0))
  end
end

local function tally(obs)
  local down = memory.run.down or {}
  memory.run.down = down
  -- A stop's boss that was no enemy until struck is no enemy dead either
  -- (Kresh, faction 7: found, struck and killed in nine seconds, his shield
  -- rolled for, and no "boss down": dg4a 2026-12-25 03:17:51; the search
  -- then went on for him). Counted when it lies dead and is of no friendly
  -- faction.
  local friendly = rawget(wb, "friendly")
  local function fallen_boss(unit)
    if unit.hostile then return true end
    if not friendly or type(unit.faction) ~= "number" or friendly(unit.faction) then return false end
    for _, stop in ipairs(here.stops) do if stop.boss == unit.entry then return true end end
    return false
  end
  for _, unit in ipairs(obs.units) do
    if unit.dead and not unit.is_player and fallen_boss(unit) then
      for _, stop in ipairs(here.stops) do
        if stop.boss == unit.entry and not down[unit.entry] then include("next").slain(memory.run, memory.fought, unit.entry) end
      end
      if memory.fought and memory.fought[unit.guid] then
        memory.fought[unit.guid] = nil
        count("kills")
        -- Where it fell, and in which fight: a place that fills again (refills()).
        local key = string.format("%d:%d", math.floor(unit.x / 5), math.floor(unit.y / 5))
        local fell = memory.run.fell or {}
        memory.run.fell = fell
        fell[key] = fell[key] or {}
        fell[key][memory.run.pulls or 0] = true
      end
      for _, stop in ipairs(here.stops) do
        if stop.boss == unit.entry and not down[unit.entry] then
          down[unit.entry] = true
          count("bosses")
          memory.run.boss_at = obs.time
          say(obs, "boss down " .. stop.name)
          include("events").out("boss", obs.time, { name = stop.name, entry = stop.boss, fight = memory.run.pulls or 0 })
        end
      end
    end
  end
  -- One killed in the moment it went out of our sight (killed_unseen.lua).
  local stop = include("killed_unseen").step(obs, here, down)
  if stop then
    include("next").slain(memory.run, memory.fought, stop.boss)
    down[stop.boss] = true
    count("bosses")
    memory.run.boss_at = obs.time
    say(obs, "boss down " .. stop.name)   -- the same words: the stream and the stats read them
    say(obs, stop.name .. " was killed out of our sight, by the server's blows: no body to open")
    include("events").out("boss", obs.time, { name = stop.name, entry = stop.boss, fight = memory.run.pulls or 0 })
  end
end

-- Any stance (Retaliation wants Battle Stance, which a tank is not in).
-- How many we have not pulled yet see us from here, by the server's own
-- geometry: living hostiles within 45 yards that are not on one of us.
local function in_sight_of_unpulled(obs)
  if not wb.sight then return 0 end
  local ours, n, asked = field.ours(obs), 0, 0
  for _, unit in ipairs(obs.units) do
    if asked >= 8 then break end
    if field.real(unit) and unit.distance < 45 and
       not (unit.target and ours[unit.target]) then
      asked = asked + 1
      if wb.sight(unit.guid) == true then n = n + 1 end
    end
  end
  return n
end

local lead_fight   -- with `LAST_DITCH`, which only it uses, in a block of their own: Lua allows this file 200 local names
do
local LAST_DITCH = { "Shield Wall", "Last Stand", "Divine Protection", "Barkskin", "Frenzied Regeneration" }
function lead_fight(obs, foes)
  if tank.ready(obs) then return end   -- a bear on the way back too, not only at the place
  include("hold").offered(obs)
  foes = include("hold").without(foes, memory.charmed)   -- spared by all that follows
  if foes[1] and foes[1].guid == memory.charmed then memory.charmed, memory.changed = nil, true end   -- nobody else left: fought
  local all_foes = foes
  memory.fought = memory.fought or {}
  -- How far from the anchor the tank fought, after six seconds to get back
  -- there: a pull of four fought 31 yards out takes ranged hits and gives the
  -- healer nothing to stand behind (dga fight 42, 2026-12-23 18:18; the lines
  -- showed him walking back, and nothing after). Told on "fight N over".
  if memory.fighting and memory.anchor and memory.plan ~= "hold" and obs.time - memory.fighting > 6 then
    local gap = field.gap(obs, memory.anchor)
    if type(memory.fight_gap) ~= "number" or gap > memory.fight_gap then memory.fight_gap = gap end
  end
  include("outlast").watch(obs, foes) include("came_later").watch(obs, foes) include("turned").fight(obs, foes, say) include("risen").fight(obs, foes, say)   -- what each deals; who came together
  -- Who joins a fight under way, and where: that is what loses fights.
  for _, unit in ipairs(foes) do
    if memory.fighting and not memory.fought[unit.guid] then
      local a = memory.anchor or obs
      -- On whom it came, and where the anchor stands: what drew it.
      local on = unit.target == obs.guid and "us" or "?"
      for _, m in ipairs(obs.party) do if m.guid == unit.target then on = string.lower(m.name or "?") end end
      local late = obs.time - memory.fighting > 10
      if late then
        learn_caller(obs, unit)
        -- Damage into the callers by the first late joiner: a caller still
        -- whole then means the kill was slow, or went elsewhere.
        if not memory.first_join then
          memory.first_join = true
          local told = {}
          for _, u in ipairs(obs.units) do
            if caller_kind(u) == "calls" and not u.dead and memory.fought[u.guid] and u.guid ~= unit.guid then
              told[#told + 1] = string.format("%s at %.0f%% health, %.0f yards", u.name or "?", 100 * u.health / math.max(u.max_health, 1), u.distance)
            end
          end
          say(obs, string.format("first joiner after %.0f s; callers in the fight: %s", obs.time - memory.fighting,
                                 #told > 0 and table.concat(told, "; ") or "none known"))
        end
        count("late_joins")
        memory.late_fight = true
        if memory.pull_spot then memory.late_spots = memory.late_spots or {} memory.late_spots[memory.pull_spot] = true end
      end
      include("came_later").joined(unit.guid)
      say(obs, string.format("joined: %s at %.0f %.0f, %.0f yards off, after %.0f s, on %s; tank %.0f yards from anchor %.0f %.0f",
                             unit.name or unit.entry, unit.x, unit.y, unit.distance, obs.time - memory.fighting, on, field.gap(obs, a), a.x, a.y))
      if on ~= "us" and on ~= "?" then tank_story(obs, "joined on " .. on) end
    end
    memory.fought[unit.guid] = true
    -- One of us fighting it alone, far from the tank: a straggler's fight.
    for _, m in ipairs(obs.party) do
      if memory.fighting and unit.target == m.guid and (m.distance or 0) > 30 then
        memory.alone = memory.alone or {}
        local key = (memory.run.pulls or 0) .. ":" .. m.guid
        if not memory.alone[key] then
          memory.alone[key] = true
          count("alone_fights")
          say(obs, string.format("alone: %s fighting %s, %.0f yards from the tank; %s at %.0f %.0f, tank at %.0f %.0f",
                                 string.lower(m.name or "?"), unit.name or unit.entry, m.distance, string.lower(m.name or "?"),
                                 m.x or 0, m.y or 0, obs.x, obs.y))
        end
      end
    end
    -- One of ours running off at low health may be fetching help: said once.
    -- Running is going away from all of us: its distance to the nearest of us
    -- grows by five yards over two seconds (not one chasing a straggler, dgh
    -- 02:53, a Shambler on Ragbol 57 yards off).
    memory.ran = memory.ran or {}
    local nearest = unit.distance
    for _, m in ipairs(obs.party) do
      if m.x and not m.dead then nearest = math.min(nearest, field.gap(m, unit)) end
    end
    include("ran_off").see(obs, unit, nearest, here, say)
    memory.ran_from = memory.ran_from or {}
    local was = memory.ran_from[unit.guid]
    if not was or obs.tick - was.tick > 8 then memory.ran_from[unit.guid] = { d = nearest, tick = obs.tick } was = nil end
    if memory.fighting and was and nearest - was.d >= 5 and unit.max_health > 0 and unit.health < unit.max_health * 0.3 and
       not memory.ran[unit.guid] then
      memory.ran[unit.guid] = true
      say(obs, string.format("running: %s at %.0f%% health, %.0f yards off, after %.0f s", unit.name or unit.entry,
                             100 * unit.health / unit.max_health, unit.distance, obs.time - memory.fighting))
    end
  end
  local r = memory.run
  if include("haul").volley(obs, foes, camp.press, camp.known, say) then return end
  -- The healer is dry: what the tank keeps for the worst, one at a time.
  -- Not before what killed him at this boss before has come (worse.lua); then at once.
  local tell = function(text) say(obs, text) end
  if include("worse").now(foes) then memory.oom_at = memory.now or 0 end
  if memory.oom_at and (memory.now or 0) - memory.oom_at < 20 and not include("worse").wait(foes, here.stops, tell) and
     not include("outlast").yes(obs, foes, { [memory.sleeper or 0] = true, [memory.charmed or 0] = true }, tell) then
    include("events").out("healer_dry", obs.time, { who = include("events").name(memory.oom_who) })
    for _, name in ipairs(LAST_DITCH) do
      local id = camp.known(name)
      if id and wb.cooldown(id) == 0 and camp.press(obs, name) then
        say(obs, "the healer is dry: " .. name)
        memory.oom_at = nil
        return
      end
    end
    if memory.oom_at then say(obs, "the healer is dry, and nothing is kept for it") memory.oom_at = nil end
  end
  -- Held on the way back with a pull (an Anvilrage Warden's Hooked Net, 08:52
  -- and 08:53: two tanks died netted 45 yards out while the party kept to the
  -- anchor): this is where we fight, and the others come here.
  if memory.phase == "pull" and memory.anchor and memory.fighting and not near(obs, memory.anchor, 8) then
    local s = memory.stuck
    if not s or (s.x - obs.x) ^ 2 + (s.y - obs.y) ^ 2 > 9 then s = { x = obs.x, y = obs.y, tick = obs.tick } memory.stuck = s end
    -- Held short in sight of what we have not pulled yet, fighting there
    -- brings them in (dga, Kam Deepfury's block, 2026-12-23 12:18: netted 13
    -- yards short of the corner, "we fight here", three more at once, the
    -- tank dead): he fights where he stands while the net holds and walks on
    -- to the anchor when it drops. Out of their sight, here is as good.
    local seen = obs.rooted and in_sight_of_unpulled(obs) or 0
    if seen > 0 then
      if not memory.held_said then
        memory.held_said = true
        say(obs, string.format("held %.0f yards short of the anchor, in sight of %d not yet pulled: on to it when free", field.gap(obs, memory.anchor), seen))
      end
      memory.stuck, memory.walk_on = nil, true
    elseif obs.rooted or obs.tick - s.tick > 12 then
      say(obs, string.format("%s %.0f yards from the anchor: we fight here", obs.rooted and "held" or "stuck", field.gap(obs, memory.anchor)))
      memory.anchor, memory.plan, memory.stuck, memory.going = { x = obs.x, y = obs.y, z = obs.z }, "hold", nil, nil
      memory.leash = { ticks = 9999 }
      memory.changed = true
      set_phase(obs, "fight")
    end
  else
    memory.stuck = nil
  end
  if not obs.rooted then memory.held_said = nil end
  r.most = math.max(r.most or 0, #foes)
  include("los").watch(obs, foes, memory.sleeper, say)
  if obs.map == here.map then include("came_with").fight(obs, foes, here.stops, say) include("lever").fight(foes, here.stops[memory.stop]) end
  if not memory.fighting then
    sap_spoiled(obs, foes)
    memory.opened_on = type(memory.opening) == "table" and type(memory.opening.guid) == "string" and memory.opening.guid or nil
    memory.opening, memory.opened_said = nil, nil
    memory.fighting, memory.thirst, memory.guest_wait = obs.time, 0, 0
    memory.fight_gap = nil
    memory.leash = { ticks = 0 }
    if not memory.plan or not memory.anchor then
      memory.anchor = { x = obs.x, y = obs.y, z = obs.z }
      -- They came for us with more of them about: take it back the way we came.
      local place = obs.map == here.map and field.crowd(obs, 35) - #foes >= 3 and field.back(obs, 25)
      if place then
        memory.anchor, memory.plan, memory.expect = place, "far", math.max(#foes, tonumber(memory.expect) or 0)
        memory.phase = "ready"   -- so that the clock starts now
        set_phase(obs, "pull")
      -- They came at us on our way to somewhere: the walk ends here. An order to close in is only given
      -- to one who stands, and the walk went on past them. (Stratholme's trap of thirty maggots, a gate
      -- between them and the tank: Nordan, 27 Dec 2026, 06:02:19, 65 yards on, into two packs, all five
      -- dead; five tanks the same way that morning, 04:54 to 04:57. Of 2,688 fights that came at us, others
      -- joined in half of the 215 that ended twenty yards off or more, in 15 of 100 of the rest.)
      elseif obs.moving and obs.map == here.map and not (wb.mounted and wb.mounted()) then
        wb.stop()
        memory.going = nil
      end
    end
    -- The healer's mana as it starts (the run line: how often we start dry).
    -- Under half, what came on us is a retreat fight: back to the ground last
    -- cleared, sheep on the second, everything a level 25 has (Thrall's rule
    -- after Kam Deepfury's block, 2026-12-23 13:16: a Convict walked in two
    -- seconds after a fight, the healer at a fifth, three more, a wipe).
    local hm = healer_mana(obs)
    -- One that comes on us within five seconds of a fight's end is that
    -- fight's tail, not a fresh start: no retreat, and not in the healer's
    -- start figures (dga, run 6, 13:29-13:37: all five "retreat fights" were
    -- one Defias straggler three seconds after a fight of three or four).
    local tail = memory.run.last_fight and obs.time - memory.run.last_fight < 5
    if tail then count("tails") hm = nil end
    if hm then
      count("start_mana", hm)
      count("start_fights")
      if hm < 0.5 then count("dry_starts") end
    end
    if hm and hm < 0.5 and obs.map == here.map then
      local back = memory.cleared or field.back(obs, 25)
      memory.retreat, memory.big, memory.changed = true, true, true
      count("retreats")
      if back then
        memory.anchor, memory.plan = back, "far"
        memory.phase = "ready"
        set_phase(obs, "pull")
      end
      say(obs, string.format("retreat fight: the healer at %.0f%%%s", hm * 100, back and string.format("; back to %.0f %.0f", back.x, back.y) or ""))
    end
    -- Where a boss comes to us after his waves, each is fought at that place (comes.lua).
    local held = obs.map == here.map and include("comes").off(obs, here.stops[memory.stop], r, memory.anchor)
    if held then
      say(obs, string.format("fought at %.0f %.0f, where we hold, not at %.0f %.0f", held.x, held.y, memory.anchor.x, memory.anchor.y))
      memory.anchor, memory.plan, memory.expect = held, "far", math.max(#foes, tonumber(memory.expect) or 0)
      memory.phase = "ready"
      set_phase(obs, "pull")
    end
    memory.pull_spot = memory.pull_spot or field.spot(obs.map, foes[1])
    count("pulls")
    memory.short_fight = memory.rest_cut
    if memory.short_fight then count("short_rests") end
    if r.last_fight then count("gaps", obs.time - r.last_fight) end
    say(obs, string.format("fight %d size=%d of %d plan=%s first=%s healer=%s", r.pulls, #foes, memory.plan and memory.expect or #foes, memory.plan or "attacked",
                           foes[1].name or foes[1].entry, hm and string.format("%.0f%%", hm * 100) or "-"))
    include("one_by_one").began(foes[1], obs.map)
    include("events").out("fight_start", obs.time, { fight = r.pulls, first = foes[1].name or tostring(foes[1].entry), size = #foes })
    -- Another came first than the one we were pulling: said, with where the
    -- one we meant stood (dga Gnomeregan 2026-12-24 19:52:31, fight 34: a
    -- Mechanized Sentry of a Mobile Alert System's pack first, 3 s after
    -- "not pulling Mobile Alert System yet"; the log did not show whether we
    -- had pulled it or woke it on the way to another).
    local meant = type(memory.pulling) == "string" and memory.pulling ~= foes[1].guid and find(obs.units, memory.pulling)
    if meant and not meant.dead then
      say(obs, string.format("fight %d: we were pulling %s, %.0f yards off; %s came first, %.0f yards from it", r.pulls, meant.name or "?", meant.distance or 0,
                             foes[1].name or "?", type(meant.x) == "number" and type(foes[1].x) == "number" and field.gap(meant, foes[1]) or 0))
    elseif type(memory.pulling) ~= "string" and memory.plan then
      say(obs, string.format("fight %d: no pull of ours under way; %s came at us", r.pulls, foes[1].name or "?"))
    end
  end
  -- One with a place of his own to be fought at, once a fight, whatever was chosen above (round_of_ale.lua).
  local ground = obs.map == here.map and r.ground_fight ~= memory.fighting and include("round_of_ale").ground(obs, foes, here.stops, r)
  if ground then
    r.ground_fight = memory.fighting
    if not memory.anchor or field.gap(memory.anchor, ground) > 1 then
      say(obs, string.format("not here: fought at %.0f %.0f", ground.x, ground.y))
      memory.anchor, memory.plan, memory.expect = { x = ground.x, y = ground.y, z = ground.z }, "far", math.max(#foes, tonumber(memory.expect) or 0)
      memory.leash, memory.stuck, memory.going, memory.changed = { ticks = 0, placed = true }, nil, nil, true   -- placed: no falling back from there
      memory.phase = "ready"
      set_phase(obs, "pull")
    end
  end
  if sap_rescue(obs, foes) then return end
  mark_callers(obs, foes)
  -- A caller that stays where it was pulled: the fight goes to it, the party
  -- with us (the anchor moves there), not back to the anchor.
  local staying = staying_caller(obs, foes)
  -- The one we walk with is struck: we fight beside him, and neither fall
  -- back from him nor go off to a caller (ward.lua).
  local ward = include("ward")
  local him = ward.struck(obs, memory.chore, foes)
  if him then
    if staying and field.gap(staying, him) > ward.CALLER then staying = nil end
    if not staying then
      if not memory.anchor or field.gap(memory.anchor, him) > ward.FROM then
        say(obs, string.format("%s is struck, %.0f yards off: we fight beside them", him.name or "the one we walk with", field.gap(obs, him)))
        memory.anchor, memory.plan, memory.walk_on, memory.changed = { x = him.x, y = him.y, z = him.z }, "hold", nil, true
      end
      memory.leash = { ticks = 9999 }
      if field.gap(obs, him) > ward.REACH and not obs.rooted then
        set_phase(obs, "fight")
        taunt_back(obs, foes, memory.sleeper)
        return go(obs, memory.anchor, "beside the one we walk with")
      end
    end
  end
  -- Held from the summoner we opened on: the Taunt for what is on a caster.
  if not staying and memory.opened_said and memory.opened_said == memory.opened_on then taunt_back(obs, foes, memory.sleeper) end
  if staying then
    if staying.guid ~= memory.target then memory.target, memory.changed = staying.guid, true end
    if memory.caller_went ~= staying.guid then
      memory.caller_went = staying.guid
      count("caller_goes")
      say(obs, string.format("caller staying back: going to %s, %.0f yards", staying.name or "?", staying.distance))
    end
    -- The anchor moves to it once. After that only when it stands over
    -- sixteen yards from it (the others go no farther than twenty from the
    -- anchor: three of dg4h's stood back from one 20 and 21 yards off): the party is not walked after each of its steps
    -- (dgh Gnomeregan 2026-12-24 18:28:56-18:29:35: the anchor moved four
    -- times in 40 s after a Mobile Alert System that ran at low health).
    if not memory.anchor or memory.plan ~= "hold" or memory.caller_anchor ~= staying.guid or field.gap(memory.anchor, staying) > 16 then
      memory.anchor, memory.plan, memory.walk_on, memory.changed = { x = staying.x, y = staying.y, z = staying.z }, "hold", nil, true
      memory.caller_anchor = staying.guid
    end
    set_phase(obs, "fight")
    if stop_caller(obs, foes) then return end
    if staying.distance > 6 then
      taunt_back(obs, foes, memory.sleeper)
      return go(obs, { x = staying.x, y = staying.y, z = staying.z }, "caller")
    end
    return tank_fight(obs, awake(foes, memory.sleeper))
  end
  -- We fight where we chose to. What hangs back among others is waited for,
  -- then drawn further back along the way we came. After fifty seconds we go
  -- where one or two more would wake, but into a full room only after three minutes.
  local leash = memory.leash or { ticks = 0 }
  memory.leash = leash
  local clear = not him and include("anchor_off").place(obs, say)
  if clear then memory.anchor, memory.changed = clear, true end
  -- Out of one that its own strike holds in its place, until it ends (held_off.lua).
  if not him then
    local off, left, place = include("held_off").step(obs, foes, go, say, off_planted)
    if place then memory.anchor, memory.changed = place, true end
    if off then return end
    foes = left
  end
  local come, risky = field.come(obs, foes, memory.anchor, 16)
  -- What is planted is stepped off on the way to the anchor and at it too, not
  -- only once they have come (anchor_off.lua).
  if #come == 0 and off_planted(obs) then return end
  -- One held where it stands by its own strike on all about it does not hang
  -- back: it comes when that ends (its aura's own time). Until then no
  -- falling back from it. (Hungarfen's Foul Spores, eleven seconds, the
  -- Underbog, 2026-12-26 14:48:24: the tank fell back from him and stood 36
  -- yards from the healer when he died.)
  local held = #come == 0 and field.held(obs, foes)
  -- The most seen by it in this fight counts, not what is seen from here: at
  -- the anchor two were in sight by it, "go"; seven yards on five, "wait":
  -- back, and so once a second for minutes, nobody hurt on either side
  -- (Bixdan, the Deadmines, 2026-12-25 21:25, a Defias Taskmaster at 100%).
  if #come == 0 then
    if risky > 0 then leash.risky = math.max(type(leash.risky) == "number" and leash.risky or 0, risky) end
    if risky > 0 and leash.risky > risky then risky = leash.risky end
  end
  -- Nothing happens: another place, or to them (quiet.lua).
  if not him and #come == 0 then
    local place, to_them = include("quiet").step(obs, foes, memory.sleeper, leash, say)
    if place then
      memory.anchor, memory.plan, memory.walk_on, memory.changed = place, "far", nil, true
      leash.placed = true
    elseif to_them then leash.ticks, leash.to_them = math.max(leash.ticks, 200), true end   -- three by it after all, seen on the way: back, once
  end
  -- Rooted he walks to no place: no waiting for them at the anchor. (Mennu, the Slave Pens,
  -- 2026-12-26 12:43:15 to 12:45:00, recording dg5a-slave-pk4: one Earthgrab Totem after
  -- another, 104 seconds, Mennu two yards from the tank and 17 or more from the anchor, so
  -- "not come"; the tank pressed nothing, the others, told "pull", shot nothing.)
  -- The wait over, and none came: to them, but not into a crowd nor after one out of our reach (stand_off.lua).
  local stand = not him and #come == 0 and not obs.rooted and leash.ticks >= (risky > 2 and 720 or 200) and leash.ticks < 9999 and party and not party.escort and
                not party.once and include("stand_off").step(obs, here, foes, leash, risky, say, {
                  party = party, me = me, raid = party.raid, now = memory.now or 0, tell_all = tell_all, stone = stone_home, holdings = camp.holdings,
                  over = function() memory.home_by = nil end,
                  back = function(h) return h.map == here.outside.map and field.gap(h, here.outside.meet) <= door_walk(here) end,
                  begin = function(o) memory.home_by = { since = o.tick, map = o.map, x = o.x, y = o.y, n = 0, fight = true } end })
  if stand == "stone" then
    memory.waited, memory.branch = obs.tick, "home by the stone out of a fight"
    return
  end
  if not (obs.rooted and #come == 0) and (leash.ticks < (risky > 2 and 720 or 200) or stand) then
    if #come > 0 then foes = come
    elseif risky > 0 then
      leash.ticks = leash.ticks + (held and 0 or 1)
      local shooter = not held and (risky > 2 and field.shooter(obs, foes, field.ours(obs)) or include("los").standing(obs, foes)) or nil
      leash.shot = shooter and (leash.shot or 0) + 1 or 0
      if leash.shot >= 8 then
        if memory.target ~= shooter.guid then memory.target, memory.changed = shooter.guid, true end
        if leash.shot == 8 then say(obs, "shooting back at " .. (shooter.name or shooter.entry)) end
        set_phase(obs, "shoot")
        taunt_back(obs, foes, memory.sleeper)
        -- Struck on this walk too, what he keeps for the worst. (Hoxdan, Stratholme,
        -- 2026-12-27 07:25:56 to 07:26:10, from the recording: three on him, slowed,
        -- 40 yards in fourteen seconds, from 4,992 health to none, some 380 a second;
        -- his healer's school locked for the last five by a kick. Shield Wall and
        -- Last Stand known, neither pressed: only the walk below did that.)
        include("haul").keep_alive(obs, foes, camp.press, camp.known, say)
        if not near(obs, memory.anchor, 4) then return go(obs, memory.anchor, "anchor") end
        if obs.moving then wb.stop() end
        return
      end
      if (leash.ticks == 20 or leash.ticks % 50 == 0) and leash.ticks <= 100 and not leash.placed and not held then
        -- Five seconds in, then at 50 and 100. Round a corner where there is one: one that shoots and does not come
        -- comes only once it cannot see us (Thrall, 2026-12-24 13:25).
        -- Never nearer any of them than where we stand: our trail ends with
        -- the walk out to the pull, and "back" along it led into their room
        -- (dga Gnomeregan 2026-12-24 14:06:37: the anchor 46 yards toward
        -- where the pack had stood; ten more joined, a wipe).
        -- Nor nearer the notice of one not in the fight. (The Alliance 36s,
        -- the Cathedral, 2026-12-26 07:09:27: from the north aisle, 1137 1440,
        -- back to 1120 1398, out in the nave; Mograine and five of his court
        -- were on them within seven seconds, all five dead. Who woke them is
        -- not known, a Wizard of the fight was running too.)
        local from = memory.anchor or obs
        local others = field.others(obs, foes)
        local function away(p)
          if type(p) ~= "table" or not field.aside(obs, others, from, p) then return nil end
          for _, f in ipairs(foes) do
            if type(f.x) == "number" and field.gap(p, f) + 2 < field.gap(from, f) then return nil end
          end
          return p
        end
        local corner = away(field.corner(obs, 8, 35, nil, others))
        local place = corner or away(field.back_quiet(obs, others, 18))
        if place then memory.anchor = place say(obs, corner and "falling back round a corner" or "falling back") end
      end
      memory.changed = memory.changed or memory.phase ~= "pull"
      set_phase(obs, "pull")
      taunt_back(obs, foes, memory.sleeper)
      include("haul").keep_alive(obs, foes, camp.press, camp.known, say)
      if not near(obs, memory.anchor, 4) then return go(obs, memory.anchor, "anchor") end
      if obs.moving then wb.stop() end
      return
    elseif near(obs, memory.anchor, 4) and include("los").stay(obs, foes, memory.anchor, leash, say) then
      memory.changed = memory.changed or memory.phase ~= "pull"
      set_phase(obs, "pull")
      taunt_back(obs, foes, memory.sleeper)
      if obs.moving then wb.stop() end
      return
    end
  end
  -- "We fight here" (`hold`, no leash): what has come to this place is fought
  -- before what stands off from it, as on any other ground. (The Library,
  -- 2026-12-26 13:00:01 to 13:01:41: a Sap failed, "we fight here", then after
  -- Diviners who stood off, 54 yards on, five more joined and one still on the
  -- hunter at the old place; tank and healer dead.)
  if memory.plan == "hold" and leash.ticks >= 9999 and #come > 0 and #come < #foes and not him then
    if not leash.stayed then
      leash.stayed = true
      say(obs, string.format("we fight here: %d came to us, %d stand off: what came first", #come, #foes - #come))
    end
    foes = come
  end
  -- Never the sheep: a caster beside the tank scored highest, and a kill
  -- target that is the sleeper makes the leader choose another one.
  -- The one we were on is in the fight but not among those that came to our
  -- ground: it hung back. Said, and kept for the fight.
  foes = include("turns").with(here, obs, foes, memory.anchor, memory.sleeper, field)
  local list = awake(foes, memory.sleeper)
  local left = memory.target and not find(list, memory.target) and find(all_foes, memory.target)
  if left and not left.dead and left.guid ~= memory.sleeper then
    if type(memory.hung_back) ~= "table" then memory.hung_back = {} end
    if not memory.hung_back[left.guid] then
      memory.hung_back[left.guid] = true
      say(obs, string.format("kill order: %s hangs back, %.0f yards from where we fight: on to what came", left.name or "?",
                             memory.anchor and type(left.x) == "number" and field.gap(memory.anchor, left) or left.distance))
    end
  end
  local target, why, was = kill_order(obs, list)
  if target.guid ~= memory.target then
    if why and was then
      count("target_swaps")
      say(obs, string.format("kill order: %s now, not %s at %.0f%%: %s", target.name or "?", was.name or "?",
                             100 * was.health / math.max(was.max_health, 1), why))
    end
    memory.target, memory.changed = target.guid, true
  end
  -- Coming back with them: walk until we stand where the party waits.
  -- Held short in sight of the rest, we fight while the net holds and walk on
  -- the moment it drops, however long that took.
  if memory.walk_on and near(obs, memory.anchor or obs, 4) then memory.walk_on = nil end
  -- One of ours struck beside us on the way back, short of the place: we
  -- fight here (bring.lua). In sight of what is not yet pulled we walk on.
  if memory.phase == "pull" and not memory.walk_on and memory.plan ~= "hold" then
    local who, n = include("bring").struck(obs, foes, memory.sleeper, memory.anchor)
    if who and in_sight_of_unpulled(obs) == 0 then
      say(obs, string.format("%d on %s beside us, %.0f yards short of the place: we fight here", n, who, field.gap(obs, memory.anchor)))
      memory.anchor, memory.plan, memory.stuck, memory.going = { x = obs.x, y = obs.y, z = obs.z }, "hold", nil, nil
      memory.leash, memory.changed = { ticks = 9999 }, true
    end
  end
  if (memory.phase == "pull" or memory.walk_on) and memory.plan ~= "hold" and memory.anchor and not obs.rooted and
     not near(obs, memory.anchor, 4) and (memory.walk_on or obs.tick - memory.since < (memory.plan == "far" and 140 or 80)) then
    if memory.walk_on and memory.phase ~= "pull" then memory.changed = true set_phase(obs, "pull") end
    taunt_back(obs, foes, memory.sleeper)
    include("haul").keep_alive(obs, foes, camp.press, camp.known, say)
    return go(obs, memory.anchor, "anchor")
  end
  set_phase(obs, "fight")
  local its_turn = include("turns").wake(here, obs, memory.sleeper, field)
  if its_turn then
    memory.sleepless = type(memory.sleepless) == "table" and memory.sleepless or {}
    memory.sleepless[its_turn.guid] = true
    memory.sleeper, memory.changed = nil, true
    say(obs, string.format("%s asleep, and becomes something bigger if it lives: its turn", its_turn.name or "?"))
  end
  local sleeper = choose_sleeper(obs, foes)
  if sleeper ~= memory.sleeper then
    memory.sleeper, memory.changed = sleeper, true
    if sleeper then
      local u = find(obs.units, sleeper)
      count("sleepers")
      say(obs, "to sleep: " .. tostring(u and (u.name or u.entry) or sleeper))
    end
  end
  gently(obs, foes, sleeper)
  foes = choose_charmed(obs, foes)
  gently(obs, foes, memory.charmed)
  if stop_caller(obs, foes) then return end
  if include("bolt").stop(obs, foes, function(u)
       return caller_kind(u) == "calls" or here and type(here.calls_once) == "table" and here.calls_once[u.entry] ~= nil
     end, say) then return end
  if memory.retreat and retreat_tank(obs, foes, sleeper) then return end
  -- One of ours struck far behind us while we are far forward (home.lua).
  local behind = not him and include("home").back(obs, all_foes, memory.anchor, say)
  if behind then
    if memory.target ~= behind.guid then memory.target, memory.changed = behind.guid, true end
    taunt_back(obs, all_foes, sleeper)
    return go(obs, { x = behind.x, y = behind.y, z = behind.z }, "one of ours struck behind us")
  end
  -- On one of ours, and out of our sight: to where we see it (step_out.lua).
  if not him then
    local _, taunt = include("taunts").ours()
    local unseen, seen = include("step_out").to(obs, foes, sleeper, taunt and wb.cooldown(taunt) == 0 and not taunt_held(obs), say)
    if unseen or seen then
      memory.anchor, memory.plan, memory.walk_on, memory.changed = { x = obs.x, y = obs.y, z = obs.z }, "hold", nil, true
    end
    if unseen then return go(obs, { x = unseen.x, y = unseen.y, z = unseen.z }, "to where we see what is on one of ours") end
    if seen then
      memory.going = nil
      wb.stop()
      taunt_back(obs, foes, sleeper)
    end
  end
  -- Not off to one that stands by others not yet in the fight (wake.lua).
  local at_hand, left = include("wake").leave(obs, awake(foes, sleeper))
  if left then
    if memory.wake_said ~= left.guid then
      memory.wake_said = left.guid
      say(obs, string.format("%s stands by others not in the fight, %.0f yards off: what is at hand first", left.name or "?", left.distance or 0))
    end
    taunt_back(obs, foes, sleeper)
  elseif not him and not leash.to_them and include("wake").await(obs, at_hand, say, not memory.plan) then   -- nor once quiet.lua sends us to it
    taunt_back(obs, foes, sleeper)
    if obs.moving then wb.stop() end
    return
  end
  tank_fight(obs, at_hand)
end
end

-- A shut door across our way. The route planner does not know doors and would
-- walk us through, which no player can do. Try the door, then every lever and
-- thing to click within reach of it; if it stays shut, say so and give up on
-- what lies behind it. Returns true while busy with one.
local DOOR, BUTTON, GOOBER = 0, 1, 10
-- A door we opened: whoever stood behind it may have seen us. Step back the
-- way we came and let them come there, a few seconds, before pulling what is
-- inside. True while at it.
local function door_opened(obs)
  local d = memory.door
  if d and d.clicks and d.back then
    local open = true
    for _, o in ipairs(obs.objects) do if o.guid == d.guid and o.ready then open = false end end
    if open then
      say(obs, "door open: " .. d.name .. ", stepping back")
      memory.door, memory.after_door = nil, { back = d.back, till = obs.tick + 48 }
    end
  end
  local a = memory.after_door
  if not a then return false end
  if obs.tick >= a.till or obs.tick < a.till - 60 then memory.after_door = nil return false end
  set_phase(obs, "ready")
  if not near(obs, a.back, 3) then go(obs, a.back, "back from a door") elseif obs.moving then wb.stop() end
  return true
end

-- What a lock wants, for the log: "the Shadowforge Key (11000) or Lockpicking 250".
local function lock_needs(lock)
  local out = {}
  if lock.key then out[#out + 1] = string.format("%s (%d)", lock.key_name or "its key", lock.key) end
  if lock.pick then out[#out + 1] = "Lockpicking " .. lock.pick end
  return #out > 0 and table.concat(out, " or ") or "a click"
end

-- A shut door whose lock the instance names (`here.locks[door entry]`), further
-- off than the 25 yards searched for levers. The party's rogue picks it if it
-- may; with the key, or a plain lever, the leader walks there and uses it.
-- True while at it; false once there is nothing more to try.
local function opener(obs, d, lock)
  local l = d.lock
  if not l then
    l = { at = obs.tick }
    d.lock = l
    for _, item in ipairs(camp.holdings(obs)) do if lock.key and item.entry == lock.key then l.how = "key" end end
    if not l.how and lock.pick then
      for _, m in ipairs(obs.party) do
        local unit = m.unit and obs.units[m.unit]
        if unit and unit.class == 4 and m.online ~= false and not m.dead then l.how, l.rogue = "pick", string.lower(m.name or "") end
      end
    end
    if not l.how and not lock.key and not lock.pick then l.how = "click" end
    if not l.how then say(obs, string.format("%s wants %s: none of us has the key, no rogue along", lock.name or "its lock", lock_needs(lock))) return false end
    say(obs, string.format("%s: %s wants %s; %s", d.name, lock.name or "its lock", lock_needs(lock),
                           l.how == "pick" and ("asking " .. l.rogue .. " to pick it") or ("going to it with " .. (l.how == "key" and "the key" or "nothing needed"))))
  end
  if obs.tick < l.at or obs.tick - l.at > 1200 then say(obs, "five minutes and " .. (lock.name or "the lock") .. " is not open") return false end
  if l.reply and not string.find(l.reply, " open$") then return false end   -- short of skill, gave up, three tries
  if l.how == "pick" then
    if not l.told or obs.tick < l.told or obs.tick - l.told > 480 then
      wb.tell(l.rogue, string.format("pick %d %.1f %.1f %.1f %d", lock.entry, lock.x, lock.y, lock.z, lock.pick))
      l.told = obs.tick
    end
    memory.waited = obs.tick
    set_phase(obs, "ready")
    if obs.moving then wb.stop() end
    return combat.upkeep(obs) or true
  end
  -- The key or a lever: there, use it, then back to the door to see.
  if l.used then
    if near(obs, d, 6) then return false end   -- back: the door says the rest
    go(obs, d)
    return true
  end
  local object
  for _, o in ipairs(obs.objects) do if o.entry == lock.entry then object = o end end
  if not object or object.distance > 4 then go(obs, object or lock) return true end
  if obs.moving then wb.stop() return true end
  if l.wait and obs.tick >= l.wait and obs.tick - l.wait < 24 then return true end
  if (l.tries or 0) >= 3 then l.used = true return true end
  if not camp.may_use(obs, object) then l.used = true return true end
  l.tries, l.wait = (l.tries or 0) + 1, obs.tick
  say(obs, "using " .. (object.name or lock.name or tostring(lock.entry)))
  wb.use_object(object.guid)
  if not object.ready then l.used = true end
  return true
end

-- Whether a place lies beyond a door seen from here: the door is nearer than
-- it, and no more than 45 degrees off the line to it.
local function beyond(obs, door, place)
  if not place then return false end
  -- A door does not lead to a stop far above or below it: a Cell Door on
  -- Shadowfang Keep's prison floor (z 81) gave up Fenrus (z 129), Nandos and
  -- Arugal (z 156) in 34 seconds (dgh, 2026-12-24 01:46).
  if type(door.z) == "number" and type(place.z) == "number" and math.abs(place.z - door.z) > 12 then return false end
  local px, py, dx, dy = place.x - obs.x, place.y - obs.y, door.x - obs.x, door.y - obs.y
  local to_place, to_door = math.sqrt(px * px + py * py), math.sqrt(dx * dx + dy * dy)
  if to_door < 0.5 then return true end
  return to_place > to_door and (px * dx + py * dy) / (to_place * to_door) > 0.7
end

-- A scripted encounter of the kind "gauntlet" (instances.lua `encounters`),
-- for the stops that name it: a place no group clears, crossed by doing what
-- opens the way. Drink before it; inside, kill only the `targets`, let their
-- `item` be looted (camp.carry uses it, whoever holds it), take the party to
-- each object in `uses` until it is lit, then see that `opens` is open. What
-- is on us is fought; nothing else is pulled. True while at it.
local function gauntlet(obs, stop)
  local key = stop.encounter
  local e = here.encounters and here.encounters[key]
  if not e or e.kind ~= "gauntlet" then return false end
  memory.run.enc = memory.run.enc or {}
  local g = memory.run.enc[key]
  if not g then g = { phase = "before", killed = {}, at = obs.tick } memory.run.enc[key] = g end
  if g.phase == "done" or g.phase == "failed" then return false end
  local function fail(text)
    g.phase = "failed"
    say(obs, e.name .. ": " .. text .. "; leaving the stops behind it")
    while here.stops[memory.stop] and here.stops[memory.stop].encounter == key do memory.stop = memory.stop + 1 end
    return false
  end
  local function object(entry) for _, o in ipairs(obs.objects) do if o.entry == entry then return o end end end
  for _, entry in ipairs(e.opens or {}) do
    local door = object(entry)
    if door and not door.ready then g.phase = "done" say(obs, e.name .. ": the way on is open") return false end
  end
  if obs.tick < g.at or obs.tick - g.at > 4800 then return fail("twenty minutes and the way is not open") end
  if g.phase == "before" then
    if not near(obs, e.before, 6) then set_phase(obs, "walk") go(obs, e.before) return true end
    memory.waited = obs.tick
    set_phase(obs, "ready")
    if obs.moving then wb.stop() end
    if unready(obs, 30) or camp.consume(obs, true) then return true end   -- everyone full before it
    g.phase = "targets"
    say(obs, string.format("%s: in, for %d %s; nobody stops to drink inside", e.name, e.need or 1, e.item_name or "of what opens it"))
  end
  if camp.carry(obs) or camp.loot(obs) then return true end
  if g.phase == "targets" then
    for _, u in ipairs(obs.units) do if e.targets[u.entry] and u.dead then g.killed[u.guid] = true end end
    local n = 0
    for _ in pairs(g.killed) do n = n + 1 end
    if n >= (e.need or 1) then
      g.looting = g.looting or obs.tick
      if obs.tick - g.looting < 40 then return true end   -- ten seconds for the others to loot
      g.phase, g.i = "uses", 1
      say(obs, string.format("%s: %d %s down; to the %s", e.name, n, "of what carries it", "objects"))
      return true
    end
    local best
    for _, u in ipairs(obs.units) do
      if e.targets[u.entry] and u.hostile and not u.dead and (not best or u.distance < best.distance) then best = u end
    end
    if best then set_phase(obs, "walk") go(obs, best) return true end   -- the fight starts when it sees us
    -- None in sight: where they stand, nearest first.
    if not g.spots then
      g.spots = {}
      for entry in pairs(e.targets) do
        for _, p in ipairs(wb.spawns and wb.spawns(entry, 8) or {}) do g.spots[#g.spots + 1] = { x = p.x, y = p.y, z = p.z } end
      end
    end
    local spot
    for _, p in ipairs(g.spots) do
      if not p.done then
        if near(obs, p, 8) then p.done = true elseif not spot or field.gap(obs, p) < field.gap(obs, spot) then spot = p end
      end
    end
    if not spot then return fail(string.format("%d of %d found and killed, no more where they stand", n, e.need or 1)) end
    set_phase(obs, "walk")
    go(obs, spot)
    return true
  end
  if g.phase == "uses" then
    local u = e.uses[g.i]
    if not u then g.phase, g.wait = "opens", obs.tick return true end
    local o = object(u.entry)
    if o and not o.ready then
      say(obs, string.format("%s: %s lit", e.name, o.name or tostring(u.entry)))
      g.i, g.wait = g.i + 1, nil
      return true
    end
    if not near(obs, u, 6) then set_phase(obs, "walk") go(obs, u) return true end
    if obs.moving then wb.stop() end
    set_phase(obs, "ready")
    g.wait = g.wait or obs.tick
    if obs.tick - g.wait > 120 then
      return fail(string.format("%s stays unlit after half a minute by it (nobody holds the %s, or using it does not light it)",
                                (o and o.name) or tostring(u.entry), e.item_name or "item"))
    end
    return true
  end
  if g.phase == "opens" then
    set_phase(obs, "ready")
    if obs.tick - g.wait > 80 then return fail("all lit, and the way on stays shut") end
    return true
  end
  return false
end

-- A door that stayed shut: what lies behind it is left, the route goes on.
local function past(obs, d, text)
  memory.shut = memory.shut or {}
  memory.shut[d.guid] = true
  local stop = here.stops[memory.stop]
  say(obs, string.format("%s; going on past stop %d%s", text, memory.stop, stop and (": " .. stop.name) or ""))
  memory.door = nil
  memory.stop = memory.stop + 1
  wb.stop()
  return true
end

-- A door the instance opens on a death (instances.lua `opened_by`) whose
-- creature still lives: shut by design, not a way that stays shut. Where it
-- takes more deaths than one, a list: shut until the last of them.
local doors   -- with `opens_later`, which only it uses, in a block of their own: Lua allows this file 200 local names
do
local function opens_later(o)
  local by = here.opened_by
  local entry = by and (by[o.entry] or by[o.name or ""])
  for _, e in ipairs(type(entry) == "table" and entry or { entry }) do
    if not (memory.run.down and memory.run.down[e]) then return true end
  end
  return false
end

-- One that a stop of the row opens with a thing we carry (`with`) or with a
-- lever of its own (`click`): not by hand.
-- The server lets a hand open the Seal of Khaz'Mul, and Ironaya comes out as
-- nobody we may strike: the Keystone's staff is what wakes her. (Degdan's five,
-- 2026-12-27 06:17:14 to 06:21:01: Taunt, Sunder and blows refused, "bad target".)
local function by_key(o)
  for _, s in ipairs(here.stops) do if (s.with or s.click) and s.opens == o.entry then return s.name end end
end

function doors(obs)
  local d = memory.door
  if not d then
    if not obs.moving then return false end
    for _, o in ipairs(obs.objects) do
      local off = math.atan2(o.y - obs.y, o.x - obs.x) - obs.facing
      if o.type == DOOR and opens_later(o) then   -- nothing to do at it yet
      elseif here.cells and here.cells[o.entry] then   -- a cell: opened for who is in it (talk, below), never in our way
      elseif o.type == DOOR and o.ready and o.distance < 8 and math.cos(off) > 0.4 and memory.shut and memory.shut[o.guid] then
        -- Known shut: skip the stop only if it lies beyond the door. Walking past
        -- it on the way elsewhere is no reason (22:06: Angerforge, Argelmach,
        -- Flamelash and Magmus were skipped in two seconds, standing at the door).
        if beyond(obs, o, here.stops[memory.stop]) then
          return past(obs, { guid = o.guid }, "shut door again: " .. (o.name or tostring(o.entry)))
        end
      -- A shut door is ours to open only if the stop lies beyond it: walking
      -- by one on the way elsewhere gave up Fenrus, who stood this side of
      -- Arugal's Lair (dgh, 2026-12-23 14:57).
      elseif o.type == DOOR and o.ready and o.distance < 8 and math.cos(off) > 0.4 and beyond(obs, o, here.stops[memory.stop]) then
        if by_key(o) then return past(obs, { guid = o.guid }, string.format("%s is opened by %s, not by hand", o.name or tostring(o.entry), by_key(o))) end
        d = { guid = o.guid, entry = o.entry, name = o.name or tostring(o.entry), tried = {}, x = obs.x, y = obs.y, z = obs.z,
              back = field.back(obs, 20) }
        memory.door = d
        wb.stop()
        say(obs, string.format("shut door: %s (%s)", d.name, tostring(o.entry)))
        return true
      end
    end
    return false
  end
  local door, best
  for _, o in ipairs(obs.objects) do
    if o.guid == d.guid then door = o end
    -- A door the row gives a lock of its own is opened at that lock, not by hand:
    -- the server opened "Giant Door Fake Collision" to a bare press, without the
    -- key (Maldan's five, 2026-12-23 09:42:40); a player cannot do that.
    if o.ready and not (here.locks and here.locks[o.entry]) and not include("shut_doors").asked(here, o.entry) and (o.type == DOOR or o.type == BUTTON or o.type == GOOBER) and not d.tried[o.guid] and
       field.gap(o, d) < 25 and (o.guid == d.guid or not include("shut_doors").between(o)) and (not best or o.guid == d.guid or (best.guid ~= d.guid and o.distance < best.distance)) then
      best = o
    end
  end
  -- Away at its lock with the key or a lever, the door out of sight: on with that.
  local lock = here.locks and d.entry and here.locks[d.entry]
  if not door and lock and d.lock and d.lock.how ~= "pick" and not near(obs, d, 20) then
    if opener(obs, d, lock) then return true end
  end
  if not door or not door.ready then
    say(obs, "door open: " .. d.name)
    memory.door = nil
    return false
  end
  if d.wait and obs.tick >= d.wait and obs.tick - d.wait < 16 then return true end
  if best then
    if best.distance > 4 then   -- the server refuses a click from further off
      d.walk = (d.walk or 0) + 1
      if d.walk > 60 then d.tried[best.guid], d.walk = true, 0 end
      if not obs.moving then wb.approach(best.guid, 3) end
      return true
    end
    if obs.moving then wb.stop() return true end
    local may, wants = camp.may_use(obs, best)
    if not may then   -- locked, and we have neither key nor skill: no click to see if it gives
      d.tried[best.guid] = true
      say(obs, string.format("%s is locked (it wants %s); we have neither, not using it", best.name or best.entry, wants))
      return true
    end
    d.clicks = (d.clicks or 0) + 1
    d.tried[best.guid], d.wait, d.walk = best.guid ~= d.guid or d.clicks >= 3, obs.tick, 0
    say(obs, "trying " .. (best.name or best.entry))
    wb.use_object(best.guid)
    return true
  end
  if lock and opener(obs, d, lock) then return true end
  return past(obs, d, "door stays shut: " .. d.name .. (lock and (", it wants " .. lock_needs(lock)) or ""))
end
end

-- A stop that is a thing to do: `take` an item `from` an object, or `use` one
-- `on` an object until what it `opens` is open. Returns false when it is done,
-- or has failed five times.
local function chore(obs, stop)
  if stop.click then return include("lever").pull(obs, stop, { say = say, unready = unready, consume = camp.consume, may_use = camp.may_use, held = camp.holdings, passes = include("rounds").passes, fires = include("lever").fires(here.stops),
                                                                 beyond = function() return include("lever").beyond(here.stops, memory.stop, type(memory.run) == "table" and memory.run.down) end }) end
  local held, object, opened
  for _, item in ipairs(camp.holdings(obs)) do if item.entry == (stop.take or stop.use) then held = item end end
  for _, o in ipairs(obs.objects) do
    if o.entry == (stop.from or stop.on or stop.chest) then object = o end
    if o.entry == stop.opens and not o.ready then opened = true end
  end
  local t = memory.chore
  if not t or t.name ~= stop.name then t = { name = stop.name, tries = 0, walk = 0 } memory.chore = t end
  if (stop.take and held) or opened then say(obs, "done: " .. stop.name) return false end
  if t.at and obs.tick >= t.at and obs.tick - t.at < 32 then return true end
  if stop.chest and t.tries > 0 and (not object or not object.ready or t.tries >= 2) then   -- opened, and empty or rolled for: a second time for what the first left
    say(obs, "done: " .. stop.name .. (object and object.ready and ", still there after two openings" or ", opened"))
    if memory.run then memory.run.taken_at = obs.time end   -- the last loot of the run: a last look round after it
    return false
  end
  if not object or (stop.use and not held) or t.tries >= 5 or t.walk > 120 then
    say(obs, string.format("cannot do %s: %s", stop.name, not object and "not there" or stop.use and not held and "nothing to use" or "no effect"))
    return false
  end
  if object.distance > 4 then
    t.walk = t.walk + 1
    if not obs.moving then wb.approach(object.guid, 3) end
    return true
  end
  if obs.moving then wb.stop() return true end
  local may, wants = camp.may_use(obs, object)
  if not may then
    say(obs, string.format("cannot do %s: it is locked, it wants %s", stop.name, wants))
    return false
  end
  t.tries, t.at = t.tries + 1, obs.tick
  if stop.take or stop.chest then wb.use_object(object.guid) else wb.use_item(held.guid, object.guid) end
  return true
end

-- A stop that is a word with somebody: `talk` to a creature, choose the option
-- whose text has `says` in it (or its first plain one), and wait while what it
-- `opens` opens: Shadowfang Keep's prisoner walks to the Courtyard Door and
-- opens it. Nothing else is touched. Returns false when the door is open, or
-- when it came to nothing (said, and the run goes on without what lies behind).
local function talk(obs, stop)
  local npc, opened
  for _, u in ipairs(obs.units) do
    if u.entry == stop.talk and not u.dead and not u.hostile then npc = u end
  end
  for _, o in ipairs(obs.objects) do if o.entry == stop.opens and not o.ready then opened = true end end
  local t = memory.chore
  if not t or t.name ~= stop.name then t = { name = stop.name, tries = 0, walk = 0 } memory.chore = t end
  if opened then say(obs, "done: " .. stop.name) return false end
  -- He sits in a cell: its own lever first (the row's `cells`).
  local cell, lever = stop.cell and not t.chosen, nil
  for _, o in ipairs(cell and obs.objects or {}) do
    if o.entry == stop.cell and not o.ready then cell = false end
    if o.entry == here.cells[stop.cell] then lever = o end
  end
  if cell and lever and type(lever.x) == "number" and not t.no_lever then
    if type(t.pulled) == "number" and obs.tick >= t.pulled and obs.tick - t.pulled < 16 then return true end
    if (lever.distance or 99) > 4 then
      t.to_lever = (tonumber(t.to_lever) or 0) + 1
      if t.to_lever <= 240 then set_phase(obs, "walk") go(obs, { x = lever.x, y = lever.y, z = stop.z }, "the lever of his cell") return true end   -- a minute, as long as a word to him may take
    elseif obs.moving then wb.stop() return true
    elseif (tonumber(t.pulls) or 0) < 3 then
      t.pulls, t.pulled = (tonumber(t.pulls) or 0) + 1, obs.tick
      say(obs, string.format("%s: the lever of his cell", stop.name))
      wb.use_object(lever.guid)
      return true
    end
    t.no_lever = true
    say(obs, string.format("%s: the lever of his cell %s", stop.name, t.pulls and "does not open it" or "is not reached"))
  end
  -- A word that sets somebody walking (`follow`): we go with them, six yards
  -- off, and fight what comes for them (escorted(), below), until the
  -- creature `till` stands alive in view, they are dead or out of sight a
  -- minute, or twenty minutes are over.
  if t.chosen and stop.follow then
    memory.waited = obs.tick
    local till
    for _, u in ipairs(obs.units) do
      if stop.till and u.entry == stop.till and not u.dead and (u.health or 0) > 0 then till = u end
    end
    if till then
      say(obs, string.format("done: %s; %s is here, %.0f yards off", stop.name, till.name or tostring(stop.till), till.distance or 0))
      return false
    end
    if obs.tick - t.chosen > 4800 then
      say(obs, string.format("cannot do %s: twenty minutes with them and no end to it", stop.name))
      return false
    end
    if not npc then
      if type(t.lost) ~= "number" or obs.tick < t.lost then t.lost = obs.tick end
      -- Out of sight five seconds: they have gone on, and where they go is
      -- known when the row has the place of the creature `till`: on to it,
      -- by the way, fighting what comes as on any walk. Given up only after
      -- a minute there without them. (The Alliance five on the Disciple's
      -- walk, 2026-12-25 08:53:17 to 08:56:21: a fight of six, a rest, and
      -- "out of sight a minute"; he had walked on to Naralex.)
      local goal
      for _, st in ipairs(here.stops) do
        if stop.till and st.boss == stop.till and type(st.x) == "number" and type(st.y) == "number" then goal = st end
      end
      if goal and not near(obs, goal, 15) then
        t.there = nil
        if obs.tick - t.lost > 20 then
          if t.after ~= true then
            t.after = true
            say(obs, string.format("%s: out of sight; on to where they walk to, %.0f yards", stop.name, field.gap(obs, goal)))
          end
          go(obs, goal, "after one we walk with")
        end
        return true
      end
      if goal then
        if type(t.there) ~= "number" or obs.tick < t.there then t.there = obs.tick end
        if obs.tick - t.there <= 240 then return true end
      elseif obs.tick - t.lost <= 240 then
        return true
      end
      say(obs, string.format("cannot do %s: out of sight a minute (dead, or gone on without us)", stop.name))
      return false
    end
    t.lost, t.after, t.there, t.following = nil, nil, nil, npc.guid
    if (npc.distance or 0) > 8 then
      -- The client's own approach: ours sets a target aside that is no
      -- nearer after two tries, and one who walks ahead of us never is.
      if not obs.moving or obs.tick % 8 == 0 then (rawget(wb, "raw_approach") or wb.approach)(npc.guid, 5) end
    elseif obs.moving and (npc.distance or 0) < 4 then
      wb.stop()
    end
    return true
  end
  if t.chosen then
    if obs.tick - t.chosen < 360 then
      if obs.tick - t.chosen >= 120 and not t.told then   -- (that very tick may go to a pull: 2026-12-27 16:36:43)
        t.told = true
        say(obs, "waiting on " .. stop.name .. ": the door is still shut")
        -- They sit where they sat: the word never reached them. Once more. (Degdan's
        -- five, 2026-12-27 12:55:00: Ashcrombe was asked and stayed in his cell.)
        if npc and not npc.moving and not t.again and type(npc.x) == "number" and field.gap(npc, stop) < 2 then
          t.again, t.chosen, t.at, t.hello, t.told = true, nil, nil, nil, nil
          t.tries, t.walk = 0, 0
          say(obs, (npc.name or tostring(stop.talk)) .. " has not stirred: asked once more")
        end
      end
      return true
    end
    say(obs, string.format("cannot do %s: chosen, but the door stayed shut for 90 s", stop.name))
    return false
  end
  -- Never got to within talking distance: once more, from the start. (See `aside`.)
  if npc and t.tries == 0 and t.walk > 160 and not t.anew then
    t.anew, t.walk = true, 0
    if type(memory.aside) == "table" then memory.aside[npc.guid] = nil end
    say(obs, string.format("%s: not got to them yet, %.0f yards off: once more", stop.name, npc.distance or 0))
    return true
  end
  if not npc or t.tries >= 3 or t.walk > 160 then
    say(obs, string.format("cannot do %s: %s", stop.name, not npc and "nobody there to talk to" or "no answer"))
    return false
  end
  if npc.distance > 4 then
    t.walk = t.walk + 1
    if not obs.moving then wb.approach(npc.guid, 3) end
    return true
  end
  if obs.moving then wb.stop() return true end
  -- What they showed us at our own hello, not what the client still holds: in every
  -- fresh copy they bear the same guid, and a choice from a menu never opened there is
  -- nothing to the server. (Degdan's five, Shadowfang Keep, 2026-12-27, from the
  -- recordings: asked at 12:55:00 and 16:36:13 from the menu of 10:16, no menu came,
  -- and Ashcrombe never stirred.)
  local d = t.at and wb.dialog and wb.dialog()
  for _, e in ipairs(d and type(t.hello) == "number" and obs.errands or {}) do if e.id == t.hello and e.stage ~= "done" then
    d = nil
    if e.stage == "sent" then return true end   -- still under way: not a second one on top of it
  end end
  if d and d.npc == npc.guid and not d.closed and d.options and #d.options > 0 then
    local pick
    for _, o in ipairs(d.options) do
      if not o.coded and (not pick or (stop.says and string.find(string.lower(o.text or ""), string.lower(stop.says), 1, true))) then pick = o end
    end
    if pick then
      wb.gossip_select(npc.guid, pick.index)
      t.chosen = obs.tick
      say(obs, string.format("said to %s: %s", npc.name or stop.talk, pick.text or pick.index))
      return true
    end
  end
  if t.at and obs.tick - t.at < 12 then return true end
  t.tries, t.at = t.tries + 1, obs.tick
  local _, id = wb.quest_hello(npc.guid)
  t.hello = id
  return true
end

-- Clearing the way, inside or on the last stretch outside. `goal`: where to,
-- when not to the next stop.
-- A boss that walks about: where it has been seen, kept across runs, a point
-- at least fifteen yards from the others, sixteen at most.
local function note_roamers(obs)
  for _, unit in ipairs(obs.units) do
    -- Any we see on the move walks about: where it stands is no sign of a
    -- place filling again (see clear).
    if field.real(unit) and unit.moving then
      if type(memory.run.walked) ~= "table" then memory.run.walked = {} end
      memory.run.walked[unit.guid] = true
    end
    if field.real(unit) then
      for _, stop in ipairs(here.stops) do
        if stop.boss == unit.entry then
          memory.roams = memory.roams or {}
          local list = memory.roams[unit.entry] or {}
          memory.roams[unit.entry] = list
          local new = true
          for _, p in ipairs(list) do if field.gap(p, unit) < 15 then new = false end end
          if new and #list < 16 then list[#list + 1] = { x = unit.x, y = unit.y, z = unit.z } end
        end
      end
    end
  end
end

-- Not at its place: look for it where it spawns and where it has been seen,
-- the nearest place not yet looked at first, four minutes at most. What we
-- meet on the way is fought as usual; the boss itself once it is in sight.
-- Getting nearer to a place: the straight gap or, while moving, the route
-- left, three yards under its best so far. Standing still is no progress,
-- and nor is pacing (dgh in Shadowfang Keep, 2026-12-23 13:40 and 15:49:
-- the body walked between two floors, the route left jumping from 36 to 55
-- yards every three seconds, ten minutes each time; the give-ups counted
-- only ticks standing still).
local function nearer(w, obs, place)
  local gap, left, better = field.gap(obs, place), obs.moving and obs.move_remaining or nil, false
  -- A far place is planned a leg at a time, and each new leg's route left
  -- starts long again, above the best of the leg before (dg4h Wailing
  -- Caverns 2026-12-24 22:58:35: Lord Pythas given up thirty seconds after
  -- Lord Cobrahn fell, the leader 150 yards on by then and still walking).
  -- So new ground counts too: a place more than the fourteen yards of that
  -- pacing from every place passed since the count began. (Until 2026-12-26
  -- it was the distance from where the count began. The way from Lord Cobrahn
  -- to Lord Pythas runs out 160 yards and back underneath itself: no farther,
  -- no nearer, and nine fives of that day gave him up on it, walking.)
  if type(w.best_gap) ~= "number" or type(w.trail) ~= "table" then w.trail = { { x = obs.x, y = obs.y, z = obs.z } } end
  if obs.moving then
    local new = true
    for i = #w.trail, 1, -1 do if field.gap(obs, w.trail[i]) <= 14 then new = false break end end
    if new then w.trail[#w.trail + 1], better = { x = obs.x, y = obs.y, z = obs.z }, true end
  end
  if type(w.best_gap) ~= "number" or gap < w.best_gap - 3 then w.best_gap, better = gap, true end
  if left and (type(w.best_left) ~= "number" or left < w.best_left - 3) then w.best_left, better = left, true end
  return better
end

local function start_seek(obs, stop)
  local s = { stop = memory.stop, points = {}, since = obs.tick, still = 0 }
  -- It stands farther off than obs.units shows: there, and nowhere else. One that is called has no spawn, and no place
  -- where it was seen before. (Tuldan's five, Zul'Farrak, 2026-12-30 11:07:21: the gong rung, "seeking Gahz'rilla: 0
  -- places", "seen in passing, 63 yards off" a second later. So too Vixdan's 03:35, Jixdan's 03:01 and 05:42, Huldan's 06:44.)
  if rawget(wb, "foes") then
    local ok, far = pcall(wb.foes, 150)   -- as far as one seen in passing is looked for, below
    for _, u in ipairs(ok and type(far) == "table" and far or {}) do
      if u.entry == stop.boss and not u.dead and (u.health or 0) > 0 and type(u.x) == "number" and type(u.y) == "number" and
         not (here.exit and field.gap(u, here.exit) < 15) then
        s.points[1], memory.seek = { x = u.x, y = u.y, z = u.z or obs.z }, s
        return say(obs, string.format("seeking %s: it stands at %.0f %.0f, %.0f yards off", stop.name, u.x, u.y, u.distance or field.gap(obs, u)))
      end
    end
  end
  for _, p in ipairs(wb.spawns and wb.spawns(stop.boss, 8) or {}) do s.points[#s.points + 1] = { x = p.x, y = p.y, z = p.z } end
  for _, p in ipairs(memory.roams and memory.roams[stop.boss] or {}) do s.points[#s.points + 1] = { x = p.x, y = p.y, z = p.z } end
  -- A boss with one or two known places may roam out of sight of them (Kresh
  -- swims): six more around each, 35 yards out. One we cannot reach is given
  -- up after ten seconds standing.
  -- Several places all in one spot are one place (dga Gnomeregan 2026-12-24
  -- 14:54-14:56: Viscous Fallout "came into sight", walked off while we
  -- rested, and "seeking: 4 places" ended in seven seconds, all four within
  -- nine yards of where we stood; the boss missed for the run): then a
  -- ring around the first at 35 yards and one at 70.
  -- One that shows itself only when its guards are dead (`hidden_by`): first
  -- to where each of those stands, then to its own place, last. (Tibdan's
  -- five, Stratholme, 2026-12-26 01:51: "no Timmy at any of its places", some
  -- of the guards still alive.)
  local guards = {}
  if type(stop.hidden_by) == "table" then
    for _, p in ipairs(s.points) do p.last = true end
    for _, kind in ipairs(stop.hidden_by) do
      for _, p in ipairs(wb.spawns and wb.spawns(kind, 32) or {}) do
        -- His are those that stand within `hidden_within` of his place, whoever
        -- else is near. (Until 27 December: those nearer to him than to any other
        -- boss. That left out the farthest of them, 68.7 yards from Timmy and 63.4
        -- from Malor, and Tibdan's five waited twice four minutes for nothing.)
        local new = field.gap(p, stop) <= stop.hidden_within
        for _, q in ipairs(guards) do if field.gap(p, q) < 12 then new = false end end
        if new then guards[#guards + 1] = { x = p.x, y = p.y, z = p.z } end
      end
    end
  end
  local bunched = #s.points > 2
  for i = 2, #s.points do if field.gap(s.points[1], s.points[i]) > 20 then bunched = false end end
  if #guards > 0 then
    for _, p in ipairs(guards) do s.points[#s.points + 1] = p end
  elseif #s.points <= 2 or bunched then
    for i = 1, bunched and 1 or #s.points do
      local c = s.points[i]
      for _, out in ipairs(bunched and { 35, 70 } or { 35 }) do
        for k = 0, 5 do
          local a = k * math.pi / 3
          s.points[#s.points + 1] = { x = c.x + out * math.cos(a), y = c.y + out * math.sin(a), z = c.z }
        end
      end
    end
  end
  -- Never a place by the way out: walking there leaves (dgh SFK 21:48:24,
  -- the leader seeking Rethilgore at -235 2093, past the exit at -231 2105).
  if here.exit then
    for i = #s.points, 1, -1 do
      if field.gap(s.points[i], here.exit) < 15 then table.remove(s.points, i) end
    end
  end
  memory.seek = s
  say(obs, string.format("seeking %s: %d places%s", stop.name, #s.points, #guards > 0 and ", its guards' first: it shows itself when they are dead" or ""))
end

-- nil: not seeking. Otherwise what clear() returns.
local function seek(obs, stop)
  local s = memory.seek
  if not s then return nil end
  if s.stop ~= memory.stop or not stop or not stop.boss then memory.seek = nil return nil end
  -- Found and killed, or not found: on to the next stop from where we are.
  local function over(text)
    memory.seek, memory.await = nil, nil
    say(obs, text)
    memory.stop = memory.stop + 1
    return false
  end
  if memory.run.down and memory.run.down[stop.boss] then return over(string.format("stop %d reached: %s", memory.stop, stop.name)) end
  -- A stop's boss that is neither enemy nor friend (Kresh, the Caverns'
  -- turtle, faction 7: both fives stood forty yards from him and said "no
  -- Kresh at any of its places", four runs, 2026-12-25) is found as well,
  -- and struck by the leader within five yards: from then on he is a foe
  -- like any other. Never one of a friendly faction, nor one that cannot be
  -- attacked (flags 0x2, 0x80, 0x100, 0x2000000).
  local function neutral(unit)
    local friendly = rawget(wb, "friendly")
    if unit.hostile or unit.is_player or not friendly or type(unit.faction) ~= "number" then return false end
    local f = unit.unit_flags or 0
    for _, bit in ipairs({ 0x2, 0x80, 0x100, 0x2000000 }) do
      if f % (bit * 2) >= bit then return false end
    end
    return not friendly(unit.faction)
  end
  for _, unit in ipairs(obs.units) do
    if unit.entry == stop.boss and not unit.dead and (unit.hostile or neutral(unit)) then
      if not s.found then s.found = true say(obs, string.format("found %s at %.0f %.0f, %.0f yards off", stop.name, unit.x, unit.y, unit.distance)) end
      set_phase(obs, "walk")
      if not unit.hostile and (unit.distance or 99) <= 5 then
        if type(s.struck) ~= "number" or obs.tick - s.struck >= 8 or obs.tick < s.struck then
          if not s.struck then say(obs, string.format("%s is no enemy until struck: striking first", stop.name)) end
          s.struck = obs.tick
          wb.attack(unit.guid)
        end
        return false
      end
      go(obs, unit, "seek: the boss in sight")
      return false
    end
  end
  if obs.tick - s.since > (stop.hidden_by and not s.waits and 2400 or 960) or obs.tick < s.since then return over(string.format("no %s found in %d minutes, going on", stop.name, stop.hidden_by and not s.waits and 10 or 4)) end
  local best
  local guarded = false
  for _, p in ipairs(s.points) do if not p.done and not p.last then guarded = true end end
  for _, p in ipairs(s.points) do
    if not p.done then
      if near(obs, p, 9) and not (p.last and guarded) then p.done = true
      elseif not best or best.last and not p.last or best.last == p.last and field.gap(obs, p) < field.gap(obs, best) then best = p end
    end
  end
  -- Seen and gone on: it walks a round and comes by again. We wait where we
  -- saw it, four minutes (the 960 ticks above, begun anew, once). Kresh swims
  -- 260 yards of water up and down: seen 59 yards off at 12:17:57, two
  -- crocolisks and a rest later "no Kresh at any of its places" (dg3h,
  -- 2026-12-25 12:19:29), five of seven bosses in a run without a death.
  -- One whose row says it walks a round (`round`) is waited for unseen as
  -- well: his takes three and a half minutes, the places are looked at in
  -- one (dg3h 13:47:01 to 13:48:12; missed so 36 times, killed six).
  if not best and (s.found or stop.round) then
    if not s.waits then
      s.waits, s.since = true, obs.tick
      say(obs, string.format(s.found and "%s was here and has gone on: waiting for it to come by again, four minutes at most" or
                                         "%s walks a round and is not here now: waiting for it to come by, four minutes at most", stop.name))
    end
    memory.waited = obs.tick
    memory.tick_kind, memory.wait_why = "wait busy", stop.name .. " to come by on its round"   -- a wait with its own end, for the standstill alarm
    set_phase(obs, "ready")
    if obs.moving then wb.stop() end
    combat.upkeep(obs)
    return false
  end
  if not best then return over(string.format("no %s at any of its places, going on", stop.name)) end
  if s.toward ~= best then s.toward, s.best_gap, s.best_left, s.still = best, nil, nil, 0 end
  if nearer(s, obs, best) then s.still = 0 else s.still = (s.still or 0) + 1 end
  if s.still > 40 then best.done, s.still = true, 0 return false end   -- no way there
  set_phase(obs, "walk")
  go(obs, best, "seek: where it walks")
  return false
end

-- Casters with no water at all: the names, from what they tell us (or their
-- frames), and ourselves.
local function dry_ones(obs)
  local list = {}
  if camp.dry(obs) then list[#list + 1] = me end
  for _, name in ipairs(expected(obs, true)) do
    local h = memory.heard[name]
    if h and h.dry and not h.dead then list[#list + 1] = name end
  end
  return list
end
-- A mage along, who can make water: one who can Polymorph says so; frames show the class.
local function mage_along(obs)
  for _, h in pairs(memory.heard) do if h.control and obs.time - h.time < 15 then return true end end
  for _, m in ipairs(obs.party) do
    local unit = m.unit and obs.units[m.unit]
    if unit and unit.class == 8 and m.online ~= false then return true end
  end
  return false
end

-- Inside: a caster dry for a minute with no mage along is a reason to go out
-- and buy, not to wait on regeneration (Joel: "Casters should never be
-- without water"). Once a run; the time dry is counted for the summary.
-- Who is not fit to pull (camp.unfit: "a" no ammunition, "b" a worn piece
-- broken), ourselves and those heard here lately: { "ragsyn:a", ... }.
local function unfit_ones(obs)
  local list = {}
  local mine = camp.unfit(obs)
  if mine ~= "-" then list[#list + 1] = me .. ":" .. mine end
  for _, name in ipairs(expected(obs, true)) do
    local h = memory.heard[name]
    if h and type(h.unfit) == "string" and not h.dead and h.map == obs.map and obs.time - (h.time or 0) < 15 then list[#list + 1] = name .. ":" .. h.unfit end
  end
  return list
end

-- Not the moment to ask for a dungeon's door (ask.lua). A global: stranded(),
-- far above, asks it, and this file is near Lua's 200 local names.
function not_fit(obs)
  local ask = include("ask")
  local unfit = ask.unfit(obs, party, me, camp.unfit(obs), camp.start_lacks(obs), function(g) return camp.aura(g, "Resurrection Sickness") end)
  if ask.town(obs, unfit) then return "town" end
  local held, anew = ask.hold(obs, party.instance, unfit, me, say)
  if anew then memory.shop = nil end
  if held and type(memory.shop) ~= "table" then memory.waited = obs.tick end
  return held
end

local function resupply_due(obs)
  -- Not fit to pull: out to mend and buy at once, once a run (Thrall,
  -- 2026-12-24); said with who and what.
  local unfit = unfit_ones(obs)
  -- Where the one way out is the hearthstone there is no walk back: no trip at
  -- a run's start, nor for ammunition or water; noted, and on short. Out only
  -- when we cannot fight on: the tank's gear broken, or that of three of us
  -- (Thrall, 2026-12-26). (Vendan's five, Stratholme, 01:10:35: out by the
  -- stone for two without arrows, warrior and rogue; home on the other
  -- continent nobody sold any, and the run was over before its first pull.)
  local h = here.hearth_out
  local far = type(h) == "table" and type(h.above) == "number" and type(obs.z) == "number" and obs.z > h.above
  local broken, tank = 0, false
  for _, u in ipairs(unfit) do
    local who, what = string.match(u, "^(.-):(.*)$")
    if what and string.find(what, "b", 1, true) then broken, tank = broken + 1, tank or who == party[1] end
  end
  local spent = (tank or broken >= 3) and (memory.run.pulls or 0) > 0
  if far and #unfit > 0 and not spent and not memory.resupply and memory.far_short ~= memory.run.n then
    memory.far_short = memory.run.n
    say(obs, "short: " .. table.concat(unfit, " ") .. " (a: no ammunition, b: a worn piece broken); the only way out is the hearthstone, with no walk back: no trip for it, going on short")
  end
  -- Out to mend, and inside with all of us heard and fit: that is done.
  -- (The same five, given arrows and set down inside again, 01:12:26: "out to
  -- mend and buy, 315 yards", into five packs on the way to the far door.)
  if memory.resupply and type(memory.resupply_why) == "string" and string.find(memory.resupply_why, "out to mend and buy", 1, true) and
     (#unfit == 0 or far and not spent) then
    local all = true
    for _, name in ipairs(party) do
      local o = memory.heard[name]
      if name ~= me and (not o or o.map ~= obs.map or obs.time - (o.time or 0) >= 15) then all = false end
    end
    if all then
      memory.resupply, memory.resupply_why = nil, nil
      say(obs, #unfit == 0 and "all fit again: no more going out to mend and buy" or "short, but able to fight on: no more going out for it")
      return false
    end
  end
  -- Nothing but ammunition lacking, and nobody by this dungeon's door sells any (the last round made there found none): no trip
  -- for it, on short at once. One for a broken piece is made all the same. (Tibdan's five, Scholomance, 29 Dec 2026, 11:08:58 to
  -- 11:19:50: out for ammunition, "nobody sells ammunition by the smith or near us", 914 yards to a smith and back with none.)
  if #unfit > 0 and broken == 0 and not memory.resupply and memory.unsold == party.instance then
    memory.unsold_run = memory.run.n
  elseif #unfit > 0 and (spent or not far) and not memory.resupply and memory.resupplied_unfit ~= memory.run.n and not obs.in_combat then
    memory.resupply, memory.resupplied_unfit, memory.shop = true, memory.run.n, nil
    memory.resupply_why = "out to mend and buy: " .. table.concat(unfit, " ") .. " (a: no ammunition, b: a worn piece broken)"
    say(obs, memory.resupply_why)
    return true
  end
  local dry = dry_ones(obs)
  if #dry == 0 then memory.dry_for = nil return false end
  count("dry_ticks")
  if type(memory.run.dry_by) ~= "table" then memory.run.dry_by = {} end
  for _, who in ipairs(dry) do memory.run.dry_by[who] = (memory.run.dry_by[who] or 0) + 1 end
  if far or memory.resupply or memory.resupplied == memory.run.n or mage_along(obs) or obs.in_combat then return false end
  memory.dry_for = (memory.dry_for or 0) + 1
  if memory.dry_for < 240 then return false end
  memory.resupply, memory.resupplied, memory.shop, memory.dry_for = true, memory.run.n, nil, nil
  memory.resupply_why = "out to buy water"
  say(obs, "out to buy water: " .. table.concat(dry, ", ") .. " dry, no mage along")
  return true
end

-- After a fight with more about: back to the ground last cleared, rest to
-- full (the healer to 80% at least), and twenty seconds with nothing new in
-- sight before the next pull; six minutes at most. True while at it.
-- New is what this run has not seen at a rest before, or what has come within
-- 25 yards since we sat down. The twenty seconds run while we rest, too. (dg3h,
-- Shadowfang Keep, 2026-12-25 22:21 to 00:02: "still ready" 1,873 of 6,061
-- seconds, more than the fights; the same Guardsman and Officer on their
-- rounds "came into sight" at every rest, twenty seconds each time.)
local function settle(obs)
  local st = memory.settle
  if not st then return false end
  -- With one we walk with (a `follow` stop under way) there is no going
  -- back to rest: they walk on (the Disciple's walk, 2026-12-25 08:54:30:
  -- "back 33 yards to 32 250 to rest", "settled after 51 s", and he was gone).
  local walking = here.stops[memory.stop or 0]
  if type(walking) == "table" and walking.follow and type(memory.chore) == "table" and memory.chore.chosen and memory.chore.name == walking.name then
    memory.settle = nil
    return false
  end
  if obs.map ~= here.map or not st.at or obs.tick - st.since > 1440 then
    if st.at and obs.tick - st.since > 1440 then say(obs, "settling: six minutes, going on") end
    memory.settle = nil
    return false
  end
  -- Ground last cleared far off is no place to rest: it was cleared before
  -- a wipe and a walk in from the door (dga Gnomeregan 2026-12-24 05:14:08:
  -- "back 761 yards to -743 615 to rest", the spot of the 05:09 wipe).
  if type(st.at) == "table" and type(st.at.x) == "number" and field.gap(obs, st.at) > 60 then
    say(obs, string.format("settling: the ground last cleared is %.0f yards off; resting here", field.gap(obs, st.at)))
    st.at = { x = obs.x, y = obs.y, z = obs.z }
  end
  if not st.counted then st.counted = true count("settles") end
  -- Waiting, as stalled() reads it: two minutes settled in place were taken
  -- for a stall and the stop given up (dga, run 7, 13:53: Targorr the Dread).
  memory.waited = obs.tick
  set_phase(obs, "ready")
  if not near(obs, st.at, 4) then
    if not st.said then
      st.said = true
      say(obs, string.format("after a fight with more about: back %.0f yards to %.0f %.0f to rest", field.gap(obs, st.at), st.at.x, st.at.y))
    end
    -- Not got to: ten seconds standing short of it, and we rest where we are
    -- (dg4h, Blackfathom's lake, 2026-12-25 17:00:10: a rock in the water
    -- before a place 4.6 yards off, and the leader stood six minutes).
    if obs.moving or type(st.short) ~= "number" or obs.tick < st.short then st.short = obs.tick end
    if obs.tick - st.short >= 40 then
      say(obs, string.format("settling: %.0f yards short of %.0f %.0f and no nearer: resting here", field.gap(obs, st.at), st.at.x, st.at.y))
      st.at, st.short = { x = obs.x, y = obs.y, z = obs.z }, nil
      return true
    end
    go(obs, st.at, "settle")
    return true
  end
  if obs.moving then wb.stop() end
  st.close = st.close or {}
  if type(memory.run.rest_seen) ~= "table" then memory.run.rest_seen = {} end
  local known, new = memory.run.rest_seen, nil
  for _, u in ipairs(obs.units) do
    if field.real(u) and u.distance < 45 and not include("let_go").leave(obs, u) then
      local near_now = u.distance < 25
      if st.looked and (not known[u.guid] or near_now and not st.close[u.guid]) then new = u end
      known[u.guid] = true
      if near_now then st.close[u.guid] = true end
    end
  end
  st.looked = true
  local why = unready(obs, 30, false, true)
  if new or not st.quiet then st.quiet = obs.tick end
  if new then say(obs, string.format("settling: %s came into sight, twenty seconds more", new.name or new.entry)) end
  if why then
    -- A wait like any other, for the standstill alarm and the time budget
    -- (dga Gnomeregan 2026-12-24 14:45-14:48: settled 220 s on a member's
    -- mana, taken for a standstill and the way dropped).
    memory.tick_kind, memory.wait_why = wait_kind(why), why
    if camp.consume(obs, true) then return true end
    combat.upkeep(obs)
    return true
  end
  -- The twenty seconds were never measured, so five parties went without them at
  -- every other rest (2026-12-27, 21 whole runs, 400 rests): from the rest's
  -- beginning to the next fight 59 s with them, 44 without; the fights as long,
  -- the tank and the healer as well off, nobody dead on either side. But two or more
  -- beyond our count came 6 times without them and never with them. So the parties
  -- whose row has `rest_at_once` go without, and the line names what walks in sight.
  if not party.rest_at_once and obs.tick - st.quiet < 80 then return true end
  local walks
  for _, u in ipairs(party.rest_at_once and obs.units or {}) do
    if field.real(u) and (u.moving or field.patrols(u)) and (not walks or u.distance < walks.distance) then walks = u end
  end
  say(obs, string.format("settled after %.0f s: rested, %s%s", (obs.tick - st.since) / 4, party.rest_at_once and "at once" or "nothing new in sight",
                         walks and string.format("; walking in sight: %s, %.0f yards off", walks.name or tostring(walks.entry), walks.distance) or ""))
  memory.settle = nil
  return false
end

-- Which camp chore took the tick, for the no-progress alarm.
local function busy(obs, name, done)
  if done then memory.busy_with, memory.busy_at = name, obs.tick end
  return done
end

-- One of us heard on another map while we are inside: said once a minute
-- after five minutes. Ragsyn stood outside Shadowfang Keep for an hour and a
-- half with no route in, and no line said so (dgh, 2026-12-24 00:14-01:52;
-- Thrall). The member says from its side whether it has a route.
local function outside_note(obs)
  if obs.map ~= here.map or obs.tick % 20 ~= 0 then return end
  if type(memory.out_members) ~= "table" then memory.out_members = {} end
  for name, h in pairs(memory.heard or {}) do
    if type(h) == "table" and h.map and h.map ~= here.map and obs.time - (h.time or 0) < 120 and member(obs, name) then
      local since = memory.out_members[name]
      if type(since) ~= "table" or type(since.at) ~= "number" then since = { at = obs.time, said = 0 } memory.out_members[name] = since end
      if obs.time - since.at >= 300 and obs.time - (since.said or 0) >= 60 then
        since.said = obs.time
        say(obs, string.format("%s has been outside %.0f minutes, on map %d%s", name, (obs.time - since.at) / 60, h.map, h.dead and ", dead" or ""))
      end
    else
      memory.out_members[name] = nil
    end
  end
end

-- A member outside while the leader is inside: once a minute after five
-- minutes, whether it has a route to the door.
local function outside_self(obs)
  local last = memory.outdoor_last
  if type(memory.outdoor_at) ~= "number" or type(last) ~= "number" or obs.time - last > 30 then memory.outdoor_at, memory.outdoor_said = obs.time, 0 end
  memory.outdoor_last = obs.time
  if obs.time - memory.outdoor_at < 300 or obs.time - (memory.outdoor_said or 0) < 60 then return end
  memory.outdoor_said = obs.time
  local d = here.outside.door
  local route, why
  if rawget(wb, "path") then route, why = wb.path(d.x, d.y, d.z) end
  local way = type(route) ~= "table" and ("none" .. (why and (" (" .. tostring(why) .. ")") or ""))
              or route.partial and "none (it ends short)" or string.format("%.0f yards", route.length or 0)
  say(obs, string.format("outside %.0f minutes, the leader inside; route to the door: %s; at %.0f %.0f %.0f",
                         (obs.time - memory.outdoor_at) / 60, way, obs.x, obs.y, obs.z))
end

-- A pull with one that summons in it, or within assisting reach of its
-- first, opens on the summoner from range: it stands off and never comes, so it is shot
-- before its pack is touched (Thrall, 2026-12-24 21:20, after three losses
-- at Gnomeregan's Agents: dga 18:21, dgh 20:36, dga 21:12, the Mobile Alert
-- System 42 yards off each time and alive to the end). Once a summoner a
-- run. Not when another, not of its pack, stands within 18 yards of where
-- we would shoot from: said, and the pull as before.
local OPEN_REACH = 28
local function open_on(obs, pack, others)
  if obs.map ~= here.map or type(memory.run) ~= "table" then return false end
  local d = callers_data()
  if not d then return false end
  if type(memory.run.opened) ~= "table" then memory.run.opened = {} end
  -- Not on a boss: he is not shot down from afar before anything reaches us, the tank goes to him with all of us.
  local s, chief = nil, {}
  for _, stop in ipairs(here.stops or {}) do if stop.boss then chief[stop.boss] = true end end
  for _, list in ipairs({ pack, others or {} }) do
    for _, u in ipairs(list) do
      local c = u.entry and d[u.entry]
      if type(c) == "table" and c.how == "summons" and not chief[u.entry] and not u.dead and not memory.run.opened[u.guid] and type(u.distance) == "number" and
         u.distance <= 60 and (list == pack or field.gap(u, pack[1]) <= field.ASSIST) and (not s or u.distance < s.distance) then
        s = u
      end
    end
  end
  if not s then return false end
  memory.run.opened[s.guid] = true
  local at = { x = obs.x, y = obs.y, z = obs.z }
  if s.distance > OPEN_REACH then
    local f = (s.distance - OPEN_REACH) / s.distance
    at = { x = obs.x + (s.x - obs.x) * f, y = obs.y + (s.y - obs.y) * f, z = obs.z + ((s.z or obs.z) - obs.z) * f }
  end
  -- What is pulled comes anyway; another lot would come too.
  for _, u in ipairs(others or {}) do
    if u.guid ~= s.guid and not u.dead and field.gap(u, s) > field.ASSIST and field.gap(u, at) < 18 then
      say(obs, string.format("%s, %.0f yards off, not opened on from range: %s, not of its pack, stands %.0f yards from where we would shoot",
                             s.name or "?", s.distance, u.name or "?", field.gap(u, at)))
      return false
    end
  end
  memory.opening = { guid = s.guid, tick = obs.tick, at = at }
  say(obs, string.format("opening on %s from range, %.0f yards off: it summons and does not come; shooting from %.0f yards",
                         s.name or "?", s.distance, math.min(s.distance, OPEN_REACH)))
  return true
end

-- The opening under way: to the place, then the shooters' ten seconds. With
-- no fight by then, the pull as before.
local function opening(obs)
  local o = memory.opening
  if o == nil then return false end
  local ok = type(o) == "table" and type(o.guid) == "string" and type(o.tick) == "number" and type(o.at) == "table" and
             type(o.at.x) == "number" and type(o.at.y) == "number" and obs.tick >= o.tick
  local unit = ok and find(obs.units, o.guid)
  if not unit or unit.dead or (type(o.shoot) == "number" and (obs.tick < o.shoot or obs.tick - o.shoot > 40)) then
    if unit and not unit.dead then say(obs, string.format("opening on %s: no fight in ten seconds of shooting; the pull as before", unit.name or "?")) end
    memory.opening, memory.target, memory.plan, memory.anchor = nil, nil, nil, nil
    set_phase(obs, "ready")
    return true
  end
  memory.waited = obs.tick
  if type(o.shoot) ~= "number" then
    if unit.distance > OPEN_REACH + 1 and not near(obs, o.at, 3) and obs.tick - o.tick < 60 then
      set_phase(obs, "walk")
      go(obs, o.at, "to shoot at one that summons")
      return true
    end
    o.shoot = obs.tick
    memory.plan, memory.anchor = "hold", { x = obs.x, y = obs.y, z = obs.z }
    memory.pulling, memory.target, memory.going, memory.changed = unit.guid, unit.guid, nil, true
  end
  if obs.moving then wb.stop() end
  set_phase(obs, "shoot")
  return true
end

-- One of ours who stays far while we wait for them: we go to them. True when
-- it used the tick. Asked wherever the leader waits on "<name> far": on the
-- way, and at the door (dg4h before the Wailing Caverns 2026-12-25 00:44:
-- "at the door, waiting: baxbel far", she 180 yards up the passage, a fifth
-- death alone).
-- `sure`: it is known to fight alone (seek.lua): gone to at once, from the door too.
local function to_far(obs, why, sure)
  local far = string.match(why, "^(%S+) far$")
  if far then
    -- One wait, whoever of ours is the far one this tick: a change of name
    -- does not start the two minutes afresh (the Alliance 61s in the
    -- Ramparts, 2026-12-25 08:25 to 08:30: two of ours on the level above,
    -- 364 yards round, "waiting: oultok far" and "waiting: oulbel far" by
    -- turns, and "going to them" never came; they stood for the leader,
    -- the leader for them, until it asked to be placed). A wait not asked
    -- about for half a minute is over, and the next is a new one.
    local fw = memory.far_wait
    if type(fw) ~= "table" or type(fw.tick) ~= "number" or type(fw.seen) ~= "number" or obs.tick < fw.seen or obs.tick - fw.seen > 120 then
      fw = { name = far, tick = obs.tick }
      memory.far_wait = fw
    elseif fw.name ~= far then
      fw.name, fw.said, fw.zi = far, nil, nil
    end
    if obs.tick - (fw.seen or obs.tick) > 4 then fw.sent = nil end      -- something else in between: our walk may be another's again
    fw.seen = obs.tick
    local m = member(obs, far)
    -- Out of sight they have no height in the frames: the one they last
    -- said themselves, if said in the last fifteen seconds on our map (dg4h
    -- 2026-12-25 00:52: "going to them", the priest 198 yards up the cave
    -- passage and 35 above; asked at our own height, "no path: the
    -- destination is not on walkable ground", and the leader stood).
    local h = type(memory.heard) == "table" and memory.heard[far] or nil
    if m and m.x and type(m.z) ~= "number" and type(h) == "table" and type(h.z) == "number" and h.map == obs.map and
       type(h.time) == "number" and (memory.now or 0) - h.time < 15 then
      local seen = m
      m = setmetatable({ z = h.z }, { __index = seen })
    end
    -- Outside the instance after twenty seconds, not two minutes: there
    -- one of us alone is struck by whatever walks by (dg4h before the
    -- Wailing Caverns 2026-12-25 00:21-00:34: the priest died three times
    -- 47 to 60 yards from a leader who stood "waiting: baxbel far").
    local patience = here and obs.map ~= here.map and 80 or 480
    -- One that comes nearer does not stay: the time it walked to get there is not counted,
    -- till we have set out ourselves. (dg5a, the Slave Pens, 2026-12-26: the
    -- tank back at the entrance 14:04:41, the four on their way, 605 yards and
    -- then 311; two minutes on it went to them alone, and four Bogstroks that
    -- stood between killed it at 14:08:22.)
    if not fw.went and m and m.x then
      if type(fw.least) ~= "table" then fw.least = {} end
      local d, least = field.gap(obs, m), fw.least[far]
      -- Only the time it walked, and not the wait from its start: a second from each new place of its, for the frames tell
      -- whole yards and a walk makes two and a half a second. (Ragbol, the Sunken Temple, 1 January 2027, 16:12:14 to past
      -- 16:19: alone on the gallery, no way to us under three times the distance, so it stood; every forty seconds it tried
      -- again and came two yards nearer, and our two minutes began anew each time.)
      -- Kept for each by name: "far" is the farthest of this tick, and two side by side change places (Uther's reading of PR 2132).
      if type(fw.walk) ~= "table" then fw.walk = {} end
      local w = fw.walk[far]
      if type(w) ~= "table" or type(w.n) ~= "number" or type(w.tick) ~= "number" then w = { n = 0, tick = obs.tick } fw.walk[far] = w end
      if w.x ~= m.x or w.y ~= m.y then w.at = w.x and obs.tick or nil w.x, w.y = m.x, m.y end
      if type(w.at) == "number" and obs.tick >= w.at and obs.tick - w.at < 4 then w.n = w.n + math.max(0, math.min(4, obs.tick - w.tick)) end
      w.tick = obs.tick
      if type(least) ~= "number" or d < least - 1 then
        if least then fw.tick, w.n = math.min(obs.tick, fw.tick + w.n), 0 end
        fw.least[far] = d
      end
    end
    -- Set down at the door before the others, we stay there: they are set
    -- down too, or come (dg5h before the Slave Pens, 2026-12-26 04:27:16:
    -- "ourmir has stayed 4186 yards off for twenty seconds: going to them",
    -- and forty seconds on the leader was through the Underbog's portal).
    local out = here and here.outside
    local far_off = not sure and out and out.map == obs.map and out.meet and near(obs, out.meet, 60) and m and m.x and field.gap(obs, m) > 600
    if far_off and not memory.far_wait.stay then
      memory.far_wait.stay = true
      say(obs, string.format("%s is %.0f yards off and we are at the door: we stay here", far, field.gap(obs, m)))
    end
    if not far_off and (sure or obs.tick - memory.far_wait.tick > patience) and m and m.x and not near(obs, m, 6) then
      local fw = memory.far_wait
      if not party.once and not party.escort and include("lone").stays(obs, here, m, say, function()
        local back = {}
        for i in ipairs(here.stops) do back[i] = true end   -- nobody is gone back for
        memory.run.back, memory.stop, memory.going = back, #here.stops + 1, nil
        if obs.moving then wb.stop() end
      end) then return true end
      if not fw.said then
        fw.said, fw.went = true, true
        count("went_to_far")
        if not sure then say(obs, string.format("%s has stayed %.0f yards off for %s: going to them", far, field.gap(obs, m),
                               patience == 480 and "two minutes" or "twenty seconds")) end
      end
      -- And out of a walk that was for elsewhere. (Ragdan, 1 January 2027, 13:20:16: "our healer ragmir is 250 yards
      -- off: to it first", on a road of 5,600 yards, and on along it for three minutes, away from him.)
      if not obs.moving or not fw.sent then
        -- One out of sight has no height in the frames. Ours first; where
        -- that is no ground (00:32: "cannot go to -740 -2214 53", they at
        -- 16), the height of each place we know within 80 yards of them
        -- in turn: the door, the meeting place, the way out, the stops.
        local heights = { type(m.z) == "number" and m.z or obs.z }
        if type(m.z) ~= "number" and here then
          local known = {}
          if type(here.outside) == "table" then
            if type(here.outside.door) == "table" then known[#known + 1] = here.outside.door end
            if type(here.outside.meet) == "table" then known[#known + 1] = here.outside.meet end
          end
          if type(here.exit) == "table" then known[#known + 1] = here.exit end
          for _, st in ipairs(type(here.stops) == "table" and here.stops or {}) do known[#known + 1] = st end
          for _, k in ipairs(known) do
            if type(k.x) == "number" and type(k.y) == "number" and type(k.z) == "number" and (k.x - m.x) ^ 2 + (k.y - m.y) ^ 2 < 6400 then
              heights[#heights + 1] = k.z
            end
          end
        end
        if type(fw.zi) ~= "number" or fw.zi < 1 or fw.zi > #heights then fw.zi = 1 end
        -- Halted first: a way planned for longer than a moment counts as taken, and its "no path" comes later and unsaid,
        -- with the old walk still going on. Standing, we ask again.
        if obs.moving and not fw.sent then wb.stop() end
        local ok, why = wb.move_to(m.x, m.y, heights[fw.zi])
        if ok then fw.sent = true end      -- refused, the old walk goes on: asked again
        if not ok and why and string.find(why, "no path", 1, true) then fw.zi = fw.zi % #heights + 1 end
      end
      return true
    end
  end
  return false
end

-- The class of one of us that has no spell to raise the dead and could buy it
-- ("v" in what it lacks to begin), or nil. A global, for shopping() below it.
function raiseless(obs)
  local lacks = camp.start_lacks(obs)
  local raised = include("ask").raiser(obs, lacks)      -- one of us does: then only the healer's lack counts
  if not raised and string.find(lacks, "v", 1, true) then return obs.class end
  for _, m in ipairs(obs.party or {}) do
    local h, unit = memory.heard[string.lower(m.name or "")], m.unit and obs.units[m.unit]
    if type(h) == "table" and type(h.start) == "string" and string.find(h.start, "v", 1, true) and type(h.time) == "number" and obs.time - h.time < 15 and
       (not raised or h.role == "healer") and unit and unit.class then return unit.class end
  end
end

-- What lure.lua asks of us (a global: this file is near Lua's 200 local names).
lure_use = {
  say = say, phase = set_phase, go = go, consume = camp.consume, upkeep = combat.upkeep,
  unready = unready,
  hold = function(p) memory.anchor, memory.plan, memory.going = { x = p.x, y = p.y, z = p.z }, "hold", nil end,
  wait = function(obs, why) memory.waited, memory.wet_since = obs.tick, nil if why then memory.wait_why = why end end,
}

local function clear(obs, foes, goal)
  field.track(obs)
  include("turned").track(obs, say) include("risen").track(obs, say)
  include("rounds").track(obs, field.patrols)
  tally(obs)
  outside_note(obs)
  if new_instance(obs) then return end
  if obs.tick % 4 == 0 then note_roamers(obs) end
  include("uncharmed").watch(obs, say)
  local kept, loose
  if memory.fighting and obs.map == here.map then kept, loose = include("hold").keep(obs, foes, include("asleep").dry(healer_mana(obs)), say) end
  if kept then
    memory.quiet, memory.waited = nil, obs.tick
    if loose then return combat.fight(obs, loose) end
    if obs.moving then wb.stop() end
    wb.stop_attack()
    return
  end
  if #foes > 0 then include("let_go").saw(foes) return lead_fight(obs, foes) end
  include("hold").hand_over(obs)
  -- Only the one we put to sleep is left: fought now (asleep.lua).
  if memory.fighting and obs.map == here.map then
    if include("asleep").breather(obs, here.stops[memory.stop], memory.sleeper and include("hold").aura(memory.sleeper), healer_mana(obs), say) then
      memory.quiet, memory.waited = nil, obs.tick
      if obs.moving then wb.stop() end
      wb.stop_attack()
      return
    end
    local last = include("asleep").last(obs, function(guid)
      for _, spell in pairs(CONTROL) do if camp.aura(guid, spell) then return true end end
      return false
    end, healer_mana(obs), say)
    if last then memory.quiet = nil return lead_fight(obs, { last }) end
  end
  -- A curse on one of ours outlives the one who laid it: apart until it is over.
  if obs.map == here.map and include("bane").apart(obs, go, say) then memory.waited = obs.tick return end
  if memory.fighting then
    if type(memory.quiet) ~= "number" then memory.quiet = nil end   -- a table lay here for an hour (2026-12-25 21:36, a name used twice)
    if obs.in_combat and obs.time - (memory.quiet or obs.time) < 4 then
      memory.quiet = memory.quiet or obs.time
      return
    end
    emptied(obs)
    if memory.late_fight then count("late_fights") memory.late_fight = nil end
    memory.short_fight, memory.rest_cut = nil, nil
    say(obs, string.format("fight %d over seconds=%.1f hp=%.2f most=%d%s", memory.run.pulls or 0, obs.time - memory.fighting, obs.health / obs.max_health, memory.run.most or 0,
                           type(memory.fight_gap) == "number" and string.format(" anchor_gap=%.0f", memory.fight_gap) or ""))
    include("events").out("fight_over", obs.time, { fight = memory.run.pulls or 0, seconds = obs.time - memory.fighting, hp = obs.health / math.max(obs.max_health, 1),
                                                    most = memory.run.most or 0, leader_died = false })
    include("hold").told(obs, say, healer_mana(obs))
    include("let_go").over(obs, say)   -- one that swims and will not stay
    memory.fight_gap = nil
    if memory.pull_spot then
      memory.spots = memory.spots or {}
      memory.spots[memory.pull_spot] = math.max(memory.spots[memory.pull_spot] or 0, memory.run.most or 0)
      memory.pull_spot = nil
    end
    local streams = obs.map == here.map and include("one_by_one").over(memory.run.most or 0, function(t) say(obs, t) end)
    memory.run.most = 0
    -- Where we stood is cleared ground; with more about, we go back there to
    -- rest, not on the floor of the pack we killed, where the others walk.
    local at = memory.anchor and { x = memory.anchor.x, y = memory.anchor.y, z = memory.anchor.z }
    local held = obs.map == here.map and not goal and (include("comes").off(obs, here.stops[memory.stop], memory.run, at) or
                                                       include("comes").off(obs, here.stops[memory.stop], memory.run, obs))
    at = held or at
    if at then memory.cleared = at end
    if held then memory.settle = { at = at, since = obs.tick }      -- back to it, whoever is or is not in view
    elseif not streams and obs.map == here.map and field.crowd(obs, 45) - include("let_go").count(obs, 45) >= 3 then
      memory.settle = { at = at or field.back(obs, 22) or { x = obs.x, y = obs.y, z = obs.z }, since = obs.tick }
    end
    memory.fighting, memory.quiet, memory.target, memory.plan, memory.sleeper, memory.big, memory.walk_on = nil, nil, nil, nil, nil, nil, nil
    memory.charmed, memory.charmed_at, memory.charm_kept = nil, nil, nil
    memory.hung_back, memory.waking, memory.expect = nil, nil, nil
    memory.call_marks, memory.call_still, memory.first_join, memory.caller_went, memory.caller_anchor = nil, nil, nil, nil, nil
    memory.sapped = nil
    memory.retreat = nil
    memory.run.last_fight = obs.time
    set_phase(obs, "ready")
  end
  field.crumb(obs)
  local enc_stop = not goal and here.stops[memory.stop]
  if enc_stop and enc_stop.encounter and gauntlet(obs, enc_stop) then return end

  if opening(obs) then return end

  -- On the way to fetch a pack.
  if memory.phase == "pull" then
    local unit = find(obs.units, memory.pulling)
    if not unit or unit.dead or obs.tick - memory.since > 100 then
      if unit and not unit.dead then skip(obs, unit, "not reached in 25 s") end
      return set_phase(obs, "ready")
    end
    local door = behind_door(obs, unit) or include("shut_doors").between(unit)
    if door or obs.moving and obs.move_remaining > unit.distance * 1.8 + 20 then   -- the long way round: not this one
      wb.stop()
      skip(obs, unit, door and "behind a door" or "the long way round")
      memory.skip[unit.guid].door = door and (door.guid or type(door.o) == "table" and door.o.guid or true) or nil
      return set_phase(obs, "ready")
    end
    -- One beside the way there, no part of its pack: that one first
    -- (on_way.lua). Twice for one target; then it is pulled all the same.
    local was = memory.skip and memory.skip[unit.guid]
    local times = type(was) == "table" and tonumber(was.n) or 0
    if times < 2 and obs.map == here.map then
      local first, along = include("on_way").first(obs, unit, field.ASSIST, function(u)
        local s = memory.skip and memory.skip[u.guid]
        return type(s) == "table" and type(s.tick) == "number" and obs.tick >= s.tick and obs.tick - s.tick < (s.long and 2400 or 120) or behind_door(obs, u)
      end)
      if first then
        wb.stop()
        field.reask(first)
        skip(obs, unit, string.format("%s stands beside the way to it, %.0f yards on: that first", first.name or tostring(first.entry), along))
        return set_phase(obs, "ready")
      end
    end
    if obs.map == here.map and include("walked_on").off(obs, unit, memory.since, memory.expect, say) then
      wb.stop()
      memory.waited = obs.tick
      return set_phase(obs, "ready")
    end
    if unit.distance < 6 then return tank.fight(obs, unit) or combat.fight(obs, unit) end
    if obs.map == here.map and include("throw").at(obs, unit, field.ASSIST, say, memory.plan == "far" and type(memory.anchor) == "table" and memory.anchor or nil) then return end
    -- A druid is a bear before the first blow (raid/tank.lua): from where the taunt reaches.
    if obs.map == here.map and unit.distance <= (select(3, include("taunts").ours()) or 0) then tank.ready(obs) end
    if not obs.moving then
      local ok, why = wb.approach(unit.guid, 3)
      if not ok and why and not string.find(why, "planning") then skip(obs, unit, why) return set_phase(obs, "ready") end
    end
    return
  end

  if obs.map == here.map and not goal then resupply_due(obs) end
  if memory.resupply and obs.map == here.map then
    set_phase(obs, "walk")
    return through(obs, here.exit, here.stops[1], type(memory.resupply_why) == "string" and string.match(memory.resupply_why, "^[^:]+") or "out to buy water")
  end
  -- Still short after one supply trip this run, made or refused: on with
  -- the run, said with who lacks what, every eight minutes. Standing is
  -- never the end state (Joel: companions never stop; Thrall, 2026-12-24
  -- 17:10: "a human party with one boss left and a hunter out of arrows
  -- pulls, with the hunter in melee and the pet"; dgh Gnomeregan 17:07,
  -- before Thermaplugg: "not pulling: ragsyn:a ... waiting").
  if obs.map == here.map and not goal and (memory.resupplied_unfit == memory.run.n or memory.unsold_run == memory.run.n) then
    local unfit = unfit_ones(obs)
    if #unfit > 0 and (type(memory.unfit_said) ~= "number" or obs.tick - memory.unfit_said > 1920 or obs.tick < memory.unfit_said) then
      memory.unfit_said = obs.tick
      say(obs, "going on short: " .. table.concat(unfit, " ") .. " (a: no ammunition, b: a worn piece broken); " ..
               (memory.resupplied_unfit == memory.run.n and "one supply trip made or refused this run" or "nobody by the door sells ammunition: no trip for it"))
    end
  end
  -- One of ours dead, and we can raise: before the loot and the rest, as for the members.
  if not party.escort and include("lead_raise").step(obs, swim_to_hidden) then
    memory.waited = obs.tick
    return set_phase(obs, "ready")
  end
  if not memory.camp and (busy(obs, "shield", camp.shield(obs)) or busy(obs, "dress", camp.dress(obs)) or busy(obs, "room", camp.room(obs)) or
     busy(obs, "loot", camp.loot(obs)) or
     field.crowd(obs, 26) == 0 and camp.consume(obs, boss_near(obs))) then memory.waited = obs.tick return set_phase(obs, "ready") end
  form(obs)
  -- Gone back for one boss: when its stop is over, not the stops after it again.
  if type(memory.run.backing) == "number" and memory.stop ~= memory.run.backing and memory.stop ~= include("lever").first(here.stops, memory.run.backing) then
    -- Gone back in passing (below): on from the stop we were at.
    local resume = type(memory.run.resume) == "number" and memory.run.resume >= 1 and memory.run.resume <= #here.stops + 1 and memory.run.resume
    memory.run.backing, memory.run.resume, memory.stop = nil, nil, resume or #here.stops + 1
  end
  -- Our healer shut out for good (whole.lua): out to it, no boss tried or gone back for.
  if type(memory.run) == "table" and memory.run.unhealed == true then
    memory.run.unhealed = "out"
    local back = type(memory.run.back) == "table" and memory.run.back or {}
    for i in ipairs(here.stops) do back[i] = true end
    memory.run.back, memory.run.backing, memory.run.resume = back, nil, nil
    memory.stop, memory.nearing, memory.seek, memory.await, memory.gave_up_at, memory.chore = #here.stops + 1, nil, nil, nil, nil, nil
  end
  local stop = goal or here.stops[memory.stop]
  -- Only what would notice us walking by. Outside, where the dead come back
  -- and we outlevel most of it, that is a little less.
  if obs.map == here.map then include("came_with").seen(obs) end
  local pack, others = field.pack(obs, goal and 23 or 30, skipped(obs), true)
  if pack and stop and include("lure").below(stop, pack[1], obs) then pack = nil end   -- those the tank swims to
  if pack and not stop and include("whole").slips(obs, party, me) then pack = nil end   -- coming out alone
  -- One standing where we killed in two fights before: the place fills again
  -- (Blackrock Depths, 22:50-22:55: Anvilrage Reservists stood again and again
  -- where the last ones fell, three lots fifteen yards apart; a pull grew to 12
  -- and wiped us). We pull nothing there, and leave the stops beyond it.
  -- A stop with a scripted encounter: its own rules, and nothing in its area is pulled.
  local enc = stop and stop.encounter and here.encounters and here.encounters[stop.encounter]
  if pack and enc and enc.area and (pack[1].x - enc.area.x) ^ 2 + (pack[1].y - enc.area.y) ^ 2 < enc.area.r ^ 2 then pack = nil end
  -- Only one standing there counts, not one seen walking about, and not in
  -- the half minute after a boss falls, when his room's walkers come through
  -- (dga, Stockade run 8, 2026-12-23 15:33:50: a Defias Insurgent walked
  -- over Hamhock's floor six seconds after his death, and Bazil Thredd's
  -- stop was given up as lying past a place that fills again).
  local walked = type(memory.run.walked) == "table" and memory.run.walked or {}
  local just_fell = type(memory.run.boss_at) == "number" and obs.time - memory.run.boss_at < 30 and obs.time >= memory.run.boss_at
  -- Nor one out of an egg: each egg breaks once, so the place comes to an end
  -- (Paxdan's five, Upper Spire, 28 December 2026, 20:25:16: whelps in two
  -- fights at 77 -262, and the last three bosses were given up. Of nine such
  -- stops given up in the raiders' logs to that evening seven were for whelps).
  local hatched = pack and here.hatched and here.hatched[pack[1].entry]
  if pack and obs.map == here.map and not goal and not enc and not pack[1].moving and not walked[pack[1].guid] and not just_fell and not hatched then
    local u = pack[1]
    local cell = (memory.run.fell or {})[string.format("%d:%d", math.floor(u.x / 5), math.floor(u.y / 5))]
    local fights = cell and (memory.run.emptied or {})[string.format("%d:%d", math.floor(u.x / 5), math.floor(u.y / 5))] or 0
    if fights >= 2 then
      memory.run.refill = memory.run.refill or {}
      table.insert(memory.run.refill, { x = u.x, y = u.y, v = 2 })
      local at = here.stops[memory.stop]
      say(obs, string.format("refilling: %s stands where we killed in %d fights (%.0f %.0f); not pulling there, going on past stop %d%s",
                             u.name or tostring(u.entry), fights, u.x, u.y, memory.stop, at and (": " .. at.name) or ""))
      memory.stop = memory.stop + 1
      return
    end
  end
  local beyond_refill = stop and not goal and obs.map == here.map and not enc
  for _, c in ipairs(beyond_refill and memory.run.refill or {}) do
    if c.v == 2 and beyond(obs, c, stop) then
      say(obs, string.format("stop %d (%s) lies past a place that fills again; going on", memory.stop, stop.name))
      memory.stop = memory.stop + 1
      return
    end
  end
  if settle(obs) then return end
  -- The rogue on its way to sap somebody is not a straggler.
  if tank.rest(obs) then return end
  local why = memory.phase ~= "sap" and unready(obs, pack and 22 or 30)
  -- No pull without the healer, nor with the sickness on it or on us (whole.lua).
  -- That wait has its own end, ten minutes: a wait for the standstill alarm (dg5h
  -- 2026-12-25 13:33:39: "standing still 3 minutes" while the tank was sick).
  local whole
  if not why and pack and memory.phase ~= "sap" and obs.map == here.map and not party.once then
    why = include("whole").poisoned(obs, say) or include("whole").lacks(obs, party, me, say, here)
    whole = why
  end
  -- The route done, everyone makes for the same exit: one far off is on the
  -- way out too, not to be waited for. Waiting set "ready", which called the
  -- members back, and "leave" sent them off again: dgh after Skum and dga
  -- after VanCleef, 1300-1500-yard walks to the exit and back, ten minutes
  -- of a run (08:14, 06:28-06:38).
  -- One through the door already ("elsewhere") is out, where we all go: dg4a,
  -- the Stockade cleared, "waiting: delzin elsewhere" two yards from the
  -- exit with three outside, 2026-12-25 13:35:55.
  if why and not stop and not party.once and (string.find(why, " far$") or string.find(why, " elsewhere$")) then why = nil end
  include("fetch").met(obs)
  if why then
    memory.tick_kind, memory.wait_why = whole and "wait busy" or wait_kind(why), why
    memory.waited = obs.tick 
    -- Dead, released and on the way back in: met at the entrance (fetch.lua).
    if stop and not party.once and not party.escort and include("fetch").step(obs, here, why, function(p) set_phase(obs, "walk") go(obs, p, "to the entrance, to meet ours") end, say) then return end
    set_phase(obs, "ready")
    -- Not beside the next lot: once a fight we go back the way we came first.
    -- Inside only: outside, on the way in, stepping back undoes the way we came.
    if pack and obs.map == here.map and memory.run.pulls ~= memory.withdrew and pack[1].distance < 28 then
      memory.withdrew = memory.run.pulls
      memory.camp = field.back(obs, 22)
      memory.camp_till = obs.tick + 60
    end
    if memory.camp then
      if obs.tick < memory.camp_till and obs.tick > memory.camp_till - 70 and not near(obs, memory.camp, 3) then return go(obs, memory.camp, "withdraw from the next lot") end
      memory.camp = nil
    end
    -- One who stays far for two minutes may have no way to us (dgh at the
    -- Wailing Caverns, 2026-12-23 10:50-11:50: Ragmir 28 yards off, her
    -- client "cannot get closer", the leader waiting an hour): we go to them.
    if to_far(obs, why) then return end
    if obs.moving then wb.stop() end
    if camp.consume(obs, boss_near(obs)) then return end
    if string.find(why, "out of mana", 1, true) then count("mana_ticks") mana_by(obs) end
    if obs.tick - memory.since > 240 and obs.tick % 120 == 0 then say(obs, "waiting: " .. why) end
    return combat.upkeep(obs)
  end
  memory.camp, memory.far_wait = nil, nil
  -- The pack behind a shut door that any hand opens: that first (open_gate.lua).
  if (pack or memory.open_gate) and obs.map == here.map and not goal and memory.phase ~= "sap" and
     include("open_gate").step(obs, pack and pack[1], function(guid, n) return wb.approach(guid, n) end, go, say) then
    memory.waited = obs.tick
    return
  end
  if door_opened(obs) then return end
  if pack then
    if obs.moving then wb.stop() return end
    local plan, anchor = field.plan(obs, pack, others)
    local patrol = field.patrol_near(pack, others, anchor, obs.level)
    -- One that walks a beat standing among others that do not: a patrol
    -- passing through a pack makes one pack of two, and is waited out the
    -- same forty seconds at most, then pulled as it stands. (The Alliance
    -- 61s' count, 2026-12-25 11:10:47: "big pull: 7 (pack 6, 1 near it)",
    -- Watchkeeper Gargolmar and his two Watchers on their beat among three
    -- of the next pack; all five dead by 11:11:31.)
    local through
    if not patrol and #pack >= 4 then
      local walkers, standers = 0, 0
      for _, u in ipairs(pack) do if field.patrols(u) then walkers, through = walkers + 1, through or u else standers = standers + 1 end end
      if walkers == 0 or standers == 0 then through = nil end
    end
    patrol = patrol or through
    -- The patrol by itself first, on the far leg of its beat, as a player
    -- would (Thrall, 2026-12-25 11:26): with a wait for it begun, the
    -- moment those that walk the beat are all more than twenty yards from
    -- everything that stands, and the nearest of them within 38 yards of
    -- us, they are the pack and the rest waits its turn. Until then one of
    -- them within 45 yards of the pack is waited on like one beside it.
    local lurks = false
    -- One whose round brings it back here, out of sight of the rule above:
    -- waited for, and by the rule below taken by itself when it comes near.
    local asked = pack[1]
    local function bars(kind) return include("one_wait").bars(obs, asked, kind, party.one_wait_trial, say) end
    local round = not patrol and include("rounds").wait(obs, pack, say, function() return bars("round") end)
    if patrol or round or (memory.patrol_wait or 0) > 0 then
      local first, standers = nil, {}
      for _, list in ipairs({ pack, others }) do
        for _, u in ipairs(list) do
          if field.patrols(u) then
            if not first or u.distance < first.distance then first = u end
          else
            standers[#standers + 1] = u
          end
        end
      end
      if first and #standers > 0 then
        local group, rest, apart = {}, {}, first.distance <= 38 and not skipped(obs)(first)   -- (one left alone is not taken up again by this)
        for _, list in ipairs({ pack, others }) do
          for _, u in ipairs(list) do
            if field.patrols(u) and field.gap(u, first) <= 12 then
              if u.guid == first.guid then table.insert(group, 1, u) else group[#group + 1] = u end
              for _, st in ipairs(standers) do if field.gap(u, st) <= 20 then apart = false end end
            else
              rest[#rest + 1] = u
            end
          end
        end
        if apart then
          if memory.patrol_first ~= first.guid then
            memory.patrol_first = first.guid
            say(obs, string.format("the patrol first: %s and %d with it, %.0f yards off and over twenty from all that stands", first.name or tostring(first.entry),
                                   #group - 1, first.distance))
          end
          pack, others = group, rest
          plan, anchor = field.plan(obs, pack, others)
          patrol, through, round = nil, nil, false
        elseif field.gap(first, pack[1]) < 45 and #pack + #group >= 4 then
          patrol, lurks = patrol or first, true
        end
        -- Fewer than four in all, the pack and those on the beat: the old
        -- forty seconds and no more (the Alliance 23s, 2026-12-25 11:53:54:
        -- "waiting: Defias Digger still stands with the pack of 1 … two
        -- minutes in all at most", for a pull of two).
        if #pack + #group < 4 and (memory.patrol_wait or 0) >= 160 then patrol, through, lurks = nil, nil, false end
      end
    end
    -- Nor a wait for one of those that come for ever: the next is on its way (one_by_one.lua).
    if include("one_by_one").is(patrol) then patrol, through, lurks = nil, nil, false end
    if round and include("one_by_one").is(pack[1]) then round = false end
    if (patrol or round) and include("one_wait").over(obs) then patrol, through, round, lurks = nil, nil, false, false end
    if patrol and bars("near") then patrol, through, lurks = nil, nil, false end
    if round and not patrol then
      memory.waited = obs.tick
      set_phase(obs, "ready")
      return
    end
    if patrol and (memory.patrol_wait or 0) < 160 then
      memory.patrol_wait = (memory.patrol_wait or 0) + 1
      memory.waited = obs.tick 
      if memory.patrol_wait == 40 then
        say(obs, through and string.format("waiting: %s walks its beat through a pack of %d, forty seconds at most", through.name or tostring(through.entry), #pack)
                 or "waiting: a patrol near " .. (pack[1].name or pack[1].entry))
      end
      set_phase(obs, "ready")
      return
    end
    -- The forty seconds over and it still stands among them, or within
    -- their call: pulled the moment they are apart, two minutes in all at
    -- most, then as it stands. (The Alliance 61s, 2026-12-25 11:20:16
    -- "waiting: a patrol near Bonechewer Ravener", 11:20:38 "big pull: 9
    -- (pack 6, 3 near it)": the forty seconds ended at a moment the
    -- Watchkeeper's beat had him in the pack; the tank dead in 14 s.)
    if patrol and (memory.patrol_wait or 0) < 480 then
      local close = through ~= nil or lurks
      if not close then
        for _, u in ipairs(pack) do if field.gap(u, patrol) < field.ASSIST then close = true end end
      end
      if close then
        memory.patrol_wait = (memory.patrol_wait or 0) + 1
        memory.waited = obs.tick
        if memory.patrol_wait == 161 then
          say(obs, string.format("waiting: %s still stands with the pack of %d: pulled the moment they are apart, two minutes in all at most",
                                 patrol.name or tostring(patrol.entry), #pack))
        end
        set_phase(obs, "ready")
        return
      end
    end
    if patrol and (memory.patrol_wait or 0) >= 160 then include("one_wait").spent(obs) end
    memory.patrol_wait = 0
    -- A pull that may bring four or more is the whole lot: rested to the
    -- full first, and fought well back on ground already cleared.
    local expect, own, near_by, seen, rise = field.expect(obs, pack, others)
    local joined = late_here(obs, pack[1])
    -- One of those that come one by one, alone: no big pull for what came here before.
    local met = obs.map == here.map and include("one_by_one").ground(obs, pack, others, near_by, field.to_spare)
    if met then expect, joined, plan, anchor = 1, false, "hold", met end
    -- A boss in the pull, or beside it: the same as a pull of four (healer and
    -- casters full, the sheep and the sap) - Kam Deepfury with his cell,
    -- Rethilgore with three (2026-12-23).
    local boss_in = false
    for _, list in ipairs({ pack, others }) do
      for _, unit in ipairs(list) do
        for _, stop in ipairs(here.stops) do
          if stop.boss == unit.entry and not (memory.run.down and memory.run.down[stop.boss]) and
             (list == pack or field.gap(unit, pack[1]) <= field.ASSIST) then boss_in = true end
        end
      end
    end
    memory.big = nil
    if expect >= 4 or joined or (boss_in and expect >= 2) then
      -- The rogue gone to sap is not waited for: the wait would call it back.
      local why = not (type(memory.sap) == "table" and not memory.sap.done) and unready(obs, 30, false, true)
      if why then
        memory.tick_kind, memory.wait_why = "big " .. wait_kind(why), why
        memory.big_wait = (memory.big_wait or 0) + 1
        if string.find(why, "out of mana", 1, true) then count("mana_ticks") mana_by(obs) end
        memory.waited = obs.tick 
        if memory.big_wait == 1 then say(obs, string.format("waiting before a pull of %d: %s", expect, why)) end
        if memory.big_wait < 480 then
          set_phase(obs, "ready")
          if camp.consume(obs, true) then return end
          return combat.upkeep(obs)
        end
      end
      if include("haul").await(obs, expect, pack[1].guid, camp.known, say, boss_in) then
        memory.tick_kind, memory.wait_why, memory.waited = "wait busy", "what the tank keeps for the worst", obs.tick   -- a wait with its own end
        set_phase(obs, "ready")
        if camp.consume(obs, true) then return end
        return combat.upkeep(obs)
      end
      -- Back on ground already cleared, round a corner where there is one:
      -- what comes must come round it, close, and the mage's sheep goes on
      -- the second that arrives, not after the third and fourth.
      local corner = obs.map == here.map and field.corner(obs, 12, 35, nil, others)
      -- With no corner: ground 25 to 60 yards back with none of the others
      -- in reach of it, where the trail has such; else 25 back as before.
      -- (The Alliance 61s at Watchkeeper Gargolmar, 2026-12-25 09:59:28 to
      -- 10:00:48: he walks his round among standing packs; the plan's own
      -- clear ground was put aside here for a fixed 25 yards back, -1183
      -- 1465, and seven more joined from 23 to 53 yards east of it; a wipe.)
      local far = corner or (obs.map == here.map and (field.clear_back(obs, others, field.REACH, 25, 60) or field.back_quiet(obs, others, 25)))
      if far then plan, anchor = "far", far end
      memory.big = true
      -- The sheep is chosen before the pull and cast as it comes into reach:
      -- three came at once at Kam's block (12:18) and the sheep went on the
      -- third, after the tank was netted.
      local sapping = type(memory.sap) == "table" and not memory.sap.done
      local mark = not sapping and mark_sleeper(obs, pack, others)
      if mark and mark.guid ~= memory.sleeper then
        memory.sleeper, memory.slept_at, memory.changed = mark.guid, obs.tick, true
        count("sleepers")
        say(obs, string.format("to sleep on the pull: %s, %.0f yards off", mark.name or mark.entry, mark.distance))
      end
      if memory.big_said ~= pack[1].guid then
        memory.big_said = pack[1].guid
        include("events").out("big_pull", obs.time, { expected = expect })
        say(obs, string.format("big pull: %d (pack %d, %d near it, %d seen here before%s), plan=%s%s", expect, own, near_by, seen,
                               joined and ", late joiners here before" or "", plan,
                               (corner and " round a corner" or "") .. (rise > 0 and string.format(", %d of it to rise or be called", rise) or "")))
        -- Who else stands in view, and where: what joins such a pull is told
        -- by the "joined" lines only once it runs. (dg5h, the Slave Pens,
        -- 2026-12-26 05:52:35: a Slavehandler and his three, a lot of their
        -- own, in the fight from its first half second; all five dead, and
        -- the log cannot say where they had stood.)
        if #others > 0 then
          local list = {}
          for _, u in ipairs(others) do list[#list + 1] = string.format("%s %.0f %.0f (%.0f)", u.name or tostring(u.entry), u.x, u.y, u.distance) end
          say(obs, string.format("others in view as we pull from %.0f %.0f to %.0f %.0f: %s", obs.x, obs.y, anchor and anchor.x or obs.x, anchor and anchor.y or obs.y,
                                 table.concat(list, ", ")))
        end
      end
    end
    memory.big_wait = nil
    -- Those that stand and shoot do not come to us: round a corner (los.lua).
    local hidden = not met and obs.map == here.map and include("los").pull(obs, pack, others, say)
    if hidden then plan, anchor = "far", hidden end
    local ground = obs.map == here.map and include("round_of_ale").ground(obs, { pack[1] }, here.stops, memory.run)
    if ground then plan, anchor = "far", ground end
    memory.expect = expect   -- before the ways that open a fight without coming by here again
    if open_on(obs, pack, others) then return end
    if sap(obs, pack, others) then return end
    memory.pull_spot = field.spot(obs.map, pack[1])
    memory.plan, memory.anchor, memory.pulling, memory.target = plan, anchor, pack[1].guid, pack[1].guid
    memory.going = nil
    set_phase(obs, "pull")
    return
  end
  if not goal and stop and stop.behind and obs.map == here.map and include("round_of_ale").left(obs, stop, memory.run) then
    say(obs, string.format("%s left in peace: the door he is fought behind was not seen open", stop.name or tostring(stop.boss)))
    memory.stop, memory.nearing, memory.seek, memory.await, memory.chore = memory.stop + 1, nil, nil, nil, nil
    return
  end
  if not goal and stop and stop.boss and obs.map == here.map then
    local first = include("came_with").next(obs, stop.boss, say)
    if first == "wait" then memory.waited = obs.tick return end
    if first then set_phase(obs, "walk") return go(obs, first, "to one who came with the boss") end
  end
  if not goal and stop and stop.rouse and not stop.boss and obs.map == here.map and near(obs, stop, 9) then memory.run.roused_at = memory.stop end
  if not goal and stop and stop.rouse and not stop.boss and obs.map == here.map and memory.run.roused_at == memory.stop then
    local first = include("rouse").left(obs, stop, say)
    if first then set_phase(obs, "walk") return go(obs, first, "to one that lets us by, and must fall") end
  end
  if not goal and stop and stop.click and obs.map == here.map then
    local first = include("lever").left(obs, stop, say)
    if first == "wait" then memory.waited = obs.tick return end
    if first then set_phase(obs, "walk") return go(obs, first, "to one the lever called") end
  end
  if not goal and stop and obs.map == here.map and memory.run and memory.run.left then
    local j, door = include("shut_doors").owed(here.stops, memory.stop, memory.run.left)
    if j then
      say(obs, string.format("%s is shut, and %s opens it: back to that (stop %d)", door, here.stops[j].name or "a stop we left", j))
      memory.stop, memory.nearing, memory.chore, memory.gave_up_at, memory.door = j, nil, nil, nil, nil
      if obs.moving then wb.stop() end
      return
    end
  end
  if not goal and stop and doors(obs) then return end
  -- A boss of an earlier stop, not found at its places, seen alive as we
  -- pass (Kresh swims the Caverns' water: dg4a 2026-12-25 05:24, "no Kresh
  -- at any of its places, going on", and the pass back from the upper level
  -- has no way to him; Thrall: a search by sight along his water, 150
  -- yards, as the party passes). Back for it now, once a boss a run, then
  -- on from the stop we were at.
  if not goal and stop and type(memory.stop) == "number" and memory.stop > 1 and memory.run.backing == nil and obs.tick % 8 == 0 then
    local passed = type(memory.run.passed) == "table" and memory.run.passed or {}
    memory.run.passed = passed
    local owed
    for i = 1, math.min(memory.stop - 1, #here.stops) do
      local s = here.stops[i]
      if s.boss and not (memory.run.down and memory.run.down[s.boss]) and not passed[i] and not include("round_of_ale").left(obs, s, memory.run) then
        owed = owed or {}
        owed[s.boss] = i
      end
    end
    if owed then
      local seen
      local function look(list)
        for _, u in ipairs(type(list) == "table" and list or {}) do
          if type(u) == "table" and owed[u.entry] and not u.dead and (u.health or 0) > 0 and type(u.distance) == "number" and u.distance <= 150 and
             (not seen or u.distance < seen.distance) then seen = u end
        end
      end
      look(obs.units)
      if not seen and rawget(wb, "foes") then
        local ok, far = pcall(wb.foes, 150)
        if ok then look(far) end
      end
      if seen then
        local i = owed[seen.entry]
        passed[i] = true
        memory.run.backing, memory.run.resume = i, memory.stop
        local first = include("lever").first(here.stops, i)
        if here.stops[first].brings == seen.entry then first = i end   -- called already: while he stands there it cannot be pressed
        memory.stop, memory.nearing, memory.await, memory.gave_up_at = first, nil, nil, nil
        if first ~= i then memory.chore = nil end
        -- Sought at once, where it was seen: not at its stop's places again.
        memory.seek = first == i and { stop = i, since = obs.tick, found = true, points = { { x = seen.x, y = seen.y, z = seen.z or obs.z } } } or nil
        say(obs, string.format("%s seen in passing, %.0f yards off at %.0f %.0f: back for it now (stop %d), then on",
                               here.stops[i].name or "?", seen.distance, seen.x or 0, seen.y or 0, i))
        return
      end
    end
  end
  -- One that sneaks close by our way: there first (sneaks.lua).
  if not goal and stop and not party.once and not party.escort and
     include("sneaks").step(obs, here, function(p) set_phase(obs, "walk") go(obs, p, "to where one may sneak") end, say) then return end
  if not stop and party.once then   -- a player's own copy: the run ends here
    if not memory.run.done then
      finish_run(obs)
      memory.run.done = true
    end
    memory.waited = obs.tick
    set_phase(obs, "ready")
    return combat.upkeep(obs)
  end
  if not stop then
    -- A boss given up or not found on the way is gone back for once, from
    -- where the run ends, before we leave (dg4h Wailing Caverns 2026-12-24:
    -- Lord Pythas given up and Kresh not found, the run ended 3 of 5 without
    -- a death; dg4a never met Kresh, 4 of 5).
    local back = type(memory.run.back) == "table" and memory.run.back or {}
    memory.run.back = back
    for i, s in ipairs(here.stops) do
      if s.boss and not (memory.run.down and memory.run.down[s.boss]) and not back[i] and not include("round_of_ale").left(obs, s, memory.run) then
        back[i], memory.run.backing = true, i
        memory.stop, memory.nearing, memory.seek, memory.await, memory.gave_up_at = include("lever").first(here.stops, i), nil, nil, nil, nil
        if memory.stop ~= i then memory.chore = nil end
        say(obs, string.format("back for %s (stop %d of %d): not down, once more before we leave", s.name or "?", i, #here.stops))
        return
      end
    end
    if include("boss_body").open(obs, memory.now) then   -- one of us is on the way to open the last one
      memory.run.taken_at = obs.time
      if not memory.run.opening then
        memory.run.opening = true
        say(obs, "one of us is opening the last body: out after that")
      end
      memory.waited = obs.tick
      set_phase(obs, "ready")
      if camp.loot(obs) then return end
      if obs.moving then memory.going = nil wb.stop() end   -- on our way out already: that ends
      return combat.upkeep(obs)
    end
    if include("ponder").open(obs) then   -- what the last one left is still rolled for
      memory.run.taken_at = obs.time
      if not memory.run.rolling then
        memory.run.rolling = true
        say(obs, "the last loot is still rolled for: out once it is won")
      end
      memory.waited = obs.tick
      set_phase(obs, "ready")
      return combat.upkeep(obs)
    end
    if include("ponder").stay(obs, memory.run) then   -- a last look round, for the film's end
      if not memory.run.staying then
        memory.run.staying = true
        say(obs, "the last one is down and his loot taken: we stay half a minute, then out")
      end
      memory.waited = obs.tick
      set_phase(obs, "ready")
      if obs.moving then memory.going = nil wb.stop() end
      return combat.upkeep(obs)
    end
    set_phase(obs, "leave")
    memory.run.leaving = true
    -- Home by the stone, all five (home_after.lua). Not where the row has us leave so
    -- anyway, nor with a second visit to this copy still to do, nor five met by chance.
    if party and not party.single and not party.escort and not (type(here.hearth_out) == "table" and here.hearth_out.above) and
       not here.keep_copy and not include("home_after").second(data.instances, party.instance) and
       include("home_after").step(obs, { party = party, me = me, raid = party.raid, run = memory.run.n or 0, now = memory.now or 0, say = say, tell_all = tell_all,
         stone = stone_home, holdings = camp.holdings, over = function() memory.home_by = nil end,
         back = function(h) return h.map == here.outside.map and field.gap(h, here.outside.meet) <= door_walk(here) end,
         begin = function(o) memory.home_by = { since = o.tick, map = o.map, x = o.x, y = o.y, n = 0 } end }) then
      memory.waited = obs.tick
      return
    end
    return through(obs, here.exit, here.stops[1], "out: no stops left")
  end
  if not goal and stop.talk and (near(obs, stop, 20) or stop.follow and type(memory.chore) == "table" and memory.chore.name == stop.name and
                                 memory.chore.chosen) then
    if talk(obs, stop) then return end
    memory.stop, memory.chore = memory.stop + 1, nil
    return
  end
  if not goal and stop.ale and (near(obs, stop, 20) or include("round_of_ale").begun(stop)) then
    if include("round_of_ale").step(obs, stop, { say = say, go = go, phase = set_phase, holdings = camp.holdings }) then return end
    memory.stop, memory.chore = memory.stop + 1, nil
    return
  end
  if not goal and stop.challenge and near(obs, stop, 20) then
    if include("challenge").step(obs, stop, memory.run, { say = say, go = go, phase = set_phase, unready = unready, consume = camp.consume, upkeep = combat.upkeep,
         busy = function(why) memory.tick_kind, memory.wait_why = "wait busy", why end }) then return end   -- a wait with its own end, for the standstill alarm
    memory.stop, memory.chore = memory.stop + 1, nil
    return
  end
  if not goal and stop.lure and near(obs, stop, 20) then
    if include("lure").step(obs, here, memory.stop, lure_use) then return end
    memory.stop, memory.chore = memory.stop + 1, nil
    return
  end
  if not goal and here.pieces and obs.map == here.map then
    local held = {}
    for _, item in ipairs(camp.holdings(obs)) do held[item.entry] = item end
    if include("pieces").make(obs, here, held, say) then return end
    if stop.unless and held[stop.unless] then   -- what it is for is in our bags already
      say(obs, "not needed: " .. stop.name)
      memory.stop, memory.chore = memory.stop + 1, nil
      return
    end
    -- A piece may still lie in the body behind us or on the table.
    if stop.with and not held[stop.with] and near(obs, stop, 20) and
       (include("boss_body").open(obs, memory.now) or include("ponder").open(obs) or type(memory.rolls) == "table" and #memory.rolls > 0) then
      memory.waited = obs.tick
      set_phase(obs, "ready")
      if camp.loot(obs) then return end
      return combat.upkeep(obs)
    end
    -- Full bags take nothing out of a chest: something that may go, goes (room.lua).
    if stop.take and obs.free_slots == 0 and not held[stop.take] and near(obs, stop, 20) and rawget(wb, "destroy") then
      local out = include("room").old(obs, camp.holdings(obs), camp.drink, camp.run_drinks or 40, math.huge)
      if out then
        if obs.tick % 4 == 0 then
          say(obs, string.format("%d %s thrown away for %s", out.count or 1, out.name or tostring(out.entry), stop.name))
          wb.destroy(out.guid)
        end
        return
      end
    end
  end
  if not goal and (stop.take or stop.use or stop.click or stop.chest) and near(obs, stop, 20) then
    if chore(obs, stop) then return end
    memory.stop, memory.chore = memory.stop + 1, nil
    return
  end
  -- A stop with a jump (instances.lua, jump = the landing): a gap or ledge a
  -- player jumps and the walking map has no link for (wb.jump). We walk to
  -- the stop, jump, and wait at the landing for the others, each of whom
  -- jumps after us (follow()); two minutes at most. Five refusals and the
  -- stop is given up, said with the reason.
  if not goal and type(stop.jump) == "table" and type(stop.jump.x) == "number" then
    local to = stop.jump
    local j = memory.jumping
    if type(j) ~= "table" or j.stop ~= memory.stop or type(j.no) ~= "number" then j = { stop = memory.stop, no = 0 } memory.jumping = j end
    if near(obs, to, 4) then
      if type(j.landed) ~= "number" or obs.tick < j.landed then
        j.landed = obs.tick
        memory.jump_again = nil
        say(obs, string.format("jumped at %s: landed at %.0f %.0f %.0f; waiting for the others", stop.name or "the jump", obs.x, obs.y, obs.z))
      end
      local behind
      for _, m in ipairs(obs.party or {}) do
        if not m.dead and m.online ~= false and (m.distance or 99) > 8 then behind = m.name or "?" end
      end
      if behind and obs.tick - j.landed < 480 then
        memory.waited = obs.tick
        if obs.moving then wb.stop() end
        set_phase(obs, "ready")
        return combat.upkeep(obs)
      end
      say(obs, string.format("stop %d reached: %s%s", memory.stop, stop.name or "the jump", behind and ("; not over in two minutes: " .. behind) or "; all over"))
      memory.stop, memory.jumping = memory.stop + 1, nil
      return
    end
    if not near(obs, stop, 2) then
      set_phase(obs, "walk")
      local w = memory.nearing
      if type(w) ~= "table" or w.stop ~= memory.stop or type(w.still) ~= "number" then w = { stop = memory.stop, still = 0 } memory.nearing = w end
      -- After a fight or a rest between, afresh, as on the way to any stop. (The
      -- Underbog, dg5h, 2026-12-26 21:06:26: the leap given up "no nearer than
      -- 123 yards", counted over ten minutes of fights and rests; a round of five
      -- minutes before it was tried again.)
      if type(w.last) == "number" and (obs.tick - w.last > 8 or obs.tick < w.last) then w.still, w.best_gap, w.best_left, w.trail = 0, nil, nil, nil end
      w.last = obs.tick
      if nearer(w, obs, stop) then w.still = 0 else w.still = w.still + 1 end
      if w.still <= 120 then return go(obs, stop, "to the jump") end
      j.no = 5
      j.why = string.format("no nearer to its take-off than %.0f yards", field.gap(obs, stop))
    elseif not wb.jump then
      j.no, j.why = 5, "this build has no wb.jump"
    elseif j.no < 5 then
      memory.waited = obs.tick
      -- The walk ends on the take-off itself, not two yards short: there the
      -- ledge is in the way (the Slave Pens' bridge, 2026-12-26 06:27:37 and
      -- 06:27:59: both parties refused, "Coilfang_Draenei.wmo is in the way",
      -- the leader seven tenths of a yard from it).
      if obs.moving then return end
      if type(j.tick) == "number" and obs.tick >= j.tick and obs.tick - j.tick < 16 then return end
      if not include("over_jump").safe(obs, to) then
        if not j.weak then
          j.weak = true
          say(obs, string.format("the fall at %s costs %.0f%% of full health, we have %.0f%%: healed first", stop.name or "the jump",
                                 100 * include("over_jump").fall(obs, to), 100 * obs.health / math.max(1, obs.max_health)))
        end
        set_phase(obs, "ready")
        return combat.upkeep(obs)
      end
      j.tick = obs.tick
      local ok, why = include("over_jump").leap(obs, to)
      if not ok then
        j.no, j.why = j.no + 1, tostring(why)
        if field.gap(obs, stop) > 0 then wb.move_to(stop.x, stop.y, stop.z) end   -- onto it, then again
      end
      return
    end
    say(obs, string.format("no jump at %s (%s): going on without it", stop.name or "the jump", tostring(j.why)))
    memory.stop, memory.jumping = memory.stop + 1, nil
    return
  end
  if not goal then
    local sought = seek(obs, stop)
    if sought ~= nil then return sought end
  end
  if not goal and near(obs, stop, 9) then
    -- Its boss walks about: twenty seconds for it to come to us, rested and
    -- on ground we know; then it is sought along its way.
    -- One who comes to us after his waves (`comes`): held here for him instead.
    if stop.comes and include("comes").hold(obs, stop, memory.run, say) then
      memory.waited = obs.tick
      if obs.moving then wb.stop() end
      set_phase(obs, "ready")
      return combat.upkeep(obs)
    end
    if stop.boss and not (memory.run.down and memory.run.down[stop.boss]) and (memory.await or 0) < 80 then
      memory.await = (memory.await or 0) + 1
      memory.waited = obs.tick 
      if memory.await == 1 then say(obs, "waiting: no " .. stop.name) end
      if obs.moving then wb.stop() end
      set_phase(obs, "ready")
      return combat.upkeep(obs)
    end
    memory.await = nil
    if stop.boss and not (memory.run.down and memory.run.down[stop.boss]) then return start_seek(obs, stop) end
    say(obs, string.format("stop %d reached: %s; %.1f minutes waited for mana, %.1f with a caster dry, so far", memory.stop, stop.name,
                           (memory.run.mana_ticks or 0) / 240, (memory.run.dry_ticks or 0) / 240))
    memory.stop = memory.stop + 1
    return
  end
  -- Thirty seconds on the walk getting no nearer, standing or pacing: the
  -- way there is not known to us (the planner stops short of it, or flips
  -- between two floors). Said, and the stop given up, rather than standing
  -- or pacing there for good. Only ticks spent here count. A kept entry of
  -- another shape starts again.
  -- Stepping back after being stuck: ten seconds to a place behind us, then the way is planned afresh.
  local u = memory.unstick
  if type(u) == "table" then
    if type(u.to) == "table" and type(u.tick) == "number" and obs.tick >= u.tick and obs.tick - u.tick < (u.shore and 240 or 40) and not near(obs, u.to, u.shore and 2 or 3) then
      set_phase(obs, "walk")
      return go(obs, u.to, u.shore and "to the other water" or "unstick")
    end
    -- At the other water: a way by it is looked for at once.
    if u.shore and type(u.to) == "table" and near(obs, u.to, 4) then
      if obs.moving then wb.stop() end
      memory.nearing = { stop = memory.stop, still = 0, shore = true }
    end
    memory.unstick = nil
  end
  local w = memory.nearing
  if type(w) ~= "table" or w.stop ~= memory.stop or type(w.still) ~= "number" then w = { stop = memory.stop, still = 0 } memory.nearing = w end
  -- Thirty seconds of walking, one after another: a fight or a rest between
  -- starts the count and the best gap afresh from where we stand (dga
  -- Gnomeregan 2026-12-24 02:22:22: Thermaplugg given up one second after
  -- 73 s of rest, the count gathered over 28 minutes of fights since stop 3,
  -- the best gap from before them).
  if type(w.last) == "number" and (obs.tick - w.last > 8 or obs.tick < w.last) then
    w.still, w.best_gap, w.best_left = 0, nil, nil
  end
  w.last = obs.tick
  if nearer(w, obs, stop) then w.still = 0 else w.still = w.still + 1 end
  if w.shore then w.still, w.shore = 121, nil end
  -- A stop across water, on ground the way on foot does not reach (Lady
  -- Sarevess on her shore across the lake: dgh BFD 2026-12-24 04:01, 07:14 and
  -- 08:09, "no nearer ... 147 yards", the leader standing at the edge and sent
  -- back to the ground by the water rule): the deep water nearest the stop
  -- on the straight line to it, swum to, then the rest on foot. Twice a stop.
  -- Standing in deep water: after ten seconds, for at fifteen the water rule
  -- takes us back to the ground and the count begins anew, for ever (dg4h,
  -- Blackfathom, 2026-12-25 17:06:32-17:10: "out of the water", "walk to
  -- stop 2", eight times and no way by water looked for).
  if w.still > (type(memory.wet_since) == "number" and 40 or 120) and not goal and wb.jump then
    -- A jump on the way that we are on the wrong side of again, after a
    -- death: that jump once more. Once until we have landed.
    local again, wait
    if type(memory.jump_again) ~= "number" then again, wait = include("over_jump").behind(here, stop, memory.stop - 1) end
    if wait then
      if obs.moving then wb.stop() end
      return
    end
    if again then
      say(obs, string.format("no way on foot to %s from this side of %s: that jump once more", stop.name or "stop", here.stops[again].name or "the jump"))
      memory.jump_again, memory.stop, memory.jumping, memory.nearing = again, again, nil, nil
      set_phase(obs, "walk")
      return
    end
  end
  if w.still > (type(memory.wet_since) == "number" and 40 or 120) and not goal then
    local water = rawget(wb, "water")
    local was = memory.landing
    local tried = type(was) == "table" and was.stop == memory.stop and was.run == (memory.run and memory.run.n) and type(was.tries) == "number" and
                  type(was.tick) == "number" and obs.tick >= was.tick and obs.tick - was.tick < 2400 and was.tries or 0   -- sent back later: two more
    if water and rawget(wb, "swim_to") and tried < 2 and type(stop.z) == "number" then
      local dx, dy = obs.x - stop.x, obs.y - stop.y
      local d = math.sqrt(dx * dx + dy * dy)
      local landing
      local samples = {}
      for along = 3, math.min(d - 3, 120), 3 do
        local p = { x = stop.x + dx / d * along, y = stop.y + dy / d * along, z = stop.z + (obs.z - stop.z) * along / d }
        local depth, surface = water(p.x, p.y, p.z)
        -- A point more than a yard or two over the surface reads as dry, and
        -- the line can run 10-15 yards over the lake (dgh BFD 2026-12-24
        -- 10:09, Sarevess given up with no water found; Thrall, 10:15, at
        -- -421 261: dry at z -50 and -53, water from -55, surface -55.97).
        -- Asked downward in steps of 1.5 yards to 15 below the line; the first
        -- water found is swum to at its surface.
        local down = 0
        while (type(depth) ~= "number" or depth < 1.4) and down < 15 do
          down = down + 1.5
          depth, surface = water(p.x, p.y, p.z - down)
        end
        if type(depth) == "number" and depth >= 1.4 then
          p.z = type(surface) == "number" and surface or p.z - down
        end
        if along % 30 == 0 then samples[#samples + 1] = string.format("%d:%s", along, type(depth) == "number" and string.format("%.1f", depth) or "-") end
        if type(depth) == "number" and depth >= 1.4 then landing = p break end
      end
      -- Water by the stop, and we farther from it than one swim goes (the
      -- client's own: "not swimming: over 200 yd", character.cpp): not to be
      -- swum to; round by the water about us. (Guxdan's five, Blackfathom,
      -- 2026-12-26 17:21:59: from Lady Sarevess' side "across the water" to Old
      -- Serra'kis, 606 yards off; refused for a minute, and he was given up.)
      if landing and field.gap(obs, landing) >= 200 then landing = nil end
      if not landing and memory.landing_none ~= memory.stop then
        memory.landing_none = memory.stop
        say(obs, string.format("no deep water on the line to %s (%.0f yards; depth by yards from it %s)", stop.name or "stop", d,
                               #samples > 0 and table.concat(samples, " ") or "none sampled"))
      end
      -- None on the line: the water about us flooded out, and round by it
      -- (a few ticks standing while it is asked).
      if not landing then
        local key = string.format("%s:%d:%d:%d", tostring(memory.run and memory.run.n), memory.stop, math.floor(obs.x / 20), math.floor(obs.y / 20))
        local f = flood_step(obs, key)
        if f and not f.done then
          if obs.moving then wb.stop() end
          return
        end
        local best, route = nil, nil
        if f and f.z then
          best, route = flood_way(f, stop, obs.tick)
          if best == "wait" then
            if obs.moving then wb.stop() end
            return
          end
        end
        if best and route and #route > 0 and ((f.pick and f.pick.best) or field.gap(best, stop) < d - 10) then
          w.still, w.best_gap, w.best_left = 0, nil, nil
          local pk = f.pick or {}
          say(obs, string.format("no way on foot to %s: round by the water, %d cells of %d flooded (%d asked), to %.0f %.0f, %.0f yards short of it, then on foot (%s)",
                                 stop.name or "stop", #route, f.n, f.asked, best.x, best.y, field.gap(best, stop),
                                 pk.best and string.format("a whole way from its shore, %.0f yards swim and walk; %d of %d shores whole", pk.cost, pk.whole, pk.asked)
                                 or pk.late and string.format("no whole way known after ten seconds, %d of %d shores answered: the nearest", pk.asked or 0, math.min(8, #(pk.list or {})))
                                 or (pk.asked or 0) > 0 and string.format("no shore of %d asked with a whole way: the nearest", pk.asked) or "the nearest"))
          memory.landing = { x = best.x, y = best.y, z = f.z - 0.5, stop = memory.stop, tick = obs.tick, tries = tried + 1,
                             run = memory.run and memory.run.n, route = route, at = 1 }
          set_phase(obs, "walk")
          return go(obs, route[1], "across the water")
        end
        -- Not this water: once a stop and run, the other we came past (shore.lua).
        local once = string.format("%s:%d", tostring(memory.run and memory.run.n), memory.stop)
        local other = f and memory.other_shore ~= once and include("shore").other(obs, f)
        if other then
          memory.other_shore = once
          memory.unstick = { tick = obs.tick, to = other, shore = true }
          say(obs, string.format("no water way to %s from here, %d cells flooded: back %.0f yards to the other water, by %.0f %.0f", stop.name or "stop",
                                 f.n or 0, field.gap(obs, other), other.x, other.y))
          set_phase(obs, "walk")
          return go(obs, other, "to the other water")
        end
        if f and f.flood_said ~= true then
          f.flood_said = true
          say(obs, string.format("no water way nearer to %s: %d cells flooded (%d asked)", stop.name or "stop", f.n or 0, f.asked or 0))
        end
      end
      if landing and field.gap(obs, landing) > 4 then
        w.still, w.best_gap, w.best_left = 0, nil, nil
        say(obs, string.format("no way on foot to %s: across the water to %.0f %.0f %.0f, %.0f yards short of it, then on foot",
                               stop.name or "stop", landing.x, landing.y, landing.z, field.gap(landing, stop)))
        memory.landing = { x = landing.x, y = landing.y, z = landing.z, stop = memory.stop, tick = obs.tick, tries = tried + 1,
                           run = memory.run and memory.run.n }
        set_phase(obs, "walk")
        return go(obs, landing, "across the water")
      end
    end
  end
  -- On the way across: to the landing, a minute at most, then on to the stop.
  local ld = memory.landing
  -- Round by the water: cell after cell, forty seconds more for each.
  local route = type(ld) == "table" and type(ld.route) == "table" and #ld.route > 0 and type(ld.at) == "number" and ld.route or nil
  local allowed = 240 + (route and 40 * #route or 0)
  -- Once there, it is done with: the walk from it is not called back to it
  -- three yards on. (dg4h, Blackfathom, 2026-12-25 19:40:39: at -444 102, 620
  -- yards' whole walk to Gelihast before them, "walk to stop 3, then across
  -- the water" by turns for thirty seconds, then another way tried that ends
  -- under a ledge; Lorgus Jett the same, 19:44:56. Three bosses given up.)
  if type(ld) == "table" and ld.stop == memory.stop and type(ld.x) == "number" and near(obs, ld, 3) then ld.landed = true end
  if type(ld) == "table" and ld.stop == memory.stop and type(ld.tick) == "number" and obs.tick >= ld.tick and obs.tick - ld.tick < allowed and
     type(ld.x) == "number" and not ld.landed and not goal then
    set_phase(obs, "walk")
    if route then
      for k = #route - 1, ld.at, -1 do   -- the farthest we are at: a dive may pass some by
        if type(route[k]) == "table" and type(route[k].x) == "number" and near(obs, route[k], 4) then ld.at = k + 1 break end
      end
      local p = route[ld.at]
      if type(p) == "table" and type(p.x) == "number" then return go(obs, p, "across the water") end
    end
    return go(obs, ld, "across the water")
  end
  if w.still > 120 and not goal then
    local dx, dy = stop.x - obs.x, stop.y - obs.y
    memory.nearing = nil
    -- A second stop given up from where the first was: our footing, not the
    -- stops (dgh, SFK 2026-12-23 18:33-18:41: seven bosses given up one a
    -- minute, 36 to 128 yards off, "walking, no nearer" each time, and the
    -- run ended with one boss of eight). Step back, plan afresh, and take
    -- the first one back; the fourth time from there it is given up for good.
    local at = memory.gave_up_at
    if type(at) == "table" and type(at.x) == "number" and type(at.stop) == "number" and (at.x - obs.x) ^ 2 + (at.y - obs.y) ^ 2 < 400 and   -- within 20 yards: the pacing spans 14
       (at.n or 1) < 4 then
      at.n = (at.n or 1) + 1
      count("stuck")
      say(obs, string.format("stuck at %.0f %.0f %.0f: no nearer to %s either (%d stops from here, %s); stepping back to plan afresh, back to stop %d",
                             obs.x, obs.y, obs.z, stop.name or "stop", at.n, obs.moving and "walking" or "standing", at.stop))
      memory.stop = at.stop
      local back = field.back(obs, 20)
      memory.unstick = back and { tick = obs.tick, to = { x = back.x, y = back.y, z = back.z } } or nil
      if obs.moving then wb.stop() end
      return
    end
    -- The fourth time from one spot the stops are given up for good: the
    -- count is kept, so each stop from here is given up once and the run
    -- reaches its end (dgh SFK run 3, 21:21-21:28: stuck 2, 3, 4, then 2
    -- again, the count started afresh every fourth time, no end in sight).
    local spent = type(at) == "table" and type(at.x) == "number" and (at.x - obs.x) ^ 2 + (at.y - obs.y) ^ 2 < 400 and (at.n or 1) >= 4
    if not spent then memory.gave_up_at = { x = obs.x, y = obs.y, z = obs.z, stop = memory.stop, n = 1 } end
    say(obs, string.format("no nearer to %s in thirty seconds (%s): %.0f yards off at %.0f %.0f %.0f, going on without it", stop.name or "stop",
                           obs.moving and "walking, no nearer" or "standing", math.sqrt(dx * dx + dy * dy), obs.x, obs.y, obs.z))
    if stop.opens then
      if type(memory.run.left) ~= "table" then memory.run.left = {} end
      memory.run.left[memory.stop] = memory.run.left[memory.stop] or "left"
    end
    memory.stop = memory.stop + 1
    return
  end
  set_phase(obs, "walk")
  go(obs, stop, "walk to stop " .. tostring(memory.stop))
end

-- On the road: someone we could wait for has dropped back, or is hurt, or we
-- are. A minute at a time, so one who is truly lost does not hold us up.
-- Whoever has dropped back alive and comes no nearer is gone to, as at the
-- door: a fight is what keeps them there as a rule. (Before the Mana-Tombs,
-- 2026-12-27 03:16:46 to 03:19:15: the leader stood a minute, then walked on to
-- the door; the healer fought two Nethermancers by herself some 100 yards behind and
-- died 420 yards from him. The Horde five's healer on 26 December 22:01:12, 199 yards.)
-- The name of the farthest such one, second. One we were with already and who stands
-- there still cannot come: waited for as before, not fetched again.
local function straggling(obs)
  local why, back, most = obs.health < obs.max_health * 0.6, nil, 30
  for _, m in ipairs(obs.party) do
    if m.online and m.distance and m.distance < 250 and
       (m.distance > 30 or m.dead or m.health < m.max_health * 0.5) then why = true end
    local h = memory.heard[string.lower(m.name or "")]
    local f = type(memory.fetched_at) == "table" and memory.fetched_at.name == string.lower(m.name or "") and memory.fetched_at or nil
    if f and (m.distance or 999) <= 30 then f.done = true end
    if m.online and not m.dead and m.x and m.distance and m.distance > most and m.distance < 250 and type(h) == "table" and h.map == obs.map and not h.busy and
       not (f and f.done and type(f.x) == "number" and type(f.y) == "number" and (m.x - f.x) ^ 2 + (m.y - f.y) ^ 2 < 900) then
      back, most = string.lower(m.name), m.distance
    end
  end
  local lag = memory.lag or 0
  -- On our way to them the minute stands still.
  local fw = memory.far_wait
  if back and obs.moving and type(fw) == "table" and fw.went and fw.name == back and lag < 240 then
    for _, m in ipairs(obs.party) do if string.lower(m.name or "") == back then memory.fetched_at = { name = back, x = m.x, y = m.y } end end
    return true, back
  end
  if why and lag < 240 then memory.lag = lag + 1 return true, back end
  memory.lag = why and lag + 1 or 0
  if memory.lag > 480 then memory.lag = 0 end
  return false
end

-- One place a tick asked of the planner for the petless hunter's stop;
-- the first with a whole way is added to the end of the round's list.
-- Thirty seconds without an answer for a place: the next.
local shopping   -- with `tame_plan_step`, which only it uses, in a block of their own: Lua allows this file 200 local names
do
local function tame_plan_step(obs)
  local t = memory.tame_plan
  if t == nil then return end
  if type(t) ~= "table" or type(t.list) ~= "table" or type(t.i) ~= "number" or type(t.since) ~= "number" or type(t.name) ~= "string" or
     obs.tick < t.since or obs.tick - t.since > 480 or t.map ~= obs.map or type(memory.shop) ~= "table" then
    memory.tame_plan = nil
    return
  end
  local p = t.list[t.i]
  if type(p) ~= "table" or type(p.x) ~= "number" or type(p.y) ~= "number" then
    memory.tame_plan = nil
    say(obs, string.format("beasts for %s at %d place(s), but no whole way to any: no stop", t.name, #t.list))
    return
  end
  -- Not where a stop was set aside for what stands by it (keep_off).
  for _, b in ipairs(type(memory.tame_bad) == "table" and memory.tame_bad or {}) do
    if type(b) == "table" and b.map == obs.map and type(b.x) == "number" and type(b.y) == "number" and (b.x - p.x) ^ 2 + (b.y - p.y) ^ 2 < 300 * 300 then
      t.i, t.asked = t.i + 1, nil
      return
    end
  end
  local whole = true
  if rawget(wb, "path") then
    local way, why = wb.path(p.x, p.y, p.z or obs.z)
    if way == nil and why == "planning" then
      t.asked = t.asked or obs.tick
      if obs.tick - t.asked < 120 and obs.tick >= t.asked then return end
    end
    whole = type(way) == "table" and not way.partial
  end
  if not whole then
    t.i, t.asked = t.i + 1, nil
    return
  end
  local tail, n = memory.shop, 0
  while type(tail.after) == "table" and n < 12 do tail, n = tail.after, n + 1 end
  tail.after = { x = p.x, y = p.y, z = p.z, tame = t.name, map = obs.map, made_gap = 100000 }
  memory.tame_plan = nil
  say(obs, string.format("a stop for %s to tame: level %s beasts, %.0f yards off", t.name, tostring(p.level or "?"), field.gap(obs, p)))
end

-- Where the smith is, when someone's gear or bags call for one between two
-- runs and there is one within a sensible walk; asked once a run, when the
-- party stands together again.
function shopping(obs)
  -- Wiped, and on the way back in: no round, but in a town, where we were set
  -- down after it (dg4a in Kharanos, 2026-12-26 02:10 to 02:22: beside smith and
  -- trainers, the healer without a raise, and only asked for the door).
  if memory.run.at and not memory.run.done and not memory.resupply and type(memory.shop) ~= "table" then
    local smith = (memory.run.wipes or 0) > 0 and wb.services and (wb.services(4096, 0, 1) or {})[1]
    if type(smith) ~= "table" or type(smith.x) ~= "number" or field.gap(obs, smith) > 300 then return nil end
  end
  -- A list belongs to the town it was made in (Thrall, 2026-12-24 09:50: dga,
  -- placed at Gnomeregan's door with an Ironforge stop still on it, walked
  -- back toward Ironforge): on another map, or 300 yards farther from all
  -- its stops than when it was made, it is dropped and asked again.
  -- Farther in one go: from the last look too. A road that winds away from
  -- its stop is no placing. (dg4a before Razorfen Kraul, 2026-12-27 22:37:45 to
  -- 22:44:18: four times dropped and made anew, to and fro between two smiths.)
  if type(memory.shop) == "table" then
    local sh, nearest = memory.shop, nil
    local p, n = sh, 0
    while type(p) == "table" and type(p.x) == "number" and n < 12 do
      local d = field.gap(obs, { x = p.x, y = p.y, z = p.z or obs.z })
      if not nearest or d < nearest then nearest = d end
      p, n = p.after, n + 1
    end
    if (type(sh.map) == "number" and sh.map ~= obs.map) or
       (type(sh.made_gap) == "number" and nearest and nearest > math.max(sh.made_gap, type(sh.last_gap) == "number" and sh.last_gap or 0) + 300) then
      say(obs, string.format("the shopping list made elsewhere dropped: its nearest stop %.0f yards off", nearest or -1))
      memory.shop = nil
    else
      sh.last_gap = nearest
    end
  end
  tame_plan_step(obs)
  local on = include("stop_way").step(obs, say)   -- a stop over ground far above us is left out
  if on ~= nil then memory.shop = on end
  if memory.shop then return memory.shop end
  -- Shopping given up there is not given up here: once on another map or
  -- 500 yards off, asked again (dga 2026-12-24 09:15: given up by
  -- Gnomeregan's door, then placed in Ironforge, and left it unmended).
  local q = memory.shop_quit
  if memory.shop == false and type(q) == "table" and type(q.x) == "number" and
     (q.map ~= obs.map or (q.x - obs.x) ^ 2 + (q.y - obs.y) ^ 2 > 250000) then
    memory.shop, memory.shop_quit = nil, nil
  end
  if memory.shop == false or memory.reset or memory.phase == "leave" or not wb.services or #obs.party == 0 or form(obs) then return nil end
  -- A trip is made for gear worn or broken (or full bags), no water or no
  -- ammunition: "b", "d", "a". Potions and training ("p", "t") go along when
  -- it is made anyway, or start one only in a town, a smith within 300
  -- yards (Thrall, 2026-12-24 11:50: dgh set off at 11:45 on a 1445-yard
  -- trip for Ragmir's "pt", with 270 conjured water, 1296 arrows and every
  -- piece near full).
  local function urgent(letters) return type(letters) == "string" and string.find(letters, "[abd]") ~= nil end
  local function minor(letters) return type(letters) == "string" and string.find(letters, "[ptw]") ~= nil end
  local kinds = camp.short_kinds(obs)
  local need, small = urgent(kinds), minor(kinds)
  local who = {}
  -- A mana user in the frames: the trip takes in the drink seller whether or
  -- not anyone has said so (Sentinel Hill, 21:00, 21:03: no one said short
  -- with Degmir at 28 and Degvar at 48 of a run's 100). Each buys only what
  -- it lacks there. It does not start one by itself.
  for _, m in ipairs(obs.party or {}) do
    if m.power_type == 0 and (m.max_power or 0) > 0 then kinds = kinds .. "d" who[#who + 1] = "(" .. string.lower(m.name or "?") .. " casts)" break end
  end
  for peer, h in pairs(memory.heard) do
    if h.needs and obs.time - h.time < 15 then
      if urgent(h.short) then need = true elseif minor(h.short) then small = true end
      kinds = kinds .. (h.short or "") who[#who + 1] = peer .. ":" .. (h.short or "?")
    end
  end
  -- No run begins short (Thrall, 2026-12-25): a hunter under two stacks of
  -- ammunition, a worn piece under a fifth, fewer than four free slots make
  -- a round now, whatever else was said; one a level past their training
  -- makes one where a smith is within 300 yards (a town). Once between two
  -- runs, kept by the number of the last run, so that one who cannot pay
  -- does not send us round again.
  local nth = type(memory.run) == "table" and memory.run.n or 0
  local lacking = false
  -- Read once after a load: a round made before a restart counts.
  local sk = memory.shopped_kept
  if sk ~= nil then
    memory.shopped_kept = nil
    if type(sk) == "number" and memory.start_shop ~= nth and obs.time >= sk and obs.time - sk < 3600 then
      memory.start_shop = nth
      say(obs, string.format("shopped %.0f minutes ago, before a restart: no second round for the same lack", (obs.time - sk) / 60))
    end
  end
  if memory.start_shop ~= nth then
    local mine = camp.start_lacks(obs)
    local raised = include("ask").raiser(obs, mine)
    local function take(name, letters, role)
      if type(letters) ~= "string" or letters == "-" then return end
      if string.find(letters, raised and role ~= "healer" and "[abr]" or "[abrv]") then need, lacking = true, true elseif string.find(letters, "t", 1, true) then small = true end
      kinds = kinds .. (string.find(letters, "a", 1, true) and "a" or "") .. (string.find(letters, "t", 1, true) and "t" or "")
      who[#who + 1] = name .. ":" .. letters .. " (to begin)"
    end
    take(me, mine)
    for peer, h in pairs(memory.heard) do
      if type(h) == "table" and type(h.time) == "number" and obs.time - h.time < 15 then take(peer, h.start, h.role) end
    end
  end
  local march = not party.raid and not party.escort and not party.once and include("crossing").marching(obs, here)
  if march then   -- from the ship on: once, and only in the town we land in (below)
    if memory.march_shop == nth then return nil end
    need = true
  end
  if not need and not small then return nil end
  -- Only potions or training: asked of the town a minute at a time.
  if not need then
    if type(memory.shop_small) == "number" and obs.tick >= memory.shop_small and obs.tick - memory.shop_small < 240 then return nil end
    memory.shop_small = obs.tick
  end
  -- A smith whose walk stalled is set aside for the next nearest (Thrall,
  -- 2026-12-24: two supply walks stalled within ten minutes, each cost a
  -- placement).
  local bad = type(memory.shop_bad) == "table" and memory.shop_bad or {}
  local place
  -- Twelve asked, not four: those set aside may stand together, a holiday's
  -- (dga Kharanos 2026-12-24 12:35:06: one crossed off, then no list made
  -- and straight to the door; Thrall: a smith can also be dead or away).
  local skipped = 0
  for _, p in ipairs(wb.services(4096, 0, 12) or {}) do
    local skip = false
    for _, b in ipairs(bad) do
      if type(b) == "table" and type(b.x) == "number" and b.map == obs.map and (b.x - p.x) ^ 2 + (b.y - p.y) ^ 2 < 400 then skip = true end
    end
    if not skip then place = p break end
    skipped = skipped + 1
  end
  -- From the ship to a door behind the other side's guards: only the smith of
  -- the town we land in, once, to make room for the gear we take off; no walk
  -- elsewhere. (Ragdan's five, Grom'gol, 2026-12-27 07:16:01: "ragmir:pt", and
  -- the round's third stop lay some thousand yards south.)
  if march then
    if not place or field.gap(obs, place) > 300 then
      say(obs, "on the march to " .. (here.name or party.instance) .. ": no smith in this town, on as we are")
      memory.march_shop = nth
      memory.shop, memory.shop_quit = false, { map = obs.map, x = obs.x, y = obs.y }
      return nil
    end
    who[#who + 1] = "(room for what we take off)"
  end
  -- Potions or training alone start a round only in a town.
  if not need and (not place or field.gap(obs, place) > 300) then
    if not place then
      say(obs, string.format("no smith known%s: on without the shopping", skipped > 0 and string.format(" (%d set aside)", skipped) or ""))
      memory.shop = false
      memory.shop_quit = { map = obs.map, x = obs.x, y = obs.y }
    end
    return nil
  end
  -- A round is walked wherever a whole way leads to the smith, however far
  -- (Thrall, 2026-12-25 06:30, in place of his cap of 600 yards of 01:02:
  -- the Alliance five stood 29 minutes at the Monastery's door, asking, with
  -- a smith 1,095 yards off; companions never stop). Past 600 yards the way
  -- is asked of the planner first, off the loop, thirty seconds at most.
  -- No smith known, or no whole way: home by the hearthstone, all five, to
  -- shop there. No stone to use: asked for a town, and after one minute on
  -- as we are. Nobody waits on an answer longer than that.
  -- Nor is it walked with our healer far off (whole.lua): home by the stone
  -- where one can be used, else we wait here for them.
  -- And by the stone only where it takes all five to one place on this land (stone_shop.lua).
  local gone, gone_yards, apart
  if (not place or field.gap(obs, place) > 60) and include("whole").just_placed(obs.time) or
     (not place or field.gap(obs, place) > 600) and include("ask").settling(obs, here) then
    memory.shop_far, memory.healer_out = nil, obs.tick   -- a wait, as for a healer far off
    return nil
  end
  if not march and not party.raid and not party.escort and not party.once then
    apart = include("stone_shop").no(obs, { party = party, me = me, out = here.outside, holdings = camp.holdings, now = memory.now or 0, tell_all = tell_all },
                                     not place or field.gap(obs, place) > 600 or type(memory.shop_home) == "table")
    if apart == "wait" then memory.shop_asks = obs.tick return nil end
    if apart then include("ask").not_home() end   -- no round "in our own town" either
  end
  if place and field.gap(obs, place) > 60 and not party.raid and not party.escort and not party.once then
    local stone = false
    for _, item in ipairs(camp.holdings(obs)) do if item.entry == 6948 then stone = true end end
    local ok, cd = pcall(wb.cooldown, 8690)
    local st, hm, hx, hy = memory.home_by, wb.home()
    if ok and type(cd) == "number" and cd > 0 and not (type(st) == "table" and not st.failed) or type(st) == "table" and st.failed or
       type(hx) == "number" and type(hy) == "number" and hm == obs.map and (hx - obs.x) ^ 2 + (hy - obs.y) ^ 2 < 200 * 200 or apart then stone = false end
    gone, gone_yards = include("whole").healer_far(obs, party, me, stone, say)
    if gone and not stone then memory.shop_far, memory.healer_out = nil, obs.tick return nil end
  end
  local unraised = raiseless(obs)
  local home = not march and include("ask").home(obs)
  local bare = not march and not party.raid and not party.escort and not party.once and not home and not apart and include("ammo_home").step(obs, kinds, place, memory.shop_far)
  home = home or bare
  if not place or gone or home or field.gap(obs, place) > 600 then
    local f = memory.shop_far
    if type(f) ~= "table" or f.map ~= obs.map or type(f.x) ~= "number" or type(f.since) ~= "number" or obs.tick < f.since or
       (f.x - obs.x) ^ 2 + (f.y - obs.y) ^ 2 > 2500 then
      f = { map = obs.map, x = obs.x, y = obs.y, since = obs.tick }
      memory.shop_far = f
    end
    if gone or home then f.way = "none" end
    if f.way == nil then
      if not place then
        f.way = "none"
      else
        local way, why = wb.path(place.x, place.y, place.z or obs.z)
        if way == nil and why == "planning" and obs.tick - f.since < 120 then return nil end
        f.way = type(way) == "table" and not way.partial and "whole" or "none"
        -- Not over 1,500 yards, whole way or not: that far the way crosses
        -- country we know nothing of, and home by the stone is the surer
        -- round. (The Alliance 33s, 2026-12-25 10:34:20, placed at the
        -- Scarlet Monastery: "the nearest smith is 2019 yards off and a
        -- whole way leads there: walked", into the Western Plaguelands'
        -- level 50s; four dead by 10:40:40.)
        -- Where the stone is no way home, walked all the same: what stands on it is asked below.
        if f.way == "whole" and field.gap(obs, place) > 1500 and not apart then
          f.way = "none"
          say(obs, string.format("the nearest smith is %.0f yards off: too far to walk for a shop round, whole way or not", field.gap(obs, place)))
        end
        -- And not over ground eight levels or more above us, at any length.
        f.top = f.way == "whole" and field.way_top(obs, way) or nil
        if f.top and f.top >= obs.level + 8 then
          f.way = "none"
          say(obs, string.format("the nearest smith is %.0f yards off by a whole way over ground of level %d, far above our %d: not walked",
                                 field.gap(obs, place), f.top, obs.level))
        end
      end
      if f.way == "whole" then
        say(obs, string.format("the nearest smith is %.0f yards off and a whole way leads there%s: walked", field.gap(obs, place),
                               f.top and string.format(", over ground up to level %d", f.top) or ""))
      end
    end
    if f.way ~= "whole" then
      table.sort(who)
      local lack = #who > 0 and table.concat(who, " ") or "?"
      local what = gone and string.format("%s is %.0f yards off", gone, gone_yards) or bare and "nobody sells ammunition by the nearest smith or near us" or home and "not to be had in this town" or place and string.format("no whole way to the nearest smith, %.0f yards off", field.gap(obs, place)) or "no smith known from here"
      if f.stone == nil and apart then
        f.stone = obs.tick
        memory.home_by = { since = obs.tick, map = obs.map, x = obs.x, y = obs.y, n = 0, failed = true }
        say(obs, string.format("%s, and not home by the hearthstone: %s; lacking %s", what, apart, lack))
      elseif f.stone == nil then
        f.stone = obs.tick
        memory.home_by = { since = obs.tick, map = obs.map, x = obs.x, y = obs.y, n = 0 }
        say(obs, string.format("%s: home by the hearthstone to shop, all five; lacking %s", what, lack))
      end
      local st = memory.home_by
      if type(st) == "table" and not st.failed and type(f.stone) == "number" and obs.tick >= f.stone and obs.tick - f.stone <= 360 then
        if obs.tick % 8 == 0 then tell_all("hs") end
        return nil
      end
      -- The stone did not take us, and all that is short is water, with nobody
      -- dry: on as we are, nobody asked. (Paxdan's five, 2026-12-27 06:54:42, at
      -- Stratholme's gate: 60 to 162 waters each, the healer 45 for a run's worth
      -- of more; "no hearthstone to use ... place us in a town", and a minute stood.)
      if not lacking and not string.find(kinds, "[ab]") and #dry_ones(obs) == 0 then
        say(obs, string.format("%s and no hearthstone to use; lacking %s, but nobody is dry: on as we are", what, lack))
        memory.shop, memory.shop_far, memory.start_shop, memory.home_by = false, nil, nth, nil
        memory.shop_quit = { map = obs.map, x = obs.x, y = obs.y }
        return nil
      end
      -- The stone did not take us: asked, and one minute stood for it.
      if type(f.asked) ~= "number" or obs.tick < f.asked then
        f.asked = obs.tick
        say(obs, place_us("a town to shop") .. string.format("%s and no hearthstone to use; lacking %s; place us in a town, please; in one minute on as we are", what, lack))
      end
      if obs.tick - f.asked >= 240 then
        say(obs, "not placed in a town in a minute: on as we are, the shopping given up")
        memory.shop, memory.shop_far, memory.start_shop, memory.home_by = false, nil, nth, nil
        keep_shopped(obs.time)
        memory.shop_quit = { map = obs.map, x = obs.x, y = obs.y }
      end
      return nil
    end
  end
  memory.shop_far = nil
  if lacking or small then memory.start_shop = nth keep_shopped(obs.time) end
  if march then memory.march_shop = nth end
  -- Then on to who sells water and ammunition, if that is not far from the smith.
  local stops = {}
  -- A round begun within the door's walk does not end beyond it: a stop
  -- farther from the door than a walk to it may be is left for a town
  -- (dg3h 2026-12-25: bound at the Crossroads, 540 yards from the Caverns,
  -- its round went stop by stop to Razor Hill's trainers and ended 1,994
  -- yards off, asking to be placed; Thrall: yes to a limit from the door).
  local door, walk
  do
    local row = here
    local out = type(row) == "table" and row.outside
    local d = type(out) == "table" and out.map == obs.map and (out.meet or out.door)
    if type(d) == "table" and type(d.x) == "number" and type(d.y) == "number" then
      local limit = door_walk(row)
      if field.gap(obs, d) <= limit then door, walk = d, limit end
    end
  end
  local function add(p, what)
    if not p then return false end
    if march and field.gap(p, place) > camp.TOWN then
      say(obs, string.format("%s is %.0f yards from the smith: not on the march", what or "a stop", field.gap(p, place)))
      return false
    end
    -- Not one in the smith's own town, 300 yards: we are there anyway.
    -- (dg4a in Kharanos, 2026-12-26 02:22:51: Gnomeregan's door 1,478 yards
    -- off by the smith, the four trainers 1,525 to 1,539: all left out, a
    -- few steps away, and the priest without Resurrection.)
    if door and field.gap(p, door) > walk and field.gap(p, place) > 300 then
      say(obs, string.format("%s is %.0f yards from the door, over %.0f: left for a town", what or "a stop", field.gap(p, door), walk))
      return false
    end
    stops[#stops + 1] = { x = p.x, y = p.y, z = p.z }
    return true
  end
  -- Drink in the smith's town (camp.TOWN): at Sentinel Hill the innkeeper is 448 off, and the
  -- Deadmines party bought none from 300 (20:29, Degmir and Degvar short of a run's worth).
  if string.find(kinds, "d", 1, true) then add(camp.shop_for(obs, place, camp.TOWN, "d")) end
  -- Ammunition by the smith if it is sold there; else from whoever sells it
  -- in the town about us, 1500 yards (dgh Orgrimmar 2026-12-24 09:13: no
  -- arrows within 300 yards of the smith, and Ragsyn left town with none;
  -- Thrall: look sellers up by item over the city, not by the smith).
  if string.find(kinds, "a", 1, true) then
    local from = #stops
    add(camp.shop_for(obs, place, 300, "a") or camp.shop_for(obs, obs, 1500, "a"))
    add(camp.shop_for_shot(obs, place, 300) or camp.shop_for_shot(obs, obs, 1500))
    if #stops == from then say(obs, "nobody sells ammunition by the smith or near us: this round brings none") end
    if door then memory.unsold = #stops == from and party.instance or nil end   -- for the next supply trip (resupply_due)
  end
  if string.find(kinds, "w", 1, true) then add(camp.shop_for(obs, place, camp.TOWN, "w")) end   -- something for a warrior to throw
  if string.find(kinds, "f", 1, true) then add(camp.shop_for(obs, place, camp.TOWN, "f")) end   -- Flash Powder for a rogue's Vanish
  -- Mana potions for the healer, from whoever sells them in the smith's town.
  if string.find(kinds, "p", 1, true) then add(camp.shop_for_potions(obs, place, camp.TOWN)) end
  -- A trainer for each of us a level past the last training, the way to it
  -- as long as the way to the smith may be.
  local classes, raise_at = {}, nil
  if camp.untrained(obs) then classes[obs.class] = "us" end
  for _, m in ipairs(obs.party or {}) do
    local h, unit = memory.heard[string.lower(m.name or "")], m.unit and obs.units[m.unit]
    if h and h.short and string.find(h.short, "t", 1, true) and obs.time - h.time < 15 and unit and unit.class then
      classes[unit.class] = string.lower(m.name or "?")
    end
  end
  for cls, who in pairs(classes) do
    local p = camp.trainer_for(obs, cls, place, 2500)
    if p then
      if add(p, "the trainer for " .. who) then
        need = true
        if cls == unraised then raise_at = p end
      end
    else
      say(obs, "no trainer for " .. who .. " within 2500 yards of the smith")
    end
  end
  -- A hunter of ours with no pet (it says "h"): the last stop is where
  -- beasts it may tame stand, the nearest within 1,500 yards of us with a
  -- whole way on foot (Thrall, 2026-12-25 03:23: the dungeon's door is the
  -- wrong place for a tame; from Orgrimmar that is Durotar outside the
  -- gate). The place is the caster lead's to find (class.beasts_near, nil
  -- on a client without the call); the tame is the hunter's own, there.
  -- The planner answers one question at a time, "planning" until it has:
  -- the places are asked about over the next ticks (tame_plan_step, from
  -- shopping()) and the stop is added to the list's end when one has a
  -- whole way. Asked all at once in the tick the list was made, three
  -- places with ways were all "no whole way" (dgh, the Undercity,
  -- 2026-12-25 04:06:24).
  local near_beasts = rawget(class, "beasts_near")
  memory.tame_plan = nil
  if near_beasts and not march then
    for _, m in ipairs(obs.party or {}) do
      local name = string.lower(m.name or "")
      local h = memory.heard[name]
      if type(h) == "table" and type(h.start) == "string" and string.find(h.start, "h", 1, true) and type(h.time) == "number" and
         obs.time - h.time < 15 then
        local ok, list = pcall(near_beasts, obs, 1500, m.level or obs.level)
        if ok and type(list) == "table" and type(list.x) == "number" then list = { list } end
        local places = {}
        for k = 1, (ok and type(list) == "table") and math.min(#list, 3) or 0 do
          local p = list[k]
          if type(p) == "table" and type(p.x) == "number" and type(p.y) == "number" then
            places[#places + 1] = { x = p.x, y = p.y, z = p.z, level = p.level }
          end
        end
        if #places > 0 then
          memory.tame_plan = { name = name, list = places, i = 1, since = obs.tick, map = obs.map }
        else
          say(obs, "no beasts for " .. name .. " to tame within 1500 yards")
        end
        break
      end
    end
  end
  -- Who cannot raise the dead goes to the trainer before the smith and the
  -- sellers: the money for it is still there (Thrall, 2026-12-26).
  local first = unraised and raise_at
  if first then for i, p in ipairs(stops) do if p.x == first.x and p.y == first.y then table.remove(stops, i) break end end end
  for i = #stops - 1, 1, -1 do stops[i].after = stops[i + 1] end
  memory.shop = { x = place.x, y = place.y, z = place.z, after = stops[1], smith = { x = place.x, y = place.y, map = obs.map, entry = place.entry },
                  map = obs.map }
  if first then memory.shop = { x = first.x, y = first.y, z = first.z, map = obs.map, after = memory.shop } end
  -- Each stop carries how far the rest of the list was when it was made:
  -- the nearest of the stops from it onward, seen from where we stood or
  -- from the stop before it, whichever is farther. One figure for the whole
  -- list (the nearest stop of all) dropped the far trainers of a wide city
  -- as "made elsewhere" once the near stops were done (dgh, Orgrimmar,
  -- 2026-12-25 02:50:18: made 90 yards from the smith, two trainers 462
  -- yards off left unvisited).
  local chain, p = {}, memory.shop
  while type(p) == "table" and #chain < 12 do chain[#chain + 1] = p p = p.after end
  for i, st in ipairs(chain) do
    local from_us, from_prev
    for j = i, #chain do
      local d = field.gap(obs, { x = chain[j].x, y = chain[j].y, z = chain[j].z or obs.z })
      if not from_us or d < from_us then from_us = d end
      if i > 1 then
        local e = field.gap({ x = chain[i - 1].x, y = chain[i - 1].y }, { x = chain[j].x, y = chain[j].y })
        if not from_prev or e < from_prev then from_prev = e end
      end
    end
    -- And never less than the way to the stop itself: the trainer first, a
    -- smith left behind us (dg4h, the Barrens, 2026-12-26 02:25:39: "made
    -- elsewhere", 420 yards on the way to the trainer, twice).
    local own = field.gap(i > 1 and { x = chain[i - 1].x, y = chain[i - 1].y } or obs, { x = st.x, y = st.y })
    st.map, st.made_gap = obs.map, math.max(from_us or 0, from_prev or 0, own)
  end
  table.sort(who)
  say(obs, string.format("off to the smith, %.0f yards, then %d more stops; asked by %s", field.gap(obs, place), #stops,
                         #who > 0 and table.concat(who, " ") or "nobody"))
  return memory.shop
end
end

-- Companions never stop. Out of combat, not resting and with nothing named
-- to wait for, a leader that has not got five yards further in a minute says
-- so and does the next thing: plans its way afresh, and the second time at
-- the same stop gives that stop up (outside: gives up the shopping).
-- Where a walk stalled, for whoever looks into the walking map: our spot,
-- the goal, whether we moved, and how far the path reaches (Thrall).
local stalled   -- with `stall_detail`, which only it uses, in a block of their own: Lua allows this file 200 local names
do
local function stall_detail(obs)
  local g = obs.map ~= here.map and memory.go_any or memory.go_last
  if type(g) ~= "table" or type(g.x) ~= "number" then
    say(obs, string.format("stall at %.1f %.1f %.1f map %d: no goal known; moving=%s", obs.x, obs.y, obs.z, obs.map, tostring(obs.moving)))
    return
  end
  local gz = type(g.z) == "number" and g.z or obs.z
  local reach = "no wb.path"
  if wb.path then
    local way, why = wb.path(g.x, g.y, gz)
    if way and type(way.points) == "table" and #way.points > 0 then
      local e = way.points[#way.points]
      local short = math.sqrt((e[1] - g.x) ^ 2 + (e[2] - g.y) ^ 2 + (e[3] - gz) ^ 2)
      reach = string.format("%s path, %d points, %.0f yards, ends %.1f %.1f %.1f, %.0f yards short of the goal", way.partial and "partial" or "whole",
                            #way.points, way.length or 0, e[1], e[2], e[3], short)
    else
      reach = "refused: " .. tostring(why)
    end
  end
  say(obs, string.format("stall at %.1f %.1f %.1f map %d: goal %s at %.1f %.1f %.1f, %.0f yards; moving=%s remaining=%.0f; %s", obs.x, obs.y, obs.z,
                         obs.map, tostring(g.why), g.x, g.y, gz, field.gap(obs, { x = g.x, y = g.y, z = gz }), tostring(obs.moving),
                         obs.move_remaining or -1, reach))
end

function stalled(obs)
  local st = memory.stall
  -- Standing where there is no way on foot, asking to be placed: no stall.
  local cut = memory.cutoff
  local asking = type(cut) == "table" and cut.no and type(cut.tick) == "number" and obs.tick >= cut.tick and obs.tick - cut.tick <= 480 and
                 cut.map == obs.map and type(cut.at) == "table" and type(cut.at.x) == "number" and field.gap(obs, cut.at) <= 50
  -- (In combat with no fight of ours for half a minute is no fight: standstill, below, keeps the count.)
  local hollow = obs.in_combat and not memory.fighting and type(memory.hollow_combat) == "number" and obs.tick >= memory.hollow_combat and
                 obs.tick - memory.hollow_combat >= 120
  if not st or field.gap(st, obs) > 5 or (obs.in_combat and not hollow) or obs.dead or obs.ghost or memory.resting_order or asking or
     (memory.waited or -9) >= obs.tick - 2 or obs.tick < st.tick then
    if not st or field.gap(st, obs) > 5 or obs.tick < st.tick then
      memory.stall = { x = obs.x, y = obs.y, z = obs.z, tick = obs.tick, n = 0, times = st and st.times or {} }
    else
      st.n = 0
    end
    return false
  end
  st.n = st.n + 1
  if st.n < 240 then return false end
  local key = (obs.map == here.map and "stop " .. memory.stop) or "outside"
  st.times[key] = (st.times[key] or 0) + 1
  say(obs, string.format("stalled: %s, %s, %d time(s)", memory.phase or "none", key, st.times[key]))
  if obs.map ~= here.map then stall_detail(obs) end
  -- The first stall on the way to a smith: that smith set aside, another sought.
  if obs.map ~= here.map and st.times[key] == 1 and type(memory.shop) == "table" and type(memory.shop.smith) == "table" then
    if type(memory.shop_bad) ~= "table" then memory.shop_bad = {} end
    table.insert(memory.shop_bad, memory.shop.smith)
    if #memory.shop_bad > 4 then table.remove(memory.shop_bad, 1) end
    say(obs, string.format("the smith at %.0f %.0f set aside: another sought", memory.shop.smith.x, memory.shop.smith.y))
    memory.shop = nil
  end
  st.n = 0
  if obs.moving then wb.stop() end
  memory.going, memory.gone, memory.pulling, memory.seek, memory.await, memory.camp = nil, nil, nil, nil, nil, nil
  if st.times[key] >= 2 then
    -- Held in a combat that is none of ours says nothing of the stop. (Guxdan,
    -- Blackfathom, 2026-12-26 10:03:53 to 10:19:53: nine stops struck off, one
    -- every two minutes, three of Aku'mai's four fires among them.)
    if obs.map == here.map and here.stops[memory.stop] and obs.in_combat then
      say(obs, "in combat with nothing to fight: the stop is kept")
    elseif obs.map == here.map and here.stops[memory.stop] then
      say(obs, "giving up " .. (here.stops[memory.stop].name or "the stop"))
      memory.stop = memory.stop + 1
    elseif obs.map ~= here.map and memory.shop then
      say(obs, "giving up the shopping" .. (memory.resupply and ": the supply trip with it, back in as we are" or ""))
      memory.shop = false
      memory.shop_quit = { map = obs.map, x = obs.x, y = obs.y }
      -- The trip ends with it: else it sends us out again from inside, and
      -- outside there is nothing left to shop (dga 09:08-09:10, in and out
      -- of the Gnomeregan door every 20 s, the tank's piece still broken).
      -- Unfit inside, "not pulling" waits, and tries again in ten minutes.
      memory.resupply = nil
    end
    st.times[key] = 0
  end
  set_phase(obs, "ready")
  return true
end
end

-- Companions never stop, and a leader that paces is no better than one that
-- stands. Progress is a pull, a kill, a boss, a stop passed or given up, a
-- run begun, a map changed or the shopping moved on; ten minutes inside (and
-- twenty outside) without any is said with what we are about, and then
-- dealt with as a stall: goals dropped, what we were going for left ten
-- minutes, and the second time the stop given up. (dgh in Shadowfang Keep,
-- 2026-12-23 12:36-13:40: an hour pacing eleven yards, not a line, the
-- stall check fooled by the walking.)
local function no_progress(obs)
  if obs.dead or obs.ghost or memory.resting_order then memory.progress = nil return false end
  local r = memory.run or {}
  local sig = string.format("%s:%s:%s:%s:%s:%s:%s", tostring(r.pulls or 0), tostring(r.kills or 0), tostring(memory.stop or 0), tostring(obs.map),
                            tostring(r.n or 0), tostring(memory.phase == "leave"), tostring(memory.shop))
  local p = memory.progress
  if type(p) ~= "table" or p.sig ~= sig or type(p.time) ~= "number" or obs.time < p.time then
    memory.progress = { sig = sig, time = obs.time, n = type(p) == "table" and p.sig == sig and tonumber(p.n) or 0 }
    return false
  end
  local limit = obs.map == here.map and 600 or 1200
  -- To and fro between the same few places: not ten minutes of that.
  local paces = obs.map == here.map and include("shuttle").seen(obs, sig)
  if paces and not obs.in_combat then
    local going = memory.pulling and find(obs.units, memory.pulling)
    say(obs, string.format("to and fro for %.0f s: %s; phase=%s stop=%s pulling=%s: dropped, planned afresh", paces.time, paces.where, memory.phase or "none", tostring(memory.stop),
                           going and string.format("%s %.0f yd", going.name or going.entry, going.distance) or "none"))
    if obs.moving then wb.stop() end
    if going then
      memory.skip = memory.skip or {}
      memory.skip[going.guid] = { tick = obs.tick, distance = going.distance, n = 3, long = true }
    end
    memory.going, memory.gone, memory.pulling, memory.seek, memory.await, memory.camp, memory.settle = nil, nil, nil, nil, nil, nil, nil
    set_phase(obs, "ready")
    return true
  end
  if obs.time - p.time < limit then return false end
  p.time, p.n = obs.time, (p.n or 0) + 1
  count("alarms")
  local stop = here.stops[memory.stop]
  local going = memory.pulling and find(obs.units, memory.pulling)
  say(obs, string.format("no progress for %d min (%d time%s): phase=%s stop=%s%s pulling=%s plan=%s waiting=%s busy=%s%s moving=%s%s",
                         limit / 60, p.n, p.n == 1 and "" or "s", memory.phase or "none", tostring(memory.stop),
                         stop and string.format(" (%s, %.0f yd)", stop.name or "?", field.gap(obs, stop)) or "",
                         going and string.format("%s %.0f yd", going.name or going.entry, going.distance) or "none", memory.plan or "none",
                         memory.tick_kind or "none", memory.busy_with or "none",
                         memory.busy_at and string.format(" %.0f s ago", (obs.tick - memory.busy_at) / 4) or "",
                         tostring(obs.moving), obs.moving and string.format(" %.0f yd left", obs.move_remaining or 0) or ""))
  -- A fight that does not end: who is still in it, and where. (Twelve leaders of newcomer fives stood in one for ten
  -- minutes to over two hours, 26 and 27 December 2026, and no log says with whom.)
  if memory.phase == "fight" or type(memory.fighting) == "number" then
    local told = {}
    for _, u in ipairs(field.engaged(obs, field.ours(obs))) do
      told[#told + 1] = string.format("%s %.0f yards off at %.0f %.0f %.0f, %.0f%% health, %s, on %s%s%s", tostring(u.name or u.entry), u.distance or -1, u.x or 0, u.y or 0, u.z or 0,
                                      100 * (u.health or 0) / math.max(u.max_health or 1, 1), wb.sight(u.guid) and "in sight" or "not in sight", tostring(u.target or "nobody"),
                                      u.guid == memory.sleeper and ", to sleep" or u.guid == memory.charmed and ", charmed" or "", u.guid == memory.target and ", ours to kill" or "")
    end
    say(obs, string.format("in this fight still, %.0f s, we at %.0f %.0f %.0f, %s: %s", type(memory.fighting) == "number" and obs.time - memory.fighting or -1, obs.x, obs.y, obs.z,
                           obs.in_combat and "in combat" or "not in combat", #told > 0 and table.concat(told, "; ") or "nobody we see"))
  end
  if obs.in_combat then return false end
  if obs.moving then wb.stop() end
  if going then
    memory.skip = memory.skip or {}
    memory.skip[going.guid] = { tick = obs.tick, distance = going.distance, n = 3, long = true }
  end
  memory.going, memory.gone, memory.pulling, memory.seek, memory.await, memory.camp, memory.settle = nil, nil, nil, nil, nil, nil, nil
  if p.n >= 2 then
    if obs.map == here.map and stop then
      say(obs, "giving up " .. (stop.name or "the stop"))
      memory.stop = memory.stop + 1
    elseif obs.map ~= here.map and memory.shop then
      say(obs, "giving up the shopping" .. (memory.resupply and ": the supply trip with it, back in as we are" or ""))
      memory.shop = false
      memory.shop_quit = { map = obs.map, x = obs.x, y = obs.y }
      -- The trip ends with it: else it sends us out again from inside, and
      -- outside there is nothing left to shop (dga 09:08-09:10, in and out
      -- of the Gnomeregan door every 20 s, the tank's piece still broken).
      -- Unfit inside, "not pulling" waits, and tries again in ten minutes.
      memory.resupply = nil
    end
  end
  set_phase(obs, "ready")
  return true
end

-- A second visit to the instance just run (a row marked `keep_copy` whose
-- `after` names this one, and whose `needs` all died in this run): the
-- party does not disband at the run's end, for a party formed again gets
-- a new copy, and goes on to that row by itself; at that row's end it
-- disbands as ever and comes back to the first. (dg4h, the Wailing Caverns,
-- 2026-12-25: "run 2 end wc" 07:13:13 and "no longer in a group" in the
-- same second; sent "instance wcd", it walked back in at 07:26:30 to a
-- cave alive again: "cannot do the Disciple of Naralex's walk: no answer".)
local function second_visit(down)
  if here.keep_copy or type(down) ~= "table" then return nil end
  for key, row in pairs(data.instances) do
    if type(row) == "table" and row.keep_copy and row.after == party.instance then
      local all = true
      for _, boss in ipairs(row.needs or {}) do if not down[boss] then all = false end end
      if all then return key end
    end
  end
end
local function first_visit(obs)
  if not here.keep_copy or type(here.after) ~= "string" or not data.instances[here.after] then return end
  local was = type(memory.second) == "table" and memory.second.ordered == true
  memory.second = nil
  say(obs, string.format("%s is done with: back to %s", here.name, data.instances[here.after].name))
  set_instance(here.after, was)
end

-- Outside, a creature far above us is kept away from: one hostile, alive,
-- eight levels or more over the leader (or of no level we can read), seen
-- within 100 yards while nothing fights us. The leader walks 60 yards
-- straight away from it and the party follows; once it is 100 yards off
-- the way is taken up again, and it is looked for every second.
-- (The Horde Outland five, level 61, on its first walk from Thrallmar,
-- 2026-12-25 07:08:55 to 07:09:24: "not after Fel Reaver", level 70, the
-- tank dead in two seconds and all five in thirty.) Lua has no levels for
-- the ground itself; this is what it can see.
local lead   -- with `keep_off`, which only it uses, in a block of their own: Lua allows this file 200 local names
do
local function keep_off(obs)
  if type(obs.level) ~= "number" then return false end
  -- With several, the way out is away from all of them together, the near
  -- ones counting most: away from the nearest alone, between two, is toward
  -- the other and back (the Alliance five's tank, up from his body in the
  -- Bulwark, 2026-12-25 08:19:27 to 08:19:37: "Werg Thickblade (level 55)
  -- 59 yards off" and "Alexi Barov (level 60) 56 yards off" by turns, eight
  -- lines in ten seconds, standing between them).
  local worst
  local n, ax, ay = 0, 0, 0
  for _, u in ipairs(obs.units or {}) do
    if field.real(u) and type(u.distance) == "number" and u.distance < 100 and type(u.x) == "number" and type(u.y) == "number" and
       (type(u.level) ~= "number" or u.level <= 0 or u.level >= obs.level + 8) then
      if not worst or u.distance < worst.distance then worst = u end
      local ux, uy = obs.x - u.x, obs.y - u.y
      local ud = math.max(math.sqrt(ux * ux + uy * uy), 1)
      n, ax, ay = n + 1, ax + ux / (ud * ud), ay + uy / (ud * ud)
    end
  end
  if not worst then return false end
  -- No way farther from them: half a minute of keeping off that has not
  -- taken us ten yards from where it began, with nothing of theirs on us,
  -- is over for five minutes, said once, and our own way goes on (the Horde
  -- 61s' leader on a hilltop by Honor Hold, 2026-12-25 09:40:01 to 09:44:24:
  -- "Gryphon Rider Guard (level 70) 58 yards off ... away from it, then on"
  -- once a minute, standing on one spot at -661 2550, a guard post's
  -- creatures 44 to 57 yards off and none striking, the hunter dead 220
  -- yards away and nobody going to it).
  do
    local ks = memory.keep_stuck
    if type(ks) ~= "table" or type(ks.since) ~= "number" or type(ks.x) ~= "number" or type(ks.y) ~= "number" or obs.time < ks.since or
       (type(ks.seen) == "number" and obs.time - ks.seen > 10 and not ks.off) then
      ks = { since = obs.time, x = obs.x, y = obs.y }
      memory.keep_stuck = ks
    end
    ks.seen = obs.time
    if ks.off then
      if type(ks.off) == "number" and obs.time >= ks.off and obs.time - ks.off < 300 then return false end
      ks = { since = obs.time, x = obs.x, y = obs.y, seen = obs.time }
      memory.keep_stuck = ks
    end
    if (obs.x - ks.x) ^ 2 + (obs.y - ks.y) ^ 2 > 100 then
      ks.since, ks.x, ks.y = obs.time, obs.x, obs.y
    elseif obs.time - ks.since > 30 then
      ks.off = obs.time
      say(obs, string.format("%s (level %s) %.0f yards off and no way farther from it in half a minute, nothing of theirs on us: on with our own way, five minutes",
                             worst.name or tostring(worst.entry), type(worst.level) == "number" and worst.level > 0 and tostring(worst.level) or "?",
                             worst.distance))
      return false
    end
  end
  -- A stop for a hunter to tame that lies within 250 yards of one far above
  -- us is no stop for us: taken off the round's list and not planned again
  -- (the Horde 61s, 2026-12-25 09:36 to 09:54: the tame stop lay at beasts
  -- 185 yards from Honor Hold's guard post; the leader held on a hill short
  -- of it, the hunter walked the last 215 yards alone and died to eight
  -- buzzards, and the guards struck the four).
  -- The same for a tame stop just left (the wait there over, the stop off
  -- the list) within ten minutes: its place is remembered as bad. (The same
  -- party, 10:18:15 "at the beasts" at the same place a second time,
  -- 10:19:40 the Gryphon Rider Guard 50 yards off, 10:20:46 "fights us".)
  do
    local tl = memory.tame_last
    if type(tl) == "table" and type(tl.x) == "number" and type(tl.y) == "number" and type(tl.tick) == "number" and tl.map == obs.map and
       obs.tick >= tl.tick and obs.tick - tl.tick < 2400 and (tl.x - worst.x) ^ 2 + (tl.y - worst.y) ^ 2 < 250 * 250 then
      if type(memory.tame_bad) ~= "table" then memory.tame_bad = {} end
      table.insert(memory.tame_bad, { x = tl.x, y = tl.y, map = obs.map })
      if #memory.tame_bad > 4 then table.remove(memory.tame_bad, 1) end
      memory.tame_last = nil
      say(obs, string.format("the beasts at %.0f %.0f we stood at lie by %s (level %s), far above our %d: no stop there again", tl.x, tl.y,
                             worst.name or tostring(worst.entry), type(worst.level) == "number" and worst.level > 0 and tostring(worst.level) or "?", obs.level))
    end
  end
  do
    local prev, st, n = nil, memory.shop, 0
    while type(st) == "table" and n < 12 do
      if st.tame and type(st.x) == "number" and type(st.y) == "number" and (st.map == nil or st.map == obs.map) and
         (st.x - worst.x) ^ 2 + (st.y - worst.y) ^ 2 < 250 * 250 then
        if type(memory.tame_bad) ~= "table" then memory.tame_bad = {} end
        table.insert(memory.tame_bad, { x = st.x, y = st.y, map = obs.map })
        if #memory.tame_bad > 4 then table.remove(memory.tame_bad, 1) end
        say(obs, string.format("the beasts at %.0f %.0f stand %.0f yards from %s (level %s), far above our %d: no stop there for %s to tame", st.x, st.y,
                               math.sqrt((st.x - worst.x) ^ 2 + (st.y - worst.y) ^ 2), worst.name or tostring(worst.entry),
                               type(worst.level) == "number" and worst.level > 0 and tostring(worst.level) or "?", obs.level, tostring(st.tame)))
        if prev then prev.after = st.after
        elseif type(st.after) == "table" then memory.shop = st.after
        else memory.shop = false end
        break
      end
      prev, st, n = st, st.after, n + 1
    end
  end
  -- A smith it stands by (within 150 yards of him) is no smith for us: set
  -- aside, and the round looks for the next, or goes home by the stone as
  -- for any smith with no way to him. The list of smiths leaves out those
  -- of an unfriendly faction already; a neutral one in the other side's
  -- post passes that. (The Alliance five at 32, 2026-12-25 07:57:29: "the
  -- nearest smith is 1110 yards off and a whole way leads there: walked",
  -- to the Bulwark; High Executor Derrington, level 61, killed four.)
  local sh = memory.shop
  if type(sh) == "table" and type(sh.smith) == "table" and type(sh.smith.x) == "number" and type(sh.smith.y) == "number" and sh.smith.map == obs.map and
     (sh.smith.x - worst.x) ^ 2 + (sh.smith.y - worst.y) ^ 2 < 150 * 150 then
    if type(memory.shop_bad) ~= "table" then memory.shop_bad = {} end
    table.insert(memory.shop_bad, sh.smith)
    if #memory.shop_bad > 4 then table.remove(memory.shop_bad, 1) end
    say(obs, string.format("the smith at %.0f %.0f stands by %s (level %s), far above our %d: no smith for us, set aside", sh.smith.x, sh.smith.y,
                           worst.name or tostring(worst.entry), type(worst.level) == "number" and worst.level > 0 and tostring(worst.level) or "?", obs.level))
    memory.shop, memory.shop_far = nil, nil
  end
  -- Said once a creature a minute: seen and unseen by turns, it was said
  -- three times in four seconds (dga and High Executor Derrington,
  -- 2026-12-25 08:01:50 to 08:01:54).
  local k = memory.keep_off
  if type(k) ~= "table" or type(k.at) ~= "number" or obs.time < k.at or obs.time - k.at > 60 or (n == 1 and k.guid ~= worst.guid) then
    memory.keep_off = { guid = worst.guid, at = obs.time }
    say(obs, string.format("%s (level %s) %.0f yards off%s, far above our %d: away from %s, then on", worst.name or tostring(worst.entry),
                           type(worst.level) == "number" and worst.level > 0 and tostring(worst.level) or "?", worst.distance,
                           n > 1 and string.format(" and %d more such within 100", n - 1) or "", obs.level, n > 1 and "them" or "it"))
  end
  local dx, dy = ax, ay
  local d = math.sqrt(dx * dx + dy * dy)
  -- Ringed evenly, the pulls cancel: away from the nearest then.
  if d < 0.002 then dx, dy = obs.x - worst.x, obs.y - worst.y d = math.sqrt(dx * dx + dy * dy) end
  if d < 0.0005 then dx, dy, d = 1, 0, 1 end
  go(obs, { x = obs.x + dx / d * 60, y = obs.y + dy / d * 60, z = obs.z }, "away from what is far above us")
  return true
end

function lead(obs, foes)
  -- Pacing: a minute within six yards of one spot, out of a fight, walking
  -- for at least a quarter of it. The stall check does not see it (we
  -- move) and the turn-taking line only orders to places thirty yards
  -- apart; so the orders are traced for fifteen seconds, once in ten
  -- minutes, and the lines name who sends us each way. (dg4h, Shadowfang
  -- Keep, 2026-12-25 12:24:00 to 12:34:30: two yards up and down the
  -- courtyard steps every three seconds, 207 times, and no line but "no
  -- progress for 10 min" at the end.)
  do
    local pc = memory.pace
    if type(pc) ~= "table" or type(pc.x) ~= "number" or type(pc.y) ~= "number" or type(pc.tick) ~= "number" or type(pc.moved) ~= "number" or
       obs.tick < pc.tick or obs.in_combat or obs.dead or obs.ghost or memory.resting_order or
       (pc.x - obs.x) ^ 2 + (pc.y - obs.y) ^ 2 > 36 then
      memory.pace = { x = obs.x, y = obs.y, tick = obs.tick, moved = 0, said = type(pc) == "table" and type(pc.said) == "number" and pc.said or nil }
    else
      if obs.moving then pc.moved = pc.moved + 1 end
      if obs.tick - pc.tick >= 240 then
        if pc.moved >= 60 and (not pc.said or obs.tick < pc.said or obs.tick - pc.said > 2400) then
          pc.said = obs.tick
          memory.trace_till = obs.tick + 60
          say(obs, string.format("pacing: a minute within six yards of %.0f %.0f %.0f, walking %d s of it; phase=%s plan=%s: the orders traced for fifteen seconds",
                                 pc.x, pc.y, obs.z, pc.moved / 4, tostring(memory.phase), tostring(memory.plan)))
        end
        pc.tick, pc.moved = obs.tick, 0
      end
    end
  end
  if stalled(obs) then return end
  if no_progress(obs) then return end
  -- Standing while we ask to be placed, the party is still formed: disbanded
  -- there ("fresh" in a town), nobody was invited again, and with no party
  -- there is no shop round either (dg4a in Ironforge 2026-12-25 01:03-01:06,
  -- placed there to shop: "PLACE US guxdan wc", the five each alone).
  if memory.ordered == party.instance and not party.escort and include("other").out(obs, data.instances, here, through) then return end
  if stranded(obs, not party.single and not party.raid and not party.once and here and
              { party = party, me = me, key = party.instance, name = here.name or party.instance, out = here.outside, now = memory.now or 0, say = say,
                tell_all = tell_all, stone = stone_home, holdings = camp.holdings,
                over = function() memory.home_by = nil end,
                begin = function(o) memory.home_by = { since = o.tick, map = o.map, x = o.x, y = o.y, n = 0 } end } or nil) then form(obs) return end
  -- Asked twice a minute, once there is a place in the party.
  if memory.guest and not memory.reset and #obs.party < 4 and #obs.party > 0 and obs.tick % 120 == 0 and not member(obs, memory.guest) then
    wb.invite((string.gsub(memory.guest, "^%l", string.upper)))
  end
  if obs.map == here.map then
    if not memory.inside then
      memory.inside = true
      if not memory.run.at or memory.run.done then start_run(obs) else memory.trail = nil end
    end
    if memory.phase == "travel" or memory.phase == "enter" or not memory.phase then set_phase(obs, "ready") end
    if obs.tick % 20 == 0 then keep_run(obs) end
    return clear(obs, foes)
  end
  memory.inside = nil
  -- The run was over and we on our way out: out it stays, whatever we waited
  -- for in there. (Maldan's five, Stratholme, 2026-12-27 17:42:52: a wait for
  -- one of us, hurt while the hearthstone was cast, turned "leave" to "ready";
  -- home so, the run was never ended, and they asked for its door till 18:05.)
  if memory.run.leaving == true and memory.run.at and not memory.run.done and not memory.reset and not here.stops[memory.stop] and
     memory.phase ~= "leave" then set_phase(obs, "leave") end
  if #foes == 0 and not obs.in_combat and keep_off(obs) then return end
  -- "fresh" (Thrall, 2026-12-24 14:20: dga's run wiped and no longer
  -- counted; a counting run needs a new copy): the run ends as at its
  -- end, the party disbands and forms again outside.
  if memory.fresh then
    memory.fresh = nil
    if memory.run.at and not memory.run.done then finish_run(obs) else drop_kept() end
    memory.run.done, memory.run.at = true, nil
    memory.stop, memory.door, memory.phase = 1, nil, "travel"
    memory.reset = obs.tick + 40
    tell_all("disband")
    say(obs, "fresh start: the run ended, the party disbands and forms again for a new copy")
    first_visit(obs)
  end
  -- One of ours away at the hunter's lesson ("q" in its word): we stand where
  -- we are and wait, an hour and a half at most, said once and then every
  -- five minutes; what comes at us is fought as ever.
  do
    local at
    for peer, h in pairs(memory.heard) do
      if type(h) == "table" and type(h.start) == "string" and string.find(h.start, "q", 1, true) and type(h.time) == "number" and
         (memory.now or 0) - h.time < 15 then at = peer end
    end
    local lw = memory.lesson_wait
    if type(lw) ~= "table" or type(lw.since) ~= "number" or obs.tick < lw.since or obs.tick - lw.since > 36000 then lw = nil end
    if at then
      if not lw then
        lw = { since = obs.tick }
        memory.lesson_wait = lw
        say(obs, at .. " is at the hunter's lesson (the level 10 quests for a pet): waiting here, an hour and a half at most")
      end
      if obs.tick - lw.since < 21600 then
        if #foes == 0 and not obs.in_combat then
          memory.waited, lw.seen = obs.tick, obs.tick
          if obs.moving then wb.stop() end
          set_phase(obs, "travel")
          if obs.tick > lw.since and (obs.tick - lw.since) % 1200 == 0 then
            say(obs, string.format("waiting: %s at the hunter's lesson, %d minutes so far", at, math.floor((obs.tick - lw.since) / 240)))
          end
          return
        end
      elseif not lw.said then
        lw.said = true
        say(obs, at .. " still at the hunter's lesson after an hour and a half: on without waiting")
      end
    elseif lw and not lw.back and obs.tick - lw.since < 21600 then
      lw.back = true
      say(obs, string.format("the hunter's lesson is over after %d minutes: on", math.floor((obs.tick - lw.since) / 240)))
    end
  end
  if #foes == 0 and here and obs.map ~= here.map and not party.raid and not party.escort and include("saddle").walks(obs, memory.heard) then return end
  if #foes == 0 and not obs.in_combat and here and obs.map ~= here.map and not party.raid and not party.escort and not party.once then
    local name, lies = include("seek").who(obs, say, here.outside and { map = here.outside.map, x = here.outside.meet.x, y = here.outside.meet.y })
    if name then
      memory.waited, memory.wait_why = obs.tick, name .. " far from us"
      set_phase(obs, "travel")
      form(obs)
      if camp.loot(obs) or camp.consume(obs) or combat.upkeep(obs) then return end
      local waits = straggling(obs)   -- the others, near us: together
      if not waits and not lies and to_far(obs, name .. " far", true) then return end
      if obs.moving then wb.stop() end
      return
    end
  end
  local shop = not include("crossing").beyond(obs, here) and shopping(obs)   -- over there nobody sells to us
  if not shop and memory.healer_out == obs.tick and #foes == 0 and not obs.in_combat then
    memory.tick_kind, memory.wait_why, memory.waited = "wait busy", "the healer to come before the shops", obs.tick   -- a wait with its own end
    if obs.moving then wb.stop() end
    if camp.consume(obs) then return end
    return combat.upkeep(obs)
  end
  -- Asked to be placed in a town to shop (the smith over 600 yards off): we
  -- stand where we asked, and fight what comes.
  -- An ask left behind (placed somewhere else, the shopping switched off,
  -- a reload with another clock) holds nobody: it is dropped.
  local far = memory.shop_far
  if type(far) == "table" and not (far.map == obs.map and type(far.x) == "number" and type(far.y) == "number" and type(far.since) == "number" and
                                   (far.x - obs.x) ^ 2 + (far.y - obs.y) ^ 2 <= 2500 and obs.tick >= far.since and obs.tick - far.since < 700 and
                                   memory.shop ~= false) then
    memory.shop_far = nil
  end
  if not shop and type(memory.shop_far) == "table" and #foes == 0 then
    if stone_home(obs) then return end
    memory.waited = obs.tick
    place_us("a town to shop")   -- a wait, for the standstill alarm
    if obs.moving then wb.stop() end
    return combat.upkeep(obs)
  end
  if shop and near(obs, shop, 12) and #foes == 0 then
    memory.phase = "shop"
    memory.waited = obs.tick 
    memory.changed = true
    -- At the smith's place and no smith there (a holiday's, in the data but
    -- not standing; dga Kharanos 2026-12-24 12:09-12:28: entry 26752 at
    -- -5572 -476, nobody there, "done trading" twice with nothing traded):
    -- after two seconds it is set aside and the next smith asked for.
    local sm = memory.shop.smith
    if type(sm) == "table" and sm.x == memory.shop.x and type(sm.entry) == "number" and sm.entry > 0 then
      local here_now = false
      for _, u in ipairs(obs.units) do
        if u.entry == sm.entry and not u.dead and (u.distance or 99) < 40 then here_now = true end
      end
      if here_now then memory.shop.seen = true
      elseif not memory.shop.seen then
        memory.shop.absent = (memory.shop.absent or 0) + 1
        if memory.shop.absent >= 8 then
          if type(memory.shop_bad) ~= "table" then memory.shop_bad = {} end
          table.insert(memory.shop_bad, sm)
          if #memory.shop_bad > 4 then table.remove(memory.shop_bad, 1) end
          say(obs, string.format("no smith at %.0f %.0f (entry %d not standing there): set aside, the next one", sm.x, sm.y, sm.entry))
          memory.shop = nil
          return
        end
      end
    end
    if camp.trade(obs) or camp.draw(obs) or camp.train(obs) then return end
    local waited = memory.shop.wait or 0
    memory.shop.wait = waited + 1
    local someone, gear, stocking = false, false, false
    local whom = {}
    for peer, h in pairs(memory.heard) do
      if h.stocking and obs.time - h.time < 15 then stocking = true whom[#whom + 1] = peer .. " stocking up" end
      if h.needs and obs.time - h.time < 15 then
        someone = true
        whom[#whom + 1] = peer .. ":" .. tostring(h.short or "?")
        if type(h.short) == "string" and string.find(h.short, "b", 1, true) then gear = true end
      end
    end
    -- At the smith, one who said "b" (gear worn, bags full) is waited for
    -- there, though more stops follow: three minutes at most (dga Kharanos
    -- 2026-12-24 12:09:36: "done trading" after 15 s with Degzan worn and
    -- Degmir's bags full, both 40-56 yards back; then on to the innkeeper).
    local at_smith = type(memory.shop.smith) == "table" and memory.shop.smith.x == memory.shop.x
    local hold = (waited < 60 or someone and not memory.shop.after or gear and at_smith or stocking) and waited < 720
    -- Where a hunter tames: a minute for it to begin, then while it says it
    -- is at it, five minutes at most.
    local tamer = memory.shop.tame
    if type(tamer) == "string" then
      local h = memory.heard[tamer]
      local at_it = type(h) == "table" and h.taming and type(h.time) == "number" and obs.time - h.time < 15
      hold = (waited < 240 or at_it) and waited < 1200
      if not memory.shop.tame_said then
        memory.shop.tame_said = true
        memory.tame_last = { x = memory.shop.x, y = memory.shop.y, map = obs.map, tick = obs.tick }   -- for keep_off, once the stop is off the list
        say(obs, "at the beasts: waiting for " .. tamer .. " to tame one, five minutes at most")
      end
    end
    -- Whom the stop waits for beyond its first fifteen seconds, said once: the two fives of level 66 stood
    -- about three minutes at some 27 of their 190 stops, and the log did not say for what
    -- (dg5a and dg5h, to 27 Dec 2026; Ourdan's five in Thrallmar, 05:50:28 to 05:53:29).
    if hold and waited >= 60 and not tamer and #whom > 0 and not memory.shop.wait_said then
      memory.shop.wait_said = true
      table.sort(whom)
      say(obs, "at the shop stop, still waiting for " .. table.concat(whom, " "))
    end
    if hold then return combat.upkeep(obs) end
    say(obs, type(tamer) == "string" and ("done waiting for " .. tamer .. "'s tame") or "done trading")
    memory.shop = memory.shop.after or false   -- false: until the next run
    if memory.shop then return end
    if memory.resupply then say(obs, "resupplied: back in") memory.resupply = nil end
    shop = nil
  end
  -- Riding and a mount, for whoever can pay and has none (saddle.lua).
  if not shop and #foes == 0 and not obs.in_combat and obs.map ~= here.map and memory.phase ~= "leave" and memory.phase ~= "enter" and not memory.reset and
     not party.raid and not party.escort and not party.once and not party.single and not include("crossing").beyond(obs, here) and
     include("saddle").errand(obs, { me = me, heard = memory.heard, run = memory.run.n or 0, go = go, say = say, way_top = field.way_top, upkeep = combat.upkeep }) then return end
  -- Before a run in an instance left by the stone: to its inn, where each
  -- of us not bound there binds (Thrall, 2026-12-25). Once between two
  -- runs; ten minutes for the walk, two at the inn; only an inn within
  -- 1,600 yards of us and of the door.
  -- A trip let be for the distance alone, and now we are set down by the inn
  -- (Southshore's, for the Monastery): made after all, whatever we were at
  -- the door for.
  if type(memory.inn_far) == "number" and memory.inn_far == (memory.run.n or 0) and obs.map ~= here.map and memory.phase ~= "leave" and not memory.reset then
    local inn = run_inn(obs)
    if inn and obs.map == inn.map and field.gap(obs, inn) <= 1600 then
      memory.inn_trip, memory.inn_far = nil, nil
      if memory.phase == "enter" then set_phase(obs, "travel") end
    end
  end
  if not shop and #foes == 0 and obs.map ~= here.map and memory.phase ~= "leave" and memory.phase ~= "enter" and not memory.reset then
    local inn, nth = run_inn(obs), memory.run.n or 0
    if inn and memory.inn_trip ~= nth and obs.map == inn.map then
      local who = {}
      if unbound(obs) then who[#who + 1] = me end
      for peer, h in pairs(memory.heard) do
        if type(h) == "table" and type(h.start) == "string" and string.find(h.start, "i", 1, true) and type(h.time) == "number" and
           obs.time - h.time < 15 then who[#who + 1] = peer end
      end
      local t = memory.inn_go
      if type(t) ~= "table" or t.run ~= nth or type(t.since) ~= "number" or obs.tick < t.since then t = nil end
      if #who == 0 and not memory.binding then
        if t then memory.inn_trip, memory.inn_go = nth, nil say(obs, "all bound at the inn: on to the door") end
      -- Measured before setting out only: a road that bends away took a five
      -- from 1,481 yards to 1,601 on the way, and the trip was given up
      -- there (dg4a 2026-12-25 03:05:44).
      elseif not t and (field.gap(obs, inn) > 1600 or not inn.by and field.gap(here.outside.meet, inn) > 1600) then
        memory.inn_trip, memory.inn_go = nth, nil
        memory.inn_far = inn.by and nth or nil
        table.sort(who)
        say(obs, string.format("not bound at the inn (%s) and it is %.0f yards off: no trip, the stone will scatter us", table.concat(who, ", "), field.gap(obs, inn)))
      else
        if not t then
          t = { run = nth, since = obs.tick }
          memory.inn_go = t
          table.sort(who)
          say(obs, string.format("to the inn first, %.0f yards: %s to bind there before the run", field.gap(obs, inn), table.concat(who, ", ")))
        end
        memory.waited = obs.tick
        if not near(obs, inn, 15) then
          if obs.tick - t.since > 2400 then
            memory.inn_trip, memory.inn_go = nth, nil
            say(obs, "ten minutes and not at the inn: on to the door unbound")
          else
            return go(obs, inn, "to the inn to bind")
          end
        else
          t.at = t.at or obs.tick
          if bind_here(obs) then return end
          if obs.tick - t.at < 480 then
            if obs.moving then wb.stop() end
            return combat.upkeep(obs)
          end
          memory.inn_trip, memory.inn_go = nth, nil
          table.sort(who)
          say(obs, "two minutes at the inn, still unbound: " .. table.concat(who, ", ") .. "; on to the door")
        end
      end
    end
  end
  -- The tunnels before some doors are as crowded as what lies behind them.
  -- Once all are met and going in, the way from the meeting place to the door
  -- is walked to its end: Stratholme's is 48 yards, and turning back at six had
  -- four parties running to and fro before the gate (08:59-09:02).
  local going_in = memory.phase == "enter" and #foes == 0 and #obs.party > 0 and field.gap(obs, here.outside.meet) < 60
  -- From 350 yards, and once begun to 450: what we clear may stand behind
  -- the line. (dga before the Armory, 2026-12-25 15:12:37 to 15:18:50: a
  -- Scarlet Vanguard twelve yards back; at 349 yards to it, at 351 on to the
  -- door, twice a second, until the alarm.)
  local to_meet = field.gap(obs, here.outside.meet)
  -- Shopped, and the healer has no mana potion for a place that wants some: to
  -- another in the meantime (next.lua).
  if not shop and #foes == 0 and memory.phase ~= "leave" and not memory.reset and not party.raid and here.mana_potions and
     not (memory.run.at and not memory.run.done) then
    local other, who = include("next").instead(obs, data.instances, party.instance)
    if other then
      say(obs, string.format("%s has no mana potion and none was to be had: not into %s, to %s in the meantime", who, here.name or party.instance, data.instances[other].name or other))
      set_instance(other, true)
      return
    end
  end
  -- A locked door on the way to where we are going out here (outer_door.lua).
  -- Nobody has what it wants: to where the row says the key lies, else elsewhere.
  if #foes == 0 and memory.phase ~= "leave" and not memory.reset then
    local enter = memory.phase == "enter"
    local at = include("outer_door").step(obs, enter and here.outside.door or shop or here.outside.meet, enter and here.map or nil, { go = go, say = say, halt = function() memory.going = nil wb.stop() end, portal = here.outside.door, meet = here.outside.meet })
    if at == "locked" then
      local key = data.instances[here.outside.key_from] and here.outside.key_from or include("next").other(obs, data.instances, party.instance)
      if key then
        say(obs, string.format("no way into %s without its key: to %s%s", here.name or party.instance, data.instances[key].name or key, here.outside.key_from and ", where it lies" or ""))
        set_instance(key, true)
      end
      return
    end
    if at then memory.waited = obs.tick combat.upkeep(obs) return end
  end
  local clearing = to_meet < (memory.clearing_to == here.outside.meet.x and 450 or 350)
  memory.clearing_to = clearing and here.outside.meet.x or nil
  if memory.phase ~= "leave" and not memory.reset and not going_in and (shop or not near(obs, here.outside.meet, 6)) and clearing then
    if memory.phase == "travel" or memory.phase == "enter" or memory.phase == "shop" or not memory.phase then set_phase(obs, "ready") end
    return clear(obs, foes, shop or here.outside.meet)
  end
  -- A fight outside on the way out keeps us on our way out: with the phase
  -- turned to "fight", the run was not ended and the leader, by the meeting
  -- place, took the party back in to "no stops left" (dga Gnomeregan
  -- 2026-12-24 02:30:11, a Caverndeep Invader at the door).
  if #foes > 0 then
    memory.target = kill_order(obs, foes).guid
    if memory.phase ~= "leave" then set_phase(obs, "fight") end
    return tank_fight(obs, foes)
  end
  memory.target = nil
  if memory.phase == "leave" then
    for _, name in ipairs(expected(obs)) do
      if memory.heard[name].map ~= obs.map then memory.waited = obs.tick return end   -- everyone out first
    end
    local nxt = not party.single and second_visit(memory.run.down)
    finish_run(obs)
    -- A clean one is written down, and the party goes on (next.lua).
    local clean = not party.single and not party.raid and not party.escort and not party.once and include("next").clean(memory.run, here)
    local but = clean and include("next").without(obs, here) or nil
    if clean then include("next").record(party.instance, but) end
    memory.run.done, memory.run.at = true, nil
    memory.phase = "travel"
    if nxt then
      memory.second = { ordered = memory.ordered == party.instance }
      say(obs, string.format("the party stays formed and the copy is kept: on to %s", data.instances[nxt].name))
      set_instance(nxt, true)
    else
      memory.reset = obs.tick + 40
      tell_all("disband")
      first_visit(obs)
      if clean and include("next").cleared(data.instances, party, party.instance) then
        local on = include("next").pick(obs, data.instances, party)
        if on then
          say(obs, string.format("%s is cleared%s, nobody dead: next %s, the one not yet cleared for our levels", here.name or party.instance, but and " but for " .. but or "", data.instances[on].name or on))
          set_instance(on, true)
        else say(obs, string.format("%s is cleared%s, nobody dead; none left for our levels: again here", here.name or party.instance, but and " but for " .. but or "")) end
      end
    end
  end
  if memory.reset then   -- a new party gets a new copy of the instance
    if obs.tick < memory.reset then
      memory.waited = obs.tick 
      if #obs.party > 0 then wb.leave_party() end
      return
    end
    memory.reset = nil
  end
  if near(obs, here.outside.meet, 6) and not shop then
    local why = form(obs) or unready(obs, 25, true)
    -- Nobody goes in dry: back to the shops once; dry after that, said and in anyway.
    local dry = not why and dry_ones(obs)
    if dry and #dry > 0 then
      if memory.door_shop ~= (memory.run.n or 0) then
        memory.door_shop, memory.shop = memory.run.n or 0, nil
        say(obs, "not going in dry: " .. table.concat(dry, ", ") .. "; to the shops")
        return
      elseif memory.door_dry_said ~= (memory.run.n or 0) then
        memory.door_dry_said = memory.run.n or 0
        say(obs, "going in with " .. table.concat(dry, ", ") .. " dry: no water to be had")
      end
    end
    -- A hunter of ours taming a pet near the door: waited for, five minutes
    -- at most a run (Thrall, 2026-12-24 11:58).
    if not why then
      local tamer
      for peer, h in pairs(memory.heard) do
        if type(h) == "table" and h.taming and type(h.time) == "number" and (memory.now or 0) - h.time < 15 then tamer = peer end
      end
      local tw = memory.tame_wait
      -- One who only says it has no pet ("h" in what it lacks to begin) is
      -- given the first minute of that wait to start: placed at the door,
      -- the order to enter came before its first try (dgh 2026-12-25).
      if not tamer then
        local fresh = type(tw) ~= "table" or tw.run ~= (memory.run.n or 0) or type(tw.since) ~= "number" or obs.tick < tw.since
        if fresh or obs.tick - tw.since < 240 then
          for peer, h in pairs(memory.heard) do
            if type(h) == "table" and type(h.start) == "string" and string.find(h.start, "h", 1, true) and type(h.time) == "number" and
               (memory.now or 0) - h.time < 15 then tamer = peer end
          end
        end
      end
      if tamer and memory.heard[tamer].map == here.map then tamer = nil end   -- inside already: it tames nothing there, in to it
      if tamer then
        if type(tw) ~= "table" or tw.run ~= (memory.run.n or 0) or type(tw.since) ~= "number" or obs.tick < tw.since then
          tw = { run = memory.run.n or 0, since = obs.tick }
          memory.tame_wait = tw
          say(obs, tamer .. " has no pet: waiting by the door while they tame one, five minutes at most")
        end
        if obs.tick - tw.since < 1200 then why = tamer .. " taming a pet"
        elseif not tw.said then
          tw.said = true
          say(obs, tamer .. " still taming after five minutes: going in")
        end
      end
    end
    -- Short where there is no coming out to buy (resupply_due): said, and not
    -- in. Ten minutes for somebody to bring what is wanting, then in as we are.
    if not why and type(here.hearth_out) == "table" and type(here.hearth_out.above) == "number" and not (memory.run.at and not memory.run.done) then
      local unfit = unfit_ones(obs)
      local sw = memory.short_wait
      if type(sw) ~= "table" or type(sw.since) ~= "number" or sw.run ~= (memory.run.n or 0) or sw.key ~= party.instance or obs.tick < sw.since then sw = nil end
      if #unfit > 0 then
        if not sw then
          sw = { run = memory.run.n or 0, key = party.instance, since = obs.tick }
          memory.short_wait = sw
          say(obs, string.format("SHORT before %s: %s (a: no ammunition, b: a worn piece broken): not going in, ten minutes at most", here.name or party.instance, table.concat(unfit, " ")))
        end
        if obs.tick - sw.since < 2400 then why = "short: " .. table.concat(unfit, " ")
        elseif not sw.said then sw.said = true say(obs, "still short after ten minutes: going in as we are") end
      end
    end
    if why or #obs.party == 0 then
      memory.waited = obs.tick 
      if why and to_far(obs, why) then return end
      if obs.tick % 240 == 0 then
        local out = false
        for _, name in ipairs(party) do out = out or name == why and not member(obs, name) end
        say(obs, "at the door, waiting: " .. (why or "alone") .. (out and " (not in the group)" or ""))
      end
      set_phase(obs, "travel")
      return combat.upkeep(obs)
    end
    -- A new run wants a new copy: with all five at the door outside, the
    -- leader resets the party's instances (the portrait menu's reset), once
    -- a run, and gives the server two seconds (dg4h 2026-12-25 05:08:55 to
    -- 05:32:15: a filmed run through a cave cleared the run before, one
    -- boss, void). Not on the way back into a run under way, and not for a
    -- row that wants the copy kept (`keep_copy`: the Disciple's walk needs
    -- the four the run before killed dead).
    local inside = false   -- one of ours heard inside: the server resets nothing then
    for _, h in pairs(memory.heard or {}) do
      if type(h) == "table" and type(h.time) == "number" and obs.time - h.time < 15 and h.map == here.map then inside = true end
    end
    -- One heard inside may be on the way out, its last word some seconds
    -- old: twenty seconds for it to come out, then in to it as before. (dga
    -- 2026-12-25 16:43:20: Degbel had stepped in and out, was heard inside
    -- half a second before; no reset, and a clean filmed run of 46 minutes
    -- did not count.)
    -- Under way too: a run kept as out on a trip when the process went.
    local under_way = memory.run.at and not memory.run.done or include("next").on_trip(party, here)
    if inside and rawget(wb, "reset_instances") and not here.keep_copy and not under_way then
      local w = memory.reset_wait
      if type(w) ~= "table" or w.key ~= party.instance or type(w.since) ~= "number" or obs.tick < w.since or obs.tick - w.since > 1200 then
        w = { key = party.instance, since = obs.tick }
        memory.reset_wait = w
        say(obs, "one of ours is still inside: the reset waits for them, twenty seconds at most")
      end
      if obs.tick - w.since < 80 then
        memory.waited = obs.tick
        return
      end
    end
    if rawget(wb, "reset_instances") and not here.keep_copy and not inside and not under_way then
      local r = memory.reset_run
      if type(r) ~= "table" or r.key ~= party.instance or type(r.at) ~= "number" or obs.tick < r.at then
        memory.reset_run = { key = party.instance, at = obs.tick }
        say(obs, "all at the door: the instance reset before the run")
        wb.reset_instances()
        drop_kept()   -- of the copy that is gone
        memory.waited = obs.tick
        return
      end
      if obs.tick - r.at < 8 then memory.waited = obs.tick return end
    end
    set_phase(obs, "enter")
    -- All of us at the door, going in, and no shop stop left or to be had: the supply trip is over, whichever way the shopping
    -- ended. Else inside sends us out for it again, and outside in. (Vendan's five, Scholomance, 29 Dec 2026, 09:25:05 to
    -- 11:22:35: out for ammunition, the smith not standing there, the round counted as made; in and out every twenty seconds
    -- for two hours, no fight.) Not while the five are still asked where their stones lead (stone_shop.lua).
    if memory.resupply and memory.shop_asks ~= obs.tick then
      say(obs, "nothing left to shop here: the supply trip is over, back in as we are")
      memory.resupply = nil
    end
  end
  if memory.phase == "enter" then return through(obs, here.outside.door, here.outside.meet, "in: entering") end
  set_phase(obs, "travel")
  form(obs)
  if not party.escort and include("lead_raise").step(obs, swim_to_hidden) or
     camp.dress(obs) or camp.room(obs) or camp.loot(obs) or camp.consume(obs, boss_near(obs)) or combat.upkeep(obs) then
    memory.waited = obs.tick
    return
  end
  local waits, back = straggling(obs)
  if waits then
    memory.waited = obs.tick
    -- Not back to one still above the lift, or below it: he rides after us.
    if back and not include("by_lift").between(obs, memory.heard[back]) and to_far(obs, back .. " far") then return end
    if obs.moving then wb.stop() end
    return
  end
  if not shop and not party.escort and not party.raid and not party.once and include("crossing").begin(obs, party.instance, here, say) then return end
  go(obs, shop or not party.escort and not party.raid and not party.once and include("crossing").first(obs, here) or here.outside.meet)
end
end

-- ------------------------------------------------------------- following

-- The leader's own way, as we saw it walk: a crumb every four yards.
local function lead_crumb(obs, leader)
  local t = memory.lead_trail
  if not t or t.map ~= obs.map then t = { map = obs.map } memory.lead_trail = t end
  if not leader or not leader.x then return end
  local last = t[#t]
  if not last or (last.x - leader.x) ^ 2 + (last.y - leader.y) ^ 2 >= 16 then
    t[#t + 1] = { x = leader.x, y = leader.y, z = leader.z }
    if #t > 80 then table.remove(t, 1) end
  end
end

-- The next crumb of the leader's trail to make for: a few past the one
-- nearest us. Nil when no crumb is within 40 yards.
-- Only a crumb with a short way to it will do: the farthest of the nine
-- ahead of the nearest whose path is at most twice the straight line (dga
-- 06:28-06:38, the ship after VanCleef: 40-170 yards from the leader, and
-- every plan 360-1300 yards). Chosen at most every two seconds; nil and
-- why when there is none.
local function trail_step(obs)
  local t = memory.lead_trail or {}
  local best, bd
  for i = 1, #t do
    local d = (t[i].x - obs.x) ^ 2 + (t[i].y - obs.y) ^ 2
    if not bd or d < bd then best, bd = i, d end
  end
  if not best or bd > 1600 then return nil, "no crumb of the leader's trail within 40 yards" end
  local pick = memory.trail_pick
  if pick and obs.tick >= pick.tick and obs.tick - pick.tick < 8 then
    if not pick.at then return nil, pick.why end
    if not near(obs, pick.at, 3) then return pick.at end
  end
  for j = math.min(#t, best + 8), best, -1 do
    local c = t[j]
    local straight = math.sqrt((c.x - obs.x) ^ 2 + (c.y - obs.y) ^ 2)
    local path = straight >= 3 and rawget(wb, "path") and wb.path(c.x, c.y, c.z)
    if path and path.length and path.length <= 2 * straight + 5 then
      memory.trail_pick = { tick = obs.tick, at = c }
      return c
    end
  end
  memory.trail_pick = { tick = obs.tick, why = "no short way onto the leader's trail" }
  return nil, memory.trail_pick.why
end

-- A walk many times longer than the way to the leader goes round, not to
-- it: stop, and walk the leader's own trail until we are with it (dgh
-- 04:27-04:34, after Skum: members 36-50 yards off with 1100-1350 yards to
-- go, out into packs). True while that walk is ours.
local follow   -- with `trail_guard`, which only it uses, in a block of their own: Lua allows this file 200 local names
do
local function trail_guard(obs, foes, st, leader, orders)
  lead_crumb(obs, leader)
  local p = orders.phase
  local free = leader and st and st.map == obs.map and here and obs.map == here.map and #foes == 0 and
               p ~= "leave" and p ~= "enter" and p ~= "shop" and p ~= "fight" and p ~= "pull" and p ~= "shoot" and p ~= "sap"
  local t = memory.trailing
  if t and (not free or leader.distance < 12 or obs.tick - t.since > 160 or obs.tick < t.since) then
    memory.trailing, t = nil, nil
  end
  if not t then
    local left = obs.move_remaining or 0
    if not (free and obs.moving and leader.distance > 15 and left > math.max(3 * leader.distance, 60)) then return false end
    if memory.trail_failed and obs.tick >= memory.trail_failed and obs.tick - memory.trail_failed < 40 then return false end
    -- One of ours back in by the door, the leader far on: the long way is
    -- the way, over ground the run has cleared. (The Horde 61s, the
    -- Ramparts, 2026-12-25 15:55:00 to 15:56:19: priest and hunter risen
    -- and back in, the leader 166 yards off over the drop and 703 to walk;
    -- stopped again at each try, and he waited for them.)
    if type(memory.arrived) == "number" and obs.tick >= memory.arrived and obs.tick - memory.arrived < 1200 and leader.distance > 60 then return false end
    if include("far_body").bound(obs) then return false end   -- to raise one of ours, by a safe way
    local asked = memory.asked or "?"
    wb.log(string.format("long way: %.0f yards to go for a leader %.0f yards off (asked: %s); walking the leader's trail",
                         left, leader.distance, asked))
    wb.stop()
    t = { since = obs.tick }
    memory.trailing = t
  end
  local step, why = trail_step(obs)
  if not step then
    -- Better to stand than to walk the long way into the packs: the leader
    -- comes within 12 yards, or after 40 s the usual way is tried again.
    if obs.moving then wb.stop() end
    if not t.said then
      t.said = true
      wb.log("long way: " .. why .. "; standing until the leader is near")
    end
    return true
  end
  go(obs, step)
  return true
end

function follow(obs, foes, role)
  local st = memory.orders
  if st and (obs.time - st.time > 6 or obs.time < st.time) then st = nil end
  -- Word from before we came through a door tells of the leader's map as it
  -- was: all five through the door together read the leader as still on the
  -- other side and walked back through, every four seconds (dgh SFK,
  -- 2026-12-23 21:48:12-21:48:40, eight times through each way). We wait for
  -- word sent since.
  if st and type(memory.arrived_time) == "number" and st.time < memory.arrived_time and obs.time >= memory.arrived_time then st = nil end
  local leader
  for _, m in ipairs(obs.party) do
    if string.lower(m.name) == party[1] and m.in_view then leader = m end
  end
  memory.seen_units, memory.leader_guid, memory.branch = obs.units, leader and leader.guid, "follow"
  local orders = { phase = st and st.phase, target = st and st.target, anchor = st and st.anchor, unit = leader, sleeper = st and st.sleeper, charmed = st and st.charmed,
                   full = st and st.full, retreat = st and st.retreat }
  -- Far behind the leader: say what keeps us, every ten seconds (dgh 02:49:
  -- Ragbol 56 yards back and fighting alone, and nobody could say why).
  if leader and leader.distance > 30 and obs.tick % 40 == 0 then
    local doing
    if #foes > 0 then doing = "fighting " .. (foes[1].name or tostring(foes[1].entry))
    elseif obs.loot and (obs.loot.stage == "opening" or obs.loot.stage == "taking") then doing = "looting"
    elseif camp.aura(obs.guid, "Drink") or camp.aura(obs.guid, "Food") then doing = "drinking or eating"
      include("events").out("drinking", obs.time, { who = wb.name or me })
    elseif obs.moving then doing = string.format("walking, %.0f yards to go", obs.move_remaining or 0)
    else doing = "standing" end
    if camp.aura(obs.guid, "Stealth") then doing = doing .. ", in stealth" end
    -- Where both stand: a path many times the gap to the leader goes round,
    -- not to it (dgh 04:28: all four, 45 yards back, 1340 yards to go).
    local where = string.format("; at %.0f %.0f, leader at %.0f %.0f", obs.x, obs.y, leader.x or 0, leader.y or 0)
    if obs.moving and memory.asked then where = where .. "; asked: " .. memory.asked end
    wb.log(string.format("behind: %.0f yards from the leader, %s (orders %s)%s", leader.distance, doing, tostring(orders.phase), where))
  end
  -- In a copy of our own: inside, in no group, and the leader inside too but
  -- nowhere in sight. The server refuses an invitation from one copy to another
  -- (result 3; raid team 08:47, two fives short after ungrouped members went
  -- in). Fifteen seconds of that and we go out, to be invited there.
  if st and here and st.map == here.map and obs.map == here.map and #obs.party == 0 and #foes == 0 and not leader then
    memory.astray = (memory.astray or 0) + 1
    if memory.astray == 60 then say(obs, "in no group and in another copy than the leader: going out to be invited") end
    if memory.astray >= 60 then return through(obs, here.exit, here.stops[1], "out: alone in a copy") end
  else
    memory.astray = nil
  end
  -- Only the charmed one left, and the leader has not let it go: she holds it on, we leave it (hold.lua).
  if orders.phase == "fight" and leader and not leader.dead and st.map == obs.map and include("hold").alone(foes, orders.charmed) then
    if put_away(obs, orders.charmed, orders.anchor, true) then return end
    if #foes > 0 then wb.stop_attack() foes = {} end
    -- The heals of a fight are in member_fight, which this leaves out.
    if role == "healer" and (mend.shape(obs) or mend.run(obs, leader.guid, true) or combat.support(obs)) then return end
  end
  -- Our Sap is over, held or not: out by the way we came; seen, by a Vanish.
  if obs.class == 4 and memory.sap_try ~= nil and include("sap_walk").after(obs, memory.sap_try, orders.phase, say, go) then return end
  memory.branch = "trail"
  if trail_guard(obs, foes, st, leader, orders) then return end
  memory.branch = "fight"
  if #foes > 0 then
    memory.resting = nil
    -- The leader's orders are for his own map: on another we fight for
    -- ourselves. (The Horde 62s before the Blood Furnace, 2026-12-25
    -- 20:46-20:48: he inside, "ready"; four outside among Shattered Hand
    -- Grunts, each waiting for him to have them first and sent to his place
    -- as if it were on theirs: "cannot go to -4 17 -45". The priest died.)
    local mine = orders
    if st and type(st.map) == "number" and st.map ~= obs.map then mine = { unit = leader } end
    if not member_fight(obs, foes, role, mine) then return end
  end
  -- Tank and healer gone, some of us left: not where the fight ended (refuge.lua).
  -- Not one of us who can raise: that comes first.
  if not party.escort and role ~= "healer" and not raise.can(obs.class) then
    local healer
    for name, h in pairs(memory.heard or {}) do if type(h) == "table" and h.role == "healer" then healer = name end end
    if include("refuge").step(obs, here, party[1], healer, foes, function(q) go(obs, q, "to dry, clear ground") end, say) then return end
  end
  -- The last of them asleep, and the fight not over: nobody is a foe, and the heals of a
  -- fight are in member_fight. (asleep.lua waits up to forty seconds there for the next
  -- wave; Jaina's reading of a scene, 2026-12-27: the tank hurt, the healer pressed nothing.)
  if role == "healer" and orders.phase == "fight" and #foes == 0 and
     (mend.shape(obs) or mend.run(obs, leader and leader.guid, true) or combat.support(obs)) then return end
  if role == "healer" and (orders.phase == "pull" or orders.phase == "shoot") and
     (mend.shape(obs) or mend.run(obs, leader and leader.guid, true) or obs.class ~= 11 and
      not include("bring").heals_wait(obs, foes, orders.phase, leader) and combat.support(obs)) then return end
  -- The leader in water our way on foot falls short of: swim to him, out
  -- of a fight, every two seconds at most (approach stops at the edge).
  if leader and not obs.in_combat and orders.phase ~= "down" and (leader.distance or 0) > 8 and type(leader.x) == "number" and
     not include("lure").dry(here, orders) and (orders.phase == "fight" or orders.phase == "leave" or not include("to_body").first(obs)) and
     not (type(memory.swim_at) == "number" and obs.tick >= memory.swim_at and obs.tick - memory.swim_at < 8) then
    if swim_leg(obs, { x = leader.x, y = leader.y, z = leader.z }) then memory.swim_at = obs.tick return end
  end
  local together = st and st.map == obs.map
  memory.branch = "orders " .. tostring(orders.phase)
  if orders.phase == "down" then   -- the leader is dead: stay where we are, mended, until it is back
    if swim_to_hidden(obs) then return end
    if raise.run(obs) then return end
    if obs.moving and memory.going then memory.going = nil wb.stop() end
    if not camp.loot(obs) and not camp.consume(obs, boss_near(obs)) and not camp.care(obs, role, false, #foes == 0) then combat.upkeep(obs) end
    return
  end
  if orders.phase == "sap" and together then
    local unit = find(obs.units, orders.sleeper)
    if obs.class == 4 and unit then
      local try = memory.sap_try
      if type(try) ~= "table" or try.guid ~= unit.guid or type(try.tick) ~= "number" or obs.tick < try.tick or obs.tick - try.tick > 8 then
        try = { guid = unit.guid }   -- another one, or the same tried again later
      end
      try.tick, memory.sap_try = obs.tick, try
      if camp.aura(unit.guid, "Sap") then try.held = true end
      -- Unseen all the way in, the pack turned away first where that takes a
      -- Distract: sap_walk.lua. Within reach, or not hidden yet, the class's own press.
      local had = try.no
      local what = include("sap_walk").step(obs, unit, try, say, go)
      if try.no and not had then tell_all("sapno " .. unit.guid .. " " .. try.no) end
      if what == true or try.no then return end
    end
    if obs.class == 4 and unit and class.control and class.control(obs, unit) == "busy" then return end
    if leader and leader.distance > 12 then
      if not obs.moving then wb.approach(leader.guid, 6) end
    elseif obs.moving then wb.stop() end
    return
  end
  -- The leader's opening on one that summons: those who shoot, shoot it
  -- from where we stand; the healer and the melee keep their places.
  if orders.phase == "shoot" and together and role ~= "healer" and orders.target and shooter(obs) then
    local unit = find(obs.units, orders.target)
    if unit and not unit.dead and unit.hostile then return engage(obs, unit) end
  end
  if (orders.phase == "pull" or orders.phase == "shoot") and together then
    local spot = stand_spot(obs, orders.anchor, role)
    if role == "healer" and not include("lure").dry(here, orders) then spot = include("haul").wait_at(obs, orders.phase, leader, spot) end
    if not near(obs, spot, 3) then go(obs, spot) end
    return
  end
  -- A petless hunter's tame, on the shop round's stop or by the door: tried
  -- after drink and care and before the upkeep, and no "rest by the leader"
  -- takes its tick (the Alliance 61s' hunter at the beasts, 2026-12-25
  -- 09:12:39 to 09:13:54: the beasts themselves were the crowd that called
  -- it back to the leader, the upkeep's own tame walk took the next tick,
  -- and this branch below both was never reached: the leader heard no
  -- "taming" and gave the stop up at the minute; the caster lead's reading).
  -- `try` false only asks whether a tame is ours to make here.
  local function tame_stop(try)
    if #foes > 0 or obs.in_combat or obs.class ~= 3 then return false end
    if orders.phase == "shop" then
      if not rawget(class, "beasts_near") then return false end
      local lacks = camp.start_lacks(obs)
      if type(lacks) ~= "string" or not string.find(lacks, "h", 1, true) then return false end
      local ok, p = pcall(class.beasts_near, obs, 250, obs.level)
      if not (ok and type(p) == "table" and (type(p.x) == "number" or type(p[1]) == "table")) then return false end
      -- By the leader: begun within 40 yards of it, gone on with out to 80.
      -- Nobody walks to the beasts alone (the Horde 61s' hunter, 2026-12-25
      -- 09:38:56: "walking 215 yards to where level 59 ones stand", the
      -- leader held on a hill, dead to eight buzzards at 09:40:24).
      local on = type(memory.taming_out) == "number" and obs.tick >= memory.taming_out and obs.tick - memory.taming_out < 20
      if not (leader and type(leader.distance) == "number" and leader.distance <= (on and 80 or 40)) then return false end
    elseif not (obs.map == here.outside.map and orders.phase ~= "enter" and
                -- Within 150 yards of the meeting place; once on the errand (a walk to
                -- where beasts stand, the caster lead's, up to 250 yards on foot), on
                -- with it out to 400.
                (field.gap(obs, here.outside.meet) < 150 or field.gap(obs, here.outside.meet) < 400 and type(memory.taming_out) == "number" and
                 obs.tick >= memory.taming_out and obs.tick - memory.taming_out < 20)) then
      return false
    end
    if not try then return true end
    if not combat.pet_errand(obs) then return false end
    memory.taming_out = obs.tick
    return true
  end
  -- The fight is over, a curse on one of ours is not: apart until it is.
  if #foes == 0 and obs.map == here.map and include("bane").apart(obs, go, say) then
    memory.branch = "apart from one cursed"
    return
  end
  if orders.phase ~= "fight" and not (orders.phase == "leave") then
    memory.branch = "raising the dead"
    if swim_to_hidden(obs) then return end
    if raise.run(obs) then return end
    -- Outside, a smith (or with full bags any vendor) within reach: trade
    -- first. Drinking, water asked of the mage and its conjuring held the
    -- tick ahead of it (dga Kharanos 2026-12-24 12:09-12:18: placed 26
    -- yards from the smith, only the leader traded; Degmir, 0 free, asked
    -- Degzan for water every few seconds, and he conjured and gave).
    memory.branch = "trade first"
    if obs.map ~= here.map and #foes == 0 and not obs.in_combat and camp.trade(obs) then return end
    memory.branch = "dress, bags or loot"
    if camp.dress(obs) or camp.room(obs) or camp.loot(obs) then return end
    memory.branch = "rest by the leader"
    -- Rest where the leader rests, not beside the next lot of enemies.
    if leader and leader.distance > 9 and field.crowd(obs, 26) > 0 and
       not (orders.phase == "shop" and tame_stop(false)) then
      if not obs.moving then wb.approach(leader.guid, 5) end
      return
    end
    if #foes == 0 and include("lay_stone").step(obs, here, party, say) then memory.branch = "a soulstone for the healer" return end
    -- Before a big pull the leader asks for everything full.
    memory.branch = "drink, care or upkeep"
    if camp.consume(obs, boss_near(obs) or orders.full) or camp.care(obs, role, boss_near(obs) or orders.full, #foes == 0) then return end
    -- (The inn's binding keeps its place ahead of the tame.)
    if obs.map ~= here.map and #foes == 0 and bind_here(obs) then memory.branch = "bind" return end
    memory.branch = "tame"
    if tame_stop(true) then return end
    -- A petless hunter on a shop round that is not by the leader goes to it
    -- before any upkeep: the upkeep's own tame walk took it off alone.
    if orders.phase == "shop" and obs.class == 3 and #foes == 0 and not obs.in_combat and leader and type(leader.distance) == "number" and
       leader.distance > 40 and not (type(memory.taming_out) == "number" and obs.tick >= memory.taming_out and obs.tick - memory.taming_out < 20) then
      local lacks = camp.start_lacks(obs)
      if type(lacks) == "string" and string.find(lacks, "h", 1, true) then
        memory.branch = "petless: by the leader"
        if not obs.moving then wb.approach(leader.guid, 5) end
        return
      end
    end
    memory.branch = "drink, care or upkeep"
    if combat.upkeep(obs) then return end
  end
  -- A hunter with no pet, outside by the door and out of a fight: tames one
  -- there, the leader waiting by the door (Thrall, 2026-12-24 11:58: Ragsyn,
  -- Tame Beast known, had no pet all day). Not in a town on a supply trip,
  -- nor once the leader has said enter.
  if obs.map ~= here.map and #foes == 0 and bind_here(obs) then memory.branch = "bind" return end
  memory.branch = "tame"
  if tame_stop(true) then return end
  memory.branch = "trade or buy"
  -- Out of the dungeon on any map: the next dungeon may be on another
  -- continent than the town we shop in (dgh Orgrimmar 2026-12-24 15:03-15:07:
  -- "instance gnomer" set, map 0's door, the party in Orgrimmar on map 1;
  -- no member traded, four with full bags).
  if obs.map ~= here.map and #foes == 0 and (camp.trade(obs) or camp.draw(obs) or camp.train(obs) or include("saddle").buy(obs, go)) then return end
  memory.branch = "stock up"
  if #foes == 0 and not party.raid and include("stock").step(obs, role, st, here.map, go) then return end
  memory.branch = "saddle"
  if obs.map ~= here.map and #foes == 0 and include("saddle").ride(obs, leader) then return end
  memory.branch = "orders " .. tostring(orders.phase)
  if orders.phase == "shop" and together then
    if field.gap(obs, st) > 12 and not obs.moving then go(obs, combat.spot(obs, st, 4)) end
    return
  end
  memory.branch = "errand"
  if camp.busy(obs) then return end
  memory.branch = "meet, doors or follow"
  if #foes == 0 and not obs.in_combat and include("fetch").hold(obs, here, leader, function(p) go(obs, p, "back to the entrance") end, say) then return end
  if #foes == 0 and not obs.in_combat and not party.escort and
     include("fetch").together(obs, party, me, here, role, function(p) go(obs, p, "together, to the tank") end, say) then return end
  if not st then   -- no word from the leader: make for the meeting place
    if obs.map == here.outside.map and not near(obs, here.outside.meet, 6) then go(obs, combat.spot(obs, here.outside.meet, 5)) end
    return
  end
  -- A locked door out here is passed all together (outer_door.lua).
  if obs.map == here.outside.map and #foes == 0 and orders.phase ~= "leave" then
    local enter = orders.phase == "enter" or st.map == here.map
    local at = include("outer_door").step(obs, (enter or st.shop) and here.outside.door or here.outside.meet, enter and here.map or nil,
                                          { go = go, say = say, halt = function() memory.going = nil wb.stop() end, portal = here.outside.door, meet = here.outside.meet }, not enter and st.shop and true or nil)
    if at == "busy" or at and together then
      memory.waited = obs.tick
      combat.upkeep(obs)
      return
    end
  end
  if not together then
    -- Out ahead of a leader who is on the way out too: wait outside. Going
    -- back in for it only to be sent out again ran the party through the
    -- door both ways for twenty seconds, and two of them came out broken.
    if st.map == here.map and obs.map == here.outside.map and st.phase == "leave" then
      if obs.moving and memory.going then memory.going = nil wb.stop() end
      return
    end
    -- Never in without a group: that opens a copy of our own.
    if st.map == here.map and obs.map == here.outside.map and #obs.party == 0 and near(obs, here.outside.door, 60) then
      if near(obs, here.outside.door, 4) then go(obs, here.outside.meet) elseif obs.moving and memory.going == here.outside.door.x then memory.going = nil wb.stop() end
      return
    end
    if st.map == here.map and obs.map == here.outside.map then
      outside_self(obs)
      if include("summon").outside(obs, party, me, say, here.outside.door) then
        memory.waited = obs.tick
        if obs.moving then memory.going = nil wb.stop() end
        return
      end
      return through(obs, here.outside.door, here.outside.meet, "in: the leader is inside")
    end
    -- Out is by the hearthstone here (hearth_out), and the leader stands at the
    -- door: he comes in to us. (dg5a, the Slave Pens, 2026-12-26 07:24:24 to
    -- 07:26:03: four got their bodies back inside while he waited at the door for
    -- a pet; all four home by the stone, 5,300 yards from a door under a lake.)
    if obs.map == here.map and type(here.hearth_out) == "table" and type(here.hearth_out.above) == "number" and (obs.z or 0) > here.hearth_out.above and
       not st.shop and st.phase ~= "leave" and st.map == here.outside.map and near(st, here.outside.door, 60) then
      if not memory.stay_in_said then
        memory.stay_in_said = true
        wb.log(string.format("DG %.1f the leader is at the door outside, and out is by the stone: waiting for him in here", memory.now or 0))
      end
      if obs.moving and memory.going then memory.going = nil wb.stop() end
      memory.waited = obs.tick
      return combat.upkeep(obs)
    end
    memory.stay_in_said = nil
    if obs.map == here.map then return through(obs, here.exit, here.stops[1], "out: the leader is outside") end
    if not party.escort and not include("other").out(obs, data.instances, here, through) and
       include("adrift").step(obs, here, function() return not not_fit(obs) end, say, place_us) then
      memory.waited = obs.tick
      if obs.moving then wb.stop() end
      combat.upkeep(obs)
    end
    return
  end
  if orders.phase == "enter" then return through(obs, here.outside.door, here.outside.meet, "in: the leader says enter") end
  if orders.phase == "leave" then return through(obs, here.exit, here.stops[1], "out: the leader says leave") end
  -- Outside, whoever is far from the leader makes their own way to him or to the
  -- door, whichever is nearer; the rest keep behind the leader, as we do inside.
  if obs.map == here.outside.map and not st.shop and (field.gap(st, obs) > 200 or near(obs, here.outside.meet, 25)) then
    local him = field.gap(st, obs) > 200 and include("seek").to_leader(obs, st, here.outside.meet)
    if him then go(obs, him, "to the leader")
    elseif not near(obs, here.outside.meet, 6) then go(obs, combat.spot(obs, here.outside.meet, 5)) end
    return
  end
  -- The leader over a jump (a stop with jump in instances.lua) and we not:
  -- to its take-off, and after him.
  if obs.map == here.map and wb.jump then
    for at, stop in ipairs(here.stops) do
      local to = stop.jump
      -- Over: within six yards of the landing and nearer its height than
      -- the take-off's (the two are six yards apart; he stands at the
      -- take-off a moment before he jumps).
      local over = type(to) == "table" and type(to.x) == "number" and type(to.z) == "number" and type(st.z) == "number" and field.gap(st, to) <= 6 and
                   math.abs(st.z - to.z) < math.abs(st.z - stop.z)
      -- Or he is out of view and behind that jump for us: back to life at the
      -- door while he waits below. Asked once for each place we both stand at.
      local late = false
      if type(to) == "table" and not over and type(st.z) == "number" and not (leader and leader.in_view) then
        local key = string.format("%d:%.0f:%.0f:%.0f:%.0f", at, st.x, st.y, obs.x, obs.y)
        local b = memory.behind_jump
        if type(b) == "table" and b.at == at and (b.on or b.key == key) then
          late = b.on == true
        elseif not obs.moving then
          local which, wait = include("over_jump").behind(here, st)
          if not wait then
            memory.behind_jump = { at = at, key = key, on = which == at }
            late = which == at
            if late then say(obs, "the leader is over " .. (stop.name or "the jump") .. ", we are not: after him") end
          end
        end
      end
      if late and near(obs, to, 5) then memory.behind_jump, late = nil, false end
      if late or over and not near(obs, to, 5) and field.gap(obs, stop) <= 150 then
        if not near(obs, stop, 2) then
          go(obs, stop, "to the jump")
        elseif obs.moving then
          return   -- the walk ends on the take-off itself (see the leader's)
        elseif not include("over_jump").safe(obs, to) then
          return combat.upkeep(obs)
        elseif type(memory.jump_tick) ~= "number" or obs.tick < memory.jump_tick or obs.tick - memory.jump_tick >= 16 then
          memory.jump_tick = obs.tick
          local ok, why = include("over_jump").leap(obs, to)
          if not ok and memory.jump_moan ~= tostring(why) then
            memory.jump_moan = tostring(why)
            say(obs, string.format("no jump at %s: %s", stop.name or "the jump", tostring(why)))
          end
          if not ok and field.gap(obs, stop) > 0 then wb.move_to(stop.x, stop.y, stop.z) end
        end
        return
      end
    end
  end
  -- The leader through a portal of the town, or back out of it: after him.
  if leader and leader.distance > 9 and obs.map ~= here.map then
    local by, hold = include("gaps").by(obs, leader, say)
    if by or hold then return go(obs, leader) end
  end
  -- Over a lift, or on it: to his landing, which stays where it is while he goes on.
  local far = obs.map ~= here.map and include("by_lift").between(obs, leader and leader.z and leader or st)
  if far then return go(obs, far, "after the leader, by the lift") end
  if leader then
    if leader.distance > 9 and not obs.moving then wb.approach(leader.guid, 5) end
  else
    go(obs, st)
  end
end
end

-- ---------------------------------------------------------- entry points

-- A healer short of gold for her potions is funded by the one of us with the
-- most: a trade of a gold piece, out of a fight, ten minutes apart at most
-- (Thrall, dga 2026-12-24 03:38: Degmir 42 s, under the 50 s potion line,
-- while three of the party held 12 to 22 gold; "a real party fixes that in
-- ten seconds"). The trade itself is camp.hand's (memory.funding).
-- A healer short of mana potions ("p") with under two gold, the price of
-- five, is funded up to two gold, a third of our purse at most (Thrall,
-- 2026-12-24 14:30: Degmir 3 g 27 and three minor potions, the others 12
-- to 17 gold).
-- Generally (Thrall, 2026-12-24 15:20: "a party with 57 gold between them
-- and a hunter who cannot pay for arrows is a rule missing"): anyone who
-- lacks what the run needs and has under its line is funded up to it, by
-- the richest, a third of that purse at most. The lines, in copper: water
-- 50 silver, ammunition 45 silver (3000 arrows), the healer's mana potions
-- 2 gold, repairs 1 gold. The water's is only for where the price is not known:
-- else a run's worth at its price. (Sornus, 29 Dec 2026: at 45 a drink is 8 silver, a run in Maraudon
-- 100 of them; over the line of half a gold, bought 77 of 200 and was dry after 44 fights,
-- with 99 gold in the leader's purse.)
local FUND_LINE, FUND_GIFT, FUND_KEEP, POTION_PURSE, FUND_POOR = 6000, 10000, 30000, 20000, 4000
local LACK_LINE = { d = 5000, a = 4500, p = POTION_PURSE, b = 10000 }
local fund   -- with `LACK_WORD`, which only it uses, in a block of their own: Lua allows this file 200 local names
do
local LACK_WORD = { d = "water", a = "ammunition", p = "potion", b = "repair" }
function fund(obs)
  if obs.in_combat or obs.dead or obs.ghost or not wb.trade_ask or not wb.trade_gold or #obs.party == 0 then return false end
  -- Only at a shop stop, out of the dungeon: nothing is bought inside, and a
  -- trade holds both still (Thrall, 2026-12-24 15:25: Ragdan funding Ragmir
  -- inside Gnomeregan at 15:22:31, the run's first minute).
  local orders = memory.orders
  if not here or obs.map == here.map or
     not (memory.phase == "shop" or type(orders) == "table" and orders.phase == "shop") then
    memory.funding = nil
    return false
  end
  local mine = obs.money or 0
  if type(memory.funded) ~= "table" then memory.funded = {} end
  local f = memory.funding
  if type(f) == "table" and type(f.tick) == "number" and obs.tick >= f.tick and obs.tick - f.tick < 160 then
    local m
    for _, x in ipairs(obs.party) do if x.guid == f.guid then m = x end end
    if not m or not m.in_view then memory.funding = nil return false end
    if (m.distance or 99) > 8 then
      if not obs.moving then wb.approach(m.guid, 3) end
      return true
    end
    if not f.asked and not (wb.trade and wb.trade()) then
      if obs.moving then wb.stop() end
      f.asked = true
      wb.trade_ask(m.guid)
    end
    return true
  end
  memory.funding = nil
  -- From forty silver a third goes for ammunition alone: a hunter without it
  -- is no use to anyone. (dg4h, 2026-12-26 02:50: Durtok, 65 copper and 495
  -- arrows before Gnomeregan, and 77 silver in the tank's purse.)
  if mine < FUND_POOR then return false end
  local purses = type(memory.purses) == "table" and memory.purses or {}
  local now = memory.now or 0
  for _, p in pairs(purses) do
    if type(p) == "table" and type(p.money) == "number" and now - (p.time or 0) < 60 and p.money > mine then return false end
  end
  for name, p in pairs(purses) do
    local last = memory.funded[name]
    local heard = type(memory.funded_heard) == "table" and memory.funded_heard[name]
    if type(heard) == "number" and now >= heard and now - heard < 600 then p = nil end
    local need, line = 0, "potion"
    if type(p) == "table" and type(p.money) == "number" then
      if mine >= FUND_KEEP and p.role == "healer" and p.money < FUND_LINE then need = FUND_GIFT end
      local lacks = type(p.lacks) == "string" and p.lacks or type(p.short) == "string" and p.short or ""
      for k, l in pairs(LACK_LINE) do
        if k == "d" then   -- what a run's drink costs one of that level, where the item data tell it
          local m = member(obs, name)
          l = m and camp.drink_cost(m.level) or l
        end
        if (k == "a" or mine >= FUND_KEEP) and string.find(lacks, k, 1, true) and (k ~= "p" or p.role == "healer") and p.money < l and l - p.money > need then
          need, line = l - p.money, LACK_WORD[k]
        end
      end
    end
    local gift = math.min(need, math.floor(mine / 3))
    if type(p) == "table" and gift >= 1000 and now - (p.time or 0) < 60 and
       not (type(last) == "number" and obs.tick >= last and obs.tick - last < 2400) then
      local m = member(obs, name)
      if m and m.in_view and not m.dead and (m.distance or 99) < 30 then
        memory.funded[name] = obs.tick
        memory.funding = { guid = m.guid, name = name, amount = gift, tick = obs.tick }
        -- Said to the party, so that no second purse gives the same (dgh
        -- 15:22:31 and 15:22:34: Ragdan and Ragbol both funding Ragmir).
        tell_all("fd " .. name)
        say(obs, string.format("funding %s: %d c in the purse, under the %s line; %d c from our %d c", name, p.money, line, gift, mine))
        return true
      end
    end
  end
  return false
end
end

-- The healer's potions from our artisans: ten healing potions wanted, and
-- twenty mana potions at a meeting place given by hand. Without one, nine mana
-- potions of the two best ranks, ordered during the run already, so that they lie
-- in the mail at the next town: 45 such orders of the five parties took 68 to 550
-- minutes, half of them over two hours (logs to 2026-12-27), and one placed at the
-- stop before a run came too late for it. (Oulmir: five Greater Mana ordered
-- 21:54:59, posted 22:21:40, the Mana-Tombs begun 22:21:36; none left from 23:06 on,
-- dry in all three tries at Nexus-Prince Shaffar.) Every other caster orders at the
-- stops of the shopping round (stock.lua). 3000 copper kept for repairs, a quarter of the purse at
-- most (Degmir's 1 g 23 s: the default fifth does not buy Arlen's stack).
-- Out of a fight and of the water only; the order is a word every ten
-- seconds at most. At a meeting place given by hand ("meet <map> x y z") we
-- stand there while the artisan is on the way (supply.waiting, 15 minutes at
-- most); the post only between runs and never under a hand "rest".
local buy_from   -- the tick of our first look after a load or restart
local function buy(obs)
  if not supply or not supply.want or role_of(obs) ~= "healer" or obs.in_combat or obs.dead or obs.ghost then return false end
  -- Two minutes after a load or restart for a meeting place to be given by
  -- hand, unless one ("meet", "meet off") has been: dga in Stormwind,
  -- 2026-12-24 06:23:01, Degmir ordered by post a second after her load, and
  -- "meet" came eleven seconds later, after the order had gone without it.
  if type(buy_from) ~= "number" or obs.tick < buy_from then buy_from = obs.tick end
  if not memory.meet_given and obs.tick - buy_from < 480 then return false end
  local swimming = rawget(wb, "swimming")
  if swimming and swimming() then return false end
  local meet = type(memory.meet) == "table" and type(memory.meet.x) == "number" and memory.meet.map == obs.map and memory.meet or nil
  if type(memory.want_at) ~= "number" or obs.tick - memory.want_at >= 40 or obs.tick < memory.want_at then
    memory.want_at = obs.tick
    local ok, err = pcall(supply.want, obs, { mana = meet and 20 or nil, heal = 10, keep = 3000, share = 0.25, meet = meet })
    if ok and not meet then
      -- mana: the most one healer drank in a run (stock.lua). The best two kinds are, from 55,
      -- Super and Major Mana, which none of ours brews: four kinds deep then, as in
      -- stock_up.lua, the best on offer first. (With two, no healer of 65 could order any.)
      ok, err = pcall(supply.want, obs, { mana = 9, keep = 3000, share = 0.25, full = true, fit = (obs.level or 0) >= 55 and 4 or 2 })
      if ok then ok, err = pcall(include("potion_wish").step, obs, supply, 9, math.floor(math.min((obs.money or 0) * 0.25, (obs.money or 0) - 3000))) end
    end
    if not ok and not memory.want_err then memory.want_err = true say(obs, "supply: want failed: " .. tostring(err)) end
  end
  if meet and supply.waiting and supply.waiting(obs) then
    -- Away from the place (to the post, after a run): back to it first.
    if not near(obs, meet, 4) then go(obs, meet, "to the meeting place") return true end
    if obs.moving then wb.stop() end
    if not memory.meet.said then
      memory.meet.said = true
      say(obs, string.format("supply: waiting at %.0f %.0f %.0f for the artisan", meet.x, meet.y, meet.z))
    end
    return true
  end
  -- Not alone to a far box while the leader stands at the instance or in it:
  -- then only a box within 60 yards, the parcel waits for the party's next
  -- time in a town (dg4h before the Wailing Caverns 2026-12-25 00:15-00:37:
  -- the priest left the door for the box at the Crossroads, 640 yards, with
  -- 196 copper for a parcel that costs more, and died four times alone in
  -- the cave passage. Thrall: one of a dungeon party does not leave alone).
  local lead = not leading and party and party[1] and type(memory.heard) == "table" and memory.heard[party[1]] or nil
  local reach = type(lead) == "table" and lead.close and 60 or nil
  if supply.collect and not memory.resting_order and here and obs.map ~= here.map and supply.collect(obs, reach) then return true end
  return false
end

-- "hi": where we are and what we lack, every three seconds. Said before
-- anything else takes the tick: one of ours at a mailbox, in a trade or
-- handing gold said nothing, the leader counted only those heard in the last
-- fifteen seconds, and went in without them (dg4h, the Wailing Caverns
-- 2026-12-25 00:16:38: "in: entering" and "run 1 start wc with 5", the priest
-- 600 yards off at the Crossroads' mailbox, silent since she set out).
local function hello(obs)
  local role = role_of(obs)
  if not leading and not party.raid and not party.escort and not party.once then include("seek").tell(obs, party[1]) end
  if obs.tick % 12 == 0 or memory.hello ~= obs.map then
    memory.hello = obs.map
    tell_all(string.format("hi %d %s %d %d %d %d %d %d %s %d", obs.map, role, (obs.dead or obs.ghost) and 1 or 0,
                           (camp.aura(obs.guid, "Drink") or (obs.loot and obs.loot.stage == "opening") or include("held_by").going(obs) or party.single and include("chance").busy(obs)) and 1 or 0,
                           include("hold").word(obs),
                           (obs.map == here.map or near(obs, here.outside.meet, 80)) and 1 or 0,
                           (memory.trading or memory.drawing or memory.training or camp.needs(obs) or camp.thirsty(obs) or
                            (camp.untrained(obs) and camp.trainer_for(obs, obs.class, obs, 40))) and 1 or 0,
                           class.can_control and include("sap_walk").word(obs) or 0, camp.short_kinds(obs), camp.dry(obs) and 1 or 0) ..
             " " .. tostring(math.floor(obs.money or 0)) .. " " .. camp.unfit(obs) ..
             " " .. ((type(memory.taming_out) == "number" and obs.tick >= memory.taming_out and obs.tick - memory.taming_out < 20) and "1" or "0") ..
             " " .. camp.lacks(obs) ..
             -- Our height: the party's frames give the others x and y of one out of sight, no z.
             " " .. string.format("%.1f", obs.z or 0) ..
             -- What we lack to begin a run (camp.start_lacks): the leader shops for it first.
             -- with "i" where the instance wants us bound at its inn and we are not.
             -- and "q" while we are away at the hunter's lesson (the level 10 quests for a pet).
             " " .. (function()
               local sl = camp.start_lacks(obs)
               if unbound(obs) then sl = (sl == "-" and "" or sl) .. "i" end
               local lo = memory.lesson_out
               -- Not while dead: the leader's wait would hold the party from one who needs raising.
               if type(lo) == "number" and obs.tick >= lo and obs.tick - lo < 20 and not obs.dead and not obs.ghost then sl = (sl == "-" and "" or sl) .. "q" end
               return sl
             end)() ..
             -- And whether we are buying potions at this stop (stock.lua): the leader holds it.
             (include("stock").at_it(obs) and " 1" or " 0") ..
             -- And whether we have a mount to buy (saddle.lua).
             " " .. include("saddle").word(obs))
  end
end

function decide(obs)
  if not party then return end
  include("pieces").sides(obs, here)
  swim_end(obs)
  -- A mana potion refused as not ready is held for one fight, and the fight is over.
  -- Here, for potion_answer is asked in fights alone. (Oulmir, 2026-12-27: refused
  -- at 06:30:04, then dry in fight after fight until 07:12, four Greater Mana
  -- Potions in the bags and none pressed.)
  -- A potion drunk in it, for mana or for health: its minute begins now.
  if type(memory.mana_pot) == "table" then
    local p, h = memory.mana_pot, type(memory.potion) == "table" and tonumber(memory.potion.used) or 0
    if type(p.healed) == "number" and h > p.healed then p.drunk, p.ended = true, nil end
    p.healed = h
    if not obs.in_combat and p.drunk then p.drunk, p.ended = nil, obs.tick end
  end
  if not obs.in_combat and type(memory.mana_pot) == "table" then
    memory.mana_pot.held, memory.mana_pot.late = nil, memory.mana_pot.sent   -- one pressed on the fight's last tick: its answer is that fight's, and holds no other
  end
  hello(obs)
  -- A hunter of ours with no way to a pet (Tame Beast and the rest come from
  -- the level 10 quests, sold by no trainer: the Horde 17s' hunter, level 19,
  -- 2026-12-25): outside, alive, the leader outside too and not going in, it
  -- goes and does them (tame_lesson.lua, the caster lead's: the whole tick is
  -- its own on "going"), ahead of every rule that would call it back. The
  -- leader waits on our "q". An hour and a half of it at most; then not for
  -- an hour.
  if not leading and obs.class == 3 and here and obs.map ~= here.map and not obs.dead and not obs.ghost then
    local st, ls = memory.orders, memory.lesson
    if type(ls) ~= "table" or type(ls.since) ~= "number" or obs.tick < ls.since then ls = nil end
    if ls and obs.tick - ls.since > 36000 then ls = nil end   -- the hour and a half, and the hour after it, are over
    local lead_out = type(st) == "table" and st.map ~= here.map and (st.phase == "travel" or st.phase == "shop") and
                     type(st.time) == "number" and (memory.now or 0) - st.time < 15
    -- Begun only from home: within 200 yards of where our hearthstone is
    -- set, the party in its town. Not from a dungeon's door (the Horde 17s'
    -- hunter, 2026-12-25 09:57:51: set out from the Wailing Caverns' door
    -- the second the party stood outside, through the cave alone, and died
    -- in the passage at 09:59:16, 150 yards from the four).
    if lead_out and not ls then
      local hm, hx, hy = wb.home()
      if not (type(hm) == "number" and hm == obs.map and type(hx) == "number" and type(hy) == "number" and
              (hx - obs.x) ^ 2 + (hy - obs.y) ^ 2 < 200 * 200) then lead_out = false end
    end
    -- The phase and a fresh order only begin it. Once under way it goes on
    -- whatever the leader's phase and however old its last order, unless the
    -- leader goes in or is inside: a fight at the leader's spot ("fight",
    -- "ready") called the hunter back from a thousand yards off, and its
    -- word went with it (the caster lead's reading of #882).
    if not lead_out and ls and not ls.said and not ls.over and type(memory.lesson_out) == "number" and obs.tick >= memory.lesson_out and
       obs.tick - memory.lesson_out < 40 and not (type(st) == "table" and (st.phase == "enter" or st.map == here.map)) then
      lead_out = true
    end
    if lead_out and not (ls and obs.tick - ls.since > 21600) then
      local ok, lesson = pcall(include, "tame_lesson")
      if ok and type(lesson) == "table" and lesson.needs and lesson.step and lesson.needs(obs) then
        local how, why = lesson.step(obs)
        if how == "going" then
          if not ls then
            ls = { since = obs.tick }
            say(obs, "off to the hunter's lesson (the level 10 quests for a pet): the leader waits, an hour and a half at most")
          end
          memory.lesson, memory.lesson_out = ls, obs.tick
          return
        end
        if ls and not ls.said then
          ls.said = true
          memory.lesson = ls
          say(obs, "the hunter's lesson: " .. tostring(how) .. (why and (", " .. tostring(why)) or "") .. ": back to the party")
        end
      end
    elseif ls and obs.tick - ls.since > 21600 and not ls.over then
      ls.over = true
      memory.lesson = ls
      say(obs, "the hunter's lesson: an hour and a half spent, not done: back to the party, not again for an hour")
    end
  end
  -- Loot rolls are answered every tick, whatever else we do.
  -- With the bags full, pass; room is made first (room.lua).
  local function pass(roll)
    wb.roll(roll.source, roll.slot, "pass")
    wb.log("roll: pass on " .. (wb.item_name(roll.item) or tostring(roll.item)) .. ", bags full")
  end
  -- A raid's five too: the two places kept for a quest are not kept from a boss. (Overlord
  -- Wyrmthalak, Gardan's, 2026-12-28 04:08:17: one or two places free with each of the
  -- five, a quest open, and nobody opened him.)
  camp.stops = here and here.stops or nil
  camp.places = here and not party.escort and include("places").step(obs, here) or nil   -- outside: as many free as bosses
  camp.gems_stay = party.once and true or nil   -- residents met for one run: their crafts' own
  if camp.stops and not party.raid then include("room").body(obs, camp.holdings(obs), camp.drink, camp.run_drinks or 40, camp.boss) end   -- a place free to open a boss's body with; a raid's five makes room only for a blue, just below
  if here then include("boss_body").look(obs, here) end   -- who opens a boss's body, and why nobody
  if here and not leading then include("boss_body").tell(obs, party[1]) end
  if here and not party.raid and not party.escort then include("ammo_home").tell(obs, not leading and party[1] or nil, function(to, text) wb.tell(to, text) end) end
  if not party.raid then include("ponder").hold(obs) end   -- each after a time of its own, and none in a fight; a raid five makes room for each as it comes
  if camp.keep_all then   -- a raid's five: a blue or better is rolled for, and room made for it (room.lua)
    include("room").rolls(obs, camp.holdings(obs), camp.drink, pass, combat.wants)
    if camp.stops then include("room").body(obs, camp.holdings(obs), camp.drink, 0, camp.boss, true) end   -- one grey piece for a boss's body
  else
    include("room").five(obs, camp.holdings(obs), camp.drink, camp.run_drinks or 40, pass)
  end
  if not party.raid then include("pieces").rolls(here, leading, wb.log) end
  if combat.rolls then combat.rolls(obs) end
  -- A sale by hand of ours first: camp.hand takes any trade the other side
  -- accepts, and this one pays only for what was ordered (supply.hand).
  if supply and supply.hand and supply.hand(obs) then return end
  -- On our way over the sea to a door on the other side's land (crossing.lua).
  if not party.escort and not party.raid and not party.once then
    local crossing = include("crossing")
    crossing.fit(obs, here)
    camp.bare_soon = here ~= nil and crossing.marching(obs, here)
    if crossing.step(obs, { rows = data.instances, key = party.instance, leading = leading, leader = party[1], names = party, say = say,
                            tell = function(to, text) wb.tell(to, text) end,
                            rest = function(o) return raise.run(o) or camp.loot(o) or camp.consume(o) or camp.care(o, role_of(o)) end }) then
      memory.branch = "crossing"
      return
    end
  end
  if camp.hand(obs) then return end   -- a trade of water under way
  if camp.pick(obs) then return end   -- a lock the leader asked us to pick
  if camp.carry(obs) then return end   -- a torch for a brazier, and the like
  if fund(obs) then return end   -- gold to a healer short of it
  -- A Healthstone to the healer and the tank, in every five; mana potions to a healer short of them, but
  -- not in the raid's fives: theirs are the raid's supplies.
  include("share").stone_tell(obs, role_of(obs), tell_all, party.raid)
  if role_of(obs) == "healer" then
    if not party.raid then include("share").tell(obs, camp.potion_list(obs), tell_all) end
  elseif obs.tick % 8 == 0 or type(memory.potion_gift) == "table" and memory.potion_gift.open then
    if include("share").offer(obs, party.raid and {} or camp.potion_list(obs), memory.now or 0, say) then return end
  end
  if buy(obs) then return end   -- potions from our artisans
  if here then include("exit_reach").obs = obs end
  -- Just through a door: stand for three seconds. A step taken at once, on
  -- what was planned on the other side, has carried members straight back in.
  if memory.on_map ~= obs.map then
    -- Places on the other map, our trail too: it is laid inside only, so outside nothing took its place. (Ragdan's five
    -- before the Sunken Temple's portal, 1 January 2027, 12:33:48: "falling back" to the temple's own hall, -315 97, led
    -- the tank on foot through the whole ruin, eleven more joined, 24% health left and four of us behind.)
    -- With a fight still on, its place is where we stand: with none every later tick of it failed (field.come).
    if memory.on_map ~= nil then memory.anchor, memory.trail = memory.fighting and { x = obs.x, y = obs.y, z = obs.z } or nil, nil end
    -- Dead since we last looked, and shown on another map: we fell on the one before. (Degdan's five in Zul'Farrak,
    -- 30 December 2026: nothing came from the realm for twenty minutes, all five were ghosts at Gadgetzan at 14:02:38,
    -- and the run line said "deaths=1 wipes=0".)
    memory.fell_from = (obs.dead or obs.ghost) and not memory.died and memory.on_map or nil
    memory.on_map, memory.arrived, memory.arrived_time = obs.map, obs.tick, obs.time
    include("fetch").arrived(obs, here)
    if obs.moving then wb.stop() end
  end
  if obs.tick >= (memory.arrived or 0) and obs.tick - (memory.arrived or 0) < 12 and not obs.in_combat then return end
  -- Outside before a run, and a banker in this town: a raid's five puts away
  -- what may go there (bank_trip.lua). The leader stands while one of us is at it.
  if camp.keep_all and camp.places and #party > 1 and not memory.resting_order then   -- a hand's "rest" holds it
    local trip = include("bank_trip")
    local allows = trip.allows()
    if trip.bag == nil then trip.bag, trip.to = trip.more(go) or false, trip.walk(go, "to the banker") end
    if allows and trip.step(obs, camp.places, type(memory.run) == "table" and memory.run.n or 0, camp.holdings(obs), allows, camp.tank or role_of(obs) == "tank", trip.bag, trip.to) then
      memory.branch = "bank"
      if not leading then trip.tell(obs, party[1]) end
      return
    end
    if leading and not obs.in_combat and trip.others(memory.now) then
      memory.branch, memory.waited = "bank: the others", obs.tick
      if obs.moving then wb.stop() end
      return
    end
  end
  if party and not obs.dead and not obs.ghost then
    include("sneaks").watch(obs, here, camp.aura, not leading and party[1] or nil, say)
  end
  -- Come in by the door: the first steps go twelve yards in, clear of the
  -- way out, unless we are on our way out (dgh SFK 2026-12-23 22:34:55 and
  -- 22:02:14: the landing lies half a yard outside the exit's trigger, and
  -- a member's first small step, on any order, took it back out).
  if here and here.exit and obs.map == here.map and not obs.in_combat and type(memory.arrived) == "number" and
     obs.tick >= memory.arrived and obs.tick - memory.arrived < 160 and field.gap(obs, here.exit) < 10 and
     not (type(memory.out_at) == "number" and obs.tick - memory.out_at < 8 and obs.tick >= memory.out_at) and not going_out(obs) then
    local dx, dy = obs.x - here.exit.x, obs.y - here.exit.y
    local d = math.max(math.sqrt(dx * dx + dy * dy), 0.5)
    local clear = { x = here.exit.x + dx / d * 12, y = here.exit.y + dy / d * 12, z = obs.z }
    go(obs, clear, "clear of the way out")
    return
  end
  -- Out of deep water when idle in it: the client cannot read our breath yet,
  -- so fifteen seconds standing in water over our heads, out of a fight, sends
  -- us back to the last place we stood on the ground, sixty yards at most
  -- (dgh Blackfathom Deeps 2026-12-24 03:20-03:24: five deaths with no fight
  -- at one spot in the water, two of them after being raised there).
  -- With the breath timer read (wb.breath, client a8cdf32; rawget so older
  -- builds run on): half of it gone out of a fight, or fifteen seconds left
  -- in one, sends us back to the ground at once. The first reading of each
  -- dive is said, so the numbers can be checked against the server's.
  local breath = rawget(wb, "breath")
  local left, full
  if breath and not obs.dead and not obs.ghost then left, full = breath() end
  if type(left) == "number" and type(full) == "number" then
    -- Our own count from the dive's first reading, and the lower of the two:
    -- a reading that holds at full while we drown is not trusted (dgh BFD
    -- 2026-12-24 03:52-03:53: four drowned about 185 s after their first
    -- "180 of 180" line, none of them going up; the tank's reading stayed at
    -- 180 where the rogue drowned). The count starts afresh only after two
    -- seconds with no timer running.
    if type(memory.dive_at) ~= "number" or obs.tick < memory.dive_at then memory.dive_at = obs.tick end
    memory.dry_ticks = 0
    left = math.min(left, full - (obs.tick - memory.dive_at) / 4)
    if memory.breath_said ~= true then
      memory.breath_said = true
      say(obs, string.format("breath: %.0f of %.0f s, at %.0f %.0f %.0f", left, full, obs.x, obs.y, obs.z))
    end
    -- Back to the last place we breathed, newest first, passing over any
    -- we already stand at: the ground under deep water is no air (dgh BFD
    -- 2026-12-24 04:04-04:07: "out of the water for air" went to a point on
    -- the lake bed, the breath timer still running there; Ragdan drowned on
    -- it, and the others stood on it to the last seconds).
    local g
    if type(memory.airs) == "table" then
      for i = #memory.airs, 1, -1 do
        local a = memory.airs[i]
        if type(a) == "table" and type(a.x) == "number" and a.map == obs.map and field.gap(obs, a) > 4 and field.gap(obs, a) < 80 and
           not include("dive").vain(obs, a) then g = a break end
      end
    end
    -- None known: straight up, toward the surface.
    if not g then g = { x = obs.x, y = obs.y, z = obs.z + 15, map = obs.map } end
    if left < 15 or (not obs.in_combat and left < full / 2) then
      if memory.breath_out ~= true then
        memory.breath_out = true
        if type(memory.run) == "table" then count("breath_outs") end
        say(obs, string.format("out of the water for air: %.0f of %.0f s left, to %.0f %.0f %.0f", left, full, g.x, g.y, g.z))
      end
      -- A wall before it, and a way under being looked for: the search, and the
      -- dive it finds, have this tick. (dg4a, Blackfathom, 2026-12-26 13:58:28
      -- to 14:00:06: this rule began the search and came before it each tick, so
      -- not one question was put; Joxfay and Delzin drowned where they stood.)
      if include("dive").step(obs, say) then return end
      return go(obs, g, "out of the water for air")
    end
  elseif breath then
    -- Where we breathe: a short trail of such places, eight yards apart.
    if not obs.dead and not obs.ghost then
      if type(memory.airs) ~= "table" then memory.airs = {} end
      local last = memory.airs[#memory.airs]
      if not (type(last) == "table" and type(last.x) == "number" and last.map == obs.map and field.gap(obs, last) < 8) then
        memory.airs[#memory.airs + 1] = { x = obs.x, y = obs.y, z = obs.z, map = obs.map }
        if #memory.airs > 8 then table.remove(memory.airs, 1) end
      end
    end
    memory.dry_ticks = (type(memory.dry_ticks) == "number" and memory.dry_ticks or 0) + 1
    if memory.dry_ticks >= 8 then memory.breath_said, memory.breath_out, memory.dive_at = nil, nil, nil end
  end
  if include("dive").step(obs, say) then return end
  if wb.swimming and not obs.dead and not obs.ghost and not include("over_jump").falling(obs) then
    -- Ground only where no deep water lies over us (client 441b460:
    -- wb.water; dgh BFD 04:27: "ground" kept at the surface of the lake, and
    -- every fifteen seconds "out of the water ... to the ground" swam on the spot).
    local water = rawget(wb, "water")
    local depth = water and water(obs.x, obs.y, obs.z)
    -- One who breathes stays by a leader who stands dry: he waits for us
    -- there. (dg4h, Blackfathom, 2026-12-25 20:32-20:36: he on a dry patch in
    -- the shallows, the others at five yards sent back every fifteen seconds
    -- to the shore 38 yards off; each time "far", he paused, and the thirty
    -- seconds after which he looks for a way by water began anew.)
    local dry_leader = false
    if not leading and party[1] and type(left) ~= "number" and type(depth) == "number" then
      local m = member(obs, party[1])
      if m and m.in_view and not m.dead and type(m.z) == "number" and type(m.distance) == "number" and m.distance <= 15 then
        local his = water(m.x, m.y, m.z)
        dry_leader = not (type(his) == "number" and his >= 1.4)
      end
    end
    if not wb.swimming() and type(left) ~= "number" and not (type(depth) == "number" and depth >= 1.4) then
      memory.ground, memory.wet_since = { x = obs.x, y = obs.y, z = obs.z, map = obs.map }, nil
      include("dive").landed()
    elseif not obs.in_combat and not obs.moving and not dry_leader and not include("ashore").busy(obs) and
           (#include("to_body").bodies(obs) == 0) then   -- nor away from one we are to raise
      if type(memory.wet_since) ~= "number" or obs.tick < memory.wet_since then memory.wet_since = obs.tick end
      if include("dive").behind(obs, memory.ground) then memory.ground = nil end   -- the other side of the wall we dived under
      local g = memory.ground
      -- Already at it, or two minutes going there and still in the water:
      -- that ground is not one we get onto from here; dropped, said, and on
      -- with the rest (dgh Blackfathom 2026-12-24 13:19-14:16: the ground 3
      -- yards above us, "out of the water to -783 -69 -30, 3 yards" every
      -- tick for an hour, the leader doing nothing else).
      if type(g) == "table" and type(g.x) == "number" and obs.tick - memory.wet_since >= 60 and
         (field.gap(obs, g) < 4 or obs.tick - memory.wet_since >= 540) then
        say(obs, string.format("out of the water: the ground at %.0f %.0f %.0f, %.0f yards off, not got onto from here in %.0f s; going on",
                               g.x, g.y, g.z, field.gap(obs, g), (obs.tick - memory.wet_since) / 4))
        memory.ground, g = nil, nil
      end
      if obs.tick - memory.wet_since >= 60 and type(g) == "table" and type(g.x) == "number" and g.map == obs.map and field.gap(obs, g) < 60 then
        if memory.wet_said ~= memory.wet_since then
          memory.wet_said = memory.wet_since
          say(obs, string.format("out of the water: %.0f s standing in it, to the ground at %.0f %.0f %.0f", (obs.tick - memory.wet_since) / 4, g.x, g.y, g.z))
        end
        return go(obs, g, "out of the water")
      end
    else
      memory.wet_since = nil
    end
  end
  -- Told to stand by: nothing of our own, but we do not let ourselves be killed.
  if memory.resting_order then
    if obs.dead or obs.ghost then return end
    local foes = field.engaged(obs, field.ours(obs))
    if #foes > 0 then combat.fight(obs, foes[1]) end
    return
  end
  local role = role_of(obs)
  -- The most a healer of ours drank in one run, of 191 runs in our logs up to
  -- 26 December 2026: nine (Oulmir, the Slave Pens). Bought on the way.
  camp.potions = role == "healer" and 9 or nil
  -- In a group led by another of our own five (one left over when a client
  -- came back): leave it, so that our leader's invitation can land. A group
  -- led by anyone else is never left: Joel plays with these parties and may
  -- lead one (the harness does not tell a brain which characters are his).
  if not leading and #obs.party > 0 and obs.tick % 20 == 0 then
    local head = obs.is_leader and me or nil
    for _, m in ipairs(obs.party) do if m.is_leader then head = string.lower(m.name) end end
    local ours = false
    for _, n in ipairs(party) do if n == head then ours = true end end
    if head and head ~= party[1] and ours then
      say(obs, "leaving a group led by " .. head)
      wb.leave_party()
    end
  end
  -- A boss we see die is told to the leader, who may be dead or elsewhere:
  -- in Deadmines run 4 the rogue killed Greenskin after the wipe, and the
  -- leader went looking for him.
  if not leading and here and obs.tick % 4 == 0 then
    memory.told_down = memory.told_down or {}
    for _, unit in ipairs(obs.units) do
      if unit.dead and unit.hostile and not unit.is_player and not memory.told_down[unit.guid] then
        for _, stop in ipairs(here.stops) do
          if stop.boss == unit.entry then
            memory.told_down[unit.guid] = true
            wb.tell(party[1], "down " .. unit.entry)
          end
        end
      end
    end
  end
  if leading then
    if obs.dead or obs.ghost then
      -- A wipe is all five down; the tank alone down is a tank death. Both
      -- were wipes on the run line before (dga's Stockade run 3: wipes=5, of
      -- them two whole-party wipes and three lone tank deaths).
      if memory.died and (memory.died.map == here.map or memory.died.from == here.map) and not memory.wiped and #obs.party > 0 then
        local all = true
        for _, m in ipairs(obs.party) do
          local h = memory.heard[string.lower(m.name or "")]
          if not (m.dead or (h and h.dead)) then all = false end
        end
        if all then
          memory.wiped = true
          count("wipes")
          say(obs, "wipe: all five down")
          include("came_with").wiped(obs, say)
          include("events").out("wipe", obs.time, { fight = memory.run and memory.run.pulls or 0 })
        end
      end
      if obs.map == here.map and not memory.died then
        count("tank_deaths")
        -- The second time at the same place (fifty yards), the party holds
        -- there once it is back up, until told to go on.
        local last = memory.fell_at
        if party.escort and last and last.map == obs.map and field.gap(last, obs) < 50 then
          memory.halt = true
          say(obs, string.format("second wipe at %.0f %.0f %.0f: holding after this, go to carry on", obs.x, obs.y, obs.z))
        end
        memory.fell_at = { map = obs.map, x = obs.x, y = obs.y, z = obs.z }
      end
      -- The leader dead in it, the fight is over for him; no "over" line is written then.
      if type(memory.fighting) == "number" and memory.run then
        -- Who came, against how many were counted: these are the fights to learn from.
        local kinds, told = {}, {}
        for guid in pairs(type(memory.fought) == "table" and memory.fought or {}) do
          local u = find(obs.units, guid)
          local name = u and (u.name or tostring(u.entry)) .. (u.dead and " dead" or "") or "out of view"
          kinds[name] = (kinds[name] or 0) + 1
        end
        for name, n in pairs(kinds) do told[#told + 1] = string.format("%d %s", n, name) end
        table.sort(told)
        say(obs, string.format("fight %d lost its leader after %.1f s: counted %s, most at once %d; who came: %s", memory.run.pulls or 0, obs.time - memory.fighting,
                               tostring(memory.expect or "nothing"), memory.run.most or 0, #told > 0 and table.concat(told, ", ") or "nobody in view"))
        include("events").out("fight_over", obs.time, { fight = memory.run.pulls or 0, seconds = obs.time - memory.fighting, hp = 0, most = memory.run.most or 0, leader_died = true })
      end
      memory.fighting, memory.target, memory.expect = nil, nil, nil
      set_phase(obs, "down")
    elseif memory.phase == "down" then
      memory.wiped = nil
      set_phase(obs, "ready")
    end
    broadcast(obs)
  end
  if obs.dead or obs.ghost then return recover(obs) end
  release_word(obs)
  if party then raise.bars = here and obs.map == here.map and include("far_body").barred or nil end
  if party and here and obs.map == here.map and not party.escort and not memory.resting_order and
     include("far_body").step(obs, role_of(obs) == "healer" and raise.can(obs.class) and camp.known(({ [2] = "Redemption", [5] = "Resurrection", [7] = "Ancestral Spirit" })[obs.class] or "Revive") and true or
                               not leading and include("far_body").stand_in(obs, party), {
       reach = raise.reach or 60, say = say, tell = tell_all, go = function(p, why) go(obs, p, why) end,
       stop = function(o) memory.going = nil if o.moving then wb.stop() end end,
       dry = function(o) return o.power < o.max_power * 0.3 end, drink = function(o) return camp.consume(o, true) end,
       busy = function(o) return camp.aura(o.guid, "Drink") or camp.aura(o.guid, "Food") end }) then
    memory.waited, memory.branch = obs.tick, "to a far body"
    return
  end
  if here and obs.map == here.map and include("door_shut").step(obs, say) then return end
  calm(obs)
  memory.inside_map = here.map
  if obs.map == here.map then camp.heel(obs) end
  -- Taming is a channel of twenty seconds with the beast striking the
  -- tamer: the tamer presses nothing of its own until it is over, and the
  -- rest of us leave that beast alone (dgh, Tirisfal, 2026-12-25 04:23:
  -- Ragsyn pressed Tame Beast, the bat struck him, and the fight's own
  -- Auto Shot and Concussive Shot ended the tame; three bats so).
  if rawget(class, "taming") and obs.max_health and obs.max_health > 0 and obs.health / obs.max_health > 0.5 then
    local ok, at_it = pcall(class.taming, obs)
    if ok and at_it then
      memory.taming_out = obs.tick
      memory.branch = "taming"
      return
    end
  end
  field.led = nil   -- the order we are under, a fight or none (field.lua)
  if not leading and party and not party.escort then
    local o = memory.orders
    if type(o) == "table" and o.map == obs.map and type(o.time) == "number" and obs.time >= o.time and obs.time - o.time < 15 then field.led = o.phase end
  end
  if leading and party and not party.escort then field.led = "lead" end
  field.beside = party and here and not party.escort and obs.map == here.map and here.beside or nil   -- those of the place who fight beside us (field.lua, ours)
  if field.beside and leading then include("comes").stand(obs, here.stops[memory.stop], memory.run, here.beside, say) end
  local foes = with_summoners(obs, escorted(obs, unplanted(obs, spare_tamed(obs, field.engaged(obs, field.ours(obs), true)))))
  if leading and party and not party.escort then field.tell_aside(obs, tell_all) end
  -- A pack on another floor awake, its way to us through all the rest: out before they come (outrun.lua).
  if here and party and not party.escort and not party.once and
     include("outrun").step(obs, here, foes, leading, say, function(text)
       for i = 2, #party do wb.tell(party[i], text) end
     end, function() through(obs, here.exit, here.stops[1], "out before they come") end) then
    memory.waited = obs.tick
    memory.branch = "out before they come"
    return
  end
  if party and not party.escort then
    class.spared = function(guid, f)
      return include("held_back").bars(guid, f) or type(f) == "table" and include("taunts").names[f.name] and include("taunts").vain(obs, guid) or false
    end
    if include("held_back").watch(obs, foes, leading and say or nil) then include("held_back").quiet(obs, class, role == "healer") end
  end
  if leading and party.escort then hear_frames(obs) end
  if #foes > 0 and here and obs.map == here.map then include("bystander").calm(obs, foes) end   -- those who sit quiet beside it
  if here and obs.map == here.map and
     include("held_by").step(obs, foes, role ~= "healer" and shooter(obs), combat.fight, say, role == "healer") then memory.branch = "what holds us in combat" return end
  if leading and party and here and obs.map == here.map then include("kept_in").watch(obs, foes) end
  if here and party and not party.escort and not party.once and
     include("kept_in").step(obs, here, foes, raise.can(obs.class) and raise.known(obs.class), leading or role == "tank", say,
                             function() through(obs, here.exit, here.stops[1], "out of a combat with nobody") end,
                             leading and function(text) for i = 2, #party do wb.tell(party[i], text) end end or nil) then
    memory.waited = obs.tick
    memory.branch = "out of a combat with nobody"
    return
  end
  -- What the fight planted outlives it: off that first, and no walk over it, not
  -- to the body either. (Ourdan's five, the Underbog, 2026-12-26 18:49:00 to
  -- 18:49:16, from the recording: Hungarfen dead, all five ran to his body, six
  -- yards from a mushroom he had planted; it burst four seconds later, and its
  -- spores took 1,700 to 2,450 every two seconds from each. Four dead.)
  if #foes == 0 and here and obs.map == here.map and off_planted(obs, true) then
    memory.waited = obs.tick
    memory.branch = "off what the fight planted"
    return
  end
  if #foes == 0 and party and not leading and here and obs.map == here.map and include("key_holder").step(obs, say) then
    memory.waited = obs.tick
    memory.branch = "a door we have the key to"
    return
  end
  if party and include("uncurse").step(obs, camp, #foes > 0) then
    if #foes == 0 then memory.waited = obs.tick end
    memory.branch = "a curse to take off"
    return
  end
  -- A wound that only full health ends (class.lua, tend) comes before
  -- everything else once the fight is over: raising, loot, drink. (Rokmar, both
  -- fives, 2026-12-26 06:48: the tank dead of it 14 and 16 seconds after him.)
  if #foes == 0 and role == "healer" and include("afterburn").step(obs, camp) then   -- nor one whom the fight still kills
    memory.waited = obs.tick
    memory.branch = "one of ours still burns"
    return
  end
  if #foes == 0 and not obs.in_combat and rawget(class, "tend") and class.tend(obs) then
    memory.branch = "a wound to close"
    return
  end
  -- Outside, one far above us fights us (eight levels or more over us, not
  -- a player): nobody stands to it. Each of us goes fifty yards straight
  -- away from it, again and again, until it lets go; it cannot be killed
  -- and a healer is emptied on it. keep_off keeps us from walking up to
  -- one; this is for one that came all the same (a pet sent at it, a
  -- patrol). (The Alliance five at 32 outside the Scarlet Monastery,
  -- 2026-12-25 08:01:55 to 08:03:51: High Executor Derrington, level 61,
  -- fought for two minutes, the tank at 96%, the priest dry at 08:03:30
  -- and dead at 08:03:51.) Not the owner's party, not a raid.
  if here and obs.map ~= here.map and not party.escort and #foes > 0 and type(obs.level) == "number" and not obs.dead and not obs.ghost then
    local big
    for _, u in ipairs(foes) do
      if not u.is_player and type(u.level) == "number" and u.level >= obs.level + 8 and type(u.x) == "number" and type(u.y) == "number" and not big then big = u end
    end
    if big then
      local f = memory.flee
      if type(f) ~= "table" or f.guid ~= big.guid or type(f.at) ~= "number" or obs.time < f.at or obs.time - f.at > 60 then
        memory.flee = { guid = big.guid, at = obs.time }
        say(obs, string.format("%s (level %d) fights us, far above our %d: away from it, nobody stands to it", big.name or tostring(big.entry), big.level, obs.level))
      end
      memory.waited = obs.tick
      local dx, dy = obs.x - big.x, obs.y - big.y
      local d = math.sqrt(dx * dx + dy * dy)
      if d < 0.5 then dx, dy, d = 1, 0, 1 end
      go(obs, { x = obs.x + dx / d * 50, y = obs.y + dy / d * 50, z = obs.z }, "away from one far above us that fights us")
      return
    end
  end
  -- Held after a second wipe at one place: we defend ourselves, nothing more.
  if leading and memory.halt then
    if #foes > 0 then return tank_fight(obs, foes) end
    memory.waited = obs.tick
    if obs.moving then wb.stop() end
    if obs.tick % 1200 == 0 then say(obs, "holding after two wipes at one place") end
    return combat.upkeep(obs)
  end
  -- A quest item near by, for one of five who met by themselves (chance.lua).
  if party.single and here then
    local p = memory.phase
    if not leading then p = type(memory.orders) == "table" and memory.orders.phase end
    if include("chance").quest(obs, here.map, #foes == 0 and (p == "ready" or p == "walk"),
        function() return camp.aura(obs.guid, "Drink") or camp.aura(obs.guid, "Food") end) then memory.waited = obs.tick return end
  end
  if leading then lead(obs, foes) else follow(obs, foes, role) end
end

function on_message(peer, text)
  peer = string.lower(peer)
  if supply and supply.heard and supply.heard(peer, text) then return end   -- words about an order ("supply:")
  if camp.heard(peer, text) then return end
  if party and party.single and include("chance").heard(peer, text, party, leading) then return end
  if include("summon").heard(peer, text, party) then return end   -- words about a summons
  if party and not leading and include("outrun").heard(peer, party[1], text) then return end   -- out by the portal, all of us
  if string.sub(text, 1, 5) == "ammo " and include("ammo_home").heard(peer, text) then return end   -- arrows or bullets
  if string.match(text, "^lock %d+ ") then   -- the rogue's answer about a lock
    local l = memory.door and memory.door.lock
    if l then l.reply = text end
    wb.log(string.format("DG %.1f %s: %s", memory.now or 0, peer, text))
    return
  end
  local words = {}
  for w in string.gmatch(text, "%S+") do words[#words + 1] = w end
  if words[1] == "release" and party and (peer == party[1] or peer == party.healer or
     type(memory.heard[peer]) == "table" and memory.heard[peer].role == "healer") then
    if type(memory.died) == "table" then memory.died.told = peer end
    wb.log(string.format("DG %.1f told to release by %s", memory.now or 0, peer))
    return
  end
  if party and include("rise").heard(peer, text) then return end
  if party and include("seek").heard(peer, text) then return end
  if party and include("crossing").heard(peer, text, party[1], data.instances) then return end
  if party and (include("far_body").heard(peer, text) or include("fetch").heard(peer, text, party[1]) or include("sneaks").heard(text) or include("wakeful").heard(text)) then return end
  if party and include("soulstone").heard(peer, text) then return end
  if party and include("kept_in").heard(peer, text, party[1]) then return end
  if party and include("key_holder").heard(peer, text, party[1]) then return end
  if party and include("boss_body").heard(peer, text, memory.now) then return end
  if party and include("bank_trip").heard(peer, text, memory.now) then return end
  if words[1] == "by" and party and tonumber(words[2]) then
    if type(memory.lies_by) ~= "table" then memory.lies_by = {} end
    local was = memory.lies_by[peer]
    memory.lies_by[peer] = { level = tonumber(words[2]), name = table.concat(words, " ", 3), time = memory.now or 0,
                             told = type(was) == "table" and type(was.time) == "number" and (memory.now or 0) - was.time < 30 and was.told or nil }
    return
  end
  if words[1] == "aside" and words[2] and party and peer == party[1] and not leading then field.told_aside(words[2], memory.now or 0) return end
  if words[1] == "sapno" then memory.sap_no = { guid = words[2], why = table.concat(words, " ", 3), time = memory.now or 0 } return end
  if words[1] == "hi" then
    local before = memory.heard[peer]
    local seen = type(memory.death_seen) == "table" and memory.death_seen or nil   -- counted already, by the frames (below)
    if leading and before and not before.dead and words[4] == "1" and (tonumber(words[2]) == here.map or before.map == here.map) and not (seen and seen[peer]) then
      count("deaths")
      if memory.short_fight then count("short_rest_deaths") end
    end
    if seen and words[4] ~= "1" and seen[peer] ~= "lies" then seen[peer] = nil end
    memory.heard[peer] = { time = memory.now or 0, map = tonumber(words[2]), role = words[3], dead = words[4] == "1", busy = words[5] == "1", control = words[6] == "1", shackle = words[6] == "2", charm = words[6] == "3" or words[6] == "5", banish = words[6] == "4" or words[6] == "5",
                           close = words[7] == "1", needs = words[8] == "1", sap = words[9] == "1" or words[9] == "2", distract = words[9] == "2", short = words[10], dry = words[11] == "1",
                           unfit = words[13] ~= nil and words[13] ~= "-" and words[13] or nil, taming = words[14] == "1",
                           z = tonumber(words[16]), start = words[17], stocking = words[18] == "1", saddle = tonumber(words[19]) }
    -- Purses kept apart: the frames rebuild what is heard every tick.
    if tonumber(words[12]) then
      if type(memory.purses) ~= "table" then memory.purses = {} end
      memory.purses[peer] = { money = tonumber(words[12]), time = memory.now or 0, role = words[3], short = words[10], lacks = words[15] }
    end
  elseif words[1] == "fell" then
    -- The dead one's own word; counted once, by whichever comes first: this, "hi" or the frame.
    local h = memory.heard[peer]
    if type(memory.death_seen) ~= "table" then memory.death_seen = {} end
    if leading and here and tonumber(words[2]) == here.map and type(memory.run) == "table" and not (type(h) == "table" and h.dead) and not memory.death_seen[peer] then
      memory.death_seen[peer] = "fell"
      count("deaths")
      if memory.short_fight then count("short_rest_deaths") end
    end
  elseif words[1] == "cannot" and type(memory.died) == "table" then
    local died = memory.died
    if type(died.cannot) ~= "table" then died.cannot = {} end
    if not died.cannot[peer] then
      died.cannot[peer] = true
      wb.log(string.format("DG %.1f %s cannot raise us: not waited for", memory.now or 0, peer))
    end
  elseif words[1] == "st" and party and peer == party[1] then
    memory.orders = { time = memory.now or 0, phase = words[2], map = tonumber(words[3]), x = tonumber(words[4]), y = tonumber(words[5]),
                      z = tonumber(words[6]), target = words[7],
                      anchor = { x = tonumber(words[8]), y = tonumber(words[9]), z = tonumber(words[10]) }, sleeper = words[11], shop = words[12] == "1",
                      full = words[13] == "1", retreat = words[14] == "1", charmed = words[15] }
  elseif words[1] == "hs" and party and peer == party[1] and not leading and not include("whole").just_placed(memory.now) then
    -- The leader goes home by the stone to shop: so do we, from where we stand.
    local t = memory.last_tick
    local m = memory.home_by
    if type(t) == "number" and not (type(m) == "table" and type(m.since) == "number" and t >= m.since and t - m.since <= 360) then
      memory.home_by = { since = t, n = 0, heard = true, fight = words[2] == "fight" or nil }   -- where we stand is filled in at the next tick
    end
  elseif words[1] == "in" and party and peer == party[1] and not leading then
    local key = words[2]
    if type(key) == "string" and key ~= party.instance and type(data.instances[key]) == "table" and type(memory.run) == "table" then
      wb.log(string.format("DG %.1f instance %s: the leader's, ours was %s", memory.now or 0, key, tostring(party.instance)))
      set_instance(key)
    end
  elseif words[1] == "down" and leading and here and memory.run then
    local entry = tonumber(words[2])
    memory.run.down = memory.run.down or {}
    for _, stop in ipairs(here.stops) do
      if stop.boss == entry and not memory.run.down[entry] then
        memory.run.down[entry] = true
        include("next").slain(memory.run, memory.fought, entry)
        count("bosses")
        wb.log(string.format("DG %.1f boss down %s (seen by %s)", memory.now or 0, stop.name, peer))
        include("events").out("boss", memory.now, { name = stop.name, entry = stop.boss, fight = memory.run.pulls or 0, seen_by = include("events").name(peer) })
      end
    end
  elseif words[1] == "oom" and leading then
    memory.oom_who = peer
    memory.oom_at = memory.now or 0
    if memory.run and memory.fighting then count("oom_calls") end
    wb.log(string.format("DG %.1f %s: out of mana", memory.now or 0, peer))
  elseif words[1] == "fd" and type(words[2]) == "string" then   -- another of us funds them: not twice
    if type(memory.funded_heard) ~= "table" then memory.funded_heard = {} end
    memory.funded_heard[string.lower(words[2])] = memory.now or 0
  elseif words[1] == "mp" then include("share").heard(peer, words[2], memory.now, words[3], words[4])   -- a healer's mana potions
  elseif words[1] == "stone" then include("share").stone_heard(peer, words[2], memory.now)   -- one without a Healthstone
  elseif words[1] == "home" and party then include("homes").heard(peer, words[2], words[3], words[4], memory.now, words[5])
  elseif words[1] == "homes" and party and peer == party[1] and not leading then
    local h = include("by_home").answer(rawget(wb, "items") and wb.items() or {})
    if h then wb.tell(party[1], h) end
  elseif words[1] == "disband" and party and peer == party[1] then
    wb.leave_party()
  end
end

-- Messages carry no time of their own: stamp them with the last tick's.
-- Companions never stop (Joel). One alarm that knows nothing of the cause
-- (Thrall, 2026-12-24 14:30; dgh Blackfathom 13:19-14:16: Ragdan stood an
-- hour on one spot, every tick looking like work): the leader alive, out of
-- a fight, nobody dead, nobody drinking or waited for, not told to rest,
-- and within 5 yards of one place: at 90 s one line with the phase, the
-- last step decided and the last order; at 3 minutes what is kept for the
-- way is dropped and the next tick decides afresh; at 6 minutes PLACE US.
local function standstill(obs)
  local k = memory.tick_kind
  local waiting = type(k) == "string" and (string.find(k, "mana", 1, true) or string.find(k, "hurt", 1, true) or string.find(k, "busy", 1, true))
  -- At a shop stop the party trades, mends and trains: a wait, counted apart
  -- (dgh Orgrimmar 2026-12-24 14:52-14:55: "standing still" at the smith
  -- while four traded, and the way dropped at 3 minutes).
  if memory.phase == "shop" and not waiting then
    waiting, memory.wait_why = true, "shopping: the party at a stop"
  end
  if not waiting and include("ask").waiting(obs) then waiting, memory.wait_why = true, "short: not asking to be placed yet" end
  -- Waiting for one of ours at the hunter's lesson: a wait with its own end.
  local lw = memory.lesson_wait
  if not waiting and type(lw) == "table" and type(lw.seen) == "number" and obs.tick >= lw.seen and obs.tick - lw.seen < 8 then
    waiting, memory.wait_why = true, "a hunter of ours at its lesson"
  end
  -- Asked to be placed in the last five minutes: waiting for that (dga
  -- Ironforge 2026-12-24 16:45-16:47: PLACE US for Gnomeregan's door, then
  -- "standing still 90 s" on top of it).
  local asked = memory.place_asked
  -- A placement seen ends that wait: another map, or 200 yards from where
  -- we stood on the first look after asking (dg4h 2026-12-25 02:52:23: placed
  -- at the Caverns and "waiting 4 minutes … asked to be placed" there).
  if type(asked) == "number" then
    local pa = memory.place_at
    if type(pa) ~= "table" or pa.asked ~= asked or type(pa.x) ~= "number" or type(pa.y) ~= "number" then
      memory.place_at = { asked = asked, map = obs.map, x = obs.x, y = obs.y }
    elseif pa.map ~= obs.map or math.abs(pa.x - obs.x) + math.abs(pa.y - obs.y) > 200 then
      memory.place_asked, memory.place_at, asked = nil, nil, nil
    end
  end
  if not waiting and type(asked) == "number" and type(memory.now) == "number" and memory.now >= asked and memory.now - asked < 300 then
    waiting, memory.wait_why = true, "placing: asked to be placed"
  end
  local someone_dead = false
  for _, m in ipairs(obs.party or {}) do if m.dead then someone_dead = true end end
  local drinking = false
  for _, a in ipairs(obs.auras or {}) do
    if a.name == "Drink" or a.name == "Food" or a.name == "Refreshment" then drinking = true end
  end
  -- In combat by the server's word with no fight of ours for half a minute
  -- is no fight: it holds the alarm off no longer. (The Horde 23s in
  -- Shadowfang Keep, 2026-12-25 10:15:55 to 10:28:16: the leader shuffled a
  -- yard on one spot for twelve minutes after three brushes of 0.2 s with
  -- a Haunting Spirit, and neither this alarm nor the stall rule spoke.)
  local hollow = false
  if obs.in_combat and not memory.fighting and not obs.dead and not obs.ghost then
    local hc = memory.hollow_combat
    if type(hc) ~= "number" or obs.tick < hc then hc = obs.tick memory.hollow_combat = hc end
    hollow = obs.tick - hc >= 120
  else
    memory.hollow_combat = nil
  end
  if obs.dead or obs.ghost or (obs.in_combat and not hollow) or memory.fighting or memory.resting_order then
    memory.still, memory.still_wait = nil, nil
    return
  end
  -- Waits have an end too: for mana, the hurt, the busy, or one dead.
  -- Counted apart: one line at 4 minutes with who and what, PLACE US at 10
  -- (Thrall, 14:30: a caster without water, or one dead nobody can raise,
  -- would stand for ever and say nothing).
  if waiting or someone_dead or drinking then
    memory.still = nil
    local w = memory.still_wait
    if type(w) ~= "table" or type(w.tick) ~= "number" or obs.tick < w.tick then
      memory.still_wait = { tick = obs.tick }
      return
    end
    local secs = (obs.tick - w.tick) / 4
    -- One of ours dead on another map, where the instance's door cannot be
    -- walked to (instances.lua, outside.cut_off): a ghost that needs a hand.
    -- Asked for at two minutes, not ten (Thrall, 2026-12-24 18:31, after
    -- dga Gnomeregan 18:26-18:30: Degzan's ghost on the hill above the
    -- door, the lift not on the walking map, the four waiting inside).
    if secs >= 120 and not w.ghost_placed and here and here.outside and here.outside.cut_off then
      local ghosts = {}
      for _, m in ipairs(obs.party or {}) do
        local h = m.dead and m.name and type(memory.heard) == "table" and memory.heard[string.lower(m.name)]
        if type(h) == "table" and h.map and h.map ~= obs.map then ghosts[#ghosts + 1] = m.name end
      end
      if #ghosts > 0 then
        w.ghost_placed = true
        say(obs, place_us("a town") .. string.format("ghost with no way to the door (%s): %s; the others up at %.0f %.0f %.0f map %d: all of us in a town, please",
                                             tostring(here.outside.cut_off), table.concat(ghosts, ", "), obs.x, obs.y, obs.z, obs.map))
      end
    end
    if secs >= 240 or secs >= 600 then
      local dead = {}
      for _, m in ipairs(obs.party or {}) do if m.dead then dead[#dead + 1] = m.name or "?" end end
      local what = (#dead > 0 and ("dead: " .. table.concat(dead, ", ") .. "; ") or "") ..
                   tostring(memory.wait_why or (drinking and "drinking" or k or "?"))
      if secs >= 240 and not w.said then
        w.said = true
        say(obs, string.format("waiting 4 minutes at %.0f %.0f %.0f map %d: %s", obs.x, obs.y, obs.z, obs.map, what))
      end
      -- Not for the hunter's lesson: that wait has its own end (an hour and
      -- a half) and nobody is to place us out of it (the Horde 17s,
      -- 2026-12-25 10:29:42: "PLACE US husdan wc: waiting 10 minutes … (a
      -- hunter of ours at its lesson)", the hunter well and at its second quest).
      if secs >= 600 and not w.placed and memory.wait_why ~= "a hunter of ours at its lesson" then
        w.placed = true
        say(obs, place_us() .. string.format("waiting 10 minutes at %.0f %.0f %.0f map %d (%s): place us, please", obs.x, obs.y, obs.z, obs.map, what))
      end
    end
    return
  end
  memory.still_wait = nil
  local st = memory.still
  if type(st) ~= "table" or type(st.x) ~= "number" or st.map ~= obs.map or field.gap(obs, st) > 5 or obs.tick < st.tick then
    memory.still = { x = obs.x, y = obs.y, z = obs.z, map = obs.map, tick = obs.tick }
    return
  end
  local secs = (obs.tick - st.tick) / 4
  if secs >= 90 and not st.said then
    st.said = true
    say(obs, string.format("standing still 90 s at %.0f %.0f %.0f map %d: phase=%s, last step %s, last order %s",
                           obs.x, obs.y, obs.z, obs.map, tostring(memory.phase), tostring(memory.branch), tostring(memory.asked or "none")))
  end
  if secs >= 180 and not st.dropped then
    st.dropped = true
    memory.ground, memory.wet_since, memory.going, memory.landing, memory.cutoff = nil, nil, nil, nil, nil
    memory.anchor, memory.plan, memory.leash, memory.caller_corner, memory.caller_held = nil, nil, nil, nil, nil
    memory.unreachable, memory.nopath, memory.seek, memory.door = nil, nil, nil, nil
    say(obs, "standing still 3 minutes: what was kept for the way (ground, hold, road, anchor) dropped; deciding afresh")
  end
  if secs >= 360 and not st.placed then
    st.placed = true
    say(obs, place_us() .. string.format("standing still 6 minutes at %.0f %.0f %.0f map %d (phase %s): place us, please",
                                         obs.x, obs.y, obs.z, obs.map, tostring(memory.phase)))
  end
end

local think = decide
function decide(obs)
  memory.now = obs.time
  memory.last_tick = obs.tick
  if here and obs.map ~= here.map and include("by_lift").aboard(obs) then memory.waited, memory.going = obs.tick, nil return end
  -- A boss that turns into another in the fight (`turns_into` in its row) is
  -- its stop's boss still, alive and dead. (Stratholme, 2026-12-26 00:38:17:
  -- Dathrohan died as Balnazzar, no "boss down", and he was sought for two
  -- minutes.)
  for _, st in ipairs(here and here.stops or {}) do
    if st.turns_into then
      for _, u in ipairs(obs.units or {}) do if u.entry == st.turns_into then u.entry = st.boss end end
    end
  end
  if here and obs.map == here.map then include("rouse").mark(obs, here, leading and here.stops[memory.stop] or nil) end   -- neutral until struck, and this stop's to kill
  -- Our hearthstone under way was `memory.stone` until 2026-12-26, where the
  -- warlock's file keeps the tick of its Healthstone: with a stone refused left
  -- there, every tick under 40% health failed until death (Degvar, 00:23:56).
  if type(memory.stone) == "table" then memory.home_by, memory.stone = memory.home_by or memory.stone, nil end
  -- A bit of character (emotes.lua, the caster lead's): once a tick, before
  -- any early return. It takes no tick and presses no spell; guarded, so a
  -- fault in it costs a run nothing.
  pcall(function() include("emotes").tick(obs) end)
  if party and here then field.crowded(obs, say, camp.boss or nil) end   -- the list of units full: whoever fights ours farther off is put in
  -- What the approach wrapper looks the target up in (the leader too).
  memory.seen_units, memory.seen_objects, memory.seen_party = obs.units, obs.objects, obs.party
  if include("shut_doors").look(obs, here, leading) then memory.going = nil end
  include("mines").note(obs, here)
  include("whole").watch(obs)
  -- In no group: an invitation that came while no policy ran (a restart, a
  -- load) was never answered, the server holds it still and refuses every
  -- later one as "in a group already" (result 5), and it is not told to us.
  -- Declined; with none held it does nothing. Every other of the leader's
  -- invitations (form: each twenty ticks), so that one always gets through.
  -- (Laxbel, 2026-12-26: invited 07:52:51, the policy loaded 07:53:27, 266
  -- invitations refused, the run given up at the door 08:05:20.)
  if party and not leading and #obs.party == 0 and obs.tick % 40 == 0 then wb.decline_invite() end
  -- Up again: the death is over. Between dying and being a ghost we look alive
  -- for a moment: be sure first. Before the fight with players below, which
  -- takes the tick: three who stood up into one and fell again kept the first
  -- death's clock, and stood at the graveyard as "no nearer in three minutes"
  -- (Husdan's five, 2026-12-26 09:40:59).
  if type(memory.died) == "table" and not obs.dead and not obs.ghost then
    memory.died.alive = (memory.died.alive or 0) + 1
    if memory.died.alive > 12 then memory.died = nil end
  end
  -- Struck by players of the other side: before all else, whatever we were told.
  if party and here and include("fend").step(obs, combat.fight, say) then
    memory.waited, memory.fought_at = obs.tick, obs.time
    hello(obs)
    return
  end
  -- The tank alone in the water after what lives there: this before the
  -- breath, the way and the fight, till it is up again (lure.lua).
  if leading and party and here and type(memory.lure) == "table" and
     include("lure").swim(obs, here, field.engaged(obs, field.ours(obs)), lure_use) then
    hello(obs)
    return
  end
  -- Charges about to blow where we stand: out, fight or not (blast.lua).
  if party and here and include("blast").step(obs, here, go, say) then
    memory.waited = obs.tick
    hello(obs)
    return
  end
  -- Thrown up onto something with no way down: over the edge (down.lua).
  if party and here and obs.map == here.map and include("down").step(obs, { go = go, say = say, hands = leading or obs.class == 1 or obs.class == 4 }) then
    memory.waited = obs.tick
    hello(obs)
    return
  end
  if party and party.single and include("chance").step(obs, party, { leading = leading, here = here, tell_all = tell_all,
      foes = function(o) return field.engaged(o, field.ours(o), true) end, fight = combat.fight }) then return end
  -- A summons for one of ours far off (summon.lua): the portal opened,
  -- clicked, or taken; nothing of it in a fight.
  if party and here and not memory.resting_order and (include("summon").step(obs, party, me, say) or
     obs.map == here.map and not leading and not party.escort and include("own_steps").back(obs, (member(obs, party[1])), function(text) say(obs, text) end) or
     obs.map == here.map and not leading and include("summon").cut_off(obs, party, me, say)) then
    memory.waited = obs.tick
    hello(obs)
    return
  end
  -- Risen alone at a spirit healer, the leader more than 300 yards off or
  -- out of sight and we not at home: home by the stone, and from there by
  -- the road, not on foot from the graveyard with the sickness on us (the
  -- Horde 61s' hunter, 2026-12-25 10:02:18 to 10:03:37: risen at the
  -- graveyard 900 yards from its four, dead again sixty yards on). Once in
  -- half an hour; with no stone or its hour not over, the walk as before.
  if not leading and party and here and obs.map ~= here.map and not obs.dead and not obs.ghost and not obs.in_combat and
     -- A stone tried and refused (its hour not over) stays in memory as
     -- failed: that is no stone under way, and the stay at home holds all
     -- the same (the same hunter, 10:12:57 "its hour is not over", then
     -- risen again at home and off alone at 10:19, dead 10:21:04).
     (memory.home_by == nil or type(memory.home_by) == "table" and memory.home_by.failed) and memory.died == nil and
     camp.aura(obs.guid, "Resurrection Sickness") then
    local lead_m = member(obs, string.lower(party[1] or ""))
    local hm, hx, hy = wb.home()
    local at_home = type(hm) == "number" and hm == obs.map and type(hx) == "number" and type(hy) == "number" and
                    (hx - obs.x) ^ 2 + (hy - obs.y) ^ 2 < 200 * 200
    -- Far by the yards where they are known: a leader 69 yards off behind
    -- a rise is not in view and is not far (the same hunter, 12:12:08:
    -- risen at the spirit healer among its four, "the leader 69 yards
    -- off", home by the stone, ten minutes in the town, then across the
    -- Peninsula alone and dead 434 yards from the leader at 12:23:17).
    -- Through a dungeon's door: the yards to the door (whole.lua).
    local lead_gap = include("whole").lead_yards(obs, here, string.lower(party[1] or ""), lead_m)
    local lead_far = lead_gap == nil or lead_gap > 300
    if lead_m and lead_gap == nil and lead_m.in_view then lead_far = false end
    -- Yards that leap by hundreds between two looks: gone through a door,
    -- the word of the new map not here yet. Fifteen seconds for it. (dg5a,
    -- the Blood Furnace, 2026-12-25 18:59:58 to 19:00:01: the leader in,
    -- three of us 30 yards from the door, "the leader 3162 yards off", home
    -- by the stone and four minutes' walk back.)
    local lg = memory.lead_gap
    if type(lg) ~= "table" or type(lg.tick) ~= "number" or type(lg.gap) ~= "number" or obs.tick < lg.tick or obs.tick - lg.tick > 60 then lg = nil end
    local leapt = lg and (lead_gap and lead_gap - lg.gap > 300 and obs.tick or type(lg.leapt) == "number" and lg.leapt <= obs.tick and lg.leapt) or nil
    if lead_gap then memory.lead_gap = { tick = obs.tick, gap = lead_gap, leapt = leapt } end
    if leapt and obs.tick - leapt < 60 then lead_far = false end
    -- At home with the sickness and the leader far: we stay in the town
    -- until it is off us (ten minutes at most, its own length) and do not
    -- set out alone; struck, we fight as ever. (The same hunter, 10:12:52
    -- home by the stone, 10:14:45 dead 130 yards outside Thrallmar.)
    if at_home and lead_far then
      local sh = memory.sick_home
      if type(sh) ~= "table" or type(sh.since) ~= "number" or obs.tick < sh.since or obs.tick - sh.since > 7200 then
        sh = { since = obs.tick }
        memory.sick_home = sh
        say(obs, "at home with the sickness, ours far off: staying in the town until it is off us, ten minutes at most")
      end
      if obs.tick - sh.since < 2400 then
        include("summon").ask(obs, party, me, say)   -- meanwhile: ours may fetch us
        memory.waited = obs.tick
        hello(obs)   -- the party still hears us
        if obs.moving then wb.stop() end
        return
      end
    end
    if not at_home and lead_far and memory.home_by == nil and
       (type(memory.rose_alone) ~= "number" or obs.tick < memory.rose_alone or obs.tick - memory.rose_alone > 7200) then
      -- First a summons, by a warlock of ours: the stone took the Alliance
      -- 33s' mage 10,800 yards from its four (2026-12-25 12:55:20).
      if include("summon").ask(obs, party, me, say) then
        memory.waited = obs.tick
        hello(obs)
        if obs.moving then wb.stop() end
        return
      end
      memory.rose_alone = obs.tick
      memory.home_by = { since = obs.tick, map = obs.map, x = obs.x, y = obs.y, n = 0 }
      say(obs, string.format("risen alone with the sickness, %s: home by the hearthstone, then to ours by the road",
                             lead_gap and string.format("the leader %.0f yards off", lead_gap) or "the leader not in sight"))
    end
  end
  -- The leader's "hs" heard (home by the stone to shop): before all else, out of a fight.
  if memory.home_by ~= nil and not leading and stone_home(obs) then return end
  -- Input "flags <part of a name>": the unit_flags of each unit so named in
  -- sight, said once (Thrall, 2026-12-23: is the caged Sorcerer Ashcrombe
  -- attackable? No ctl command prints flags).
  if type(memory.flags_ask) == "string" then
    local found = 0
    for _, u in ipairs(obs.units) do
      if u.name and string.find(string.lower(u.name), memory.flags_ask, 1, true) then
        found = found + 1
        say(obs, string.format("flags: %s (entry %s) unit_flags=0x%x hostile=%s %.0f yards", u.name, tostring(u.entry), tonumber(u.unit_flags) or 0,
                               tostring(u.hostile), u.distance or -1))
      end
    end
    if found == 0 then say(obs, "flags: no unit named like " .. memory.flags_ask .. " in sight") end
    memory.flags_ask = nil
  end
  if obs.in_combat then memory.fought_at = obs.time end
  if party and party.raid then talents.role = role_of(obs) end   -- a raid's tanks and healers fill the trees of their part
  if talents.spend(obs) then return end      -- before all else: nobody walks into a fight with points unspent (27 Dec)
  memory.branch = "before following"   -- the steps of follow() name themselves
  -- Where a fresh process woke: inside, a run may be taken up (resume).
  -- A run already in memory (a reload, not a restart) is not one to take up:
  -- dga, 00:02, took up a run finished an hour before, and ended its own.
  if memory.woke == nil and here then
    memory.woke = obs.map == here.map and not (memory.run and memory.run.at) and "inside" or "outside"
  end
  -- A minute outside the instance, alive and on no corpse run: the kept run is
  -- abandoned (hearthed out, taken elsewhere). The instance may reset; a later
  -- restart inside starts afresh.
  -- Nor with Resurrection Sickness on us: a spirit healer's res after a death
  -- (dga, 2026-12-24 00:44: restarted as ghosts after a Gnomeregan wipe, the
  -- body out of reach from where the server put them, a spirit healer's res,
  -- and the kept run dropped a minute later; memory.died went with the restart).
  -- Nor on a supply trip: the leader keeps the run, marked as out (dga
  -- 09:00-09:01: out to mend at stop 4, the kept run dropped a minute later).
  -- Nor with the run still open for the leader, whatever he is out for: he goes
  -- back in to it. (Nexdan's five, the Deadmines, 2026-12-26: wiped 06:12:46,
  -- shopped, which was no "supply trip"; still waiting outside for the others
  -- at 06:23:51, the kept run dropped. Muradin's finding.)
  if leading and here and obs.map ~= here.map and memory.run and memory.run.at and not memory.run.done then
    memory.outside_since = nil
    if obs.tick % 20 == 0 then keep_run(obs) end
  elseif here and obs.map ~= here.map and not (obs.dead or obs.ghost or memory.died or camp.aura(obs.guid, "Resurrection Sickness")) then
    memory.outside_since = memory.outside_since or obs.time
    if obs.time - memory.outside_since > 60 and not memory.kept_dropped then
      local d = wb.kept and (wb.kept() or {}).dungeon
      -- One kept as out on a supply trip stays: a restart in town forgets
      -- the trip, not the run.
      if type(d) == "table" and d.out ~= true then
        wb.log("dungeon: a minute outside, alive: the kept run is dropped")
        drop_kept()
      end
      memory.kept_dropped = true
    end
  else
    memory.outside_since, memory.kept_dropped = nil, nil
  end
  memory.tick_kind = nil
  note_presses(obs)
  if leading and type(memory.run) == "table" then
    if type(memory.run.seen_dead) ~= "table" then memory.run.seen_dead = {} end
    for _, m in ipairs(obs.party) do
      local name = string.lower(m.name or "?")
      if m.dead and not memory.run.seen_dead[name] then
        memory.run.seen_dead[name] = true
        tank_story(obs, name .. " died")
        -- Counted when seen, once: one up again at once by a soulstone never
        -- says "dead". (Oulmir at Quagmirran, the Slave Pens, 2026-12-26
        -- 10:45:42: "run 4 end … deaths=0".)
        local h = memory.heard[name]
        if not party.escort and here and obs.map == here.map and type(h) == "table" and h.map == here.map and not h.dead and
           not (type(memory.death_seen) == "table" and memory.death_seen[name]) then
          if type(memory.death_seen) ~= "table" then memory.death_seen = {} end
          memory.death_seen[name] = "lies"
          count("deaths")
          if memory.short_fight then count("short_rest_deaths") end
        end
      elseif not m.dead then
        memory.run.seen_dead[name] = nil
        if type(memory.death_seen) == "table" and memory.death_seen[name] == "lies" then memory.death_seen[name] = "up" end
      end
    end
  end
  if party and here and not obs.dead and not obs.ghost then
    include("shut").keep(obs, here, type(memory.run) == "table" and memory.run.down, say,
                         obs.in_combat and obs.map == here.map and field.engaged(obs, field.ours(obs)) or nil)
    -- One about to burst is stunned by it and has no target: no enemy of the
    -- fight, and the fight "over" (Keli'dan, 2026-12-25 19:05:50 to
    -- 19:05:55). So it is looked for here among all in sight, in any phase.
    if here.map == obs.map and here.bursts and include("burst").off(obs, obs.units, here, obs.class == 1 or obs.class == 4, go, say) then
      budget(obs)
      hello(obs)
      return
    end
  end
  if memory.order_check and type(obs.items) == "table" and #obs.items > 0 then   -- before anybody is placed (Uther, 2026-12-26)
    memory.order_check = nil
    local lack = camp.unfit(obs)
    if lack ~= "-" then say(obs, string.format("not fit for %s: %s%s", here and here.name or "a dungeon", string.find(lack, "a", 1, true) and "no ammunition for the ranged weapon" or "",
                                               string.find(lack, "b", 1, true) and (lack == "b" and "a worn piece is broken" or ", a worn piece is broken") or "")) end
  end
  local result = think(obs)
  budget(obs)
  if leading then standstill(obs) end
  return result
end

-- The leader's word in every tick that ended before its place in the order of
-- things (a swim, players on us, air, water, a trade, a summons: some twenty
-- ways out). Silent, the last word stands, and after six seconds none:
-- "ready" was the last they had, and all four swam in after the tank (dg4a,
-- Blackfathom, 2026-12-26 14:02:01; two had drowned in there at 14:00). Not
-- while told to rest: that holds the leader alone.
do
  local inner = decide
  function decide(obs)
    local result = inner(obs)
    if leading and party and here and type(memory.phase) == "string" and not memory.resting_order and memory.spoke ~= obs.tick then broadcast(obs) end
    return result
  end
end

function on_invite(name)
  if party and string.lower(name) == party[1] and not memory.resting_order then wb.accept_invite() else wb.decline_invite() end
end

function on_input(text)
  if string.match(text, "^flags .+") then memory.flags_ask = string.lower(string.sub(text, 7)) return end
  if text == "thrown" then include("down").told() return end
  if talents.input(text) then return end      -- "talents five": the build our points go to (talents.lua)
  if include("hold").trial(text) then return end
  if text == "trace" then memory.trace_till = (memory.last_tick or 0) + 240 return end
  if string.match(text, "^party ") then   -- "party <tank> <healer> <three more> <dungeon>": one run together (chance.lua)
    local five, why = include("chance").order(text, data, me)
    if not five then error(why, 0) end
    party, leading, here = five, five[1] == me, data.instances[five.instance]
    camp.tank = leading   -- as at the load above, which knew no party yet: a chance five's tank was none for the shops, its spare shield and sword goods
    memory.heard, memory.stop, memory.run, memory.phase = {}, 1, { n = 0 }, nil
    camp.run_drinks = include("places").drinks(here)
    wb.log("DG party by word: " .. table.concat(five, " ") .. ", " .. five.instance .. (leading and "; we lead" or ""))
    return
  end
  local mm, mx, my, mz = string.match(text, "^meet (%d+) (%-?[%d.]+) (%-?[%d.]+) (%-?[%d.]+)$")
  if mm then   -- the healer: where an artisan comes to sell by hand; "meet off" ends it
    memory.meet = { map = tonumber(mm), x = tonumber(mx), y = tonumber(my), z = tonumber(mz) }
    memory.meet_given = true
    wb.log(string.format("supply: meet set at map %s %s %s %s", mm, mx, my, mz))
    return
  elseif text == "meet off" then memory.meet, memory.meet_given = nil, true return end
  if text == "rest" then memory.resting_order = true wb.stop() wb.stop_attack()
  elseif text == "go" then memory.resting_order, memory.halt, memory.progress = nil, nil, nil   -- the rest was no lack of progress
  elseif text == "fresh" then   -- to the leader, outside: the run under way ends, the party disbands and forms again (a new copy)
    memory.fresh = true
  elseif text == "sap on" or text == "sap off" then   -- to the leader (sap_on())
    memory.sap_on = text == "sap on"
    local k = rawget(wb, "kept") and wb.kept()
    k = type(k) == "table" and k or {}
    k.sap = memory.sap_on or nil
    if rawget(wb, "keep") then wb.keep(k) end
  elseif text == "noshop" then   -- to the leader: no trip to the smith this time
    memory.shop = false
    -- and a supply trip on is over: else inside it sends us out again at
    -- once (dga 09:46, placed at Gnomeregan's door before the trip's last
    -- stop, in and out of the door every 20 s).
    if memory.resupply then wb.log("DG noshop: the supply trip over, back in as we are") end
    memory.resupply = nil
  elseif text == "shop" then   -- to anyone: go to the smith again now, even if just there
    memory.traded, memory.drew, memory.shop = nil, nil, nil
    memory.aside = nil   -- a smith set aside at the last stop is tried again (dgh Orgrimmar 14:51)
    -- and the round "already made since the last run" is asked again: a
    -- round cut short left three untrained with nothing to send the leader
    -- round once more (dgh Orgrimmar 2026-12-25 02:41).
    memory.start_shop, memory.shopped_kept, memory.shop_far = nil, nil, nil
    keep_shopped(nil)
  elseif text == "shops" then   -- logs the smith nearest us and who sells water and arrows by it
    local smith = (wb.services(4096, 0, 1) or {})[1]
    if not smith then wb.log("shops: no smith on this map") return end
    wb.log(string.format("shops: smith %d at %.0f %.0f, %.0f yards", smith.entry, smith.x, smith.y, smith.distance))
    for _, e in ipairs({ 159, 1179, 1205, 1708, 2512, 2515, 2516, 2519 }) do
      local out = {}
      for _, p in ipairs(wb.sellers(e, 6) or {}) do
        out[#out + 1] = string.format("%d@%.0f", p.entry, math.sqrt((p.x - smith.x) ^ 2 + (p.y - smith.y) ^ 2))
      end
      wb.log("shops: item " .. e .. " sold by " .. (#out > 0 and table.concat(out, " ") or "nobody"))
    end
  elseif text == "bench" then   -- make room for a guest
    memory.resting_order = true wb.stop() wb.stop_attack() wb.leave_party()
  elseif string.match(text, "^guest %a+$") then   -- to the leader: who plays along by hand, or "none"
    local name = string.lower(string.match(text, "^guest (%a+)$"))
    memory.guest, memory.guest_wait = name ~= "none" and name or nil, 0
  elseif string.match(text, "^instance %S+$") then   -- to the leader: the next run is there; the one under way ends
    local key = string.match(text, "^instance (%S+)$")
    if not data.instances[key] then error("no such instance: " .. key) end
    set_instance(key, true)
    memory.order_check = true   -- what we lack for it, said at our next tick
  elseif string.match(text, "^forget caller %d+$") then   -- a caller learned wrongly: out of the run and the kept file
    local entry = tonumber(string.match(text, "%d+$"))
    for _, key in ipairs({ "callers", "fleers", "ran_off" }) do
      if type(memory.run) == "table" and type(memory.run[key]) == "table" then memory.run[key][entry] = nil end
      local k = wb.kept and wb.kept()
      if type(k) == "table" and type(k[key]) == "table" and k[key][tostring(entry)] then
        k[key][tostring(entry)] = nil
        wb.keep(k)
      end
    end
    memory.kept_callers = nil
    include("ran_off").again()
    if type(memory.caller_seen) == "table" then memory.caller_seen["callers:" .. entry], memory.caller_seen["fleers:" .. entry] = nil, nil end
    wb.log(string.format("dungeon: caller %d forgotten", entry))
  elseif string.match(text, "^stop %d+$") then   -- the leader takes up the route there
    -- Sent back in a run for a boss still up: on from where we were once it is
    -- over, as when we go back by ourselves. (dg4h in Blackfathom, 2026-12-25
    -- 17:21: "stop 2" by hand for Lady Sarevess; she fell, and they went to
    -- Gelihast's place, dead forty minutes, into a pool with no way out of it.)
    local n, was, r = tonumber(string.match(text, "%d+")), memory.stop, memory.run
    local s = here and here.stops[n]
    local boss = n
    if s and s.click and here.stops[n + 1] then boss, s, memory.chore = n + 1, here.stops[n + 1], nil end   -- a lever: for the boss behind it
    if type(r) == "table" and r.at and not r.done and type(was) == "number" and n < was and s and s.boss and
       not (type(r.down) == "table" and r.down[s.boss]) then
      r.resume = type(r.backing) == "number" and type(r.resume) == "number" and r.resume or was
      r.backing = boss
    end
    memory.stop, memory.door = n, nil
  else error("unknown input: " .. text) end
end
