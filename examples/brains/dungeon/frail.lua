-- One that summons, has next to no health and stands among others not yet in
-- the fight: ours who shoot kill it from where they stand, and the tank keeps
-- his place. (dg4a, Gnomeregan, 2026-12-26 04:09:39: a Mobile Alert System,
-- dead of 98 damage, twenty yards off; the tank went to it "among 6 not in the
-- fight", eight were on us by the end, three of them Agents; a wipe.) It is
-- gone to after all when it still lives after six seconds, or at once when
-- nobody who shoots has it in reach and in sight.
local M = {}

local SHOOTS = { [3] = true, [8] = true, [9] = true }
local SHARE = 0.25   -- of our own health at most, all it has
local REACH = 30     -- yards from the shooter to it
local WAIT = 6       -- seconds

function M.is(obs, u)
  return type(u.max_health) == "number" and u.max_health > 0 and type(obs.max_health) == "number" and u.max_health <= SHARE * obs.max_health
end

local function shooter(obs, u)
  for _, m in ipairs(obs.party or {}) do
    local unit = m.unit and obs.units[m.unit]
    if unit and SHOOTS[unit.class or 0] and not m.dead and m.in_view ~= false and type(m.x) == "number" and type(m.y) == "number" and
       (m.x - u.x) ^ 2 + (m.y - u.y) ^ 2 <= REACH * REACH and
       not (rawget(wb, "sight") and wb.sight(m.x, m.y, m.z or obs.z, u.x, u.y, u.z or obs.z) == false) then return m end
  end
end

-- True while the tank leaves it to them.
function M.leave(obs, u, others, say)
  if not M.is(obs, u) or memory.caller_went == u.guid then return false end
  local f = memory.frail
  if type(f) ~= "table" or f.guid ~= u.guid or type(f.at) ~= "number" or obs.time < f.at then f = nil end
  if f and obs.time - f.at >= WAIT then return false end
  local who = shooter(obs, u)
  if not who then return false end
  if not f then
    memory.frail = { guid = u.guid, at = obs.time }
    say(obs, string.format("%s, %d health, stands among %d not in the fight, %.0f yards off: ours who shoot take it, %s nearest at hand; we stay",
                           u.name or "?", u.max_health, others, u.distance or 0, string.lower(who.name or "?")))
  end
  return true
end

return M
