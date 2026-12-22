-- A standing world-PvP brawl: both factions walk to one field and fight
-- whoever of the other side is there. Killed, they run back from the
-- graveyard to their body and go again. Every character on both sides runs
-- this one file.
--
--   wb ctl <name> brain use lua:/path/to/brawl.lua
--   wb ctl <name> brain input rest | go | field <x> <y> <z>
--
-- The field is Hillsbrad's, between Tarren Mill and Southshore; `field`
-- moves it for this character.

memory = memory or { resting = false, deaths = 0, kills = 0 }

local combat = include("combat")
local class = include("class")

local ALLIANCE_RACES = { [1] = true, [3] = true, [4] = true, [7] = true, [11] = true }
local FIELD = { map = 0, x = -436, y = -690, z = 55, radius = 30 }

-- The winners do not stand on the losers' bodies: with no enemy in sight they
-- push on toward the enemy's town, a step at a time, where its guards and its
-- risen dead meet them. Whoever dies starts again from the field.
local PUSH = {
  [true]  = { { x = -332, y = -746, z = 52 }, { x = -227, y = -802, z = 53 }, { x = -123, y = -859, z = 54 }, { x = -18, y = -915, z = 55 } },
  [false] = { { x = -531, y = -654, z = 42 }, { x = -626, y = -618, z = 33 }, { x = -720, y = -581, z = 24 }, { x = -815, y = -545, z = 15 } },
}
local QUIET = 80             -- ticks without an enemy before the next step
-- Two steps, half way to the enemy's town and no further: in the town its guards do the
-- killing, and at one moment 60 of 100 were dead or walking back (21 Dec 2026).
local REACH = 2
local WAVE = 20              -- seconds between the moments a side's dead stand up

local function alliance(race) return ALLIANCE_RACES[race] == true end
local function apart(ax, ay, bx, by) return math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2) end

local function go(obs, place, near)
  if apart(place.x, place.y, obs.x, obs.y) <= near then return true end
  local goal = memory.goal
  if not obs.moving or not goal or apart(goal.x, goal.y, place.x, place.y) > 4 then
    local ok, why = wb.move_to(place.x, place.y, place.z)
    if not ok and obs.tick % 40 == 0 then wb.log("no way to the field: " .. tostring(why)) end
    memory.goal = { x = place.x, y = place.y }
  end
  return false
end

local function dead(obs)
  if obs.dead and not obs.ghost then
    if not memory.fell then
      memory.fell = true
      memory.push, memory.quiet = 0, 0
      memory.deaths = memory.deaths + 1
    end
    if obs.tick % 12 == 0 then wb.release() end
    return true
  end
  if not obs.ghost then
    memory.fell = nil
    return false
  end
  local corpse = obs.corpse
  if corpse and corpse.same_map then
    if corpse.distance > 25 then
      if not obs.moving or obs.tick % 40 == 0 then wb.move_to(corpse.x, corpse.y, corpse.z) end
    -- The dead of a side rise together, in the same few seconds of each wave:
    -- one at a time they are cut down as they stand up.
    elseif corpse.wait <= 0 and obs.time % WAVE < 5 and obs.tick % 4 == 0 then
      wb.reclaim()
    end
  end
  return true
end

function decide(obs)
  if dead(obs) then return end
  if memory.resting then return end
  -- Off a PvP realm nobody can be attacked until flagged; the flag is ours to raise, and is asked for again now and then.
  if not memory.flagged_at or obs.tick - memory.flagged_at > 240 or obs.tick < memory.flagged_at then
    wb.set_pvp(true)
    memory.flagged_at = obs.tick
  end
  if class.taming and class.taming(obs) then return end   -- A taming channel: no step, no press.
  local mine = alliance(obs.race)
  local field = memory.field or FIELD

  local enemy = combat.pick(obs, function(unit)
    return unit.is_player and alliance(unit.race) ~= mine
  end, 45)
  if enemy then
    memory.goal, memory.quiet = nil, 0
    return combat.fight(obs, enemy)
  end
  -- A creature or guard that has picked on us.
  for _, unit in ipairs(obs.units) do
    if not unit.is_player and unit.hostile and unit.targeting_me and not unit.dead and unit.distance < 30 then
      memory.goal = nil
      return combat.fight(obs, unit)
    end
  end
  if combat.support(obs) then return end
  if not obs.in_combat and combat.upkeep(obs) then return end
  -- A hunter with no pet tames one, and every pet is called, revived and fed.
  if not obs.in_combat and combat.pet_errand(obs) then
    if obs.moving then wb.stop() end   -- Tame Beast is a channel: a step breaks it.
    memory.goal = nil
    return
  end
  if obs.map ~= field.map then return end
  local step = not memory.field and PUSH[mine][math.min(memory.push or 0, REACH)]
  local place = step and { x = step.x, y = step.y, z = step.z } or field
  if go(obs, combat.spot(obs, place, field.radius), 4) or apart(obs.x, obs.y, place.x, place.y) < field.radius + 8 then
    memory.quiet = (memory.quiet or 0) + 1
    if memory.quiet > QUIET and (memory.push or 0) < REACH then
      memory.push, memory.quiet, memory.goal = (memory.push or 0) + 1, 0, nil
    end
  end
end

function on_input(text)
  if text == "rest" then memory.resting = true wb.stop() wb.stop_attack()
  elseif text == "go" then memory.resting = false
  else
    local x, y, z = string.match(text, "^field (%-?[%d.]+) (%-?[%d.]+) (%-?[%d.]+)$")
    if x then memory.field = { map = 0, x = tonumber(x), y = tonumber(y), z = tonumber(z), radius = 22 } memory.goal = nil end
  end
end
