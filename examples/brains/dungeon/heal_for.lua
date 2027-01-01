-- The healer's heal refused for want of sight: whom it was for, and up to that one, not to the tank.
-- (Tuldan's five, Zul'Farrak, 30 Dec 2026, 14:16:58 to 14:17:16: Hydromancer Velratha and three with her on Voxhil, fourteen
-- yards out before us; the healer "out of sight of the tank, 3 yards: stepping up", six seconds later "1 yards", and Voxhil dead
-- with the healer beside the tank. In the logs of our groups to that day the step up was said within five yards of the tank in every one.)
local M = {}
-- Both as in the step up to the tank (party.lua): as long, in ticks, and as near, in yards; refused so near, to the very place.
local LONG, NEAR = 16, 5

-- Whom that press was at: a guid, or nil where nobody noted it.
local function at(last)
  return type(last) == "table" and memory.pressed_spell == last.spell and type(memory.pressed_on) == "string" and memory.pressed_on or nil
end

local function ours(obs, guid)
  for _, m in ipairs(obs.party or {}) do
    if m.guid == guid then return not m.dead and m.in_view ~= false and type(m.distance) == "number" and m or nil end
  end
end

-- `last`: a press just refused for sight. True when it was for the tank, or for nobody we know of: the step up to him is right.
function M.tank(obs, last, lead)
  local guid = at(last)
  return guid == nil or guid == lead.guid
end

-- True while we walk to the one of us our heal could not see.
function M.step(obs, last, lead, say)
  local w = type(memory.heal_for) == "table" and memory.heal_for or nil
  if last and last.stage == "failed" and last.reason == 47 and last.age < 1.5 and not (w and w.id == last.id) then
    local m = not M.tank(obs, last, lead) and ours(obs, at(last))
    w = m and { id = last.id, guid = m.guid, at = obs.tick, to = m.distance <= NEAR and 1 or NEAR } or nil
    if m then say(obs, string.format("out of sight of %s, %.0f yards: stepping up", m.name or "one of us", m.distance)) end
    memory.heal_for = w
  end
  if not w or w.over then return false end
  local m = ours(obs, w.guid)
  if not m or obs.tick < w.at or obs.tick - w.at >= LONG or m.distance <= w.to then
    w.over = true   -- kept with its id: the same refusal is not taken up twice
    return false
  end
  if not obs.moving then wb.approach(m.guid, w.to - 1) end
  return true
end

return M
