-- Which bosses of the place are dead: the leader's word for all forty, on each of his order lines.
-- Told by hand to the leader alone, "stop 5" left Broodlord alive for the other thirty-nine, and the rule that
-- wakes no neighbour took Firemaw, 27 yards from him, off their list: lost at 88 % (27 Dec 2026).
local M = {}

function M.told(here, run)
  local down, list = run and run.down or {}, {}
  for _, s in ipairs(here.stops or {}) do
    if (s.boss or 0) > 0 and down[s.boss] then list[#list + 1] = string.format("%d", s.boss) end
  end
  return #list > 0 and table.concat(list, ",") or "none"
end

-- For the bosses of this place his word is the whole truth: one he counts alive again is alive for us.
-- Heard from another map it says nothing: he may not know yet where he is.
function M.heard(here, word, map)
  if map ~= here.map then return end
  local dead = {}
  for id in string.gmatch(word, "%d+") do dead[tonumber(id)] = true end
  memory.run = type(memory.run) == "table" and memory.run or {}
  memory.run.down = memory.run.down or {}
  for _, s in ipairs(here.stops or {}) do
    if (s.boss or 0) > 0 then memory.run.down[s.boss] = dead[s.boss] or nil end
  end
end

-- The boss of a stop, alive, among all the client knows of, not only the nearest twenty-four; the nearest first.
function M.seen(obs, stop)
  if (stop.boss or 0) <= 0 or not rawget(wb, "foes") then return nil end
  local best
  for _, u in ipairs(wb.foes(150) or {}) do      -- 150: he stood 105 yards off that evening
    if u.entry == stop.boss and not u.dead and u.x and (not best or (u.distance or 999) < (best.distance or 999)) then best = u end
  end
  return best
end

return M
