-- Our own characters who meet on the same ground join up: creature kills count
-- for all of them, nobody races a friend for a creature, and two attackers are
-- half as bad. Everyone still follows their own quests; a member far away
-- costs nothing (experience and credit are shared only among those near).
--
--   band.step(obs, mates)   -- mates: guid -> name, those that are ours; never takes the tick
--   band.invited(name, mates)
--
-- State is in memory.band.

local M = {}
local MOST = 3                   -- Three share a kill at little loss; more thin it out.
local NEAR, FAR = 45, 250

local function store()
  memory.band = memory.band or { asked = {} }
  return memory.band
end

function M.invited(name, mates)
  for _, ours in pairs(mates or {}) do
    if ours == name then return wb.accept_invite() end
  end
  wb.decline_invite()
end

local function useful(obs, level)
  return math.abs(level - obs.level) <= 3
end

function M.step(obs, mates)
  if not mates or obs.tick % 8 ~= 0 or obs.dead or obs.ghost then return end
  local b = store()
  if #obs.party > 0 then
    local with = false
    for _, m in ipairs(obs.party) do
      if m.online and useful(obs, m.level) and (m.in_view or m.distance and m.distance < FAR) then with = true end
    end
    b.alone = not with and (b.alone or obs.tick) or nil
    if b.alone and obs.tick - b.alone > 480 then  -- Two minutes with nobody about.
      b.alone = nil
      wb.log("leaving the group: nobody near")
      wb.leave_party()
      return
    end
    if not obs.is_leader or #obs.party + 1 >= MOST then return end
  end
  for _, unit in ipairs(obs.units) do
    local name = unit.is_player and mates[unit.guid]
    if name and not unit.in_party and not unit.dead and unit.distance < NEAR and useful(obs, unit.level) and
       (#obs.party > 0 or obs.guid < unit.guid) and obs.tick - (b.asked[name] or -9999) > 240 then
      b.asked[name] = obs.tick
      wb.log("inviting " .. name)
      wb.invite(name)
      return
    end
  end
end

-- What is hitting a friend close by.
function M.assist(obs)
  if #obs.party == 0 then return end
  local best
  for _, unit in ipairs(obs.units) do
    if not unit.dead and not unit.is_player and unit.target and unit.distance < 30 and unit.level <= obs.level + 4 then
      for _, m in ipairs(obs.party) do
        if m.guid == unit.target and (not best or unit.health < best.health) then best = unit end
      end
    end
  end
  return best
end

return M
