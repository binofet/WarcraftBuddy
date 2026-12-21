-- Warsong Gulch, played by every character on both sides from this one file.
--
-- Out of a battle it queues and takes the invitation. In one, most of the
-- team runs for the enemy flag and brings it home; every third character
-- stays to guard its own flag room. Everyone fights the enemy players they
-- meet, and the dead wait at the graveyard's spirit guide.
--
--   wb ctl <name> brain use lua:/path/to/warsong.lua
--   wb ctl <name> brain input rest | go

memory = memory or { resting = false, goal = nil, queued_at = -100, deaths = 0, told_end = false }

local ALLIANCE_RACES = { [1] = true, [3] = true, [4] = true, [7] = true, [11] = true }
local WARSONG = 2
-- Where each side keeps its flag. Standing there with the enemy's flag scores.
local BASE = {
  [true]  = { x = 1539.9, y = 1481.4, z = 352.7 },   -- Alliance
  [false] = { x = 918.5,  y = 1434.0, z = 346.1 },   -- Horde
}
local FLAG_STAND = { [179830] = true, [179831] = true }      -- A flag at home.
local FLAG_DROPPED = { [179785] = true, [179786] = true }    -- A flag on the ground.
local CARRYING = { [23333] = true, [23335] = true }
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
    wb.bg_join(WARSONG)
    memory.queued_at = obs.time
  end
  return nil
end

function decide(obs)
  if memory.resting then return end
  local field = queue(obs)
  if not field or obs.map ~= field.map then return end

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

  local mine = alliance(obs.race)
  local carrying = false
  for _, aura in ipairs(obs.auras) do
    if CARRYING[aura.spell] then carrying = true end
  end

  -- The gates are shut until the battle starts.
  local home = BASE[mine]
  if (obs.x - home.x) ^ 2 + (obs.y - home.y) ^ 2 < 70 * 70 then
    for _, object in ipairs(obs.objects) do
      if object.type == 0 and object.ready and object.distance < 45 then return end
    end
  end

  -- The nearest living enemy; one that is on us comes first.
  local enemy
  for _, unit in ipairs(obs.units) do
    if unit.is_player and not unit.dead and unit.health > 1 and alliance(unit.race) ~= mine and unit.distance < 35 then
      if not enemy or (unit.targeting_me and not enemy.targeting_me) or
         (unit.targeting_me == enemy.targeting_me and unit.distance < enemy.distance) then
        enemy = unit
      end
    end
  end

  if carrying then
    -- Run it home; only fight what is in the way at the end.
    if go(obs, BASE[mine], 2) and enemy then fight(obs, enemy) end
    return
  end

  -- A flag within reach: take the enemy's from its stand, or touch one on the ground.
  for _, object in ipairs(obs.objects) do
    if (FLAG_STAND[object.entry] or FLAG_DROPPED[object.entry]) and object.distance < 25 then
      local at_enemy_base = (object.x - BASE[not mine].x) ^ 2 + (object.y - BASE[not mine].y) ^ 2 < 400
      if FLAG_DROPPED[object.entry] or at_enemy_base then
        if object.distance > 3 then
          if not obs.moving or memory.goal then wb.approach(object.guid, 1.5) memory.goal = nil end
        elseif obs.tick % 4 == 0 then
          wb.use_object(object.guid)
        end
        return
      end
    end
  end

  if enemy then return fight(obs, enemy) end
  local guard = tonumber(string.sub(obs.guid, -2), 16) % 3 == 0
  local side = mine
  if not guard then side = not mine end
  go(obs, BASE[side], guard and 8 or 3)
end

function on_input(text)
  if text == "rest" then memory.resting = true wb.stop() wb.stop_attack()
  elseif text == "go" then memory.resting = false end
end
