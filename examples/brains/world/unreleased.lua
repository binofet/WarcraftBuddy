-- Dead for the server and alive for our client: health 1 that never rises, food refused, no ghost, no body known. Urksyn, 26 Dec
-- 15:08:58: a death and a teleport within 15 ms; it rested for three hours and twenty minutes, over two restarts, until it was
-- told to release (Thrall, 18:30:29) and stood at a graveyard at once, its body known.
--   unreleased.step(obs)     -- one call a tick; takes none
-- No waiting time is needed: the server does not heed a release from the living or from a ghost (AzerothCore, MiscHandler.cpp,
-- HandleRepopRequestOpcode), so one who really has a single point left loses nothing by asking.
local M = {}
function M.step(obs)
  local s = memory.unreleased
  if (obs.health or 0) > 1 then memory.unreleased = nil return end
  if obs.dead or obs.ghost or obs.health ~= 1 or (obs.max_health or 0) <= 1 or obs.in_combat then return end
  if not s then
    memory.unreleased = { at = obs.tick }
    wb.log(string.format("health 1 and not dead, at %d %.0f %.0f: a release asked for, in case the server holds us dead", obs.map, obs.x, obs.y))
  elseif (obs.tick - s.at) % 12 ~= 0 then return end          -- as often as the match policies ask (arathi_play.lua)
  wb.release()
end
return M
