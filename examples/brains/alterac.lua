-- Alterac Valley, played by every character on both sides from this one file.
--
-- The battle is won on reinforcements, so the policy plays the map rather
-- than the general: it reads who holds each graveyard and tower from the
-- world states and works down the valley one objective at a time.
--
--   Most characters attack: go to the first objective on their side's list
--   that is still the enemy's, clear what attacks them there, and cast on
--   its banner. A fifth of them stay behind at each banner their side has
--   assaulted until it turns. A fifth defend: they answer any of their own
--   banners the enemy has assaulted, and otherwise hold the home graveyard.
--   Nobody goes for the general until all four enemy towers have burned
--   (each standing tower keeps one of his lieutenants beside him), and then
--   only once enough of the team has gathered outside.
--
--   wb ctl <name> brain use lua:/path/to/alterac.lua
--   wb ctl <name> brain input rest | go

memory = memory or { resting = false, goal = nil, queued_at = -100, deaths = 0, told_end = false,
                     tried = {}, captain_dead = false, pushing = false }

local combat = include("combat")
local busy, fight = combat.busy, combat.fight

local ALTERAC = 1
-- The road, from the Alliance cave to the Horde one: stepping stones for long walks.
local ROAD = {
  { x = 873.0,   y = -491.0, z = 96.5 },   -- Alliance start
  { x = 669.0,   y = -294.1, z = 30.3 },   -- Stormpike graveyard
  { x = 77.8,    y = -404.7, z = 46.8 },   -- Stonehearth graveyard
  { x = -57.0,   y = -286.0, z = 15.6 },   -- Stonehearth outpost
  { x = -202.6,  y = -112.7, z = 78.5 },   -- Snowfall graveyard
  { x = -611.9,  y = -396.2, z = 60.9 },   -- Iceblood graveyard
  { x = -1082.4, y = -346.8, z = 54.9 },   -- Frostwolf graveyard
  { x = -1437.0, y = -610.0, z = 51.2 },   -- Horde start
}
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
-- Each side's objectives, nearest its own end first.
local ATTACK = {
  alliance = { "snowfall", "iceblood_tower", "iceblood_grave", "tower_point", "frostwolf_grave",
               "frostwolf_etower", "frostwolf_wtower", "frostwolf_hut" },
  horde    = { "snowfall", "stonehearth_bunker", "stonehearth_grave", "icewing_bunker", "stormpike_grave",
               "dunbaldar_south", "dunbaldar_north", "firstaid" },
}
local DEFEND = { alliance = ATTACK.horde, horde = ATTACK.alliance }
local STATION = { alliance = "stormpike_grave", horde = "frostwolf_grave" }
-- The enemy captain (worth a hundred reinforcements) and general, and where each side gathers first.
local CAPTAIN = {
  alliance = { name = "Galvangar", x = -545.2, y = -165.4, z = 57.8 },
  horde    = { name = "Balinda",   x = -57.8,  y = -286.6, z = 15.6 },
}
local GENERAL = {
  alliance = { name = "Drek'Thar", x = -1370.9, y = -219.8, z = 98.4, rally = "frostwolf_hut" },
  horde    = { name = "Vanndar",   x = 722.4,   y = -11.0,  z = 50.6, rally = "firstaid" },
}
local PUSH_WITH = 10    -- Teammates within 45 yards before anyone goes in to the general.

local function state(node)
  for column, id in ipairs(node.states) do
    if wb.world_state(id) == 1 then return STATE[column] end
  end
  return "nobody"
end

local function distance2(obs, place) return (obs.x - place.x) ^ 2 + (obs.y - place.y) ^ 2 end

local function road_index(place)
  local best, at
  for index, stone in ipairs(ROAD) do
    local d = (stone.x - place.x) ^ 2 + (stone.y - place.y) ^ 2
    if not best or d < best then best, at = d, index end
  end
  return at
end

