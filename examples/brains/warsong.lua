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

local function has_flag(auras)
  for _, aura in ipairs(auras or {}) do
    if CARRYING[aura.spell] then return true end
  end
  return false
end

local function prefer(unit, current)
  if not current then return true end
  if unit.targeting_me ~= current.targeting_me then return unit.targeting_me end
  return unit.distance < current.distance
end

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

local combat = include("combat")
local busy, fight = combat.busy, combat.fight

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
  local carrying = has_flag(obs.auras)
  -- Mounting drops the flag, and the class engine mounts when a long run lies
  -- ahead: a carrier tells it there is none.
  if carrying then obs.move_remaining = 0 memory.mounting = nil end
  if not obs.in_combat and combat.upkeep(obs) then return end

  -- The gates are shut until the battle starts.
  local home = BASE[mine]
  if (obs.x - home.x) ^ 2 + (obs.y - home.y) ^ 2 < 70 * 70 then
    for _, object in ipairs(obs.objects) do
      if object.type == 0 and object.ready and object.distance < 45 then return end
    end
  end

  local function opponent(unit) return unit.is_player and alliance(unit.race) ~= mine end
  local enemy = combat.pick(obs, opponent, 35)
  local carrier
  if not carrying then
    for _, unit in ipairs(obs.units) do
      if opponent(unit) and not unit.dead and unit.health > 1 and unit.distance < 35
          and has_flag(unit.auras) and prefer(unit, carrier) then carrier = unit end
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

  -- Only break off for a carrier whose flag we can see this tick.
  enemy = carrier or enemy
  if enemy then return fight(obs, enemy) end
  local guard = tonumber(string.sub(obs.guid, -2), 16) % 3 == 0
  local side = mine
  if not guard then side = not mine end
  if guard then go(obs, combat.spot(obs, BASE[side], 7), 3) else go(obs, BASE[side], 3) end
end

function on_input(text)
  if text == "rest" then memory.resting = true wb.stop() wb.stop_attack()
  elseif text == "go" then memory.resting = false end
end
