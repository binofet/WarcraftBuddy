-- Alterac Valley, played by every character on both sides from this one file.
--
-- The battle is won by killing the enemy general, and each of the enemy's
-- four towers still standing keeps a lieutenant beside him. So a side splits
-- into squads: one per tower to take its banner and hold it for the four
-- minutes until it burns, a strike force for the captain, a few for the
-- graveyards beside the general (whoever dies there comes back there), and
-- whoever is nearest answers when one of our own places is assaulted. When
-- the towers are down everyone gathers beside the general and goes in at once.
--
-- The raid leader does the splitting. Everyone reports to them every two
-- seconds (place, health, class, enemies in sight) and gets an order back: a
-- place and what to do there. The plan is worked out afresh each time from
-- those reports and the world states, and people keep the job they have
-- unless something more pressing is short of hands. A character that hears
-- nothing for a while makes the same plan for itself alone.
--
-- On the road nobody stops for a fight from the saddle; at the objective they
-- fight whoever is on the same floor and near the banner.
--
--   wb ctl <name> brain use lua:/path/to/alterac.lua
--   wb ctl <name> brain input rest | go
--   wb ctl <name> brain input plan     -- log the order held and, for the leader, the head count of every job

memory = memory or {}
if memory.deaths == nil then memory.deaths = 0 end
memory.queued_at = memory.queued_at or -100
memory.tried = memory.tried or {}
memory.reports = memory.reports or {}   -- leader: name -> last report
memory.jobs = memory.jobs or {}         -- leader: name -> job key

local combat = include("combat")
local busy, fight = combat.busy, combat.fight

local ALTERAC = 1
local PREPARE = 120        -- seconds from the start of a match until the gates open
local START = { alliance = { x = 873.0, y = -491.0 }, horde = { x = -1437.0, y = -610.0 } }
-- Every banner: where it stands, whose it is at the start, and the four world
-- states that say who has it now, in the order alliance holds, alliance
-- assaulted, horde holds, horde assaulted. A tower "held" by the other side
-- has burned down.
local NODE = {
  firstaid         = { x = 638.6,   y = -32.4,  z = 46.1,  home = "alliance", states = { 1325, 1326, 1327, 1328 } },
  stormpike_grave  = { x = 669.0,   y = -294.1, z = 30.3,  home = "alliance", states = { 1333, 1335, 1334, 1336 } },
  stonehearth_grave = { x = 77.8,   y = -404.7, z = 46.8,  home = "alliance", states = { 1302, 1304, 1301, 1303 } },
  snowfall         = { x = -202.6,  y = -112.7, z = 78.5,  home = "nobody",   states = { 1341, 1343, 1342, 1344 } },
  iceblood_grave   = { x = -612.0,  y = -396.2, z = 60.8,  home = "horde",    states = { 1346, 1348, 1347, 1349 } },
  frostwolf_grave  = { x = -1082.5, y = -346.8, z = 54.9,  home = "horde",    states = { 1337, 1339, 1338, 1340 } },
  frostwolf_hut    = { x = -1402.2, y = -307.4, z = 89.4,  home = "horde",    states = { 1329, 1331, 1330, 1332 } },
  dunbaldar_south  = { x = 553.8,   y = -78.7,  z = 51.9,  home = "alliance", tower = true, states = { 1361, 1375, 1370, 1378 } },
  dunbaldar_north  = { x = 674.0,   y = -143.1, z = 63.7,  home = "alliance", tower = true, states = { 1362, 1374, 1371, 1379 } },
  icewing_bunker   = { x = 203.3,   y = -360.4, z = 56.4,  home = "alliance", tower = true, states = { 1363, 1376, 1372, 1380 } },
  stonehearth_bunker = { x = -152.4, y = -441.8, z = 40.4, home = "alliance", tower = true, states = { 1364, 1377, 1373, 1381 } },
  iceblood_tower   = { x = -571.9,  y = -262.8, z = 75.0,  home = "horde",    tower = true, states = { 1368, 1390, 1385, 1395 } },
  tower_point      = { x = -768.9,  y = -363.7, z = 90.9,  home = "horde",    tower = true, states = { 1367, 1389, 1384, 1394 } },
  frostwolf_etower = { x = -1302.9, y = -317.0, z = 113.9, home = "horde",    tower = true, states = { 1366, 1388, 1383, 1393 } },
  frostwolf_wtower = { x = -1297.5, y = -266.8, z = 114.2, home = "horde",    tower = true, states = { 1365, 1387, 1382, 1392 } },
}
local STATE = { "alliance", "alliance_assault", "horde", "horde_assault" }
-- The enemy's places, by whose side attacks them: towers in the order they are
-- manned, graveyards nearest the general first.
local TOWERS = {
  alliance = { "frostwolf_etower", "frostwolf_wtower", "tower_point", "iceblood_tower" },
  horde    = { "dunbaldar_south", "dunbaldar_north", "icewing_bunker", "stonehearth_bunker" },
}
local GRAVES = {
  alliance = { "frostwolf_hut", "frostwolf_grave" },
  horde    = { "firstaid", "stormpike_grave" },
}
local CAPTAIN = {
  alliance = { name = "Galvangar", entry = 11947, x = -545.2, y = -165.4, z = 57.8 },
  horde    = { name = "Balinda",   entry = 11949, x = -57.8,  y = -286.6, z = 15.6 },
}
local GENERAL = {
  alliance = { name = "Drek'Thar", entry = 11946, x = -1370.9, y = -219.8, z = 98.4 },
  horde    = { name = "Vanndar",   entry = 11948, x = 722.4,   y = -11.0,  z = 50.6 },
}
local RALLY = { alliance = "frostwolf_hut", horde = "firstaid" }

