-- The tank does not walk from what is on us to one that stands by others not
-- yet in the fight: his walk to it wakes them. (The Horde 62s in the Blood
-- Furnace, 2026-12-25 20:30:39: five on us, and a Shadowmoon Warlock on its
-- beat joined from nineteen yards off, some eleven from two Summoners and an
-- Adept. At 20:30:44 the tank struck it, thirteen yards from where we fought;
-- at 20:30:46 those three joined, then two Felhounds; all five dead by
-- 20:32:04.) What is at hand comes first; it is taunted from where we stand,
-- and gone to when nothing else is left, or when it strikes one of ours.
local field = include("field")
local M = {}

local BESIDE = 8      -- yards: at our side already, no walk to it
local CALL = 20       -- yards from one not in the fight: too near it
local STRIKES = 6     -- yards from the one of ours it is on: it strikes them

local function placed(u) return type(u.x) == "number" and type(u.y) == "number" end

-- `foes` without those, and the first one left out (nil with none).
function M.leave(obs, foes)
  local fighting, idle = {}, {}
  for _, u in ipairs(foes) do fighting[u.guid] = true end
  local sap = type(memory.sap) == "table" and memory.sap.held and memory.sap.guid or nil
  for _, u in ipairs(obs.units or {}) do
    if field.real(u) and placed(u) and not field.in_fight(u) and not fighting[u.guid] and u.guid ~= sap then idle[#idle + 1] = u end
  end
  if #idle == 0 then return foes end
  local function strikes(u)
    for _, m in ipairs(obs.party or {}) do
      if m.guid and u.target and string.lower(m.guid) == string.lower(u.target) and placed(m) and field.gap(m, u) < STRIKES then return true end
    end
    return false
  end
  local out, left = {}, nil
  for _, u in ipairs(foes) do
    local by = false
    if placed(u) and (u.distance or 0) > BESIDE and not strikes(u) then
      for _, i in ipairs(idle) do
        if field.gap(u, i) <= CALL and math.abs((u.z or 0) - (i.z or 0)) < 10 then by = true break end
      end
    end
    if by then left = left or u else out[#out + 1] = u end
  end
  if #out == 0 then return foes end
  return out, left
end

return M
