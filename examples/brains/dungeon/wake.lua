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

-- Those in view who are not in the fight.
local function not_in_it(obs, foes)
  local fighting, idle = {}, {}
  for _, u in ipairs(foes) do fighting[u.guid] = true end
  local sap = type(memory.sap) == "table" and memory.sap.held and memory.sap.guid or nil
  for _, u in ipairs(obs.units or {}) do
    if field.real(u) and placed(u) and not field.in_fight(u) and not fighting[u.guid] and u.guid ~= sap then idle[#idle + 1] = u end
  end
  return idle
end

-- `foes` without those, and the first one left out (nil with none).
function M.leave(obs, foes)
  local idle = not_in_it(obs, foes)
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

-- Nothing at hand, and what is on us is still on its way: the tank waits for
-- it where it stands, when nobody else notices us here and somebody would
-- where it is. (The Cathedral, 2026-12-26 15:25:22: a Wizard came at us, the
-- tank went eight yards to meet it, into the notice of an Abbot 23 yards off;
-- it came with four more, then five from behind them, all five dead.) One that
-- has stood still longer than the game's global cooldown, a second and a half,
-- does not come: gone to as before.
-- Moving is another place than at the last look, not the client's word for it.
-- (The Deadmines, 2026-12-26 20:06 to 20:36: a Defias Taskmaster "moving" at
-- every look and 59.8 yards off at each; the five waited for it half an hour,
-- and a second five for another one from 20:20.)
local COOLDOWN = 1.5
function M.await(obs, foes, say)
  local a = memory.awaited
  if type(a) ~= "table" or type(a.at) ~= "table" or a.fight ~= memory.fighting then a = { at = {}, fight = memory.fighting } memory.awaited = a end
  local ours = field.ours(obs)
  local others = not_in_it(obs, foes)
  if #foes == 0 or #others == 0 or field.to_spare(obs, others, obs) <= 0 then return nil end
  local wakes
  for _, u in ipairs(foes) do
    if not placed(u) or (u.distance or 0) <= BESIDE or not (u.target and ours[u.target]) then return nil end
    for _, m in ipairs(obs.party or {}) do
      if m.guid and string.lower(m.guid) == string.lower(u.target) and placed(m) and field.gap(m, u) < STRIKES then return nil end
    end
    local since = a.at[u.guid]
    if type(a.was) ~= "table" then a.was = {} end
    local was = a.was[u.guid]
    local moved = type(was) ~= "table" or was[1] ~= u.x or was[2] ~= u.y
    a.was[u.guid] = { u.x, u.y }
    if u.moving and moved or type(since) ~= "number" or since > obs.time then since = obs.time a.at[u.guid] = since end
    if obs.time - since > COOLDOWN then return nil end
    if field.to_spare(obs, others, u) <= 0 then wakes = wakes or u end
  end
  if wakes and a.said ~= wakes.guid then
    a.said = wakes.guid
    say(obs, string.format("%s comes to us, %.0f yards off, in the notice of others: waited for here", wakes.name or "?", wakes.distance or 0))
  end
  return wakes
end

return M
