-- Where to go for quests: the givers that have something for this character, by the published quest data
-- (quest_places/<side>_<map>.lua, written by tools/quest_places.py), not by a list of towns. The list of towns
-- had no Mirage Raceway: four of ours, 31 to 35, lived 2,300 yd from its quests, had none left where they were,
-- and in the log of all their days nobody had ever taken one there (26 Dec).
--   best(obs)             -> { map, x, y, z, name, n = quests open there, ends = ours handed in there } or nil
--   seed(obs, place)      the givers there made known to quest.lua, which then goes to each (quest.offered)
--   done(obs, place)      after the look round: what was not to be had there is not counted again
--   vain(obs, place)      no way there: left for longer each time at this level
-- A place the data does not know is not proposed; nothing is refused for it.
local travel = include("travel")
local quest = include("quest")
local M = {}

local OPEN = { [0] = true, [1] = true, [530] = true, [571] = true }
local ROUND = quest.OFFER_NEAR        -- within it quest.lua goes from one giver to the next by itself
local PACE = 7                        -- yards a second: the game's running speed
-- Seconds from taking a quest to handing it in: the median of 484 in hw's log to 26 Dec.
local QUEST_TIME = 1350

local function store()
  local s = memory.quest_places
  if type(s) ~= "table" then
    s = {}
    local k = wb.kept and (wb.kept() or {}).quest_places
    if type(k) == "table" and type(k.not_had) == "table" then s.not_had = k.not_had end
    memory.quest_places = s
  end
  if type(s.not_had) ~= "table" then s.not_had = {} end
  return s
end

