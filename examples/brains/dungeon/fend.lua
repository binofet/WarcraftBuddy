-- Players of the other side who strike one of ours are fought back, by all
-- within reach, on one target. field.lua counts creatures only, so to the
-- party there was nobody: dga (five of level 35) on the road to the Scarlet
-- Monastery, 2026-12-25 23:35:36 to 23:36:33, all dead to three residents,
-- the tank's last words each time "foes: none", and nothing pressed. The
-- owner's rule: one struck defends itself, whatever it was told.
-- Only one who has begun it: in combat (the flag), with one of ours for its
-- target who is in combat too. One riding by, or only looking, is left be.
local M = {}
local field = include("field")

local REACH, HOLD = 40, 20      -- yards; seconds one that struck is still a foe with another target or none
local VAIN, LEFT = 40, 120      -- seconds without harm either way, then so long left alone

local function store()
  local s = memory.fend
  if type(s) ~= "table" or type(s.on) ~= "table" or type(s.left) ~= "table" then s = { on = {}, left = {} } memory.fend = s end
  return s
end

-- Those players, nearest first.
function M.foes(obs)
  local s, ours, fighting, list = store(), field.ours(obs), {}, {}
  for _, u in ipairs(obs.units or {}) do if field.in_fight(u) then fighting[u.guid] = true end end
  if obs.in_combat then fighting[obs.guid] = true end
  for guid, t in pairs(s.on) do if obs.time < t or obs.time - t > HOLD then s.on[guid] = nil end end
  for guid, t in pairs(s.left) do if obs.time >= t or t - obs.time > LEFT then s.left[guid] = nil end end
  for _, u in ipairs(obs.units or {}) do
    if u.is_player and u.hostile and not u.dead and (u.health or 0) > 1 and not ours[u.guid] and (u.distance or 99) <= REACH then
      if u.target and ours[u.target] and field.in_fight(u) and fighting[u.target] then s.on[u.guid] = obs.time end
      if s.on[u.guid] and not s.left[u.guid] then list[#list + 1] = u end
    end
  end
  table.sort(list, function(a, b) return a.distance < b.distance end)
  return list
end

-- True when it used the tick. `fight(obs, unit)`: the class's own.
function M.step(obs, fight, say)
  if obs.dead or obs.ghost then return false end
  local s, list = store(), M.foes(obs)
  if #list == 0 then s.at = nil return false end
  -- One target for all: the weakest; the one we are on is kept while it lives.
  local best
  for _, u in ipairs(list) do
    if u.guid == s.at then best = u break end
    if not best or u.health < best.health then best = u end
  end
  if s.at ~= best.guid then
    s.at, s.since, s.health, s.mine = best.guid, obs.time, best.health, obs.health
    say(obs, string.format("struck by players, %d of them: at %s (level %s, %.0f yards)", #list, tostring(best.name or best.guid), tostring(best.level or "?"), best.distance))
  elseif best.health < s.health or obs.health < s.mine then
    s.since, s.health, s.mine = obs.time, best.health, obs.health
  elseif obs.time - s.since > VAIN then
    say(obs, string.format("no harm done either way in %d s: %s left alone for %d s", VAIN, tostring(best.name or best.guid), LEFT))
    s.left[best.guid], s.at = obs.time + LEFT, nil
    wb.stop_attack()
    return false
  else
    s.health, s.mine = best.health, obs.health   -- healed meanwhile: hurt is less than that
  end
  fight(obs, best)
  return true
end

return M