-- Walks to a place, by way of the road when it is far. True on arrival.
-- The stepping stone is chosen once and kept until it is reached: choosing
-- afresh every tick can flip between the stone behind and the one ahead.
local function go(obs, place, near)
  if distance2(obs, place) <= near * near then return true end
  local target = place
  if distance2(obs, place) > 350 * 350 then
    local there = road_index(place)
    local via = memory.via
    if not via or via.x ~= place.x or via.y ~= place.y then
      local here = road_index(obs)
      local index = here
      if here ~= there then
        local ahead = here + (there > here and 1 or -1)
        -- Already past the nearest stone on the way to the next: skip it.
        if distance2(obs, ROAD[ahead]) < distance2(ROAD[here], ROAD[ahead]) then index = ahead end
      end
      via = { x = place.x, y = place.y, index = index }
      memory.via = via
    end
    if distance2(obs, ROAD[via.index]) < 30 * 30 and via.index ~= there then
      via.index = via.index + (there > via.index and 1 or -1)
    end
    if via.index ~= there or distance2(ROAD[there], place) < distance2(obs, place) then
      target = ROAD[via.index]
    end
  else
    memory.via = nil
  end
  local goal = memory.goal
  if not obs.moving or not goal or goal.x ~= target.x or goal.y ~= target.y then
    wb.move_to(target.x, target.y, target.z)
    memory.goal = { x = target.x, y = target.y }
  end
  return false
end

local function dead(obs)
  if obs.dead and not obs.ghost then
    if obs.tick % 12 == 0 then wb.release() end
    return true
  end
  if not obs.ghost then
    memory.at_guide = nil
    return false
  end
  memory.pushing = false
  memory.via = nil
  if not memory.at_guide then
    for _, unit in ipairs(obs.units) do
      if unit.name and string.find(unit.name, "Spirit Guide", 1, true) and unit.distance < 40 then
        wb.spirit_queue(unit.guid)
        memory.at_guide = unit.guid
        memory.deaths = memory.deaths + 1
        break
      end
    end
  end
  -- The server marks a queued ghost with Waiting to Resurrect (2584). Without
  -- it the request did not take: ask again, and look for the guide afresh.
  if memory.at_guide and obs.tick % 40 == 0 then
    local waiting = false
    for _, aura in ipairs(obs.auras) do
      if aura.spell == 2584 then waiting = true end
    end
    if not waiting then
      memory.at_guide = nil
      for _, unit in ipairs(obs.units) do
        if unit.name and string.find(unit.name, "Spirit Guide", 1, true) and unit.distance < 40 then
          wb.spirit_queue(unit.guid)
          memory.at_guide = unit.guid
          break
        end
      end
    end
  end
  -- A ghost with no guide in sight (it logged in dead, say) takes its body back.
  if not memory.at_guide and obs.corpse and obs.corpse.same_map and obs.tick % 12 == 0 then
    if obs.corpse.distance > 30 then
      if not obs.moving then wb.move_to(obs.corpse.x, obs.corpse.y, obs.corpse.z) end
    elseif obs.corpse.wait <= 0 then
      wb.reclaim()
    end
  end
  return true
end

local function queue(obs)
  for _, field in ipairs(obs.battlefields) do
    if field.status == "in_progress" then return field end
    if field.status == "invited" then
      if obs.tick % 8 == 0 then wb.bg_enter(field.type) end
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
  if obs.time - memory.queued_at > 15 then
    wb.bg_join(ALTERAC)
    memory.queued_at = obs.time
  end
  return nil
end

-- What this character should be doing: a place, and what to do there.
local function objective(obs, me, them, role)
  if role == "defend" then
    local nearest, best
    for _, key in ipairs(DEFEND[me]) do
      local node = NODE[key]
      if state(node) == them .. "_assault" then
        local d = distance2(obs, node)
        if not best or d < best then nearest, best = node, d end
      end
    end
    if nearest then return nearest, "capture" end
    return NODE[STATION[me]], state(NODE[STATION[me]]) == me and "hold" or "capture"
  end

  local first, held, towers_left = nil, nil, 0
  for _, key in ipairs(ATTACK[me]) do
    local node, now = NODE[key], state(NODE[key])
    if node.tower and now ~= me then towers_left = towers_left + 1 end
    if now == me .. "_assault" then
      held = held or node
    elseif now ~= me and not first then
      first = node
    end
  end
  if role == "hold" and held then return held, "hold" end
  if not memory.captain_dead then
    local captain = CAPTAIN[me]
    -- On the way past: only before the first objective beyond him is ours.
    if first and distance2(captain, first) < 500 * 500 then return captain, "kill" end
  end
  if first then return first, "capture" end
  if towers_left > 0 then return held or NODE[GENERAL[me].rally], "hold" end
  return GENERAL[me], "general"
