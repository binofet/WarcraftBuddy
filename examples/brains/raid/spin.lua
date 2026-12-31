-- Those who spin, and strike all about them each second while they do (Battleguard Sartura and her guards).
--
--   spin.on(u)                     does it spin now? By the mark on it (data.spins)
--   spin.from(obs, foes, tank)     whom I am too near to and how far to go, or nil. A tank it looks at stays while its
--                                  health is over half: then it goes too, nobody is worth a tank
--   spin.wait(obs, foes, target)   the one we strike spins: who strikes at arm's length waits outside
--
-- From the guides: blades step back while they spin, and whoever they come at goes out of their way. Not seen in play yet.
local data = include("raid/data")
local M = {}

function M.on(u)
  if not data.spinners[u.entry or 0] or u.dead then return false end
  for _, a in ipairs(wb.auras(u.guid) or {}) do if data.spins[a.spell] then return true end end
  return false
end

function M.from(obs, foes, tank)
  local best, least
  for _, u in ipairs(foes) do
    local reach = data.spinners[u.entry or 0]
    if reach and u.x and not u.dead then
      local d = (u.x - obs.x) ^ 2 + (u.y - obs.y) ^ 2
      if d < reach ^ 2 and (not least or d < least) and not (tank and u.target == obs.guid and obs.health > obs.max_health * 0.5) and M.on(u) then best, least = u, d end
    end
  end
  if best then return best, data.spinners[best.entry] + 3 end
end

function M.wait(obs, foes, target)
  for _, u in ipairs(foes) do if u.guid == target then return M.on(u) end end
  return false
end

return M