local function count(t) local n = 0 for _ in pairs(t or {}) do n = n + 1 end return n end
local function apart(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end

-- Whether a quest is there for us to take, by what the data and our own record say.
local function open_to(obs, q, log, f, groups, any)
  local id = f.id
  if log[id] or q.finished and q.finished[id] or obs.level < f.least or f.level < obs.level - 5 or not any and f.level > obs.level + 3 then return false end
  if f.races and math.floor(f.races / 2 ^ (obs.race - 1)) % 2 == 0 then return false end
  if f.before and f.before > 0 and not (q.finished and q.finished[f.before]) then return false end
  if f.before and f.before < 0 and not log[-f.before] then return false end
  if f.group and groups[f.group] then return false end
  if f.crumb and (log[f.crumb] or q.finished and q.finished[f.crumb]) then return false end
  local dropped = q.dropped and q.dropped[id]
  if dropped and obs.level < dropped + 3 then return false end                          -- as quest.lua's acceptable()
  -- What we put back ourselves within the hour we do not take, and it is not "not to be had" (Tangor, 26 Dec: Solomon's
  -- Law dropped 18:44, gone back for 19:00, not taken, and struck off for the level; 15 of 16 sent there in vain so).
  if quest.put_back(obs, id) then return false end
  local n = store().not_had[id]
  return not (type(n) == "table" and (n.times > 1 or obs.level <= n.level))
end

-- The givers of a map with something for us; any: of every level the giver would give it at.
local function read(obs, side, map, any)
  local q, log = memory.quest or {}, {}
  for _, held in ipairs(obs.quests) do log[held.id] = held end
  local text = include("quest_places/" .. side .. "_" .. map)
  local list, groups = {}, {}
  -- One of a group done or in hand closes the rest of it.
  for id, group in string.gmatch(text, "[ |](%d+):%d+:%d*:%d*:%-?%d*:(%d+)") do
    id = tonumber(id)
    if log[id] or q.finished and q.finished[id] then groups[tonumber(group)] = true end
  end
  for kind, entry, x, y, z, name, quests in string.gmatch(text, "(o?)(%d+)|(%-?%d+)|(%-?%d+)|(%-?%d+)|([^|\n]*)|([^\n]*)") do
    local has
    for one in string.gmatch(quests, "[^ ]+") do
      local v, i = {}, 0
      for part in string.gmatch(one .. ":", "([^:]*):") do i = i + 1 v[i] = tonumber(part) end
      if open_to(obs, q, log, { id = v[1], level = v[2], least = v[3] or 0, races = v[4], before = v[5], group = v[6], crumb = v[7] }, groups, any) then
        has = has or {}
        has[#has + 1] = v[1]
      end
    end
    if has then
      list[#list + 1] = { entry = tonumber(entry), object = kind == "o", map = map, x = tonumber(x), y = tonumber(y), z = tonumber(z), name = name, ids = has }
    end
  end
  return list
end

-- Those of this map. Read anew only when what it depends on has changed.
local known, known_key
local function givers(obs)
  local side = travel.side(obs)
  if not OPEN[obs.map] or not side then return {} end
  local q, ids, s = memory.quest or {}, {}, store()
  for _, held in ipairs(obs.quests) do ids[#ids + 1] = held.id end
  table.sort(ids)
  local back = 0
  for id in pairs(type(q.put_back) == "table" and q.put_back or {}) do if quest.put_back(obs, id) then back = back + 1 end end
  local key = table.concat({ back, side, obs.map, obs.level, count(q.finished), count(q.dropped), s.struck or 0, table.concat(ids, ",") }, " ")
  if known_key ~= key then known, known_key = read(obs, side, obs.map), key end
  return known
end
M.givers = givers

-- Only for the log (the level window and the one map are choices: the data is to say whether they are good ones):
-- the place with the most quests with no upper level, here and on the other old continent. nil when it says nothing new.
function M.wider(obs)
  local side = travel.side(obs)
  if not OPEN[obs.map] or not side then return nil end
  local parts = {}
  local function most(name, map, any)
    local list, best, top = read(obs, side, map, any), nil, 0
    for _, g in ipairs(list) do
      local seen, n = {}, 0
      for _, o in ipairs(list) do if apart(g, o) <= ROUND then for _, id in ipairs(o.ids) do if not seen[id] then seen[id] = true n = n + 1 end end end end
      if n > top then best, top = g, n end
    end
    parts[#parts + 1] = string.format("%s: %s %d", name, best and best.name or "none", top)
  end
  most("here", obs.map)
  most("here, any level", obs.map, true)
  if obs.map <= 1 then most("over the sea", 1 - obs.map) end
  local text = table.concat(parts, "; ")
  if store().wider == text then return nil end
  store().wider = text
  return text
end

-- Where our finished quests are taken on this map.
local function ends(obs)
  local list = {}
  for _, held in ipairs(obs.quests) do
    if held.complete and not held.failed then
      for _, who in ipairs(wb.quest_givers and wb.quest_givers(held.id) or {}) do
        if who.ender then
          for _, p in ipairs((who.kind == "object" and wb.object_spawns or wb.spawns)(who.entry, 1) or {}) do
            if p.map == nil or p.map == obs.map then list[#list + 1] = { id = held.id, x = p.x, y = p.y } end
          end
        end
      end
    end
  end
  return list
end

-- No way to a place: as long without it, and all about it, as quest.lua leaves a giver it cannot reach.
local function rested(obs, place)
  for _, v in ipairs(type(store().vain) == "table" and store().vain or {}) do
    if type(v) == "table" and v.map == place.map and v.level == obs.level and type(v.till) == "number" and obs.tick < v.till and
       v.till - obs.tick <= quest.OFFER_REST[#quest.OFFER_REST] and apart(v, place) <= ROUND then return true end
  end
  return false
end
function M.vain(obs, place)
  local s, list, times = store(), {}, 1
  for _, v in ipairs(type(s.vain) == "table" and s.vain or {}) do
    if type(v) == "table" and v.level == obs.level then                     -- (another level: tried afresh)
      if v.map == place.map and apart(v, place) <= ROUND then times = math.max(times, (v.times or 0) + 1) else list[#list + 1] = v end
    end
  end
  local rest = quest.OFFER_REST[math.min(times, #quest.OFFER_REST)]
  list[#list + 1] = { map = place.map, x = place.x, y = place.y, level = obs.level, times = times, till = obs.tick + rest }
  s.vain = list
  return rest
end

-- The place with the most quests for the time: those open within ROUND of a giver and those of ours handed in
-- there, over the way at a run and the time so many take. Never longer on the road than at work there: Dunbel
-- would have gone 11,000 yd for one.
function M.best(obs)
  local list = givers(obs)
  if #list == 0 then return nil end
  local taken, best, most = ends(obs), nil, 0
  for _, g in ipairs(list) do
    local seen, n, handed = {}, 0, 0
    for _, o in ipairs(list) do
      if apart(g, o) <= ROUND then for _, id in ipairs(o.ids) do if not seen[id] then seen[id] = true n = n + 1 end end end
    end
    for _, e in ipairs(taken) do if apart(g, e) <= ROUND and not seen[e.id] then seen[e.id] = true handed = handed + 1 end end
    -- Room for one is room for all: each one done there makes room for the next. None in a full log.
    if #obs.quests >= quest.LOG_FULL and handed == 0 then n = 0 end
    local way, work = apart(g, obs) / PACE, (n + handed) * QUEST_TIME
    local worth = (n + handed) / (way + work)
    if n + handed > 0 and worth > most and way <= work then
      local place = { map = obs.map, x = g.x, y = g.y, z = g.z, name = g.name, n = n, ends = handed }
      if not quest.deadly(obs, place) and not travel.hot(obs, obs.map, g.x, g.y) and not rested(obs, place) then
        best, most = place, worth
      end
    end
  end
  return best
end

local function round(obs, place)
  local list = {}
  for _, g in ipairs(givers(obs)) do if g.map == place.map and apart(g, place) <= ROUND then list[#list + 1] = g end end
  return list
end
local function key_of(g) return g.object and "o" .. g.entry or g.entry end

function M.seed(obs, place)
  local q = memory.quest
  for _, g in ipairs(round(obs, place)) do
    q.givers[key_of(g)] = { map = g.map, x = g.x, y = g.y, z = g.z, mark = "offer", name = g.name }
    if q.called then q.called[key_of(g)] = nil end
  end
end

-- Whom we came to and who still has not given it, has not got it for us: most likely done before our record
-- began. Not counted until the next level, and after a second time in vain not at all. With the log full
-- nothing is learned: we turned it down.
function M.done(obs, place)
  local q, s, had = memory.quest, store(), 0
  for _, g in ipairs(round(obs, place)) do
    local known_as = q.givers[key_of(g)]
    local called = q.called and q.called[key_of(g)]
    -- (called is set for one we could not get to as well: offer_vain.)
    local come = known_as and (known_as.mark ~= "offer" or type(called) == "number" and called > obs.tick and not (q.offer_vain and q.offer_vain[key_of(g)]))
    if come and #obs.quests < quest.LOG_FULL then
      for _, id in ipairs(g.ids) do
        local n = s.not_had[id]
        s.not_had[id] = { level = obs.level, times = (type(n) == "table" and n.times or 0) + 1 }
        had = had + 1
      end
    end
  end
  if had > 0 then
    s.struck = (s.struck or 0) + 1
    if wb.keep then local k = wb.kept() or {} k.quest_places = { not_had = s.not_had } wb.keep(k) end
  end
  return had
end

return M
