-- Emotes: a bit of character for everyone, with or without a model attached.
-- A policy calls it once a tick, wherever it likes in its decide:
--   include("emotes").tick(obs)
-- It never takes the tick (always returns false), never presses a spell, and
-- costs a few comparisons when nothing happened; the units are looked over
-- once a second.
--
-- Occasions, all out of combat:
--   a friend near us or in our party gains a level   cheer, congratulate (ours: flex, victory)
--   a boss dies                                      cheer, dance
--   raised from the dead                             thank, at who raised us
--   a party forms; a friend of ours comes into sight wave, hello
--   idle in a town                                   now and then a joke, a laugh, a dance, a seat; rarely a fart
--   an enemy who killed us, killed by us             salute
--   what others do (wb.heard, where the client has it): a laugh or a rude
--   answer to a fart, a laugh at a joke, a wave back
--
-- Each character has a temperament from its guid, shy to clown: how often it
-- joins in and what it picks. It never does the same thing twice in a row,
-- at most one emote a minute, and of a crowd that sees the same thing only
-- some react (a roll on the guid, the event and the tick).
-- Never in a fight, dead, stealthed, mid-cast, or over a drink that is needed.
local M = {}

local GAP = 240            -- ticks between two emotes of one character: a minute
local AWHILE = 2400        -- a friend not seen for ten minutes is greeted again
local CROWD = 2.5          -- about how many of a crowd react to one thing
local HEALERS = { [2] = true, [5] = true, [7] = true, [11] = true }

-- What each temperament picks, by occasion: { shy, plain, warm, clown }.
local PICKS = {
  ding    = { { "clap", "congratulate", "smile" }, { "cheer", "congratulate", "applaud" }, { "cheer", "congratulate", "hug" }, { "cheer", "dance", "applaud", "roar" } },
  own     = { { "happy", "victory" }, { "flex", "victory" }, { "victory", "cheer", "flex" }, { "flex", "roar", "dance", "victory" } },
  boss    = { { "cheer", "clap" }, { "cheer", "victory", "dance" }, { "cheer", "dance", "applaud" }, { "dance", "roar", "flex", "cheer" } },
  raised  = { { "thank", "bow" }, { "thank", "bow" }, { "thank", "hug" }, { "thank", "kneel", "kiss" } },
  greet   = { { "nod", "wave" }, { "wave", "hello", "greet" }, { "hello", "wave", "hug" }, { "wave", "hail", "bow", "hello" } },
  idle    = { { "sit", "yawn", "fidget", "whistle" }, { "yawn", "sit", "whistle", "laugh", "dance" }, { "joke", "laugh", "dance", "sit", "whistle" },
              { "joke", "dance", "chicken", "burp", "guffaw", "flop", "laugh" } },
  salute  = { { "bow", "salute" }, { "salute", "bow" }, { "salute", "bow" }, { "salute", "gloat", "flex" } },
  fart    = { { "cough", "blush" }, { "laugh", "rude", "stink" }, { "laugh", "giggle", "stink" }, { "rofl", "rude", "applaud", "stink" } },
  joke    = { { "smile", "giggle" }, { "laugh", "chuckle", "groan" }, { "laugh", "rofl", "applaud" }, { "rofl", "guffaw", "groan" } },
  back    = { { "nod", "wave" }, { "wave", "hello" }, { "wave", "hello", "hug" }, { "wave", "bow", "hail" } },
  thanks  = { { "bow", "smile" }, { "thank", "bow" }, { "thank", "hug" }, { "flex", "thank", "bow" } },
  join    = { {}, {}, { "dance" }, { "dance" } },
}
-- How readily each joins in: { shy, plain, warm, clown }.
local EAGER = { 0.35, 1, 1.5, 2 }
local IDLE_CHANCE = { 0.03, 0.08, 0.15, 0.25 }     -- a minute, idle in a town
local FART = { 0.02, 0.04, 0.05, 0.2 }             -- of those, a fart

-- A number 0 .. 999 from a text, the same everywhere for the same text.
local function roll(text)
  local h = 7
  for i = 1, #text do h = (h * 31 + string.byte(text, i)) % 1000003 end
  -- Stirred, so that texts one letter apart do not come out one apart.
  for _ = 1, 2 do h = (h * (h % 9973 + 7) + 104729) % 1000003 end
  return h % 1000
