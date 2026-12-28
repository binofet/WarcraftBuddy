-- Out of a boss's sight while what he piles up on everybody runs out (data.lua, a stop's `hide`).
-- Firemaw's Flame Buffet strikes all he sees every five seconds, 150 and 150 more for each one
-- already on us, and lies twenty seconds from the last. In the try of 27 Dec 21:13 nobody died of
-- his breath; from the fifteenth on each took five or six of us, and he stood at 92%.
-- Behind a wall nothing is added and it all falls off: there and back by turns, two halves of each
-- trade, so that never all who heal are away. Whoever tanks stays.
--   if hide.run(obs, boss, stop, half, go, stand, say) then return end
local M = {}

local function piled(obs, spell)
  for _, a in ipairs(wb.auras(obs.guid) or {}) do
    if a.spell == spell then return math.max(a.stacks or 0, 1) end
  end
  return 0
end

function M.run(obs, boss, stop, half, go, stand, say)
  -- The count's first name was the rogues' own (classes/rogue.lua, the tick of their stealth), and our
  -- table under it stopped all four of them in Firemaw's last fight (27 Dec 21:29): taken out again.
  if type(memory.hid) == "table" then memory.hid = nil end
  if obs.dead or obs.ghost then memory.hiding, memory.hide_n = nil, nil return false end
  local on = memory.hiding
  if type(on) ~= "table" or type(on.at) ~= "table" or obs.tick < on.tick then on = nil end
  -- Behind the wall he may be off our list: we stay for as long as his pile is on us.
  local h = stop and stop.hide or on and on.at
  if not h or not on and not boss then return false end
  local n = piled(obs, h.spell)
  if boss and (type(memory.hide_n) ~= "table" or memory.hide_n.guid ~= boss.guid) then memory.hide_n = { guid = boss.guid, n = 0 } end
  if on and n == 0 then
    say(obs, string.format("HIDE over after %.0f s, health %.0f%%: back to my place", (obs.tick - on.tick) / 4, 100 * obs.health / math.max(obs.max_health, 1)))
    memory.hiding = nil
    return false
  end
  if not on then
    -- The first time one half goes at half the pile: from then on they are away by turns.
    if n < (half and memory.hide_n.n == 0 and math.floor(h.at / 2) or h.at) then return false end
    memory.hiding = { at = h, tick = obs.tick }
    memory.hide_n.n = memory.hide_n.n + 1
    say(obs, string.format("HIDE: %d on me, health %.0f%%: out of his sight till they are gone", n, 100 * obs.health / math.max(obs.max_health, 1)))
  end
  if (obs.x - h.x) ^ 2 + (obs.y - h.y) ^ 2 > 3 ^ 2 then go(obs, h) elseif obs.moving then stand(obs) end
  return true
end

return M
