-- Our own characters who meet on the same ground join up: creature kills count
-- for all of them, nobody races a friend for a creature, and two attackers are
-- half as bad. Everyone still follows their own quests; a member far away
-- costs nothing (experience and credit are shared only among those near).
--
-- Who is one of ours: a player near by, of our level, whose client answers us.
-- Nobody else is invited.
--
--   band.step(obs)            -- never takes the tick
--   band.heard(peer, text)    -- from on_message
--   band.invited(name)        -- from on_invite
--
-- State is in memory.band.

local M = {}
local MOST = 3                   -- Three share a kill at little loss; more thin it out.
local NEAR, FAR = 45, 250

local function store()
  memory.band = memory.band or { asked = {} }
  memory.band.ours, memory.band.hailed = memory.band.ours or {}, memory.band.hailed or {}
  return memory.band
end

local HAIL, ANSWER = "world:hail", "world:here"

function M.heard(peer, text)
  if text ~= HAIL and text ~= ANSWER then return end
  peer = string.lower(peer)
  store().ours[peer] = true
  if text == HAIL then wb.tell(peer, ANSWER) end
end

function M.invited(name)
  if store().ours[string.lower(name)] then return wb.accept_invite() end
  wb.decline_invite()
end

-- The name of a player who is one of ours, else nil: not known yet, or a stranger.
local function mate(obs, unit)
  local name = wb.player_name and wb.player_name(unit.guid)
  if not name then return nil end
  local b, key = store(), string.lower(name)
  if b.ours[key] then return name end
  if not b.hailed[key] or obs.tick < b.hailed[key] or obs.tick - b.hailed[key] > 2400 then   -- Again in ten minutes.
    b.hailed[key] = obs.tick
    wb.tell(key, HAIL)
  end
end

local function useful(obs, level)
  return math.abs(level - obs.level) <= 3
end

function M.step(obs)
  if obs.tick % 8 ~= 0 or obs.dead or obs.ghost then return end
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
    local name = unit.is_player and not unit.hostile and unit.guid ~= obs.guid and not unit.in_party and not unit.dead and
                 unit.distance < NEAR and useful(obs, unit.level) and mate(obs, unit)
    -- One invite at a time, half a minute for an answer, the same name again in
    -- ten minutes: in a crowded starting zone (300 newcomers, 08:00 on 23 Dec)
    -- most asked were in a group already, and a minute's wait per name alone
    -- sent an invite every 2-4 s.
    if name and
       (#obs.party > 0 or obs.guid < unit.guid) and obs.tick - (b.asked[name] or -9999) > 2400 and
       (obs.tick - (b.last or -9999) > 120 or obs.tick < b.last) then
      b.asked[name], b.last = obs.tick, obs.tick
      wb.log("inviting " .. name)
      wb.invite(name)
      return
    end
  end
end

-- Not alone where enemy players are about (Thrall and Joel, 24 Dec: ten of
-- thirteen deaths to players in an hour were first meetings alone, with
-- players of 35 to 41 against our 28 to 31; "five of ours at 30 beat one
-- 38"). For ten minutes after an enemy player was in sight, those in a group
-- keep within 40 yd of one of them: the one with the lowest guid among those
-- in reach carries on, the others come to it. True while walking to it.
local CLOSE, WARY = 40, 2400
function M.close(obs, walk)
  local b = store()
  -- Alone: nothing to keep with, and nothing looked at. The look for enemy
  -- players is once in two seconds, not each tick (Thrall: the tick is dear).
  if #obs.party == 0 then b.closing = nil return false end
  if obs.tick % 8 == 0 then
    for _, unit in ipairs(obs.units) do
      if unit.is_player and unit.hostile and not unit.dead then b.foe_at = obs.tick break end
    end
  end
  if not b.foe_at or obs.tick < b.foe_at or obs.tick - b.foe_at > WARY then return false end
  if obs.in_combat or obs.dead or obs.ghost then return false end
  local lead
  for _, m in ipairs(obs.party) do
    if m.online and not m.dead and m.guid and m.x and m.distance and m.distance < FAR and
       useful(obs, m.level) and m.guid < obs.guid and (not lead or m.guid < lead.guid) then lead = m end
  end
  if not lead or lead.distance <= CLOSE then b.closing = nil return false end
  if not b.closing then
    b.closing = obs.tick
    wb.log(string.format("enemy players about: keeping with the group (%.0f yd off)", lead.distance))
  end
  return walk(obs, { map = obs.map, x = lead.x, y = lead.y, z = lead.z or obs.z }, CLOSE - 15) == "going"
end

-- What is hitting a friend close by. An enemy player on one of us is helped
-- against at once, whatever its level.
function M.assist(obs)
  if #obs.party == 0 then return end
  local best
  for _, unit in ipairs(obs.units) do
    if not unit.dead and unit.is_player and unit.hostile and unit.target and unit.distance < 60 then
      for _, m in ipairs(obs.party) do
        if m.guid == unit.target and (not best or not best.is_player or unit.health < best.health) then best = unit end
      end
    elseif not (best and best.is_player) and not unit.dead and not unit.is_player and unit.target and unit.distance < 30 and unit.level <= obs.level + 4 then
      for _, m in ipairs(obs.party) do
        if m.guid == unit.target and (not best or unit.health < best.health) then best = unit end
      end
    end
  end
  return best
end

return M