end
M.roll = roll

-- 1 shy (a fifth), 2 plain (half), 3 warm (a fifth), 4 clown (a tenth).
-- Kept for the guids asked about, a few hundred at most.
local tempers, kept = {}, 0
function M.temper(guid)
  local t = tempers[guid]
  if not t then
    local r = roll("temper" .. tostring(guid))
    t = r < 200 and 1 or r < 700 and 2 or r < 900 and 3 or 4
    if kept >= 200 then tempers, kept = {}, 0 end
    tempers[guid], kept = t, kept + 1
  end
  return t
end

local function state(obs)
  local m = memory.emotes
  if not m then
    m = { born = obs.tick, level = obs.level, lv = {}, seen = {}, n = 0, still = obs.tick, bucket = -1, party = #(obs.party or {}),
          fought = obs.in_combat or false, dead = (obs.dead or obs.ghost) and true or false }
    memory.emotes = m
  end
  return m
end

-- One thing wanted, in a second or three; a weightier one takes its place.
local function want(obs, m, kind, at, weight, pick)
  local due = m.due
  if due and due.weight >= weight then return end
  local wait = 4 + roll(obs.guid .. kind .. obs.tick) % 12
  m.due = { kind = kind, at = at, weight = weight, tick = obs.tick + wait, pick = pick }
end

-- Of those who see the same thing, only some react: about CROWD of them,
-- the eager likelier. `key` names the thing (whose level, which corpse).
local function joins(obs, m, key, base)
  local p = (base or 1) * EAGER[M.temper(obs.guid)]
  local crowd = math.max(m.crowd or 1, 1)
  p = math.min(p, CROWD / crowd * EAGER[M.temper(obs.guid)])
  return roll(obs.guid .. key .. math.floor(obs.tick / 40)) < p * 1000
end

local names = {}
local function aura_name(id)
  local n = names[id]
  if n == nil then
    local s = wb.spell and wb.spell(id)
    n = s and s.name or false
    names[id] = n
  end
  return n
end
local HIDDEN = { ["Stealth"] = true, ["Prowl"] = true, ["Shadowmeld"] = true, ["Vanish"] = true, ["Invisibility"] = true, ["Feign Death"] = true }
local MEAL = { ["Drink"] = true, ["Food"] = true, ["Refreshment"] = true }
-- Whether an emote may go out now. Asked only when one is due.
local function free(obs)
  if obs.in_combat or obs.dead or obs.ghost or (obs.health or 1) <= 0 then return false end
  if (obs.casting_spell or 0) ~= 0 or (wb.channeling and wb.channeling()) then return false end
  for _, p in ipairs(obs.presses or {}) do
    if p.stage == "sent" or p.stage == "started" then return false end
    break
  end
  local short = (obs.max_health or 0) > 0 and obs.health < obs.max_health * 0.95 or
                (obs.power_type or 0) == 0 and (obs.max_power or 0) > 0 and (obs.power or 0) < obs.max_power * 0.95
  for _, a in ipairs(obs.auras or {}) do
    local n = aura_name(a.spell)
    if n and HIDDEN[n] then return false end
    if n and MEAL[n] and short then return false end     -- getting up would end a drink we need
  end
  return true
end

-- Does it: the first of the picks the client knows that is not what we did last.
local function perform(obs, m, due)
  local list = due.pick or PICKS[due.kind][M.temper(obs.guid)]
  local n = #list
  if n == 0 then return false end
  local first = roll(obs.guid .. due.kind .. obs.tick) % n
  for i = 0, n - 1 do
    local name = list[(first + i) % n + 1]
    if name ~= m.did or n == 1 then
      local ok
      if due.at then ok = wb.emote(name, due.at) else ok = wb.emote(name) end
      if ok then
        m.last, m.did, m.n = obs.tick, name, (m.n or 0) + 1
        if wb.log then wb.log("emote: " .. name .. (due.at and " at " .. tostring(due.at) or "") .. " (" .. due.kind .. ")") end
        return true
      end
    end
  end
  return false
end

