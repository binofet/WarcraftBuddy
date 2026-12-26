-- One of us alone on a map that is neither the dungeon nor the ground before its
-- door: no way there on foot, no order of the leader's fits. It asks to be
-- placed, and keeps asking.
--
-- (Ragtok, 2026-12-26: killed by players at the Monastery's door, up by the
-- spirit healer, home by the hearthstone to the other continent at 09:13:44,
-- the sickness off ten minutes later; and there it stood at 11:23 without a
-- word, the four a whole run farther. The rule that asks for a place is
-- reached by one who has tried to walk to the door, which here nobody does.)
--
--   adrift.step(obs, here, fit, say, head)   -- true: we are, and stay where we are
--
-- The first time after as long as between two times: the leader may be on his
-- way over to us, or we to him.
local M = {}
local EVERY = 300   -- seconds, as party.lua's stranded() asks

function M.step(obs, here, fit, say, head)
  if obs.map == here.map or obs.map == here.outside.map then memory.adrift = nil return false end
  local a = memory.adrift
  if type(a) ~= "table" or type(a.at) ~= "number" or a.came ~= memory.arrived or obs.time < a.at then
    a = { at = obs.time, came = memory.arrived }   -- came to this map since: anew
    memory.adrift = a
  end
  if obs.time - a.at >= EVERY and fit() then
    a.at = obs.time
    say(obs, head() .. string.format("alone on map %d, %s's door on map %d, no way there on foot: place us at its door, please", obs.map,
                                     here.name or "the dungeon", here.outside.map))
  end
  return true
end

return M
