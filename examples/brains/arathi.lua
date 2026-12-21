-- Arathi Basin, played by every character on both sides from this one file.
--
-- Each character is given one of the five bases by its guid, runs there, and
-- takes the banner if it is not already its side's. Half of them then stay to
-- hold it and the other half move on to the next base. Everyone fights the
-- enemy players they meet, and the dead wait at a graveyard's spirit guide.
--
--   wb ctl <name> brain use lua:/path/to/arathi.lua
--   wb ctl <name> brain input rest | go

memory = memory or { resting = false, goal = nil, queued_at = -100, deaths = 0, told_end = false,
                     node = nil, held_since = nil, taken = 0 }

local ALLIANCE_RACES = { [1] = true, [3] = true, [4] = true, [7] = true, [11] = true }
local ARATHI = 3
local HOME = {
  [true]  = { x = 1285.8, y = 1281.5 },   -- Alliance
  [false] = { x = 686.0,  y = 683.2 },    -- Horde
}
local NODES = {
  { name = "stables",     x = 1166.8, y = 1200.1, z = -56.7 },
  { name = "blacksmith",  x = 977.0,  y = 1046.6, z = -44.8 },
  { name = "farm",        x = 806.2,  y = 874.3,  z = -56.0 },
  { name = "lumber mill", x = 856.1,  y = 1148.9, z = 11.2 },
  { name = "gold mine",   x = 1146.9, y = 848.2,  z = -110.9 },
}
-- A base's banner changes kind with its owner.
local BANNER_OF = { [180058] = true, [180059] = true, [180060] = false, [180061] = false }
local NEUTRAL = { [180087] = true, [180088] = true, [180089] = true, [180090] = true, [180091] = true }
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
    wb.bg_join(ARATHI)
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
    memory.node = nil
    return
  end
  memory.told_end = false
  if dead(obs) then return end
  if obs.casting_spell then return end   -- Taking a banner: stand still.

  local mine = alliance(obs.race)
  local home = HOME[mine]
  if (obs.x - home.x) ^ 2 + (obs.y - home.y) ^ 2 < 70 * 70 then
    for _, object in ipairs(obs.objects) do
      if object.type == 0 and object.ready and object.distance < 45 then return end
    end
  end

  local number = tonumber(string.sub(obs.guid, -2), 16)
  if not memory.node then memory.node = number % #NODES + 1 end

  local enemy
  for _, unit in ipairs(obs.units) do
    if unit.is_player and not unit.dead and unit.health > 1 and alliance(unit.race) ~= mine and unit.distance < 30 then
      if not enemy or (unit.targeting_me and not enemy.targeting_me) or
         (unit.targeting_me == enemy.targeting_me and unit.distance < enemy.distance) then
        enemy = unit
      end
    end
  end
  if enemy then return fight(obs, enemy) end

  local node = NODES[memory.node]
  if not go(obs, node, 12) then return end

  -- At the base: take the banner unless it is already ours.
  for _, object in ipairs(obs.objects) do
    local owner = BANNER_OF[object.entry]
    if (owner ~= nil or NEUTRAL[object.entry]) and object.distance < 30 then
      if owner == mine then
        memory.held_since = memory.held_since or obs.time
        -- Every other character moves on once the base has been ours a while.
        if number % 2 == 1 and obs.time - memory.held_since > 20 then
          memory.node = memory.node % #NODES + 1
          memory.held_since = nil
        end
        return
      end
      memory.held_since = nil
      if object.distance > 4 then
        if not obs.moving then wb.approach(object.guid, 2) memory.goal = nil end
      elseif not busy(obs) then
        if obs.moving then wb.stop() end
        wb.use_object(object.guid)
        memory.taken = memory.taken + 1
      end
      return
    end
  end
end

function on_input(text)
  if text == "rest" then memory.resting = true wb.stop() wb.stop_attack()
  elseif text == "go" then memory.resting = false
  elseif tonumber(text) and NODES[tonumber(text)] then memory.node = tonumber(text) end
end