end

local function banner(obs, node)
  local best
  for _, object in ipairs(obs.objects) do
    local name = object.name
    if name and object.ready and object.distance < 30 and string.find(name, "Banner", 1, true) and
       not string.find(name, "Aura", 1, true) and not string.find(name, "BIG", 1, true) then
      local again = memory.tried[object.guid]
      if (not again or obs.time > again) and (not best or object.distance < best.distance) then best = object end
    end
  end
  return best
end

local function named(obs, name, within)
  for _, unit in ipairs(obs.units) do
    if not unit.dead and unit.name and unit.distance < within and string.find(unit.name, name, 1, true) then
      return unit
    end
  end
end

function decide(obs)
  if memory.resting then return end
  local field = queue(obs)
  if not field or obs.map ~= field.map then
    memory.captain_dead, memory.pushing = false, false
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
  if dead(obs) then return end
  if obs.casting_spell then return end   -- Taking a banner, or mid-spell: stand still.
  if not obs.in_combat and combat.upkeep(obs) then return end

  local me = field.alliance and "alliance" or "horde"
  local them = field.alliance and "horde" or "alliance"
  local start = ROAD[field.alliance and 1 or #ROAD]
  if distance2(obs, start) < 70 * 70 then
    for _, object in ipairs(obs.objects) do
      if object.type == 0 and object.ready and object.distance < 45 then return end   -- The gate is shut.
    end
  end

  local slot = tonumber(string.sub(obs.guid, -2), 16) % 10
  local role = slot < 2 and "defend" or slot < 4 and "hold" or "attack"
  local place, task = objective(obs, me, them, role)
  local there = distance2(obs, place) < 45 * 45

  -- Enemy players nearby, whatever is on us, and the one we came to kill.
  local enemy
  for _, unit in ipairs(obs.units) do
    if unit.hostile and not unit.dead and unit.health > 1 and unit.distance < 30 and
       (unit.is_player or unit.targeting_me) then
      if not enemy or (unit.targeting_me and not enemy.targeting_me) or
         (unit.targeting_me == enemy.targeting_me and unit.distance < enemy.distance) then
        enemy = unit
      end
    end
  end
  if not enemy and there and (task == "kill" or task == "general") then
    enemy = named(obs, place.name, 45)
    if not enemy and task == "kill" and distance2(obs, place) < 12 * 12 then
      memory.captain_dead = true          -- Stood where he stands and he is not here.
    end
  end
  if enemy then return fight(obs, enemy) end
  if combat.support(obs) then return end

  if task == "general" and not memory.pushing then
    local rally = NODE[place.rally]
    if not go(obs, rally, 20) then return end
    local friends = 0
    for _, unit in ipairs(obs.units) do
      if unit.is_player and not unit.hostile and not unit.dead and unit.distance < 45 then friends = friends + 1 end
    end
    if friends < PUSH_WITH then return end
    memory.pushing = true
  end

  if task == "capture" and there then
    local flag = banner(obs, place)
    if flag then
      if flag.distance > 4 then
        if not obs.moving or memory.goal then wb.approach(flag.guid, 2) memory.goal = nil end
      elseif not busy(obs) then
        if obs.moving then wb.stop() end
        wb.use_object(flag.guid)
        memory.tried[flag.guid] = obs.time + 15
      end
      return
    end
  end
  go(obs, place, task == "hold" and 12 or 4)
end

function on_input(text)
  if text == "rest" then memory.resting = true wb.stop() wb.stop_attack()
  elseif text == "go" then memory.resting = false end
end
