-- One of ours cursed to strike its own side (field.bane): the cursed one and
-- the others walk apart until none of ours stands within its reach. In a fight
-- asked by all but the tank (off_blast in party.lua); after one by the tank as
-- well, since the curse outlives the one who laid it. (The Alliance five in
-- the Ramparts, 2026-12-25: Omor the Unscarred dead at 14:21:25 with his
-- Treacherous Aura fresh on Oulbel; the five gathered to rest, eight blows of
-- some 370 each on all, and Oultok dead at 14:21:35.)
local field = include("field")
local M = {}

-- True while we walk: the caller orders nothing else this tick.
function M.apart(obs, go, say)
  local mine, other, fact = field.bane(obs)
  local ax, ay, reach, nearest = 0, 0, 0, nil
  if mine then
    reach = mine.reach
    for _, m in ipairs(obs.party or {}) do
      local u = m.unit and obs.units[m.unit]
      if u and not u.dead and type(u.x) == "number" and type(u.y) == "number" then
        local g = field.gap(obs, u)
        if g < reach + 3 then
          local d = math.max(g, 1)
          ax, ay = ax + (obs.x - u.x) / (d * d), ay + (obs.y - u.y) / (d * d)
          if not nearest or g < nearest then nearest = g end
        end
      end
    end
  end
  if other and field.gap(obs, other) < fact.reach + 3 then
    local g = field.gap(obs, other)
    local d = math.max(g, 1)
    ax, ay = ax + (obs.x - other.x) / (d * d), ay + (obs.y - other.y) / (d * d)
    reach = math.max(reach, fact.reach)
    if not nearest or g < nearest then nearest = g end
  end
  if nearest then
    if type(memory.bane_at) ~= "number" or obs.tick - memory.bane_at > 60 or obs.tick < memory.bane_at then
      say(obs, string.format("%s on %s: it strikes ours within %.0f yards of the one cursed; apart, one of ours is %.0f off",
                             tostring((mine or fact).name or "a curse"), mine and "us" or tostring(other.name or "one of ours"), reach, nearest))
    end
    memory.bane_at = obs.tick
    local d = math.sqrt(ax * ax + ay * ay)
    if d < 0.0005 then ax, ay, d = 1, 0, 1 end
    go(obs, { x = obs.x + ax / d * (reach + 6 - nearest), y = obs.y + ay / d * (reach + 6 - nearest), z = obs.z }, "apart from one cursed")
    return true
  end
  return false
end

return M
