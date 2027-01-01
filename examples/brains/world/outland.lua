-- To Outland on our own feet: by the Dark Portal in the Blasted Lands to Hellfire Peninsula. On 31 Dec 2026 41 residents
-- of 61 to 64 and 21 of 58 to 60 were all in Azeroth, and no rule named another place: a list of places covers one map.
--
--   outland.step(obs, walk)     -- life.lua, every tick: true while the journey has it. It begins one by itself
--   outland.on()                -- on the way now: called to nothing else
--   outland.hubs(obs)           -- the town to live by over there (alliance.lua, horde.lua); nil anywhere else
--   outland.settled(obs)        -- once after an arrival: a resident takes a new home (resident.lua)
--   outland.input(text)         -- "outland on", "outland off": one by name, kept over a restart
--
-- The way: a flight, a ship or the road to the Blasted Lands, the first quest from the one who stands by the portal, through
-- it, two more quests at the head of the stair, and by the flight the last of them gives, free, to the town. The road down
-- from the stair is no way for us: creatures of 69 to 72 stand along it (levels.bin; travel.lua refuses it up to level 67).
local travel, quest, ride = include("travel"), include("quest"), include("ride")
local M = {}

-- For everybody of the level; false: only for those told "outland on". Both sides were seen from end to end on 31 Dec:
-- Wyndan (62) to Honor Hold in 10 minutes, Tarnus (62, from Kalimdor) to Thrallmar in 27.
M.everyone = true

