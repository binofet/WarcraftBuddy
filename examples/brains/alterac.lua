-- Alterac Valley, played by every character on both sides from this one file.
--
-- Each side marches down the valley road toward the other's general,
-- fighting the enemy players it meets and whatever else attacks it, and
-- trying every banner it passes. The dead wait at a graveyard's spirit guide
-- and pick the march up again from wherever they rise.
--
--   wb ctl <name> brain use lua:/path/to/alterac.lua
--   wb ctl <name> brain input rest | go

memory = memory or { resting = false, goal = nil, queued_at = -100, deaths = 0, told_end = false,
                     step = nil, tried = {} }

local ALLIANCE_RACES = { [1] = true, [3] = true, [4] = true, [7] = true, [11] = true }
local ALTERAC = 1
-- The road, from the Alliance cave to the Horde general. The Horde walks it backwards.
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
local GENERAL = {
  [true]  = { x = -1370.9, y = -219.8, z = 98.4 },   -- Where the Alliance is going: Drek'Thar
  [false] = { x = 722.4,   y = -11.0,  z = 50.6 },   -- Where the Horde is going: Vanndar
}
-- The one attack each class starts with.
local OPENER = { [1] = 78, [3] = 2973, [4] = 1752, [5] = 585, [7] = 403, [8] = 133, [9] = 686, [11] = 5176 }
local CASTER = { [5] = true, [7] = true, [8] = true, [9] = true, [11] = true }

local function alliance(race) return ALLIANCE_RACES[race] == true end

local function go(obs, place, near)
  local dx, dy = place.x - obs.x, place.y - obs.y
  if dx * dx + dy * dy <= near * near then return true end
  local goal = memory.goal
  if not obs.moving or not goal or goal.x ~= place.x or goal.y ~= place.y then
    wb.move_to(place.x, place.y, place.z)
    memory.goal = { x = place.x, y = place.y }
  end
  return false
end

local function busy(obs)
  local last = obs.presses[1]
  return obs.casting_spell ~= nil or (last and (last.stage == "sent" or last.stage == "started"))
end

local function fight(obs, enemy)
  memory.goal = nil
  local spell = OPENER[obs.class]
  if CASTER[obs.class] and spell and obs.power >= 30 then
    if enemy.distance > 26 then
      if not obs.moving then wb.approach(enemy.guid, 22) end
    else
      if obs.moving then wb.stop() end
      wb.face_unit(enemy.guid)
      if not busy(obs) then wb.cast(spell, enemy.guid) end
    end
    return
  end
  if obs.attack_target ~= enemy.guid then wb.attack(enemy.guid) end
  if enemy.distance > 4 then
    if not obs.moving then wb.approach(enemy.guid, 2.5) end
  else
    wb.face_unit(enemy.guid)
    if spell and not CASTER[obs.class] and not busy(obs) and obs.tick % 8 == 0 then wb.cast(spell, enemy.guid) end
  end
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

local function nearest_step(obs)
  local best, at
  for index, place in ipairs(ROAD) do
    local d = (obs.x - place.x) ^ 2 + (obs.y - place.y) ^ 2
    if not best or d < best then best, at = d, index end
  end
  return at
end

function decide(obs)
  if memory.resting then return end
  local field = queue(obs)
  if not field or obs.map ~= field.map then memory.step = nil return end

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
  if dead(obs) then memory.step = nil return end
  if obs.casting_spell then return end   -- Taking a banner: stand still.

  local mine = alliance(obs.race)
  local start = ROAD[mine and 1 or #ROAD]
  if (obs.x - start.x) ^ 2 + (obs.y - start.y) ^ 2 < 70 * 70 then
    for _, object in ipairs(obs.objects) do
      if object.type == 0 and object.ready and object.distance < 45 then return end
    end
  end

  -- Enemy players nearby, and anything at all that is on us.
  local enemy
  for _, unit in ipairs(obs.units) do
    if not unit.dead and unit.health > 1 and unit.distance < 30 then
      local hostile = (unit.is_player and alliance(unit.race) ~= mine) or (not unit.is_player and unit.targeting_me)
      if hostile and (not enemy or (unit.targeting_me and not enemy.targeting_me) or
                      (unit.targeting_me == enemy.targeting_me and unit.distance < enemy.distance)) then
        enemy = unit
      end
    end
  end
  if enemy then return fight(obs, enemy) end

  -- A banner on the way: try it, and leave it alone for a while after.
  for _, object in ipairs(obs.objects) do
    if object.name and string.find(object.name, "Banner", 1, true) and object.distance < 25 and object.ready then
      local again = memory.tried[object.guid]
      if not again or obs.time > again then
        if object.distance > 4 then
          if not obs.moving or memory.goal then wb.approach(object.guid, 2) memory.goal = nil end
        elseif not busy(obs) then
          if obs.moving then wb.stop() end
          wb.use_object(object.guid)
          memory.tried[object.guid] = obs.time + 90
        end
        return
      end
    end
  end

  -- The march.
  local toward = mine and 1 or -1
  if not memory.step then memory.step = nearest_step(obs) end
  local place = ROAD[memory.step]
  if not place or (mine and memory.step >= #ROAD) or (not mine and memory.step <= 1) then
    go(obs, GENERAL[mine], 5)
    return
  end
  if go(obs, place, 25) then memory.step = memory.step + toward end
end

function on_input(text)
  if text == "rest" then memory.resting = true wb.stop() wb.stop_attack()
  elseif text == "go" then memory.resting = false end
end
