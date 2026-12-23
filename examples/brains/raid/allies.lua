-- Our own people in reach, from the whole group's roster. obs.units keeps
-- eight places for friends once enemies crowd it, so in a raid of forty a
-- healer would not find its tank there. Without a roster: obs.units.
--
--   allies.list(obs, yards)   { guid, health, max_health, distance, dead, class, x, y, z }, ourselves not among them
--   allies.find(obs, guid)
local M = {}
local at, all

local function everyone(obs)
  if at == obs then return all end
  at, all = obs, {}
  local r = rawget(wb, "roster") and wb.roster()
  for _, m in ipairs(r and r.members or {}) do
    if m.in_view and m.online ~= false and m.distance then all[#all + 1] = m end
  end
  if #all == 0 then
    for _, u in ipairs(obs.units) do
      if u.is_player and u.hostile == false then all[#all + 1] = u end
    end
  end
  return all
end

function M.list(obs, yards)
  local list = {}
  for _, m in ipairs(everyone(obs)) do if m.distance <= yards then list[#list + 1] = m end end
  return list
end

function M.find(obs, guid)
  for _, m in ipairs(everyone(obs)) do if m.guid == guid then return m end end
end

return M
