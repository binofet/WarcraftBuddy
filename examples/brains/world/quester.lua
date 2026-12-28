-- World party scout, derived from quester.lua's talk step. One fresh
-- "scout" input per reconciled episode. A new VM starts disarmed.
-- Only OBS1 fields drive the choice. The actual menu is outside OBS1.
world = world or { phase = "idle" }
memory = memory or {}

function on_input(text)
  if text == "stop" then
    world.stopped = true
  elseif text == "scout" and world.phase == "idle" then
    world.phase = "gather"
  elseif include("company").input(text, memory.shown) then   -- "stay_out 45": stored for the company's boards (company.lua)
  end
end

local function gathered(obs)
  if not obs.is_leader or not obs.guid or obs.party_leader ~= obs.guid or
     obs.dead or obs.ghost or obs.in_combat or obs.moving or #obs.party == 0 then
    return false
  end
  for _, m in ipairs(obs.party) do
    if not m.online or not m.in_view or m.dead or not m.distance or m.distance > 10 then
      return false
    end
  end
  return true
end

function decide(obs)
  memory.shown = obs                                 -- for the stay_out word (as horde.lua and alliance.lua have it)
  -- A missing or evicted receipt cannot clear an earlier uncertainty.
  -- The actuator returns a boolean, not an errand id, so never attribute
  -- a later receipt to this action or use it as authority to retry.
  for _, e in ipairs(obs.errands) do
    if (e.kind == "quest_hello" or e.kind == "quest_accept" or e.kind == "quest_turn_in")
       and (e.stage == "sent" or e.stage == "unknown") then
      world.held = true
    end
  end
  if world.stopped or world.held or world.phase ~= "gather" or not gathered(obs) then return end
  -- Native units are nearest first. Speak only for this leader.
  for _, unit in ipairs(obs.units) do
    if unit.quest == "offer" and unit.guid and not unit.dead and unit.distance <= 4 then
      world.phase = "attempted"
      world.npc, world.tick = unit.guid, obs.tick
      world.submitted, world.error = wb.quest_hello(unit.guid)
      return
    end
  end
end