local HOLD_S = 240          -- how long an assaulted place takes to turn
local TOWER_SQUAD = 5
local STRIKE_FORCE = 12     -- for the captain
local MOST_DEFENDERS = 12
local PUSH_WITH = 22        -- gathered at the rally point before the general is attacked, its graveyard ours
local PUSH_ANYWAY = 30      -- or this many without the graveyard
local PUSH_WITH_80 = 28     -- a general of the highest bracket kills with a single blow: go in all at once
local WAIT_FOR_ALL = 90     -- seconds outside before three quarters of the living will do
local TOO_FEW = 8           -- a push with fewer than this inside for 10 s is over
local NEARLY = 30           -- unless the general is below this many percent: then everyone keeps coming
local PUSH_FORCE = 36       -- sent for the general once his towers are down
local DEFEND_FROM = 700     -- nobody is called back from further than this to defend
local GUARDS = 12           -- most that stand by our own general when he is attacked
local GUARD_FROM = 400      -- and only those already this near him
local STALE_S = 15          -- a report or an order older than this counts for nothing
local HEALER = { [2] = true, [5] = true, [7] = true, [11] = true }

local function state(node)
  for column, id in ipairs(node.states) do
    if wb.world_state(id) == 1 then return STATE[column] end
  end
  return "nobody"
end

