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
local struck = include("struck")       -- which enemy players have truly struck one of us
local prize = include("prize")         -- who makes one goes about alone until it is made
local company = include("company")     -- a group called together for one quest: while it stands, nothing here moves it
local MOST = 3                   -- Three share a kill at little loss; more thin it out.
local NEAR, FAR = 45, 250

local function store()
  memory.band = memory.band or { asked = {} }
  memory.band.ours, memory.band.hailed = memory.band.ours or {}, memory.band.hailed or {}
  return memory.band
end

local HAIL, ANSWER = "world:hail", "world:here"

function M.heard(peer, text)
  if company.heard(peer, text) then return end
  if text ~= HAIL and text ~= ANSWER then return end
  peer = string.lower(peer)
  store().ours[peer] = true
  if text == HAIL then wb.tell(peer, ANSWER) end
end

function M.invited(name)
  local called = company.invited(name)
  if called ~= nil then
    if called then return wb.accept_invite() end
    return wb.decline_invite()
  end
  if store().ours[string.lower(name)] and not prize.busy() then return wb.accept_invite() end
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

-- An invitation from before this policy was loaded was answered by nobody, and while the
-- server holds it every later one is refused as "in a group already" (Laxbel, 26 Dec, 07:52
-- to 08:05: 262 refusals). In no group at our first look: whatever it holds is declined.
local looked = false
function M.step(obs)
  struck.world(obs)                    -- every tick: a wound is told from the health of the tick before
  if not looked then
    looked = true
    if #(obs.party or {}) == 0 then wb.decline_invite() end
  end
  if obs.tick % 8 ~= 0 or obs.dead or obs.ghost or company.on() then return end
  local b = store()
  -- In a chance group a maker neither works, hunts, buys nor posts: Hinzin and Hisnus stood still so for three hours (29 Dec).
  if prize.busy() then
    local trip = type(memory.mount) == "table" and memory.mount.trip
    if #obs.party > 0 and not trip and (wb.map_kind and wb.map_kind(obs.map) or "world") == "world" then
      wb.log("leaving the group: a prize to make")
      wb.leave_party()
    end
    return
  end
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
-- Come to once in those ten minutes, and then each goes on with its own work: our work lies elsewhere
-- than the other's, and led us off again to the line where the walk back began. Zasgor turned so
-- between its group and five goals one after the other, a new way every tick or two, from 16:12 to
-- 16:17, each goal refused for it in turn (26 Dec).
local CLOSE, WARY = 40, 2400
local function been(b, obs, whom)
  local at = type(b.been) == "table" and b.been[whom]
  return type(at) == "number" and obs.tick >= at and obs.tick - at < WARY
end
local function came(b, obs, whom)
  local list = {}
  for w in pairs(type(b.been) == "table" and b.been or {}) do if been(b, obs, w) then list[w] = b.been[w] end end
  list[whom] = obs.tick
  b.been = list
end
function M.close(obs, walk)
  if company.on() then return false end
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
  -- Begun over 40 yd, and carried on to 25: stopping at 40 had Dungor step in
  -- and out across the line for four minutes, eighty lines said (24 Dec).
  if lead and b.closing and lead.distance <= CLOSE - 15 then came(b, obs, lead.guid) end
  if not lead or lead.distance <= CLOSE - 15 or (lead.distance <= CLOSE and not b.closing) or been(b, obs, lead.guid) then b.closing = nil return false end
  b.closing = b.closing or obs.tick
  if not b.close_said or obs.tick < b.close_said or obs.tick - b.close_said > WARY then
    b.close_said = obs.tick
    wb.log(string.format("enemy players about: keeping with the group (%.0f yd off)", lead.distance))
  end
  if walk(obs, { map = obs.map, x = lead.x, y = lead.y, z = lead.z or obs.z }, CLOSE - 15) == "going" then return true end
  came(b, obs, lead.guid)                          -- there, or no way there: not asked again either
  b.closing = nil
  return false
end