local function ours(guid)
  local name = wb.player_name and wb.player_name(guid)
  if not name or name == "" then return nil end
  return wb.is_ours and wb.is_ours(name) or false
end

-- Once a second: who is near, whose level rose, who came into sight.
local function look(obs, m)
  local crowd, town, near, count = 0, false, nil, 0
  for _, u in ipairs(obs.units or {}) do
    if u.is_player and u.hostile == false and not u.dead and u.distance <= 40 then
      crowd = crowd + 1
      if not near or u.distance < near.distance then near = u end
      local was = m.lv[u.guid]
      if was == nil then count = count + 1 end
      m.lv[u.guid] = u.level
      if was and u.level == was + 1 and joins(obs, m, "ding" .. u.guid, u.in_party and 1 or 0.5) then
        want(obs, m, "ding", u.guid, 5)
      end
      -- A friend of ours not seen for a while, come close.
      local seen = m.seen[u.guid]
      if seen ~= false and u.distance <= 25 then
        if seen == nil then
          local mine = ours(u.guid)
          if mine == false then m.seen[u.guid] = false
          elseif mine then
            m.seen[u.guid] = obs.tick
            if obs.tick - m.born > 120 and joins(obs, m, "greet" .. u.guid, 0.3) then want(obs, m, "greet", u.guid, 2) end
          end
        else
          if obs.tick - seen > AWHILE and joins(obs, m, "greet" .. u.guid, 0.3) then want(obs, m, "greet", u.guid, 2) end
          m.seen[u.guid] = obs.tick
        end
      end
    elseif not u.is_player and u.hostile == false and (u.vendor or u.trainer or u.quest_giver) and u.distance <= 30 then
      town = true
    end
  end
  m.crowd, m.town, m.near = crowd, town, near and near.guid or nil
  -- The party's levels, for those out of sight of the units' list too.
  for _, p in ipairs(obs.party or {}) do
    local was = m.lv[p.guid]
    if p.guid and (p.level or 0) > 0 then
      if was and p.level == was + 1 and p.in_view ~= false and joins(obs, m, "ding" .. p.guid, 1) then want(obs, m, "ding", p.guid, 5) end
      m.lv[p.guid] = p.level
    end
  end
  -- What is kept of others does not grow for ever.
  m.kept = (m.kept or 0) + count
  if m.kept > 200 then m.lv, m.seen, m.kept = {}, {}, 0 end
end

-- What others did near us (wb.heard, where the client has it): lines of kind
-- "emote" carry the token (emote), who did it (from, a guid) and, when it was
-- aimed, at whom by name (at_name): ours is wb.name.
local function listen(obs, m)
  local lines = wb.heard()
  if type(lines) ~= "table" then return end
  for _, line in ipairs(lines) do
    local from = line.from
    if line.kind == "emote" and line.emote and from and from ~= obs.guid then
      local token = string.lower(line.emote)
      local at_us = line.at_name ~= nil and wb.name ~= nil and string.lower(line.at_name) == string.lower(wb.name)
      if token == "fart" and joins(obs, m, "fart" .. tostring(from), 1) then want(obs, m, "fart", from, 3)
      elseif token == "joke" and joins(obs, m, "joke" .. tostring(from), 0.8) then want(obs, m, "joke", from, 3)
      elseif at_us and (token == "wave" or token == "hello" or token == "greet" or token == "hail") then want(obs, m, "back", from, 4)
      elseif at_us and (token == "cheer" or token == "congratulate" or token == "applaud" or token == "thank") then
        if joins(obs, m, "thanks" .. tostring(from), 1) then want(obs, m, "thanks", from, 3) end
      elseif token == "dance" and joins(obs, m, "dance" .. tostring(from), 0.5) then want(obs, m, "join", from, 1)
      end
    end
  end
end

-- A boss by the client's creature facts, or an elite with eight times our health.
local function boss(obs, u)
  if u.is_player or not u.dead or u.hostile == false or (u.distance or 99) > 50 then return false end
  local c = wb.creature and wb.creature(u.entry)
  return c ~= nil and ((c.rank or 0) == 3 or (c.rank or 0) >= 1 and (u.max_health or 0) >= 8 * (obs.max_health or 1e9))