local LEAST = 58        -- the least level the first quest is given at (quest_places/*_0.lua, 10119 and 9407)
-- Trigger 4354 of the client's data: a box 3.8 yd deep round -11908.9 -3209.1. The walking map ends at -11909.9.
local PORTAL = { map = 0, x = -11909, y = -3209, z = -14.8 }
local STAIR = { map = 530, x = -248, y = 1000, z = 54 }           -- between where the portal sets down (y 922) and the givers
local AT_STAIR = 250                                              -- yards: as far as quest.deliver looks for a taker
-- `by`: the town on the way. `quests`: beside the portal, then the two at the stair. `flies`: who flies us for the third.
-- `hub`: the inn (spawn data), up to the last level at which it has more than a few quests (town_quests.lua).
local SIDES = {
  alliance = { by = { name = "Nethergarde Keep", map = 0, x = -11004, y = -3380, z = 62 }, inn = 16826, quests = { 10119, 10288, 10140 },
               flies = { entry = 18931, name = "Amish Wildhammer", map = 530, x = -323.8, y = 1027.6, z = 54.2 }, word = "honor hold",
               hub = { name = "Honor Hold", map = 530, x = -708, y = 2739, z = 95, from = LEAST, to = 66 } },
  horde = { by = { name = "Stonard", map = 0, x = -10487, y = -3259, z = 21 }, inn = 16602, quests = { 9407, 10120, 10289 },
            flies = { entry = 18930, name = "Vlagga Freyfeather", map = 530, x = -176.4, y = 1028.5, z = 54.3 }, word = "thrallmar",
            hub = { name = "Thrallmar", map = 530, x = 191, y = 2611, z = 87, from = LEAST, to = 66 } },
}
local GIVER = { map = 0, x = -11816, y = -3192, z = -31 }         -- both sides' stand eight yards apart
local STOOD = 120       -- ticks beside a giver without a word: as over_sea.lua waits by a taker
local IN_PORTAL = 40    -- ticks in the portal: the client says it four times, two seconds apart
local ANSWER, TRIES, NEVER_UP = 12, 3, 80      -- a word to a flight master: as jump.lua

local function store()
  if type(memory.outland) ~= "table" then memory.outland = {} end
  return memory.outland
end
local function apart(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end
local function mine(obs) return SIDES[travel.side(obs) or ""] end
local function over_there(obs) return obs.map == 530 and not ride.other_land(STAIR, obs) end
M.there = over_there
local function in_log(obs, id)
  for _, q in ipairs(obs.quests) do if q.id == id and not q.failed then return true end end
  return false
end
local function finished(id) local q = memory.quest return type(q) == "table" and type(q.finished) == "table" and q.finished[id] == true end

-- The word outlives a restart, as "sea trips on" does (over_sea.lua).
local function told()
  local s = store()
  if s.word == nil and not s.read then
    s.read = true
    local k = rawget(wb, "kept") and wb.kept()
    if type(k) == "table" and type(k.outland) == "boolean" then s.word = k.outland end
  end
  return s.word
end
local function allowed()
  local word = told()
  if word ~= nil then return word end
  -- Never by itself: a raider, who is called to raids over here (raider.lua), or an artisan, who lives by a city's trade.
  return M.everyone and not raider_base and not (type(memory.artisan) == "table" and memory.artisan.on)
end
function M.input(text)
  local want = string.match(text, "^outland (o[nf]+)$")
  if want ~= "on" and want ~= "off" then return false end
  local s, on = store(), want == "on"
  s.word, s.read, s.looked, s.rest = on, true, nil, nil
  if not on then s.stage = nil end
  if rawget(wb, "kept") and rawget(wb, "keep") then
    local k = wb.kept()
    k = type(k) == "table" and k or {}
    if k.outland ~= on then k.outland = on wb.keep(k) end      -- it replaces the whole table: read first, then written
  end
  wb.log("to Outland: " .. want)
  return true
end

function M.on()
  local s = memory.outland
  return type(s) == "table" and s.stage ~= nil and s.stage ~= "back"
end
function M.hubs(obs)
  local us = obs.level >= LEAST and over_there(obs) and mine(obs)
  return us and { us.hub } or nil
end
function M.settled(obs)
  local s = memory.outland
  if type(s) ~= "table" or not s.arrived or s.stage or not over_there(obs) then return false end
  s.arrived = nil
  return true
end

local function quests_at(row, level) return row and row[2][level - row[1] + 1] or 0 end
-- Whether this continent has more for us than Hellfire: a place with quests open to us, and one town with more of our
-- level than the inn over there, by the same count of the game's data.
local function better_here(obs, us)
  local list, here = include("town_quests")[travel.side(obs)], 0
  local there = quests_at(list[us.inn], obs.level)
  if there == 0 then return true end                     -- over there, too, we are past it
  for _, row in pairs(list) do if row[3] == obs.map then here = math.max(here, quests_at(row, obs.level)) end end
  return here > there and include("quest_places").best(obs) ~= nil, there, here
end

-- What is left behind gives its place in the log to the first quest: the lowest unfinished one. With none such, the lowest
-- of the finished: Ardfay, 61, had held eleven whose takers it never got to, and could not set out (1 Jan 2027).
local function lowest(obs, finished)
  local pick, low
  for _, q in ipairs(obs.quests) do
    if (q.complete or false) == (finished or false) and not include("company").keeps(obs, q.id) then
      local facts = wb.quest and wb.quest(q.id)
      local level = facts and facts.level or 0
      if not low or level < low then pick, low = q.id, level end
    end
  end
  if not pick and not finished then return lowest(obs, true) end
  return pick
end
local function full(obs) return #obs.quests >= quest.LOG_FULL end

-- Over here to stay, the quests of the old world only fill the log: Calfay, 63, came to Honor Hold with ten and took one of its
-- quests; Wyndan and Tarnus did 5 and 6 in their first 18 hours (1 Jan 2027). Each whose every giver and taker known to the
-- data stands elsewhere is dropped, one at a time. Kept: a class's own, and one a company is for.
-- (wb.spawns tells of the map we stand on only, and names no map.)
local function old(obs, q)
  local known = false
  for _, who in ipairs(wb.quest_givers and wb.quest_givers(q.id) or {}) do
    for _, p in ipairs((who.kind == "object" and wb.object_spawns or wb.spawns)(who.entry, 1) or {}) do
      if not ride.other_land(STAIR, { map = 530, x = p.x, y = p.y }) then return false end
    end
    known = true
  end
  return known and not (quest.class_quest and quest.class_quest(q.id)) and not include("company").keeps(obs, q.id)
end
local function clear(obs, s)
  if type(s.cleared) == "number" and obs.tick >= s.cleared and obs.tick - s.cleared <= ANSWER then return s.clearing end
  s.cleared, s.clearing = obs.tick, nil
  for _, q in ipairs(wb.quest_drop and obs.quests or {}) do
    if old(obs, q) and (s.tried or {})[q.id] == nil then
      s.tried = s.tried or {}
      s.tried[q.id] = true
      s.clearing = true
      wb.log("dropping quest " .. q.id .. ": of the old world, and we live in Outland now")
      wb.quest_drop(q.id)
      return true
    end
  end
  return false
end
-- Those who live here already: by the stone's home.
local function lives_here(obs)
  if not over_there(obs) or not wb.home then return false end
  local map, _, y = wb.home()
  return map == 530 and y ~= nil and not ride.other_land(STAIR, { map = 530, y = y, x = 0 })
end

local function begins(obs)
  local s = store()
  if type(s.looked) == "number" and obs.tick >= s.looked and obs.tick - s.looked < 240 then return false end
  s.looked = obs.tick
  if obs.level < LEAST or obs.in_combat or not allowed() then return false end
  local r, us = s.rest, mine(obs)
  if not us or type(r) == "table" and r.level == obs.level and obs.tick < r.till and r.till - obs.tick <= quest.OFFER_REST[#quest.OFFER_REST] then return false end
  -- Woken at the head of the stair, with the journey forgotten in a restart, or by its spirit healer: on from there.
  if over_there(obs) and apart(obs, STAIR) < AT_STAIR and not s.been and not finished(us.quests[3]) then
    s.stage, s.deaths = "stair", memory.stats and memory.stats.deaths or 0
    return true
  end
  if obs.map ~= 0 and obs.map ~= 1 or not include("over_sea").free(obs, true) or memory.life and memory.life.ride then return false end
  -- (A ship that could not be reached rests longer than we do: no try before it can be one.)
  if (obs.map ~= 0 or ride.other_land(PORTAL, obs)) and ride.resting(obs) then return false end
  local goal = type(memory.quest) == "table" and memory.quest.goal
  if type(goal) == "table" and goal.complete then return false end      -- on the way to hand one in: that first
  if full(obs) and not lowest(obs) then return false end
  local better, there, here = better_here(obs, us)
  if better then return false end
  memory.outland = { word = s.word, read = s.read, rest = r, looked = obs.tick, stage = "road", deaths = memory.stats and memory.stats.deaths or 0 }
  -- (Tolmir, 62, kept away from Southshore, held still by players, an hour at a time, and so never set out.)
  if type(memory.life) == "table" then memory.life.leave = nil end
  wb.log(string.format("to Outland by the Dark Portal: %d quests for one of %d at %s, %d in the best town here", there, obs.level, us.hub.name, here))
  return true
end

-- Not now: for longer each time at this level, as quest.lua leaves a giver it cannot reach.
local function fail(obs, why)
  local s = store()
  local r = type(s.rest) == "table" and s.rest.level == obs.level and s.rest or { times = 0 }
  local times = math.min((r.times or 0) + 1, #quest.OFFER_REST)
  s.rest = { level = obs.level, times = times, till = obs.tick + quest.OFFER_REST[times] }
  s.stage = obs.map == 530 and "back" or nil
  s.route, s.leg, s.since, s.talk = nil, nil, nil, nil
  wb.log(string.format("not to Outland: %s; %.0f minutes without", why, quest.OFFER_REST[times] / 240))
  return false
end
local function stage(s, name) s.stage, s.since, s.talk = name, nil, nil return true end
local function waited(obs, s)
  local seen = s.seen
  s.seen = obs.tick
  -- (Another part of life had the ticks between, to hand a quest in: the wait begins anew.)
  if type(s.since) ~= "number" or type(seen) ~= "number" or obs.tick < seen or obs.tick - seen > 4 then s.since = obs.tick end
  return obs.tick - s.since
end

-- The ship that brings us to the portal's side of the sea, or nil: by air or on foot from here (travel.to knows both).
local function ship(obs, us)
  if obs.map == 0 then
    if not ride.other_land(PORTAL, obs) then return nil end
    local flies, land = travel.by_air(obs, us.by)
    if flies and land and not ride.other_land(PORTAL, { map = 0, x = land.x, y = land.y }) then return nil end
    return ride.route(obs, PORTAL)
  end
  local direct = ride.route(obs, PORTAL)
  if direct then return direct end
  -- Further than ride.route goes for a place (Silithus to Orgrimmar and on): the nearest pier, or its neighbour that serves us better.
  local first = ride.route(obs, 0)
  return first and ride.route(first.from, PORTAL) or first
end

local function road(obs, s, us, walk)
  ride.side = ride.side or travel.side(obs)
  if s.leg ~= obs.map and not s.route then
    s.leg, s.route = obs.map, ship(obs, us)
    if s.route then wb.log("to Outland: first the " .. s.route.name) end
  end
  if s.route then
    local how = ride.step(obs, s.route, walk)
    if how == "failed" then return fail(obs, "no ride by the " .. s.route.name) end
    if how == "there" then s.route, s.leg = nil, nil end
    return true
  end
  if obs.map ~= 0 then return fail(obs, "no ship from here") end
  if not s.passed and apart(obs, PORTAL) > apart(us.by, PORTAL) then
    if walk(obs, us.by, 25) == "going" then return true end      -- there, or no way to it: straight on
  end
  s.passed = true
  local how = walk(obs, GIVER, 10)
  if how == "going" then return true end
  if how ~= "there" then return fail(obs, "no way to the portal") end
  return stage(s, "giver")
end

local function giver(obs, s, us, walk)
  local id = us.quests[1]
  if in_log(obs, id) or finished(id) then return stage(s, "portal") end
  if full(obs) then
    local drop = lowest(obs)
    if not drop then return fail(obs, "no room for the first quest") end
    if type(s.dropped) ~= "number" or obs.tick < s.dropped or obs.tick - s.dropped > ANSWER then
      s.dropped = obs.tick
      wb.log("dropping quest " .. drop .. ": room for the one that leads to Outland")
      wb.quest_drop(drop)
    end
    return true
  end
  if not s.asked then
    s.asked = true
    include("quest_places").seed(obs, GIVER)
  end
  if waited(obs, s) > STOOD then return fail(obs, "quest " .. id .. " not given") end      -- without it nobody flies us from the stair
  quest.look_round(obs, walk)
  return true
end

local function portal(obs, s, walk)
  local how = walk(obs, PORTAL, 1)
  if how == "going" then s.since = nil return true end
  if how ~= "there" then return fail(obs, "no way into the portal") end
  if waited(obs, s) > IN_PORTAL then return fail(obs, "the portal does not carry us") end
  return true
end

-- The first is handed in here, the second taken and handed in to the flight master, the third is his.
local function stair(obs, s, us, walk)
  local last = us.quests[3]
  if in_log(obs, last) then return stage(s, "word") end
  if finished(last) then return stage(s, "node") end
  if quest.deliver(obs, walk) or quest.look_round(obs, walk) then s.since = nil return true end
  if waited(obs, s) > STOOD then return stage(s, "node") end
  return true
end

local function word(obs, s, us, walk)
  local t = type(s.talk) == "table" and s.talk or { n = 0 }
  s.talk = t
  if t.said then
    if obs.tick - t.said < NEVER_UP then return true end
    return stage(s, "node")
  end
  local npc
  for _, u in ipairs(obs.units) do if u.entry == us.flies.entry and not u.dead then npc = u end end
  if not npc or (npc.distance or 99) > 5 then
    if walk(obs, npc and { map = 530, x = npc.x, y = npc.y, z = npc.z } or us.flies, 4) == "going" then return true end
    if not npc or npc.distance > 5 then return stage(s, "node") end
  end
  if obs.moving then wb.stop() return true end
  if t.at and obs.tick - t.at < ANSWER then
    local d = wb.dialog()
    for _, o in ipairs(d and d.npc == npc.guid and not d.closed and d.options or {}) do
      if not o.coded and string.find(string.lower(o.text or ""), us.word, 1, true) then
        wb.gossip_select(npc.guid, o.index)
        t.said = obs.tick
        wb.log(string.format("said to %s: %s", us.flies.name, o.text))
        return true
      end
    end
    return true
  end
  t.n = t.n + 1
  if t.n > TRIES then return stage(s, "node") end
  t.at = obs.tick
  if not travel.afoot(obs) then wb.quest_hello(npc.guid) end      -- no flight for whoever rides or wears a beast's form
  return true
end

local function arrived(obs, s, us)
  if clear(obs, s) then return true end      -- before the look round for the town's own
  s.stage, s.rest, s.since, s.talk, s.arrived, s.been = nil, nil, nil, nil, true, true
  local L = memory.life
  if type(L.surveyed) == "table" then L.surveyed[us.hub.name] = nil end
  include("life").moved(obs, "Azeroth")      -- the inn there becomes home
  travel.afresh()                            -- what was refused from the stair is judged anew
  wb.log(string.format("in Outland, by %s: this is our land now", us.hub.name))
  return false
end

function M.step(obs, walk)
  local s = store()
  if obs.dead or obs.ghost then return false end
  if not s.stage and not obs.in_combat and allowed() and obs.level >= LEAST and lives_here(obs) then clear(obs, s) end
  if not s.stage and not begins(obs) then return false end
  s = store()
  local us = mine(obs)
  local aboard = wb.riding and wb.riding()
  if not us or obs.in_combat and not aboard or include("company").on() then return false end
  if s.stage == "back" then
    -- No way on from the stair: home by the stone, asked once a minute until it is ready.
    if not over_there(obs) then s.stage = nil return false end
    if type(s.stone) == "number" and obs.tick >= s.stone and obs.tick - s.stone < 240 then return false end
    s.stone = obs.tick
    return travel.home(obs, "no way on from the Dark Portal") and true or false
  end
  if over_there(obs) then
    if s.stage == "road" or s.stage == "giver" or s.stage == "portal" then
      wb.log("through the Dark Portal")
      stage(s, "stair")
    end
    if apart(obs, us.hub) < apart(obs, STAIR) then return arrived(obs, s, us) end
    if s.stage == "stair" then return stair(obs, s, us, walk) end
    if s.stage == "word" then return word(obs, s, us, walk) end
    -- Who knows the town's flight master already flies there as anywhere (travel.to); on foot only where that is fair.
    if walk(obs, us.hub, 25) == "going" then return true end
    return fail(obs, "nobody flies us to " .. us.hub.name)
  end
  if s.stage == "stair" or s.stage == "word" or s.stage == "node" then return stage(s, nil) and false end      -- carried off: by the stone
  if obs.map ~= 0 and obs.map ~= 1 then return aboard and road(obs, s, us, walk) or false end      -- a battleground: after it
  -- Twice, as mount.lua's trips and those for a lesson (lessons_away.lua). Zulmir, 62, fell once to players in Stranglethorn and
  -- gave it up (1 Jan 2027). After the first the way is asked anew: the spirit healer or the stone may have set us down far off.
  local fell = (memory.stats and memory.stats.deaths or 0) - (s.deaths or 0)
  if not aboard and fell >= 2 then return fail(obs, "killed twice on the way") end
  if not aboard and fell ~= (s.fell or 0) then s.fell, s.route, s.leg = fell, nil, nil end
  if s.stage == "road" then return road(obs, s, us, walk) end
  if apart(obs, PORTAL) > apart(us.by, PORTAL) then return fail(obs, "carried off from the portal") end
  if s.stage == "giver" then return giver(obs, s, us, walk) end
  return portal(obs, s, walk)
end

return M
