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
local FIELD = { map = 0, x = -436, y = -690, z = 55, radius = 22 }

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
    elseif corpse.wait <= 0 and obs.tick % 8 == 0 then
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
  local mine = alliance(obs.race)
  local field = memory.field or FIELD

  local enemy = combat.pick(obs, function(unit)
    return unit.is_player and alliance(unit.race) ~= mine
  end, 45)
  if enemy then
    memory.goal = nil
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
  if obs.map ~= field.map then return end
  go(obs, combat.spot(obs, field, field.radius), 4)
end

function on_input(text)
  if text == "rest" then memory.resting = true wb.stop() wb.stop_attack()
  elseif text == "go" then memory.resting = false
  else
    local x, y, z = string.match(text, "^field (%-?[%d.]+) (%-?[%d.]+) (%-?[%d.]+)$")
    if x then memory.field = { map = 0, x = tonumber(x), y = tonumber(y), z = tonumber(z), radius = 22 } memory.goal = nil end
  end
end