end

function M.tick(obs)
  if not wb.emote or not obs or not obs.guid then return false end
  local m = state(obs)
  local tick = obs.tick
  if m.born > tick then memory.emotes = nil m = state(obs) end       -- the clock began again

  -- Our own level.
  if obs.level and m.level and obs.level == m.level + 1 then want(obs, m, "own", nil, 6) end
  m.level = obs.level or m.level

  -- Dying and coming back: who killed us, who raised us.
  local dead = (obs.dead or obs.ghost) and true or false
  if dead and not m.dead then
    m.due, m.fell, m.raiser, m.killer = nil, { x = obs.x, y = obs.y }, nil, nil
    for _, u in ipairs(obs.units or {}) do
      if u.is_player and u.hostile and not u.dead and (u.targeting_me or u.distance <= 10) and (not m.killer or u.targeting_me) then m.killer = u.guid end
    end
  elseif dead then
    if tick % 4 == 0 and wb.resurrect_offer then m.raiser = wb.resurrect_offer() or m.raiser end
  elseif m.dead then
    -- Up again where we fell: somebody raised us.
    local fell = m.fell
    if fell and obs.x and (obs.x - fell.x) ^ 2 + (obs.y - fell.y) ^ 2 < 900 then
      local who = m.raiser
      if not who then
        for _, u in ipairs(obs.units or {}) do
          if u.is_player and u.hostile == false and not u.dead and HEALERS[u.class] and u.distance <= 30 and u.in_party then who = u.guid break end
        end
      end
      if who then want(obs, m, "raised", who, 7) end
    end
    m.fell, m.raiser = nil, nil
  end
  m.dead = dead

  -- A fight over: a boss on the floor, or the one who killed us before.
  local fights = obs.in_combat and true or false
  if m.fought and not fights and not dead then
    for _, u in ipairs(obs.units or {}) do
      if m.killer and u.guid == m.killer and u.dead and u.distance <= 40 then
        want(obs, m, "salute", u.guid, 6)
        m.killer = nil
      elseif boss(obs, u) and m.boss ~= u.guid then
        m.boss = u.guid
        if joins(obs, m, "boss" .. u.guid, 1.5) then want(obs, m, "boss", nil, 5) end
      end
    end
  end
  m.fought = fights
  if fights or dead then
    m.due, m.still = nil, tick
    return false
  end

  if obs.moving then m.still = tick end
  -- A party formed around us.
  local party = #(obs.party or {})
  if party > 0 and m.party == 0 and tick - m.born > 20 then
    local to = obs.party[1 + roll(obs.guid .. tick) % party]
    if joins(obs, m, "party", 1.2) then want(obs, m, "greet", to and to.guid or nil, 3) end
  end
  m.party = party

  -- Once a second, each character on its own tick of the four.
  -- (Which of the four is worked out once: the roll on every tick was most of
  -- this file's cost, 4% of a character's Lua time on lab1, 24 Dec.)
  if not m.phase then m.phase = roll(obs.guid) % 4 end
  if (tick + m.phase) % 4 == 0 then
    look(obs, m)
    if wb.heard then listen(obs, m) end
    -- Idle in a town for twenty seconds: once a minute, perhaps.
    local bucket = math.floor(tick / GAP)
    if m.town and tick - m.still >= 80 and bucket ~= m.bucket and not m.due then
      m.bucket = bucket
      local t = M.temper(obs.guid)
      local r = roll(obs.guid .. "idle" .. bucket)
      if r < IDLE_CHANCE[t] * 1000 then
        if roll(obs.guid .. "wind" .. bucket) < FART[t] * 1000 then want(obs, m, "idle", nil, 1, { "fart" })
        else want(obs, m, "idle", m.near, 1) end
      end
    end
  end

  -- What is due: when its moment has come, the minute is up and we are free.
  local due = m.due
  if due and tick >= due.tick then
    if tick - due.tick > 40 then m.due = nil                       -- its moment has passed
    elseif m.last and tick >= m.last and tick - m.last < GAP then m.due = nil
    elseif free(obs) then
      m.due = nil
      perform(obs, m, due)
    end
  end
  return false
end

return M