local function distance2(a, b) return (a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 end
local function within(a, b, yards) return distance2(a, b) <= yards * yards end

-- Notes what the world states alone do not say: how long each place has been
-- assaulted, and that a captain died (his side loses a hundred at one stroke).
local function watch(obs)
  memory.since = memory.since or {}
  for key, node in pairs(NODE) do
    local now, seen = state(node), memory.since[key]
    if not seen or seen.state ~= now then memory.since[key] = { state = now, at = obs.time } end
  end
  local left = { alliance = wb.world_state(3127) or 0, horde = wb.world_state(3128) or 0 }
  local before = memory.left
  if before then
    if before.alliance - left.alliance >= 100 then memory.balinda_dead = true end
    if before.horde - left.horde >= 100 then memory.galvangar_dead = true end
  end
  memory.left = left
end

local function captain_dead(me)
  return me == "alliance" and memory.galvangar_dead or me == "horde" and memory.balinda_dead or false
end

-- ---------------------------------------------------------------- the plan

-- Everything that wants people right now, most pressing first:
-- { key, task, place, need }. `enemies(place)` is how many were reported there.
local function wanted(me, them, now, enemies, pushing)
  local jobs, burned, turning = {}, 0, 0
  local function add(key, task, place, need, reach)
    jobs[#jobs + 1] = { key = key, task = task, place = place, need = need, reach = reach }
  end
  for _, key in ipairs(TOWERS[me]) do
    if state(NODE[key]) == me then burned = burned + 1 end
  end
  -- Our own general under attack: whoever is at home, or has just come back to
  -- life there, stands by him before anything else.
  local raiders = math.max(enemies(GENERAL[them]), enemies(NODE[RALLY[them]]))
  if raiders >= 5 then add("home", "guard", GENERAL[them], math.min(raiders, GUARDS), GUARD_FROM) end
  for _, key in ipairs(TOWERS[me]) do
    if state(NODE[key]) == me .. "_assault" then turning = turning + 1 end
  end
  -- With his towers down the general is all that matters: gather, then go in.
  -- (All but one and nothing more about to fall will do.)
  local ready = burned == 4 or (burned == 3 and turning == 0)
  if pushing then add("general", "general", GENERAL[me], PUSH_FORCE)
  elseif ready then add("rally", "rally", NODE[RALLY[me]], PUSH_FORCE) end
  for _, key in ipairs(TOWERS[me]) do
    local node, held = NODE[key], state(NODE[key])
    if held == me .. "_assault" then
      add(key, "hold", node, math.min(TOWER_SQUAD - 1 + enemies(node), 9))
    elseif held ~= me then
      add(key, "capture", node, math.min(TOWER_SQUAD + enemies(node), 9))
    end
  end
  -- Our own places under assault, while there is still time to get there.
  local spare = MOST_DEFENDERS
  for _, list in ipairs({ TOWERS[them], GRAVES[them] }) do
    for _, key in ipairs(list) do
      local since = memory.since and memory.since[key]
      if state(NODE[key]) == them .. "_assault" and spare > 0 and now - (since and since.at or now) < HOLD_S - 25 then
        local need = math.min(4 + enemies(NODE[key]), 8, spare)
        spare = spare - need
        add(key, "capture", NODE[key], need, DEFEND_FROM)
      end
    end
  end
  for _, key in ipairs(GRAVES[me]) do
    local held = state(NODE[key])
    if held == me .. "_assault" then add(key, "hold", NODE[key], 3)
    elseif held ~= me then add(key, "capture", NODE[key], TOWER_SQUAD + math.min(enemies(NODE[key]), 4)) end
  end
  if not ready and not captain_dead(me) then add("captain", "kill", CAPTAIN[me], STRIKE_FORCE) end
  return jobs, burned, turning, ready
end

-- Gives every reported character a job. `reports`: name -> { x, y, alive,
-- class, enemies, at }; `held`: name -> the job key they had. Returns
-- name -> job, and the jobs with their head counts.
local function plan(me, them, now, reports, held)
  local function enemies(place)
    local most = 0
    for _, r in pairs(reports) do
      if r.enemies > most and within(r, place, 45) then most = r.enemies end
    end
    return most
  end
  local rally, general = NODE[RALLY[me]], GENERAL[me]
  local up, gathered, inside, weakest = 0, 0, 0, 100
  for _, r in pairs(reports) do
    if r.alive then
      up = up + 1
      if within(r, rally, 60) or within(r, general, 60) then gathered = gathered + 1 end
      if within(r, general, 45) then
        inside = inside + 1
        weakest = math.min(weakest, r.boss or 100)
      end
    end
  end
  local jobs, burned, turning, ready = wanted(me, them, now, enemies, memory.pushing)
  -- Go in when enough of us stand outside. The general kills one of us every
  -- second or two, so what wins is that the dead come back at the graveyard
  -- next door and run in again while he is still hurt. Once only a few are
  -- left with him they die one by one for nothing (only a player's kill costs
  -- reinforcements, so that could go on for ever): then everyone gathers again.
  local top = (memory.level or 0) > 70
  if inside >= TOO_FEW or inside > 0 and weakest < NEARLY then memory.inside_at = now end
  if memory.pushing then
    if now - (memory.inside_at or now) > 10 and (gathered < PUSH_WITH or top) then
      memory.pushing, memory.waiting = false, now
    end
  elseif ready then
    memory.waiting = memory.waiting or now
    local need = state(rally) == me and (top and PUSH_WITH_80 or PUSH_WITH) or PUSH_ANYWAY
    if not top or now - memory.waiting > WAIT_FOR_ALL then need = math.min(need, math.max(up * 0.75, 3)) end
    if gathered >= need then
      memory.pushing, memory.inside_at, memory.waiting = true, now + 20, nil     -- time to run in
    end
  end

  local given, free = {}, {}
  for name, r in pairs(reports) do
    if r.alive then free[name] = r end     -- the dead come back somewhere else: they are placed afresh
  end
  local function take(job, name)
    given[name], free[name] = job, nil
    job.have = (job.have or 0) + 1
  end
  for _, job in ipairs(jobs) do
    job.have = 0
    -- Whoever is on it already, nearest first, then the nearest others.
    while job.have < job.need do
      local best, least
      for name, r in pairs(free) do
        local d = math.sqrt(distance2(r, job.place))
        local far = job.reach and d > job.reach
        if held[name] == job.key then d = d - 400 end
        if job.have == 1 and HEALER[r.class] then d = d - 80 end       -- a healer in every squad
        if not far and (not best or d < least or (d == least and name < best)) then best, least = name, d end
      end
      if not best then break end
      take(job, best)
    end
  end
  -- Everyone left over: beside the general once the towers are done or nearly
  -- so, otherwise thicken the holds, the thinnest first.
  local rest = { key = "rally", task = memory.pushing and "general" or "rally",
                 place = memory.pushing and general or rally, need = 0, have = 0 }
  if memory.pushing then rest.key = "general" end
  local holds = {}
  for _, job in ipairs(jobs) do
    if job.key ~= "general" and job.key ~= "rally" and job.key ~= "captain" and
       (not job.reach) then holds[#holds + 1] = job end
  end
  local names = {}
  for name in pairs(free) do names[#names + 1] = name end
  table.sort(names)
  for _, name in ipairs(names) do
    local job = rest
    if not ready and #holds > 0 then
      job = nil
      for _, h in ipairs(holds) do
        local d = h.have * 120 + math.sqrt(distance2(free[name], h.place)) - (held[name] == h.key and 300 or 0)
        if not job or d < job.cost then job = h h.cost = d end
      end
    end
    take(job, name)
  end
  jobs[#jobs + 1] = rest
  return given, jobs
end

local function place_of(key, me)
  if key == "captain" then return CAPTAIN[me] end
  if key == "general" then return GENERAL[me] end
  if key == "home" then return GENERAL[me == "alliance" and "horde" or "alliance"] end
  if key == "rally" then return NODE[RALLY[me]] end
  return NODE[key]
end

local function enemies_near(obs)
  local n = 0
  for _, unit in ipairs(obs.units) do
    if unit.is_player and unit.hostile and not unit.dead and unit.distance < 45 then n = n + 1 end
  end
  return n
end

-- Whether the server has lost track of us (issue 15). For some logins it goes on
-- believing the character is still in the starting cave: whatever it
-- does out here reaches nobody. It shows as teammates "in view" a valley away.
local function lost(obs)
  for _, unit in ipairs(obs.units) do
    if unit.is_player and unit.distance > 500 then return true end
  end
  return false
end

-- Reports to the leader, and as the leader answers everyone. Returns this
-- character's own order: a job key and a task.
-- How much of his health the general we are after has left, in percent; 100 when out of sight.
local function boss_health(obs, me)
  for _, unit in ipairs(obs.units) do
    if unit.name and unit.max_health > 0 and not unit.is_player and string.find(unit.name, GENERAL[me].name, 1, true) then
      return math.ceil(unit.health * 100 / unit.max_health)
    end
  end
  return 100
end

local function command(obs, me, them, alive)
  if alive and lost(obs) then alive = false end      -- the plan must not count on us
  local mine = { x = obs.x, y = obs.y, alive = alive, class = obs.class, enemies = alive and enemies_near(obs) or 0,
                 boss = boss_health(obs, me), at = obs.time }
  local beat = (obs.tick + (tonumber(string.sub(obs.guid, -2), 16) or 0)) % 8 == 0
  if obs.is_leader then
    if beat or not memory.order then
      local reports = { [""] = mine }
      for name, r in pairs(memory.reports) do
        if obs.time - r.at < STALE_S and r.at <= obs.time then reports[name] = r else memory.reports[name] = nil end
      end
      local given, jobs = plan(me, them, obs.time, reports, memory.jobs)
      memory.board = jobs
      local fallen = (memory.balinda_dead and "b" or "") .. (memory.galvangar_dead and "g" or "") .. "-"
      for name in pairs(reports) do
        local job = given[name]
        memory.jobs[name] = job and job.key or nil
        if name == "" then memory.order = job and { key = job.key, task = job.task } or memory.order
        elseif job then wb.tell(name, "av order " .. job.key .. " " .. job.task .. " " .. fallen) end
      end
      if memory.order then memory.order.at = obs.time end
    end
  elseif beat then
    for _, member in ipairs(obs.party) do
      if member.is_leader then
        wb.tell(string.lower(member.name), string.format("av report %.0f %.0f %d %d %d %d", mine.x, mine.y,
                                                         alive and 1 or 0, mine.class, mine.enemies, mine.boss))
      end
    end
  end
  local order = memory.order
  if (not order or obs.time - order.at > STALE_S or order.at > obs.time) then
    -- Nobody is leading: the same plan, for ourselves alone.
    local given = plan(me, them, obs.time, { [""] = { x = obs.x, y = obs.y, alive = true, class = obs.class, enemies = 0 } },
                       { [""] = order and order.key })
    local job = given[""]
    if job then order = { key = job.key, task = job.task, at = obs.time } memory.order = order end
  end
  return order
end

function on_message(peer, text)
  local x, y, alive, class, enemies, boss = string.match(text, "^av report (%-?%d+) (%-?%d+) (%d) (%d+) (%d+) ?(%d*)$")
  if x then
    memory.reports[peer] = { x = tonumber(x), y = tonumber(y), alive = alive == "1", class = tonumber(class),
                             enemies = tonumber(enemies), boss = tonumber(boss) or 100, at = memory.now or 0 }
    return
  end
  local key, task, fallen = string.match(text, "^av order ([%w_]+) (%w+) ([bg]*)%-$")
  if key then
    memory.order = { key = key, task = task, at = memory.now or 0 }
    if string.find(fallen, "b", 1, true) then memory.balinda_dead = true end
    if string.find(fallen, "g", 1, true) then memory.galvangar_dead = true end
  end
end

-- ---------------------------------------------------------------- the body

-- Runs to a place; the harness plans the whole valley in one route. True on
-- arrival, on the right floor. Stepping aside when it gets nowhere for a while.
local function go(obs, place, near)
  if within(obs, place, near) and (not place.z or math.abs(obs.z - place.z) < 5) then return true end
  local was = memory.was
  if not was or not within(obs, was, 3) or obs.tick < was.tick or obs.tick - was.tick > 60 then
    memory.was = { x = obs.x, y = obs.y, tick = obs.tick }
  elseif obs.tick - was.tick == 32 then
    local a = math.random() * 2 * math.pi
    wb.move_to(obs.x + 12 * math.cos(a), obs.y + 12 * math.sin(a), obs.z)
    memory.goal = nil
    memory.aside = obs.tick
    return false
  end
  if memory.aside and obs.tick >= memory.aside and obs.tick - memory.aside < 8 then return false end
  local goal = memory.goal
  if not obs.moving or not goal or not within(goal, place, 2) then
    wb.move_to(place.x, place.y, place.z)
    memory.goal = { x = place.x, y = place.y }
  end
  return false
end

-- In a crowd our own raid takes the observation slots ahead of the spirit
-- guide: thirty of us dead at one graveyard and none of them sees him. So
-- every guide anyone sees is remembered (a guide's guid stays good while his
-- graveyard is ours), and a ghost asks the nearest one it remembers.
local GUIDE_KEPT = 600      -- seconds a guide seen is remembered
local UNGUIDED_WAIT = 60    -- seconds a ghost in a battleground waits for an unseen guide (a last resort)
local function remember_guides(obs, mine)
  local want = mine and "Alliance Spirit Guide" or "Horde Spirit Guide"
  memory.guides = memory.guides or {}
  for _, unit in ipairs(obs.units) do
    if unit.name == want then memory.guides[unit.guid] = { x = unit.x, y = unit.y, at = obs.time } end
  end
end

local function find_guide(obs, mine)
  local want = mine and "Alliance Spirit Guide" or "Horde Spirit Guide"
  for _, unit in ipairs(obs.units) do
    if unit.name == want and unit.distance < 40 then return unit end
  end
  local best, least
  for guid, seen in pairs(memory.guides or {}) do
    local d = math.sqrt(distance2(obs, seen))
    if obs.time - seen.at > GUIDE_KEPT or seen.at > obs.time then memory.guides[guid] = nil
    elseif d < 40 and (not best or d < least) then best, least = guid, d end
  end
  return best and { guid = best }
end

-- A request sent the moment we turn ghost is often lost, so ask a second
-- after that, and again every two seconds until the Waiting to Resurrect aura
-- shows. The aura alone is not enough: when the base changes hands its ghosts
-- are moved to another graveyard and dropped from the queue with the aura
-- still on. So ask again when the guide is a new one, and after any wait
-- longer than the guide's thirty-second round.
local function waiting(obs)
  for _, aura in ipairs(obs.auras) do
    if aura.spell == 2584 then return true end
  end
  return false
end

local function dead(obs, mine)
  if obs.dead and not obs.ghost then
    if obs.tick % 12 == 0 then wb.release() end
    return true
  end
  if not obs.ghost then
    memory.at_guide, memory.unguided, memory.ghost_since = nil, nil, nil
    return false
  end
  memory.ghost_since = memory.ghost_since or obs.time
  local guide = find_guide(obs, mine)
  if guide then
    if obs.time - memory.ghost_since < 1 then return true end
    local since = obs.time - (memory.asked or 0)
    local first = obs.time - (memory.first_ask or obs.time)
    if not guide.name and memory.at_guide == guide.guid and first > 6 and not waiting(obs) then
      -- A remembered guide that does not answer is gone (his graveyard was lost).
      memory.guides[guide.guid], memory.at_guide = nil, nil
      return true
    end
    if memory.at_guide ~= guide.guid or since > 33 or since < 0 or (since > 2 and not waiting(obs)) then
      if not memory.at_guide then memory.deaths = memory.deaths + 1 end
      if memory.at_guide ~= guide.guid then memory.first_ask = obs.time end
      memory.at_guide, memory.asked = guide.guid, obs.time
      wb.spirit_queue(guide.guid)
    end
    memory.unguided = nil
    return true
  end
  -- Just moved to another graveyard: its guide takes a moment to show.
  memory.unguided = memory.unguided or obs.time
  if obs.time - memory.unguided < 5 then return true end
  -- In a battleground the run back to the body is a run into the enemy's base,
  -- to get up among his guards and die again: so first wait where the server
  -- put us for a guide to show. But a guide hidden by the crowd may never show,
  -- and a ghost waiting for ever is worse (all eighty stood a night like that).
  -- Now that two observation slots are kept for guides it should hardly fire.
  if obs.map == 30 and obs.time - memory.unguided < UNGUIDED_WAIT then return true end
  if obs.corpse and obs.corpse.same_map and obs.tick % 12 == 0 then
    -- A ghost with no guide in sight (it logged in dead, say) takes its body back.
    if obs.corpse.distance > 30 then
      if not obs.moving then wb.move_to(obs.corpse.x, obs.corpse.y, obs.corpse.z) end
    elseif obs.corpse.wait <= 0 then
      wb.reclaim()
    end
  end
  return true
end

local function queue(obs, hold)
  for _, field in ipairs(obs.battlefields) do
    if field.status == "in_progress" then return field end
    if field.status == "invited" then
      if not hold and obs.tick % 8 == 0 then wb.bg_enter(field.type) end
      return nil
    end
    if field.status == "queued" then
      -- This realm only fills a running battle when someone joins the queue,
      -- so a long wait is answered by leaving it and joining again.
      if field.time > 45 and obs.time - memory.queued_at > 45 then
        wb.bg_leave(field.type)
        memory.queued_at = obs.time - 13
      end
      return nil
    end
  end
  if not hold and obs.time - memory.queued_at > 15 then
    wb.bg_join(ALTERAC)
    memory.queued_at = obs.time
  end
  return nil
end


-- The banner to use at a node, and how far it really is: a tower has floors.
local function banner(obs, node)
  local best, reach
  for _, object in ipairs(obs.objects) do
    local name = object.name
    if name and object.ready and object.distance < 30 and string.find(name, "Banner", 1, true) and
       not string.find(name, "Aura", 1, true) and not string.find(name, "BIG", 1, true) and
       within(object, node, 6) and math.abs(object.z - node.z) < 5 then
      local d = math.sqrt(object.distance ^ 2 + (object.z - obs.z) ^ 2)
      if not best or d < reach then best, reach = object, d end
    end
  end
  return best, reach
end

-- Goes to the banner and uses it. True when that is what this tick was for.
local function take(obs, flag, reach)
  if reach > 4 then
    if not obs.moving or memory.goal then wb.approach(flag.guid, 2) memory.goal = nil end
    return true
  end
  if wb.mounted() then wb.dismount() return true end
  local tried = memory.tried[flag.guid]
  if busy(obs) or tried and obs.time >= tried and obs.time - tried < 2 then return false end
  if obs.moving then wb.stop() end
  wb.use_object(flag.guid)
  memory.tried[flag.guid] = obs.time
  return true
end

-- A general or captain whirls for most of a character's health, eight yards or
-- so around him. Those who fight from afar stop short of him, and walk back
-- out when he has come to them for somebody else. True when it used the tick.
local FAR = { [3] = true, [5] = true, [8] = true, [9] = true }
local function keep_clear(obs, boss)
  if not FAR[obs.class] or boss.distance > 24 then return false end
  if memory.goal and obs.moving then                -- still on the run that brought us here
    memory.goal = nil
    if boss.distance > 14 then wb.stop() return true end
  end
  if boss.distance > 11 or boss.targeting_me then return false end
  local last = memory.cleared
  if last and obs.tick >= last and obs.tick - last < 12 then return obs.tick - last < 8 and obs.moving end
  local dx, dy = obs.x - boss.x, obs.y - boss.y
  local d = math.max(math.sqrt(dx * dx + dy * dy), 0.1)
  memory.cleared = obs.tick
  wb.move_to(boss.x + dx / d * 19, boss.y + dy / d * 19, obs.z)
  return true
end

local function named(obs, name, yards)
  for _, unit in ipairs(obs.units) do
    if not unit.dead and unit.name and unit.distance < yards and string.find(unit.name, name, 1, true) then
      return unit
    end
  end
end

-- We are shown only the nearest twenty-four units, and in a push our own
-- raid fills them: the general twenty yards off is then shown to almost
-- nobody. When the list is full, put back in from wb.foes() the boss we are
-- sent for and whoever is fighting one of ours. Not the others: an idle
-- guard put in would be pulled.
local function whole_sight(obs, boss)
  if not wb.foes or #obs.units < 24 then return end
  local seen = {}
  for _, u in ipairs(obs.units) do seen[u.guid] = true end
  for _, u in ipairs(wb.foes(60) or {}) do
    local wanted = boss and u.entry == boss.entry
    if not seen[u.guid] and not u.dead and u.hostile and (wanted or u.on_group and u.in_combat) then
      u.name = wanted and boss.name or nil
      u.moving, u.unit_flags, u.npc_flags, u.dynamic_flags, u.power, u.max_power = false, 0, 0, 0, 0, 0
      u.auras, u.combat_reach = {}, 1.5
      u.targeting_me = u.target == obs.guid
      if u.casting_spell == 0 then u.casting_spell = nil end
      local b = math.atan2(u.y - obs.y, u.x - obs.x) - (obs.orientation or 0)
      u.bearing = math.atan2(math.sin(b), math.cos(b))
      obs.units[#obs.units + 1] = u
    end
  end
end

-- Whom to fight, if anyone, on the way to or at a place.
local function threat(obs, place, task, there)
  local riding = wb.mounted()
  if not there then
    if riding then return nil end          -- outride them
    return combat.pick(obs, function(unit)
      return unit.hostile and math.abs(unit.z - obs.z) < 8 and
             (unit.is_player and unit.distance < 25 or unit.targeting_me and unit.distance < 12)
    end, 25)
  end
  if task == "kill" or task == "general" then
    -- Close in first: from the door there is no line of sight to him.
    local boss = named(obs, place.name, 50)
    if boss and (boss.distance < 24 or boss.targeting_me) then return boss end
    if boss then return nil end
  end
  local tower = place.tower
  return combat.pick(obs, function(unit)
    if not unit.hostile then return false end
    if tower and math.abs(unit.z - obs.z) > 5 and not (unit.targeting_me and unit.distance < 12) then return false end
    if not within(unit, place, tower and 25 or 45) and not unit.targeting_me then return false end
    -- Guards count too when it is their banner we are after.
    return unit.is_player or unit.targeting_me or (task == "capture" and unit.max_health > 1 and unit.level < 70 and unit.distance < 20)
  end, 35)
end

function decide(obs)
  memory.now, memory.level = obs.time, obs.level
  include("emotes").tick(obs)   -- a salute, a cheer when a boss falls; never takes the tick, never presses a spell
  if memory.resting then return end
  if memory.benched then
    -- Out of the battle and out of the queue, to leave a place for somebody else.
    for _, field in ipairs(obs.battlefields) do
      if obs.tick % 20 == 0 then wb.bg_leave(field.type) end
    end
    return
  end
  -- A hunter with no pet gets one before the next battle.
  local hold = obs.map ~= 30 and combat.pet_errand(obs)
  local field = queue(obs, hold)
  if not field or obs.map ~= field.map then
    memory.balinda_dead, memory.galvangar_dead, memory.pushing, memory.waiting = false, false, false, nil
    memory.guides = nil
    memory.order, memory.left, memory.since, memory.reports, memory.jobs, memory.tried = nil, nil, nil, {}, {}, {}
    return
  end

  local winner = wb.match_ended()
  if winner then
    if not memory.told_end then
      wb.log("match over: " .. winner .. " won")
      memory.told_end = obs.time
    elseif obs.time - memory.told_end > 20 then
      wb.bg_leave(field.type)
      memory.told_end = obs.time
    end
    return
  end
  memory.told_end = false

  local me = field.alliance and "alliance" or "horde"
  local them = field.alliance and "horde" or "alliance"
  watch(obs)
  remember_guides(obs, field.alliance)
  local order = command(obs, me, them, not obs.dead and not obs.ghost)
  if dead(obs, field.alliance) then return end
  whole_sight(obs, order and (order.key == "general" and GENERAL[me] or order.key == "captain" and CAPTAIN[me]) or nil)
  if obs.casting_spell and obs.casting_spell ~= memory.repeating then return end   -- Taking a banner, or mid-spell.
  -- The start is a cave: no mount can be called there, and each refusal makes
  -- the class engine wait longer before it asks again. Run out first.
  -- The server lets us walk through a shut gate, so the clock holds us as
  -- well: nobody leaves before the preparation time is over, gate seen or not.
  local shut = (field.time or PREPARE) < PREPARE
  if shut and obs.moving then wb.stop() end
  if within(obs, START[me], 70) then
    for _, object in ipairs(obs.objects) do
      if object.type == 0 and object.ready and object.distance < 45 then shut = true end   -- The gate.
    end
  end
  if not obs.in_combat and (shut or not within(obs, START[me], 100)) and combat.upkeep(obs) then return end
  if shut then return end
  if not order then return end

  local place, task = place_of(order.key, me), order.task
  -- An order is up to two seconds old; the banner may have turned since.
  if NODE[order.key] and task ~= "rally" then
    task = state(place) == me .. "_assault" and "hold" or state(place) == me and "hold" or "capture"
  end
  local there = within(obs, place, 45)

  -- At the banner of a place that is not ours: one of us takes it as soon as
  -- nobody is on them, the others keep the floor clear.
  local flag, reach
  if there and (task == "capture" or task == "rally" and state(place) ~= me and state(place) ~= me .. "_assault") then
    flag, reach = banner(obs, place)
  end
  local pressed, taken = false, false
  if flag and reach < 12 then
    for _, unit in ipairs(obs.units) do
      if not unit.dead and unit.targeting_me and unit.hostile and unit.distance < 12 then pressed = true end
      if unit.is_player and not unit.hostile and unit.casting_spell and within(unit, flag, 6) and
         math.abs(unit.z - flag.z) < 4 then taken = true end
    end
    if not pressed and not taken and take(obs, flag, reach) then return end
  end

  local enemy = threat(obs, place, task, there)
  if task == "kill" and not enemy and within(obs, place, 12) then
    -- Stood where the captain stands and he is not here.
    if me == "alliance" then memory.galvangar_dead = true else memory.balinda_dead = true end
  end
  -- The general's death ends the match: a healing priest spends its spare mana
  -- on him (class.lua, memory.decider).
  memory.decider = task == "general" and enemy and enemy.entry == place.entry and enemy.guid or nil
  if enemy and (task == "kill" or task == "general") and enemy.name and
     string.find(enemy.name, place.name, 1, true) and keep_clear(obs, enemy) then return end
  if enemy then return fight(obs, enemy) end
  if combat.support(obs) then return end

  if flag and not taken then
    take(obs, flag, reach)
    return
  end
  if task == "hold" or task == "rally" or task == "guard" then place = combat.spot(obs, place, place.tower and 3 or 10) end
  go(obs, place, task == "capture" and 2 or 4)
end

function on_input(text)
  if text == "rest" then memory.resting = true wb.stop() wb.stop_attack()
  elseif text == "bench" then memory.benched = true wb.stop() wb.stop_attack()
  elseif text == "go" then memory.resting, memory.benched = false, false
  elseif text:match("^creature %d+$") then     -- what the server says of a creature kind this character has seen
    local entry = tonumber(text:match("%d+"))
    local kind = wb.creature(entry)
    local at = (wb.spawns(entry, 3) or {})[1]
    wb.log(("creature %d %s tameable %s type %s family %s, nearest spawn %s"):format(entry, kind and kind.name or "not seen",
      tostring(kind and kind.tameable), tostring(kind and kind.type), tostring(kind and kind.family),
      at and ("%.0f %.0f %.0f at %.0f yd"):format(at.x, at.y, at.z, at.distance) or "none"))
  elseif text == "plan" then
    local order = memory.order
    local line = "order " .. (order and order.key .. " " .. order.task or "none")
    if memory.board then
      line = line .. " | pushing " .. tostring(memory.pushing or false)
      for _, job in ipairs(memory.board) do
        line = line .. " | " .. job.key .. " " .. job.task .. " " .. (job.have or 0) .. "/" .. job.need
      end
    end
    wb.log(line)
  end
end
