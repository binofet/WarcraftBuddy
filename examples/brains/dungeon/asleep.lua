-- The last foe of a fight, put to sleep by us. A sheep has no target, so it
-- is not among the foes, and with the others dead the fight was called over
-- with it standing whole in our midst; the party rested beside it and went on
-- past it, and it woke on us when it liked. (The Alliance five in the
-- Ramparts, 2026-12-25: a Darkcaster asleep at the end of fight 33, 14:09:53,
-- awake 14:10:04, the healer at 42%; two packs came in on that fight and the
-- tank died.) Now it is fought while it is alone, as part of the same fight.
local M = {}

local NEAR = 40      -- yards: farther off it is none of ours
local REACH = 40     -- ticks: ten seconds to get to it and wake it
local DRY = 0.2      -- the healer's mana under which it is left asleep

-- The unit to fight now, or nil. `aura(guid)`: is it asleep by one of us?
function M.last(obs, aura, healer_mana, say)
  local w = memory.waking
  if type(w) ~= "table" or type(w.guid) ~= "string" or type(w.at) ~= "number" or obs.tick < w.at then w = nil end
  local guid = w and w.guid or memory.sleeper
  local unit
  for _, u in ipairs(obs.units or {}) do if u.guid == guid then unit = u break end end
  if not unit or unit.dead or not unit.hostile or (unit.health or 0) <= 1 or (unit.distance or 99) > NEAR then memory.waking = nil return nil end
  if w then
    if obs.tick - w.at <= REACH then return unit end
    memory.waking = nil
    return nil
  end
  if not aura(guid) then return nil end
  if healer_mana and healer_mana < DRY then return nil end
  memory.waking = { guid = guid, at = obs.tick }
  memory.sleeper, memory.target, memory.changed = nil, guid, true
  say(obs, string.format("the last one is asleep: %s, %.0f yards off, fought now that it is alone", tostring(unit.name or unit.entry), unit.distance or 0))
  return unit
end

return M