-- What is hitting a friend close by. An enemy player who has struck one of us is
-- helped against at once, whatever its level; one who only has one of us selected
-- is left alone (struck.lua).
function M.assist(obs)
  if #obs.party == 0 then return end
  local best = struck.pick(obs, function(_, whom) return whom ~= obs.guid end)      -- (on ourselves: pvp.lua weighs that one)
  if best then return best end
  for _, unit in ipairs(obs.units) do
    if not unit.dead and not unit.is_player and unit.target and unit.distance < 30 and unit.level <= obs.level + 4 then
      for _, m in ipairs(obs.party) do
        if m.guid == unit.target and (not best or unit.health < best.health) then best = unit end
      end
    end
  end
  return best
end

-- Alone where enemy players are about: two of ours within 300 yd of each
-- other meet where they are and go on as two (Thrall, 24 Dec). No fixed
-- place and no waiting: one alone that has seen an enemy player in the last
-- ten minutes, or is leaving a zone for them, posts where it stands (a
-- board, one entry each); another alone and of like level, 45 to 300 yd
-- off, walks to it, and band.step invites within 45 yd. Of two, the one
-- whose name sorts later walks. The board is written and read once in
-- thirty seconds, never each tick. True while walking.
-- Each entry says its side: the board is every character's. Without it Lontok,
-- a dwarf, walked 238 yd to Dungor, a tauren, "to go on as two",
-- and the two stood and faced each other for six minutes (25 Dec). One that
-- does not say (posted by an older policy) is not walked to.
local ALONE, EVERY, MEET = "alonehere", 120, 300
local ALLIANCE = { [1] = true, [3] = true, [4] = true, [7] = true, [11] = true }
function M.meet(obs, walk)
  if company.on() or prize.busy() then return false end
  local b = store()
  if obs.tick % 8 ~= 0 and not b.meeting then return false end
  local life = memory.life or {}
  local wary = type(life.leave) == "table" or
               (type(life.sight_at) == "number" and obs.tick >= life.sight_at and obs.tick - life.sight_at < WARY)
  local alone = #obs.party == 0 and not obs.dead and not obs.ghost
  if not (wary and alone and wb.post and wb.posters and wb.posted and type(obs.time) == "number") then
    if b.posted then b.posted = nil wb.post(ALONE, {}) end        -- no longer alone or wary: taken down, once
    b.meeting = nil
    return false
  end
  if not b.met_at or obs.tick < b.met_at or obs.tick - b.met_at >= EVERY then
    b.met_at, b.posted = obs.tick, true
    local ours = ALLIANCE[obs.race] and "alliance" or "horde"
    wb.post(ALONE, { map = obs.map, x = obs.x, y = obs.y, z = obs.z, level = obs.level, time = obs.time, side = ours })
    -- Not to one who stands in ground closed to us, unless we stand in it too: those on
    -- leave from a town were led back to it so, up to 300 yd at a time. It came within
    -- seven minutes before 8 of 13 deaths of residents on ground they had left (Tirion, 25 Dec).
    local closed = include("quest").contested
    local within = closed and closed(obs, obs)
    local me, best, least = string.lower(wb.name or ""), nil, nil
    for _, name in ipairs(wb.posters(ALONE) or {}) do
      local e = name ~= me and wb.posted(ALONE, name)
      if type(e) == "table" and not been(b, obs, name) and e.side == ours and e.map == obs.map and type(e.x) == "number" and type(e.time) == "number" and
         obs.time - e.time < 60 and obs.time >= e.time and useful(obs, e.level or 0) and name < me then
        local d = math.sqrt((e.x - obs.x) ^ 2 + (e.y - obs.y) ^ 2)
        if d < MEET and d > NEAR and (not least or d < least) and (within or not (closed and closed(obs, e))) then best, least = { name = name, map = e.map, x = e.x, y = e.y, z = e.z or obs.z }, d end
      end
    end
    if best and not (b.meeting and b.meeting.name == best.name) then
      wb.log(string.format("alone with enemy players about: to %s, %.0f yd off, to go on as two", best.name, least))
    end
    b.meeting = best
  end
  if not b.meeting or obs.in_combat then return false end
  if walk(obs, b.meeting, NEAR - 15) == "going" then return true end
  came(b, obs, b.meeting.name)                     -- within reach of an invitation now, or no way to it
  b.meeting = nil
  return false
end

return M
