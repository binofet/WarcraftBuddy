-- A small wb policy: hunt the creature kinds listed in `prey`.
--
--   brain = lua:/path/to/hunter.lua          (config), or live:
--   wb ctl <name> brain use lua:/path/to/hunter.lua
--   wb ctl <name> brain input prey 299 69    change what is hunted
--   wb ctl <name> brain input rest           stand down until told otherwise
--   wb ctl <name> brain reload               after editing this file
--
-- Globals survive a reload, so `memory` keeps its contents across edits.

memory = memory or { prey = { [299] = true }, resting = false, kills = 0 }

local TAPPED_BY_OTHER = 4
local STRIKE_POWER = 150   -- Rage is observed in tenths.

local function choose(obs)
  local fallback
  for _, unit in ipairs(obs.units) do          -- Nearest first.
    if not unit.dead then
      if unit.guid == obs.attack_target then return unit end
      if not fallback and memory.prey[unit.entry]
          and unit.dynamic_flags % (TAPPED_BY_OTHER * 2) < TAPPED_BY_OTHER then
        fallback = unit
      end
    end
  end
  return fallback
end

-- Between fights, pick up what the dead are carrying. Returns true while
-- there is looting to do, so the next fight waits for it.
local function loot_nearby(obs)
  if obs.in_combat then return false end
  if obs.loot and (obs.loot.stage == "opening" or obs.loot.stage == "taking") then return true end
  for _, unit in ipairs(obs.units) do
    -- The corpse just tried is left alone for a while: its lootable mark
    -- lingers a moment after it is emptied, and a refusal will not change.
    local tried = obs.loot and obs.loot.guid == unit.guid and obs.loot.age < 30
    if unit.lootable and unit.distance < 25 and not tried then
      if unit.distance > 4 then
        if not obs.moving then wb.approach(unit.guid, 2) end
      elseif not obs.moving then
        wb.loot(unit.guid)
      end
      return true
    end
  end
  return false
end

function decide(obs)
  if obs.dead or memory.resting then return end
  if loot_nearby(obs) then return end
  local target = choose(obs)
  if memory.target and (not target or target.guid ~= memory.target) then
    for _, unit in ipairs(obs.units) do
      if unit.guid == memory.target and unit.dead then
        memory.kills = memory.kills + 1
        wb.log("kill " .. memory.kills .. ": " .. (unit.name or "entry " .. unit.entry))
      end
    end
  end
  memory.target = target and target.guid
  if not target then return end

  if target.distance > 4 then
    if not obs.moving then wb.approach(target.guid, 2.5) end
    return
  end
  if math.abs(target.bearing) > 0.3 then wb.face_unit(target.guid) end
  if not obs.attacking or obs.attack_target ~= target.guid then wb.attack(target.guid) end

  local strike = obs.bar[1]
  local last = obs.presses[1]
  local waiting = last and (last.stage == "sent" or last.stage == "started")
  if strike and strike.known and obs.power >= (strike.cost or STRIKE_POWER) and not waiting then
    wb.cast(strike.spell, target.guid, obs.tick)
  end
end

function on_input(text)
  local words = {}
  for word in string.gmatch(text, "%S+") do words[#words + 1] = word end
  if words[1] == "rest" then
    memory.resting = true
    wb.stop()
    wb.stop_attack()
  elseif words[1] == "hunt" then
    memory.resting = false
  elseif words[1] == "prey" then
    memory.prey = {}
    for i = 2, #words do memory.prey[tonumber(words[i])] = true end
    memory.resting = false
  else
    error("unknown input: " .. text)
  end
end

function on_message(peer, text)
  wb.log(peer .. " says " .. text)
end
