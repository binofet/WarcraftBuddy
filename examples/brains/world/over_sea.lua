-- Over the sea to hand quests in. At 20:40 on 26 Dec every fifth newcomer (300, holding 2,751 quests) held 480 finished
-- ones whose taker stands on another map only: paid work that brought nothing, and a place in the log each.
--
--   local sea = include("over_sea")
--   sea.note(obs, xp)            -- every tick; xp: all ever gained (memory.stats.xp). Keeps the last hour of it.
--   sea.choose(obs, side)        -- a route (ride.lua) worth taking for them, or nil. Looked for once a minute.
--   sea.landed(obs, route, town) -- off any ride: which of ours are handed in before the walk to that town
--   sea.step(obs, walk)          -- true while on the way to one of them, or home again
--   sea.on()                     -- over there for them now: called to nothing else
--
-- One goes when the trip, there and back, brings more experience for the time than the last hour did. Whoever is over
-- there for another reason hands in what does so for the way round it costs. Home stays where it is on such a trip: the
-- hearthstone is the way back, once it is ready; till then we live over there.
-- Not counted in a trip's worth: dying on the way (no figures by ground and level yet). A way that kills is left (outcomes).
local M = {}
local quest = include("quest")
local travel = include("travel")

-- On for the Horde since 28 Dec: of 114 trips (27 Dec, 17:48, to 28 Dec, 03:14) 102 landed and 96 were home again, 120
-- quests handed in. In the hour from setting out 1.24 quests against 0.51 of their like who stayed, the experience about the
-- same (50 trips compared); somebody died on 16, 13.5 to be expected, but after landing on 9 against 4.7: counted on.
-- The Alliance's harbours are not looked at yet. A word to one goes before it: "sea trips on", "sea trips off" (M.input).
M.sides = M.sides or { horde = true }
local HOUR = 14400
-- Yards of the straight line a second, fights, rests and bends in it: the middle one of 1,128 journeys of newcomers to
-- quest places over 1,000 yd off that arrived and flew nowhere (26 Dec; quartiles 3.35 and 6.64).
local PACE = 4.78
-- Seconds from coming to the pier to stepping off over there: the middle one of 2,343 rides (all logs to 26 Dec;
-- quartiles 123 and 239).
local RIDE = 181
local MAPS = { 0, 1, 530 }

-- The switch by word outlives a restart: in the character's own store, read back once when the memory is empty. (The restarts
-- of 28 Dec, 01:05 on, had switched the trips off in one group after the other, and the count went on without them.)
local function told()
  if type(memory.over_sea) ~= "table" then memory.over_sea = {} end
  local s = memory.over_sea
  if s.trial == nil and not s.read then
    local k = rawget(wb, "kept") and wb.kept()
    s.read = true
    if type(k) == "table" and type(k.sea_trips) == "boolean" then
      s.trial = k.sea_trips
      wb.log("quest trips over the sea: " .. (s.trial and "on" or "off") .. ", as before the restart")
    end
  end
  return s.trial
end
local function keep_switch(on)
  memory.over_sea.read = true
  if not (rawget(wb, "kept") and rawget(wb, "keep")) then return end
  local k = wb.kept()
  k = type(k) == "table" and k or {}
  if k.sea_trips == on then return end
  k.sea_trips = on
  wb.keep(k)                                       -- it replaces the whole table: read first, then written
end
-- A resident keeps to its own town: only by the word.
local function goes(side, resident)
  local word = told()
  if word ~= nil then return word end
  return M.sides[side] == true and not resident
