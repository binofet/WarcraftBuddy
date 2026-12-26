-- While the tank walks a pack back to where we fight, it has struck few of
-- them: the least heal on it is more threat than it holds, and they turn on
-- the healer. (The Alliance 24s, Stockade, 2026-12-25 14:59:05, by the film:
-- the tank at 77% with four behind it, Renew on it from 28 yards, and within
-- 0.4 s three of the four ran for the healer. It went eighteen yards forward
-- to "bring the tank what bites us", the tank walked on past it to the
-- corner, and it was dead eight seconds after.)
local M = {}

local HALF = 0.5     -- of its health: under it nothing waits
local BITES = 8      -- yards between one of ours and what strikes it
local BESIDE = 12    -- yards from the tank: it can fight for that one from here
local AT = 8         -- yards: at the place we fight

local function gap(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end
local function placed(p) return type(p) == "table" and type(p.x) == "number" and type(p.y) == "number" end
local function low(u) return type(u.health) == "number" and type(u.max_health) == "number" and u.max_health > 0 and u.health > 1 and u.health < u.max_health * HALF end

-- Do our heals wait for the tank to be back? Not once something is on us, nor
-- for anyone of ours under half. The druid's own rule (raid/mend.lua, `early`).
function M.heals_wait(obs, foes, phase, lead)
  if phase ~= "pull" and phase ~= "shoot" or type(lead) ~= "table" or lead.dead or low(lead) or low(obs) then return false end
  for _, u in ipairs(foes or {}) do if u.targeting_me and not u.dead then return false end end
  for _, m in ipairs(obs.party or {}) do if not m.dead and m.in_view ~= false and low(m) then return false end end
  return true
end

-- Bitten while the tank is still on its way: to the place it is walking to,
-- not to the tank among the pack. The place, or nil: there already, or none.
function M.to_place(obs, phase, anchor)
  if phase ~= "pull" or not placed(anchor) or gap(obs, anchor) <= 6 then return nil end
  return anchor
end

-- The tank on its way back: is one of ours beside it being struck, short of
-- the place, by one that is not asleep? Its name and how many are on it.
function M.struck(obs, foes, sleeper, anchor)
  if not placed(anchor) or gap(obs, anchor) <= AT then return nil end
  for _, m in ipairs(obs.party or {}) do
    if m.guid and not m.dead and placed(m) and gap(obs, m) <= BESIDE and gap(m, anchor) > AT then
      local n, id = 0, string.lower(m.guid)
      for _, u in ipairs(foes or {}) do
        if not u.dead and u.guid ~= sleeper and type(u.target) == "string" and string.lower(u.target) == id and placed(u) and gap(u, m) <= BITES then n = n + 1 end
      end
      if n > 0 then return m.name or "?", n end
    end
  end
  return nil
end

return M
