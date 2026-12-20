-- A two-role party policy. The same file runs on every member.
--
-- A fighter (any class but paladin here) hunts the creature kinds in
-- memory.prey and tells the party which one it is on. A healer accepts
-- invitations, stays near the leader, heals whoever is hurt, and otherwise
-- helps with the fighter's target.
--
--   wb ctl <name> brain use lua:/path/to/party.lua
--   wb ctl <leader> brain input invite Brenwyn
--   wb ctl <name> brain input prey 299 69
--   wb ctl <name> brain input heal_below 0.9
--   wb ctl <name> brain input rest | hunt

memory = memory or {
  prey = { [299] = true },
  resting = false,
  heal_below = 0.7,   -- Heal anyone under this share of their health.
  heal_spell = 635,   -- Holy Light.
  follow_yards = 8,
  assist = nil,       -- The guid the fighter said it is on.
  heals = 0,
}

local PALADIN = 2
local TAPPED_BY_OTHER = 4

local function waiting(obs)
  local last = obs.presses[1]
  return last and (last.stage == "sent" or last.stage == "started")
end

local function find_unit(obs, guid)
  for _, unit in ipairs(obs.units) do
    if unit.guid == guid then return unit end
  end
end

local function fight(obs, target)
  if target.distance > 4 then
    if not obs.moving then wb.approach(target.guid, 2.5) end
    return
  end
  if math.abs(target.bearing) > 0.3 then wb.face_unit(target.guid) end
  if not obs.attacking or obs.attack_target ~= target.guid then wb.attack(target.guid) end
  local strike = obs.bar[1]
  if strike and strike.known and obs.power >= (strike.cost or 150) and not waiting(obs) then
    wb.cast(strike.spell, target.guid, obs.tick)
  end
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

local function fighter(obs)
  if loot_nearby(obs) then return end
  local target
  for _, unit in ipairs(obs.units) do
    if not unit.dead and not unit.in_party then
      if unit.guid == obs.attack_target then target = unit break end
      if not target and memory.prey[unit.entry]
          and unit.dynamic_flags % (TAPPED_BY_OTHER * 2) < TAPPED_BY_OTHER then
        target = unit
      end
    end
  end
  local guid = target and target.guid
  if guid ~= memory.told then
    wb.tell_party("target " .. (guid or "none"))
    memory.told = guid
  end
  if target then fight(obs, target) end
end

-- The most hurt of the healer and the members it can see, if anyone is
-- hurt enough.
local function most_hurt(obs)
  local worst, share = nil, memory.heal_below
  local function consider(guid, health, max_health, distance)
    if max_health > 0 and health > 0 and health / max_health < share then
      worst, share = { guid = guid, distance = distance }, health / max_health
    end
  end
  consider(obs.guid, obs.health, obs.max_health, 0)
  for _, member in ipairs(obs.party) do
    if member.in_view and not member.dead then
      consider(member.guid, member.health, member.max_health, member.distance)
    end
  end
  return worst
end

local function healer(obs)
  local hurt = most_hurt(obs)
  if hurt then
    if obs.casting_spell or waiting(obs) then return end      -- A heal is already on its way.
    -- Know the price before pressing: the spell data says what it costs.
    local heal = wb.spell(memory.heal_spell)
    if heal and obs.power < heal.cost + heal.cost_percent * obs.base_mana / 100 then hurt = nil end
  end
  if hurt then
    -- The server said there was no mana for the last one: give it time to
    -- come back instead of pressing into the same answer.
    local last = obs.presses[1]
    if last and last.reason_name == "not enough power" and last.age < 8 then
      hurt = nil
    end
  end
  if hurt then
    if hurt.distance > 30 then
      if not obs.moving then wb.approach(hurt.guid, 20) end
      return
    end
    if obs.moving then wb.stop() return end                    -- Cast from standing, next tick.
    if hurt.guid ~= obs.guid then wb.face_unit(hurt.guid) end
    if wb.cast(memory.heal_spell, hurt.guid, obs.tick) then memory.heals = memory.heals + 1 end
    return
  end

  local assist = memory.assist and find_unit(obs, memory.assist)
  if assist and not assist.dead then return fight(obs, assist) end

  for _, member in ipairs(obs.party) do                        -- Nothing to do: keep up.
    if member.is_leader and member.in_view and member.distance > memory.follow_yards
        and not obs.moving then
      wb.approach(member.guid, memory.follow_yards / 2)
    end
  end
end

function decide(obs)
  if obs.dead or memory.resting then return end
  if obs.class == PALADIN then healer(obs) else fighter(obs) end
end

function on_message(peer, text)
  local guid = string.match(text, "^target (%x+)$")
  if guid then memory.assist = guid
  elseif text == "target none" then memory.assist = nil end
end

-- This example joins anyone who asks. A real policy would check the name.
function on_invite(name)
  wb.log("joining " .. name)
  wb.accept_invite()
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
  elseif words[1] == "invite" and words[2] then
    wb.invite(words[2])
  elseif words[1] == "leave" then
    wb.leave_party()
  elseif words[1] == "heal_below" and tonumber(words[2]) then
    memory.heal_below = tonumber(words[2])
  elseif words[1] == "prey" then
    memory.prey = {}
    for i = 2, #words do memory.prey[tonumber(words[i])] = true end
  else
    error("unknown input: " .. text)
  end
end