end
M.goes = goes              -- for dev/brain-checks/sea_switch.lua
local function apart(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end
local function store()
  if type(memory.over_sea) ~= "table" then memory.over_sea = {} end
  return memory.over_sea
end

function M.note(obs, xp)
  local s = store()
  local h = s.hour
  if type(h) ~= "table" or #h % 2 == 1 or #h > 0 and (type(h[#h - 1]) ~= "number" or type(h[#h]) ~= "number" or obs.tick < h[#h - 1] or xp < h[#h]) then h = {} s.hour = h end
  if #h > 0 and obs.tick - h[#h - 1] < 240 then return end
  h[#h + 1], h[#h + 2] = obs.tick, xp
  while #h > 2 and obs.tick - h[3] >= HOUR do table.remove(h, 1) table.remove(h, 1) end
end
-- Experience a second over the last hour; nil while we have no whole hour.
local function own(obs)
  local h = store().hour
  if type(h) ~= "table" or #h < 4 or obs.tick - h[1] < HOUR then return nil end
  return (h[#h] - h[2]) / ((h[#h - 1] - h[1]) / 4)
end
M.own = own

local lists = {}
local function takers(side, map)
  local key = side .. "_" .. map
  if lists[key] == nil then
    local list = {}
    for id, x, y, z, level, xp in string.gmatch(include("quest_takers/" .. key), "(%d+) (%-?%d+) (%-?%d+) (%-?%d+) (%d+) (%d+)") do
      list[tonumber(id)] = { id = tonumber(id), map = map, x = tonumber(x), y = tonumber(y), z = tonumber(z), level = tonumber(level), xp = tonumber(xp) }
    end
    lists[key] = list
  end
  return lists[key]
end
M.takers = takers           -- (quest.lua: whose taker is not on this side of the sea)

-- What a quest brings at our level: whole to five over it, a fifth less for each level more, a tenth at the least (the game's rule).
local function brings(t, level) return t.xp * math.max(1, math.min(10, 2 * (t.level - level) + 20)) / 10 end

local function safe(obs, side, t)
  if travel.enemy_town(side, t.map, t.x, t.y) then return false end
  local top = wb.ground_levels and select(2, wb.ground_levels(t.map, t.x, t.y, side))
  return not (top and top > obs.level + 4)                      -- as class_trip.lua
end

local function finished(obs, side, map)
  local list = {}
  for _, q in ipairs(obs.quests) do
    if q.complete and not q.failed then
      local t = takers(side, map)[q.id]
      if t and safe(obs, side, t) then list[#list + 1] = t end
    end
  end
  return list
end

-- From one to the next nearest, from a dock and at last back to it: the yards and the experience.
local function round(from, list, level)
  local left, at, way, xp = {}, from, 0, 0
  for i, t in ipairs(list) do left[i] = t end
  while #left > 0 do
    local n = 1
    for i = 2, #left do if apart(left[i], at) < apart(left[n], at) then n = i end end
    local t = table.remove(left, n)
    way, xp, at = way + apart(t, at), xp + brings(t, level), t
  end
  return way + apart(at, from), xp
end

-- Those of them worth the most for the time: one far off is left out where the trip is worth more without it.
local function pick(obs, route, list)
  local there = 2 * (apart(obs, route.from) / PACE + RIDE)
  local function worth(l)
    local way, xp = round(route.to, l, obs.level)
    return xp / (there + way / PACE), xp, there + way / PACE
  end
  local most, xp, time = worth(list)
  while #list > 1 do
    local better
    for i = 1, #list do
      local l = {}
      for k, t in ipairs(list) do if k ~= i then l[#l + 1] = t end end
      local w, x, s = worth(l)
      if w > most then better, most, xp, time = l, w, x, s end
    end
    if not better then break end
    list = better
  end
  return list, most, xp, time
end

-- Nobody is carried off from what it is in the middle of (the Alliance lead's list, 26 Dec).
local function free(obs, for_good)          -- for_good: we leave this land, so a town to keep away from holds nobody
  local function of(name, ...)
    local t = memory[name]
    for _, k in ipairs({ ... }) do t = type(t) == "table" and t[k] or nil end
    return t
  end
  if #(obs.party or {}) > 0 or include("company").on() or include("abroad").on() or include("outland").on() then return false end
  if of("quest", "trip") or of("mount", "trip") or of("errands", "far") or of("errands", "job", "trip") or of("trades", "job", "far") then return false end
  -- travel.tunnel is weighed anew within a minute on the way to its door (travel.lua, to_tunnel). Left from a place that was
  -- flown to (air), or older, it is no journey: Sormir, 63, was held by one for 18 hours from Outland (31 Dec).
  local door = of("travel", "tunnel")
  if type(door) == "table" and not door.air and type(door.at) == "number" and obs.tick >= door.at and obs.tick - door.at < 240 then return false end
  if of("travel", "sail") or of("jump", "ride") or travel.island(obs) or travel.homing(obs) then return false end
  if of("errands", "broken") or of("errands", "ragged") then return false end       -- the mender first
  return not (of("life", "landed") or not for_good and of("life", "leave") or of("life", "leaving") or of("life", "settling"))
end

local function town_there(obs, side, dock, ride)
  for _, hub in ipairs(side.hubs or {}) do
    if hub.map == dock.map and obs.level >= hub.from and obs.level <= hub.to and not ride.other_land(dock, hub) then return true end
  end
  return false
end

-- The stone in our bags, and ready by the time we step off over there: home at once when all is paid, so no town of our
-- level is needed. 334 of 610 of the Alliance's newcomers, of 21 to 29, held 612 finished quests taken in Kalimdor only,
-- where their side's list has no town for those levels (Muradin, 27 Dec).
local STONE, STONE_SPELL = 6948, 8690
local function stone_by(obs, route)
  local left = wb.cooldown(STONE_SPELL)
  if (left or 0) > apart(obs, route.from) / PACE + RIDE then return false end
  local home = wb.home and wb.home()
  if not home or home == route.to.map then return false end
  for _, item in ipairs(quest.holdings(obs)) do if item.entry == STONE then return true end end
  return false
end

-- The highest ground too far over us (travel's own measure) from the pier over there to the taker; nil: fair.
local function between(obs, pier, t)
  if not wb.ground_levels then return nil end
  local _, _, high = travel.hottest(setmetatable({ map = t.map, x = pier.x, y = pier.y }, { __index = obs }), { { t.x, t.y } }, t)
  return high
end

-- How the way from the pier to the taker went for all of us: each posts its own last outcome for a quest and a ride (a
-- board on the disk: all groups read it, and it outlives a restart): `paid`, the level it had, or `killed`, with `by`, the
-- level of the strongest creature that did it. A death speaks to everybody no higher than that creature; who came to the
-- taker, to those of its level and over. Where as many were killed as came through, it is not tried, and never by one it
-- killed itself. The ground alone does not tell: the Dalaran camp on the way to 502 is of 31 to 35, fair for one of 30,
-- but they come three and more at once. At first a death spoke only to its own level and below: at 31 the two deaths at
-- 30 no longer counted while both who came through did, and Zesnus was sent there twice and died twice (27 Dec).
local BOARD = "seaways"
-- From the log of 27 Dec, 05:37 to 15:12: Ronnus, Kesgor, Nunnus, Jardan, Zesnus.
local BEFORE = { ["502 Undercity-Orgrimmar zeppelin"] = { { paid = 28 }, { paid = 30 }, { killed = 30, by = 35 }, { killed = 30, by = 34 }, { killed = 31, by = 35 } } }
local function went(id, ride, how, level, by)
  if not ride then return end
  local mine = wb.posted(BOARD, string.lower(wb.name or ""))
  if type(mine) ~= "table" then mine = {} end
  mine[id .. " " .. ride] = { [how] = level, by = by }
  wb.post(BOARD, mine)
end
local function outcomes(key, level)
  local killed, paid, me = 0, 0, false
  local function count(o)
    if type(o) ~= "table" then return false end
    if type(o.paid) == "number" and o.paid <= level then paid = paid + 1 end
    if type(o.killed) ~= "number" or math.max(o.killed, type(o.by) == "number" and o.by or 0) < level then return false end
    killed = killed + 1
    return true
  end
  for _, o in ipairs(BEFORE[key] or {}) do count(o) end
  for _, who in ipairs(wb.posters(BOARD) or {}) do
    local entry = wb.posted(BOARD, who)
    if count(type(entry) == "table" and entry[key]) and who == string.lower(wb.name or "") then me = true end
  end
  return killed, paid, me
end

M.free = free              -- outland.lua begins no journey either from the middle of something

function M.choose(obs, side)
  local s, us = store(), travel.side(obs)
  if not goes(us) or side.towns or obs.map ~= 0 and obs.map ~= 1 and obs.map ~= 530 or type(s.at) == "number" and obs.tick >= s.at and obs.tick - s.at < 240 then return nil end
  s.at = obs.tick
  local rate = own(obs)
  if not rate then return nil end
  local held = false
  for _, q in ipairs(obs.quests) do held = held or q.complete and not q.failed and not takers(us, obs.map)[q.id] end
  if not held then return nil end
  if not free(obs) then return nil end
  local ride = include("ride")
  local best, most = nil, rate
  for _, map in ipairs(MAPS) do
    if map ~= obs.map then
      local by = {}
      for _, t in ipairs(finished(obs, us, map)) do
        -- One we found no way to over there (the ground is judged once we stand on it): not before the next level.
        -- Kept by quest and ride: Auberdine's takers are far from Theramore's pier, and stand beside the boat from Stormwind (Muradin).
        local route = not takers(us, obs.map)[t.id] and ride.route(obs, t)
        local no = route and type(s.no_way) == "table" and s.no_way[t.id .. " " .. route.name]
        if type(no) == "number" and obs.level <= no then route = nil end
        local fell = route and type(s.fell) == "table" and s.fell[route.name]        -- (M.fallen)
        if type(fell) == "number" and obs.level <= fell then route = nil end
        -- The ground between the pier and the taker, by the straight line: refused only over there, 38 quests were carried
        -- across for nothing (1065, the Undercity's tower to Tarren Mill, 23 times).
        local high = route and between(obs, route.to, t)
        if high then
          s.no_way = type(s.no_way) == "table" and s.no_way or {}
          s.no_way[t.id .. " " .. route.name] = obs.level
          wb.log(string.format("quest %d not taken over the sea: ground of level %d between %s and its taker", t.id, high, route.name))
        elseif route then
          by[route.name] = by[route.name] or { route = route, list = {} }
          table.insert(by[route.name].list, t)
        end
      end
      for _, b in pairs(by) do
        local list, worth, xp, time = pick(obs, b.route, b.list)
        if worth > most then
          if town_there(obs, side, b.route.to, ride) or stone_by(obs, b.route) then
            best, most = { route = b.route, list = list, xp = xp, time = time }, worth
          elseif not (type(s.barred) == "number" and obs.tick >= s.barred and obs.tick - s.barred < HOUR) then       -- said once an hour
            s.barred = obs.tick
            wb.log(string.format("not over the sea by the %s, though %d quests would bring %.0f an hour: no town there for level %d, and the stone not ready",
                                 b.route.name, #list, worth * 3600, obs.level))
          end
        end
      end
    end
  end
  if not best then return nil end
  -- Asked only of the trip about to begin (some nine an hour), not of all each minute: it reads a file for every poster.
  -- A deadly one is left out until our next level, and the next look chooses without it.
  local deadly = false
  for _, t in ipairs(best.list) do
    local key = t.id .. " " .. best.route.name
    local killed, paid, me = outcomes(key, obs.level)
    if me or killed > 0 and killed >= paid then
      s.no_way = type(s.no_way) == "table" and s.no_way or {}
      s.no_way[key], deadly = obs.level, true
      wb.log(string.format("quest %d not taken over the sea: %d of ours killed between %s and its taker, %d came to it", t.id, killed, best.route.name, paid))
    end
  end
  if deadly then return nil end
  wb.log(string.format("over the sea to hand in %d quests: %.0f experience in %.0f minutes there and back, %.0f an hour against our %.0f",
                       #best.list, best.xp, best.time / 60, most * 3600, rate * 3600))
  best.route.hand_in = best.list
  best.route.deaths = memory.stats and memory.stats.deaths or 0
  return best.route
end

-- Killed on the way to the ride: the trip is off, and that ride not taken for quests again before the next level. Keshil,
-- 33, set out from Stonetalon for Orgrimmar's tower and died nine times in 32 minutes, up and on toward it each time
-- (27 Dec, 05:46 to 06:17); ten of the eleven deaths of the first 22 trips fell before the ride.
function M.fallen(obs, route)
  if type(route.hand_in) ~= "table" or type(route.deaths) ~= "number" or type(route.from) ~= "table" then return false end
  if obs.map ~= route.from.map or wb.riding and wb.riding() then return false end
  if (memory.stats and memory.stats.deaths or 0) <= route.deaths then return false end
  local s = store()
  s.fell = type(s.fell) == "table" and s.fell or {}
  s.fell[route.name] = obs.level
  wb.log(string.format("killed on the way to the %s: no quest trip by it before level %d", route.name, obs.level + 1))
  return true
end

function M.landed(obs, route, town, resident)
  local s, us = store(), travel.side(obs)
  local on = goes(us, resident)
  s.list, s.back = nil, nil
  s.by = type(route.name) == "string" and route.name or nil          -- the ride we came by
  -- (One who set out before the switch went off still hands in and comes home by the stone.)
  if not on and type(route.hand_in) ~= "table" then return end
  local list, has, rate = {}, {}, own(obs)
  for _, t in ipairs(type(route.hand_in) == "table" and route.hand_in or {}) do list[#list + 1], has[t.id] = t, true end
  if on and rate and town and (obs.map == 0 or obs.map == 1 or obs.map == 530) then
    for _, t in ipairs(finished(obs, us, obs.map)) do
      local more = (apart(obs, t) + apart(t, town) - apart(obs, town)) / PACE
      -- (With nothing earned in the last hour no way is too far: Bondan, off at Grom'gol, set out on foot for the
      -- Undercity with 513 and was twelve minutes at it, 27 Dec. Land no way on foot leads to, and ground too far over us, never.)
      if not has[t.id] and brings(t, obs.level) > more * rate and not include("ride").other_land(obs, t) and not between(obs, obs, t) then list[#list + 1] = t end
    end
  end
  s.back = type(route.hand_in) == "table" or nil
  if #list == 0 then return end
  s.list, s.deaths = list, memory.stats and memory.stats.deaths or 0
  wb.log(string.format("off the ride: %d finished quests to hand in first", #list))
end

-- Over there with something to hand in, or with the way home still open: no inn there becomes our home (life.lua).
function M.away() return type(memory.over_sea) == "table" and (type(memory.over_sea.list) == "table" or memory.over_sea.back) and true or false end
function M.input(text)
  if include("journey").input(text) then return true end      -- "tell rides on", "tell rides all", "tell rides off"
  if text == "on deck" or text == "below deck" then      -- where we stand on a ship from now on (ride.lua, DECK)
    memory.on_deck = text == "on deck" or nil
    wb.log("aboard a ship: " .. text)
    return true
  end
  local want = string.match(text, "^sea trips (o[nf]+)$")
  if want ~= "on" and want ~= "off" then return false end
  store().trial = want == "on"              -- one on the way comes home all the same
  keep_switch(want == "on")
  wb.log("quest trips over the sea: " .. want)
  return true
end
function M.on() return type(memory.over_sea) == "table" and type(memory.over_sea.list) == "table" end

-- All handed in: home by the stone, tried once a minute until it is ready. By another way home, or bound over here: done.
local function back(obs, s)
  if not s.back then return false end
  local map = wb.home and wb.home()
  if not map or map == obs.map then s.back = nil return false end
  if #(obs.party or {}) > 0 or include("company").on() then return false end      -- when they part
  if type(s.back) == "number" and obs.tick >= s.back and obs.tick - s.back < 240 then return false end
  s.back = obs.tick
  return travel.home(obs, "handed in over the sea")
end

function M.step(obs, walk)
  local s = store()
  local list = s.list
  if type(list) ~= "table" then return back(obs, s) end
  local log = {}
  for _, q in ipairs(obs.quests) do log[q.id] = q.complete and not q.failed end
  for i = #list, 1, -1 do
    local t = list[i]
    if type(t) == "table" and t.id and log[t.id] == nil then went(t.id, s.by, "paid", obs.level) end      -- gone from the log: handed in
    if type(t) ~= "table" or not log[t.id] or t.map ~= obs.map or not (t.x and t.y) then table.remove(list, i) end
  end
  if #list == 0 then s.list = nil return back(obs, s) end
  local n = 1
  for i = 2, #list do if apart(list[i], obs) < apart(list[n], obs) then n = i end end
  local t = list[n]
  local function without(why)
    table.remove(list, n)
    wb.log(string.format("quest %d not handed in over here: %s", t.id, why))
    return #list > 0
  end
  local deaths = memory.stats and memory.stats.deaths or 0
  if deaths > (s.deaths or deaths) then s.deaths = deaths 
    -- Killed by players it says nothing of the way.
    local felled = type(memory.life) == "table" and type(memory.life.felled) == "table" and memory.life.felled or {}
    if not felled.players then went(t.id, s.by, "killed", obs.level, felled.by) end
    return without("killed on the way") end
  if quest.deliver(obs, walk) then return true end
  local how = walk(obs, t, 5)
  if how == "going" then return true end
  if how ~= "there" then
    s.no_way = type(s.no_way) == "table" and s.no_way or {}
    if s.by then s.no_way[t.id .. " " .. s.by] = obs.level end
    return without("no way there")
  end
  -- Beside the taker: spoken to as soon as the server marks it, which it is asked for only once it is in view. Given up two
  -- seconds after the arrival, as at first, 80 quests came back undone. Half a minute stood here, as on a trip by land (quest.lua).
  if type(s.there) ~= "table" or s.there.id ~= t.id or type(s.there.n) ~= "number" then s.there = { id = t.id, n = 0 } end
  if quest.talk(obs) then return true end
  s.there.n = s.there.n + 1
  if s.there.n > 120 then s.there = nil return without("not taken") end
  return true
end

return M
