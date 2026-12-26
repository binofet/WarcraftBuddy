-- A foe that says beforehand it will burst: an aura on it, and seconds later
-- damage on all about it. The aura's own facts name no damage, so the row in
-- instances.lua does: bursts = { [aura] = the spell that strikes }. All of
-- us, the tank too, step out of that spell's reach, by the shortest way, and
-- stay out until a second after the aura is gone.
-- (Keli'dan the Breaker, the Blood Furnace, from our recordings dg5a-bf-run1,
-- dg5a-bf-pk1 and dg5h-bf-pk1, five of his Fire Novas (33132): each time an
-- aura more on him 5.0 seconds before; those of us at 2 to 9 yards were struck
-- for 1,466 to 2,631, a pet at 14 too, one at 18 and all at 21 to 23 were not.
-- Our casters have 4,000 to 4,500 health. First fought 2026-12-25 19:05: the
-- aura takes his target from him, and he was no foe of ours while it ran.)
local M = {}

local EDGE = 6       -- yards beyond the reach: nearer is struck (both bodies count; bane.lua)
local PAST = 9       -- yards beyond the reach we go to
local AFTER = 4      -- ticks after the aura is gone
local LONGEST = 60   -- ticks: an aura that stays longer is no warning

local function auras_of(u)
  local ok, list = pcall(wb.auras, u.guid)
  if ok and type(list) == "table" then return list end
  return type(u.auras) == "table" and u.auras or {}
end

-- The foe about to burst, and the strike's reach.
function M.near(foes, row)
  local bursts = type(row) == "table" and row.bursts
  if type(bursts) ~= "table" then return nil end
  for _, u in ipairs(foes or {}) do
    if not u.dead and u.hostile ~= false and not u.is_player and type(u.x) == "number" and type(u.y) == "number" and (u.distance or 0) < 60 then
      for _, a in ipairs(auras_of(u)) do
        local strike = type(a) == "table" and bursts[a.spell]
        if strike then
          local ok, f = pcall(wb.spell, strike)
          return u, ok and type(f) == "table" and type(f.radius) == "number" and f.radius > 0 and f.radius or 15
        end
      end
    end
  end
end

-- True while stepping out, or waiting outside (whoever fights at arm's length).
function M.off(obs, foes, row, close, go, say)
  if type(row) ~= "table" or type(row.bursts) ~= "table" then return false end
  local m = memory.burst
  if type(m) ~= "table" or type(m.x) ~= "number" or type(m.y) ~= "number" or type(m.reach) ~= "number" or type(m.at) ~= "number" or type(m.seen) ~= "number" or
     obs.tick < m.seen or obs.tick - m.seen > AFTER then m = nil end
  local u, reach = M.near(foes, row)
  if u then
    if not m then
      m = { at = obs.tick }
      say(obs, string.format("%s is about to burst: out of its %.0f yards", u.name or "?", reach))
    end
    m.x, m.y, m.reach, m.seen = u.x, u.y, reach, obs.tick
  end
  memory.burst = m
  if not m or obs.tick - m.at > LONGEST then return false end
  local dx, dy = obs.x - m.x, obs.y - m.y
  local d = math.sqrt(dx * dx + dy * dy)
  if d < m.reach + EDGE then
    if d < 0.5 then dx, dy, d = 1, 0, 1 end
    local out = m.reach + PAST
    go(obs, { x = m.x + dx / d * out, y = m.y + dy / d * out, z = obs.z }, "out of a burst")
    return true
  end
  if not close then return false end
  if obs.moving and d > m.reach + PAST - 1 then wb.stop() end
  memory.waited = obs.tick
  return true
end

return M
