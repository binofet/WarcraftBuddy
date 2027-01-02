-- A resident: a grown character (the 100 of the brawl group, level 30 in
-- Hillsbrad) that lives in the world like a player. Its town is its own side's
-- inn in Hillsbrad (else the nearest friendly one where it first wakes), kept
-- across restarts, and it makes that inn its home. Its days
-- are life.lua's: quests, errands, enemy players met on the way, death and
-- the corpse run. This file adds only the town, the home and the flag.
--
--   brain = lua:examples/brains/world/resident.lua
--   wb ctl <name> brain input rest | go | why | forget | where
--
-- State is in memory.resident; life.lua's in memory.life, memory.quest,
-- memory.errands, memory.stats.

memory = memory or {}
local life = include("life")
-- A resident keeps to its own town. life.lua's far quest places (quest_places.lua, #1520) leave out whoever has side.towns, but
-- ours is only there while a leave is on (towns(), below): 66 of 212 set out within three minutes, some 9,000 yd (26 Dec 18:00).
life.seek_quests = function() return false end
life.quest_place = function()
  if type(memory.life) == "table" then memory.life.quest_place = nil end
  return nil
end
local quest = include("quest")
local closed = include("closed_kept")
local travel = include("travel")
local class = include("class")
local days = include("days")
local lineage = include("lineage")
local rest_note = include("rest_note")
local errands = include("errands")
local supply = include("supply")
local enchants = include("enchants")
local market = include("market")
include("trades").picks, include("trades").ranks = true, true      -- a craft for whoever has a place free (workshop.lua, Malfurion), and over the sea for its next rank
local glance = include("world/glance")
local far_lessons = include("world/far_lessons")
local unreleased = include("world/unreleased")
local combat = include("combat")
local chance = include("dungeon/chance")   -- a dungeon with four more, called from the board (company.lua)
local in_dungeon_run = false
local artisan = include("artisan")
local fishing = include("fishing")
local ride = include("ride")
local emotes = include("emotes")
local tavern = include("world/tavern")          -- a drink, a chair and a joke at the inn, while sick
-- Where we died twice, were mobbed, or players hold the field, an artisan does not gather or go to the post either.
artisan.deadly = quest.deadly
local rally = include("rally")
local watch = include("watch")
days.on_end = lineage.match             -- Each match decided goes into the life's record.
-- The battlegrounds of the 30s, each a module of its lead's (Cairne's
-- arathi_play.lua, Saurfang's warsong_play.lua); one this tree lacks is left out.
local fields = {}
for _, f in ipairs({ { name = "Arathi Basin", map = 529, file = "arathi_play", res = { 1776, 1777 } },
                       { name = "Warsong Gulch", map = 489, file = "warsong_play", res = { 1581, 1582 } } }) do
  local ok, mod = pcall(include, f.file)
  if ok and type(mod) == "table" and mod.play and mod.queue then fields[#fields + 1] = { name = f.name, map = f.map, res = f.res, play = mod } end
end
-- A battleground left alone for a while ("skip Warsong Gulch 60"): another
-- group's test may need its bracket. A match under way is played out; a queue
-- for it is left, and the next stretch picks among the others. Lifts by itself.
local function open_fields(obs)
  local k = memory.resident and memory.resident.skip
  if not k then return fields end
  if obs.tick >= k.till or obs.tick < k.from then
    memory.resident.skip = nil
    wb.log("resident: " .. k.name .. " open again")
    return fields
  end
  local list = {}
  for _, f in ipairs(fields) do
    if f.name ~= k.name or obs.map == f.map then list[#list + 1] = f end
  end
  return list
end

local function named_field(name)
  for _, f in ipairs(fields) do if f.name == name then return f end end
end

local function in_field(obs)
  for _, f in ipairs(fields) do if obs.map == f.map then return true end end
  return false
end

-- A long walk of our own (errands.lua's training trip, mount.lua's for riding) begins
-- neither on watch, where the post would stand empty, nor in a battleground's queue.
errands.trip_gate = function(obs)
  if rally.watching then return false end
  for _, f in ipairs(obs.battlefields or {}) do
    if f.status == "queued" or f.status == "invited" then return false end
  end
  return true
end

-- One who has moved house keeps the ground it left for last: traders and new quests there come
-- after every other in reach, a hunting ground unless the other is 2,000 yards further. In three hours of 25 Dec those who had moved were
-- killed by players 43 times in 54 hours round the two inns of Hillsbrad and never in 77 hours
-- outside Hillsbrad and Arathi. For the Horde at Hammerfall the ground by Refuge Pointe too:
-- 22 of their 27 deaths in Arathi, none within 700 yd of Hammerfall. Nothing is closed: quests
-- in hand, posts, rallies and calls for help go there as ever (Thrall, 25 Dec).
local OLD_GROUND, OLD_NEAR = { { x = -857, y = -571 }, { x = -6, y = -942 } }, 1500      -- Southshore's inn, Tarren Mill's
local HAMMERFALL, REFUGE, REFUGE_NEAR = { x = -912, y = -3525 }, { x = -1240, y = -2514 }, 700
local function last(obs, place)
  local inn = type(memory.resident) == "table" and memory.resident.inn
  if type(inn) ~= "table" or type(inn.moved) ~= "number" or place.map ~= 0 then return false end
  local function near(p, q, r) return (p.x - q.x) ^ 2 + (p.y - q.y) ^ 2 < r * r end
  for _, old in ipairs(OLD_GROUND) do
    if inn.map == 0 and near(inn, old, OLD_NEAR) then return false end      -- moved back: this is home again
  end
  for _, old in ipairs(OLD_GROUND) do if near(place, old, OLD_NEAR) then return true end end
  return inn.map == 0 and near(inn, HAMMERFALL, 500) and near(place, REFUGE, REFUGE_NEAR)
end
errands.last, quest.last = last, last
include("water").keep_back = errands.repair_estimate      -- a vendor's drink leaves the smith his money (Jaina, #1342)
-- Kept out of the auction house and potion orders: the repair, the next lesson, and what is
-- set aside for riding (errands.put_by, which life.lua fills from mount.lua).
local function put_by(obs)
  return (errands.repair_estimate and errands.repair_estimate(obs) or 0) + (errands.lesson_due and errands.lesson_due(obs) or 0) +
         (errands.put_by and errands.put_by(obs) or 0)
end
-- And once under way to the riding trainer (mount.lua), it is seen through: no watch, queue
-- or alchemist's half hour takes it over. A watch would have walked us home, or on another
-- map had us stand still for the shift.
-- So is a five called together from the board (company.lua), from the call to its end.
local function on_trip()
  return include("company").on() or include("outland").on() or type(memory.mount) == "table" and type(memory.mount.trip) == "table"
end

local INNKEEPER = 0x10000
local TUNNEL = 369         -- The Deeprun tunnel's map.
local TOWN = 1500          -- Yards: the inn a resident first wakes near is its town's.
local BOUND = 60           -- Yards: a home this near the inn is that inn.
local RETRY = 2400         -- Ticks (ten minutes) before a refused or unreached bind is tried again.

local function store()
  memory.resident = memory.resident or {}
  return memory.resident
end

local function apart(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end
-- In our town: on its map too, for the same numbers are other places elsewhere.
local function by_inn(obs, inn) return (not inn.map or inn.map == obs.map) and apart(obs, inn) < 300 end

-- Whether an innkeeper is of our own side. wb.services leaves out only NPCs whose
-- faction template is hostile, and a town's innkeeper is not: after the 00:12
-- restart three residents took the enemy's inn as home. With wb.friendly (asked
-- of the harness) its word; until then the brawl's two inns by name; else yes.
local ALLIANCE_RACE = { [1] = true, [3] = true, [4] = true, [7] = true, [11] = true }
local function ours(obs, faction, name)
  if rawget(wb, "friendly") and faction then return wb.friendly(faction) and true or false end
  local owner = watch.OWNER[name]
  if owner then return owner == (ALLIANCE_RACE[obs.race] and "alliance" or "horde") end
  return true
end

-- The residents' own two are known by number as well: on a new resident's first ticks the server has
-- not told any name yet, and Valdan took Stormwind for its town, Varbel (50) Hammerfall (26 Dec).
local KNOWN = { [2352] = "Innkeeper Anderson", [2388] = "Innkeeper Shay" }
local function inn_name(entry)
  return (wb.creature and wb.creature(entry) or {}).name or wb.creature_name(entry) or KNOWN[entry] or tostring(entry)
end

-- The town: chosen once in a life, kept across restarts (wb.keep, k.resident.inn),
-- so a restart in another zone does not move it. The choice: the residents' town
-- of our own side on this map (watch.OWNER: the inns of the zone the residents
-- work in), however far; failing that, the nearest friendly inn within TOWN.
-- A home chosen by an older rule is looked at once more: the enemy's, or another
-- inn while a residents' town of ours is on the map, is given up, and with it
-- the bind and homecoming, so the resident goes to the right one.
local CHECK = 6

local function residents_town(obs)
  local best
  for _, c in ipairs(wb.services(INNKEEPER, 0, 64) or {}) do
    local name = inn_name(c.entry)
    if watch.OWNER[name] and ours(obs, c.faction, name) and (not best or c.distance < best.distance) then best = c end
  end
  return best
end

-- The levels of the ground round an inn: wb.ground_levels at eight points 300 yd out.
local function ground_round(obs, c)
  if not rawget(wb, "ground_levels") then return nil end
  local low, high
  for i = 0, 7 do
    local typical, top = wb.ground_levels(obs.map, c.x + 300 * math.cos(i * math.pi / 4), c.y + 300 * math.sin(i * math.pi / 4),
                                          ALLIANCE_RACE[obs.race] and "alliance" or "horde")
    if type(typical) == "number" then
      low = math.min(low or typical, typical)
      high = math.max(high or typical, type(top) == "number" and top or typical)
    end
  end
  return low, high
end

-- No town of the residents' on this map (one of 55 wakes in the Valley of Trials, where creatures are of 1 to 5):
-- of our inns whose ground does not begin above us, the one whose creatures come nearest to our level, by the game's
-- own data, however far; of equals the nearest. An inn counts where a flight master of ours stands in town (300 yd, as
-- everywhere here): Vargor (50) took the Caverns of Time, with neither quests nor a mailbox (26 Dec).
-- The game's own line: a creature of this level or under gives us no experience.
local function grey(level)
  if level <= 5 then return 0 elseif level < 40 then return level - 5 - math.floor(level / 10) elseif level < 60 then return level - 1 - math.floor(level / 5) end
  return level - 9
end
-- Map 530 is three lands to one on foot: the draenei's isles, Quel'Thalas and Outland. In the spawn data nothing stands
-- between y -10,519 and -8,059, nor between -5,387 and -155; the lines run through the middle of those gaps.
local function land(map, y)
  if map ~= 530 then return 0 end
  return y < -9289 and 1 or y < -2771 and 2 or 3
end
-- Second result: the best of them still lies in ground grey to us (the draenei's isles to one of 49; the isles share
-- their map with Outland, whose towns are above us and count for nothing here).
-- A town tried and not reached (s.unreached, by entry) is passed over: Feathermoon stands on an isle, and nobody walks there.
local FLIGHTS = 0x2000
local function fitting_town(obs)
  if not obs.level then return nil end
  local best, gap
  local unreached = store().unreached or {}
  local flights = wb.services(FLIGHTS, 0, 64) or {}
  for _, c in ipairs(wb.services(INNKEEPER, 0, 64) or {}) do      -- the nearest first
    local town
    for _, f in ipairs(flights) do town = town or apart(f, c) < 300 and ours(obs, f.faction, nil) end
    if town and not unreached[c.entry] and land(obs.map, c.y) == land(obs.map, obs.y) and ours(obs, c.faction, inn_name(c.entry)) then
      local low, high = ground_round(obs, c)
      local g = low and low <= obs.level and math.max(0, obs.level - high)
      if g and (not gap or g < gap) then best, gap = c, g end
    end
  end
  if best and obs.level - gap <= grey(obs.level) then return best, true end
  return best
end

-- The town with the most quests for our level on this map, of equals the nearest (town_quests.lua: the game's published
-- data, counted as quest.lua takes them). Before creatures and before the residents' own town: Valtok (49) and Valmir
-- (51) were sent to Southshore, which has not one quest past 45, with eleven at Aerie Peak (26 Dec). Nil: none anywhere here.
-- Lard's at Revantusk is left out, as for a leave (NOT_FOR_LEAVE): 25 of 27 were turned back above it.
local town_quests = include("town_quests")
local TRAP = 14731
local function quests_at(obs, entry)
  local row = (town_quests[ALLIANCE_RACE[obs.race] and "alliance" or "horde"] or {})[entry]
  return row and row[2][(obs.level or 0) - row[1] + 1] or 0
end
-- A town that takes us in: our side's, or a neutral one such as Gadgetzan. ours() asks the client, which calls neither a
-- neutral innkeeper nor an enemy's hostile; the table has each side's towns by the game's own factions, no enemy's.
local function takes_us(obs, entry)
  return (town_quests[ALLIANCE_RACE[obs.race] and "alliance" or "horde"] or {})[entry] ~= nil
end
local function town_by_quests(obs)
  local best, most
  local unreached = store().unreached or {}
  for _, c in ipairs(wb.services(INNKEEPER, 0, 64) or {}) do      -- the nearest first
    local n = quests_at(obs, c.entry)
    if n > (most or 0) and c.entry ~= TRAP and land(obs.map, c.y) == land(obs.map, obs.y) and not unreached[c.entry] then best, most = c, n end
  end
  return best, most
end
-- One who became a resident later in life (k.resident.converted): its town is a matter of its level. The first
-- residents' is Southshore or Tarren Mill, whatever their level: their guard, their fights and their calls are there.
-- Asked for each tick, and wb.kept() builds the whole of what we keep: remembered, and looked up again only when
-- converted() below, the one place that writes it, has done so.
local function came_later()
  local s = store()
  if s.later == nil then
    local k = wb.kept and wb.kept() or {}
    s.later = type(k.resident) == "table" and k.resident.converted ~= nil
  end
  return s.later
end

-- The most quests for our level at one town of a land, by the same table: here and over the sea counted alike.
local function most_in(obs, map, y)
  local most, unreached = 0, store().unreached or {}
  for entry, row in pairs(town_quests[ALLIANCE_RACE[obs.race] and "alliance" or "horde"] or {}) do
    if row[3] == map and land(map, row[4]) == land(map, y) and entry ~= TRAP and not unreached[entry] then most = math.max(most, quests_at(obs, entry)) end
  end
  return most
end

-- Over the sea only to more quests than the best town here has, so nobody comes back for the same reason: from 18:50 on 27 Dec
-- Valmir (54) sailed between Theramore and Menethil some 200 times, and Kerzin (60) flew between Orgrimmar and the Undercity, both
-- sides "no ground" by the inns of their own side, with fourteen quests at Gadgetzan and sixteen at Light's Hope.
-- Nothing here for our level, and a proven boat or zeppelin leaves for another map: no town is taken on this one, the
-- ride is, and the town is chosen where it lands. Valgor (49) and Kelgor (58) have their stone in the Exodar, and the
-- isles end at 20 (26 Dec). True while it uses the tick. A fight or a death on the way is life.lua's.
local function way_off(obs)
  ride.side = ALLIANCE_RACE[obs.race] and "alliance" or "horde"
  if ride.resting(obs) then return nil end
  local best
  local here = most_in(obs, obs.map, obs.y)
  for _, r in ipairs(ride.ROUTES) do
    for _, far in ipairs({ r.a, r.b }) do
      if far.map ~= obs.map then
        local w = ride.route(obs, far.map)
        if w and most_in(obs, far.map, w.to.y) > here and (not best or apart(obs, w.from) < apart(obs, best.from)) then best = w end
      end
    end
  end
  -- Quel'Thalas: the orb in Silvermoon to the Undercity's ruins (life.lua, leave_by_orb: used by ours since 24 Dec).
  if not best and obs.map == 530 and land(530, obs.y) == 2 and not ALLIANCE_RACE[obs.race] and life.leave_by_orb then
    best = { name = "orb to the Undercity", orb = true, from = { map = 530, x = 10032, y = -7000 }, to = { map = 0 } }
  end
  return best
end
-- One step by the orb, in ride.step's words. None to be seen there for ten seconds (40, as mount.lua waits), no way
-- to it, or it does nothing: failed, and rests as a failed ride does.
local function by_orb(obs, off)
  if obs.map ~= 530 then return "there" end
  if life.leave_by_orb(obs, { hubs = {}, faction = "horde" }, travel.to) then off.vain = nil return "going" end
  off.vain = (off.vain or 0) + 1
  if off.vain <= 40 and not (memory.life and memory.life.orb_failed) then return "going" end
  if memory.life then memory.life.orb_failed, memory.life.orb_at = nil, nil end
  memory.ride = { failed_till = obs.tick + 7200 }
  return "failed"
end
local function off_the_map(obs)
  local s = store()
  local route = s.off
  if type(route) ~= "table" or type(route.to) ~= "table" then return false end
  if obs.dead or obs.ghost then return false end
  if not (wb.riding and wb.riding()) then
    if obs.in_combat then return false end
    for _, unit in ipairs(obs.units) do
      if unit.targeting_me and unit.hostile and not unit.dead then return false end
    end
  end
  -- A lift on the way to the pier is no boat: ride.lua takes whatever carries us for its own, and Valtok and Valgor stood on
  -- the Great Lift waiting for Theramore (27 and 28 Dec, once from 12:41 until past 14:29). Off it by lifts.lua's rule first.
  if include("lifts").aboard(obs) then return true end
  local state = route.orb and by_orb(obs, route) or not route.orb and ride.step(obs, route, travel.to)
  if state ~= "there" and state ~= "failed" then return true end
  wb.log(state == "there" and "resident: across by the " .. route.name .. ": a town here" or "resident: the " .. route.name .. " came to nothing: again in half an hour")
  s.off, s.off_failed = nil, state == "failed" or nil
  return false
end

local function keep_inn(inn)
  if not (wb.keep and wb.kept) then return end
  local k = wb.kept() or {}
  k.resident = type(k.resident) == "table" and k.resident or {}
  k.resident.inn = inn and { entry = inn.entry, map = inn.map, x = inn.x, y = inn.y, z = inn.z, name = inn.name, faction = inn.faction,
                             moved = type(inn.moved) == "number" and inn.moved or nil, onward = inn.onward == true or nil } or nil
  if not inn or k.resident.home ~= inn.entry then k.resident.home = nil end   -- a new town: home again
  wb.keep(k)
end

-- Homecoming done, kept across restarts: the inn's entry (k.resident.home).
-- After the 11:10 restart (24 Dec) all residents walked home again: 46 -> 414
-- homecoming lines in the hour, class trips 2 -> 0, deaths +27%.
local function keep_home(inn)
  if not (wb.keep and wb.kept and inn and inn.entry) then return end
  local k = wb.kept() or {}
  k.resident = type(k.resident) == "table" and k.resident or {}
  if k.resident.home == inn.entry then return end
  k.resident.home = inn.entry
  wb.keep(k)
end

-- A house moved to (move_house) is meant, and nothing here sends us off again within the rest between two moves. After that
-- it is looked at like any other home: Valdan (57), shut out of Gadgetzan on 27 Dec at 20:36, moved to Theramore, which
-- has no quest past 45, and had not fought one creature there by 04:50. Ten of 27 who came later lived so on 28 Dec, in a
-- town without a quest for their level.
local MOVE_REST = 21600                           -- seconds between two moves
local function settled(obs, inn)
  if type(inn.moved) ~= "number" then return true end
  return type(obs.time) == "number" and (obs.time < inn.moved or obs.time - inn.moved >= MOVE_REST)
end

-- On through Outland as its quests run out. town_quests.lua counts a town's quests with their chains done, 20 at Thrallmar
-- for one of 62; of those 4 are open to one who comes there (quest_places.lua). Wyndan and Tarnus did 5 and 6 quests in
-- their first 18 hours by Hellfire's two towns and fell 18 and 38 times (1 Jan 2027). So: to the inn with more quests open
-- to us round it than are left here and in hand together. Once a minute it is asked, and a house is moved at most every
-- MOVE_REST, as elsewhere. An inn nobody gets to is passed over by settle (unreached).
local function open_round(obs, list, p)
  local seen, n = {}, 0
  for _, g in ipairs(list) do
    if apart(g, p) <= quest.OFFER_NEAR then for _, id in ipairs(g.ids) do if not seen[id] then seen[id] = true n = n + 1 end end end
  end
  return n
end
local function in_hand(obs)           -- of ours, those given or taken over here: an old quest of Azeroth's holds nobody
  local n = 0
  for _, held in ipairs(obs.quests or {}) do
    local here = false
    for _, who in ipairs(not held.failed and wb.quest_givers and wb.quest_givers(held.id) or {}) do
      local p = ((who.kind == "object" and wb.object_spawns or wb.spawns)(who.entry, 1) or {})[1]      -- on the map we stand on only
      here = here or p ~= nil and land(530, p.y) == 3
    end
    if here then n = n + 1 end
  end
  return n
end
local function onward(obs, inn)
  local s = store()
  if inn.map ~= 530 or obs.map ~= 530 or land(530, obs.y) ~= 3 or land(530, inn.y) ~= 3 or not s.home_done or obs.tick % 240 ~= 0 then return nil end
  if obs.dead or obs.ghost or obs.in_combat or #(obs.party or {}) > 0 or on_trip() or type(memory.life) == "table" and memory.life.leave then return nil end
  if type(s.onward_at) == "number" and obs.time >= s.onward_at and obs.time - s.onward_at < MOVE_REST or not settled(obs, inn) then return nil end
  local list = include("quest_places").givers(obs)
  local left, best = open_round(obs, list, inn) + in_hand(obs), nil
  local most = left
  for _, c in ipairs(wb.services(INNKEEPER, 0, 64) or {}) do      -- the nearest first
    if c.entry ~= inn.entry and land(530, c.y) == 3 and not (s.unreached or {})[c.entry] and ours(obs, c.faction, inn_name(c.entry)) then
      local n = open_round(obs, list, c)
      if n > most and not travel.hot(obs, 530, c.x, c.y) then best, most = c, n end
    end
  end
  if not best then return nil end
  wb.log(string.format("resident: on from %s: %d quests open round %s for one of %d, %d left here and in hand", inn.name, most, inn_name(best.entry), obs.level, left))
  s.onward_at = obs.time
  s.onward_from, s.onward_deaths = inn, memory.stats and memory.stats.deaths or 0
  s.inn = { entry = best.entry, map = 530, x = best.x, y = best.y, z = best.z, name = inn_name(best.entry), faction = best.faction, onward = true }
  s.inn_checked, s.home_done, s.home_kept, s.bound, s.arrived, s.barren, s.stretch = CHECK, nil, nil, nil, nil, nil, nil
  s.wait, s.no_way = nil, nil
  keep_inn(s.inn)
  if rally then rally.about = nil end
  return s.inn
end

-- Killed twice on the way to the new house: not on into it, as with the other long trips (outland.lua, mount.lua). Back to
-- the town we left, by the stone, which is still bound there (settle). Of the first seven to move on 1 Jan 2027 four came there
-- with one death between them; Rakgor (61) fell 20 times in 50 minutes between Thrallmar and the next inn, Bartok (62) 6 times.
local function turned_back(obs)
  local s = store()
  if not s.inn or not s.inn.onward or s.home_done or obs.dead or obs.ghost then return end
  local deaths = memory.stats and memory.stats.deaths or 0
  if type(s.onward_deaths) ~= "number" or deaths < s.onward_deaths then s.onward_deaths = deaths end
  if deaths - s.onward_deaths < 2 then return end
  s.unreached = s.unreached or {}
  s.unreached[s.inn.entry] = true
  local other = s.onward_from
  if not other then                                        -- (moved before a restart)
    local c = town_by_quests(obs)
    other = c and { entry = c.entry, map = obs.map, x = c.x, y = c.y, z = c.z, name = inn_name(c.entry), faction = c.faction }
  end
  s.onward_deaths = nil
  if not other then return end
  wb.log(string.format("resident: killed twice on the way to %s: back to %s", s.inn.name, other.name))
  s.inn, s.inn_checked, s.home_done, s.bound, s.arrived, s.wait, s.no_way = other, CHECK, true, nil, nil, nil, nil
  s.onward_from, s.turned = nil, true
  keep_inn(other)
  keep_home(other)
  if rally then rally.about = nil end
end

local function town(obs)
  local s = store()
  if not s.inn and not s.kept_read then
    s.kept_read = true
    local k = wb.kept and wb.kept() or {}
    local i = type(k.resident) == "table" and k.resident.inn
    if type(i) == "table" and i.entry and i.map and i.x and i.y and i.z then
      s.inn = { entry = i.entry, map = i.map, x = i.x, y = i.y, z = i.z, name = i.name or inn_name(i.entry), faction = i.faction,
                moved = type(i.moved) == "number" and i.moved or nil, onward = i.onward == true or nil }
      s.inn_checked = nil
      if k.resident.home == i.entry then s.home_done = true end
    end
  end
  -- Come to Outland to stay (outland.lua): the town is chosen anew over here, by the quests for our level.
  if include("outland").settled(obs) and s.inn then
    wb.log(string.format("resident: %s left for Outland: a home here", s.inn.name))
    s.inn, s.home_done, s.home_kept, s.bound, s.arrived, s.barren, s.stretch = nil, nil, nil, nil, nil, nil, nil
    keep_inn(nil)
    if rally then rally.about = nil end
  end
  -- Once a level, and once more for each new rule.
  if s.inn and obs.level and s.inn_level ~= obs.level then
    if came_later() then s.inn_checked = nil end
    s.inn_level = obs.level
  end
  -- And once when the rest after a move is over.
  if s.inn and type(s.inn.moved) == "number" and s.moved_seen ~= s.inn.moved and came_later() and settled(obs, s.inn) then
    s.moved_seen, s.inn_checked = s.inn.moved, nil
  end
  -- A whole stretch of questing from this home (days.lua) and no quest done: the town is looked at once more.
  local own, days_n = came_later() and s.home_done and lineage.record(), type(s.days) == "table" and s.days.n
  local done = own and type(own.record) == "table" and own.record.quests
  if done and days_n and not (s.stretch and s.stretch.n == days_n) then
    local last = s.stretch
    if last and last.whole and last.quest and last.n + 1 == days_n then
      s.barren = done == last.done or nil
      if s.barren then s.inn_checked = nil end
    end
    s.stretch = { n = days_n, done = done, quest = s.days.kind == "quest", whole = last ~= nil }
  end
  if s.inn and s.inn_checked ~= CHECK and obs.race and not obs.dead and not obs.ghost and obs.map == s.inn.map then
    s.inn_checked = CHECK
    local why
    if not ours(obs, s.inn.faction, s.inn.name) and not (came_later() and takes_us(obs, s.inn.entry)) then
      why = "is the other side's inn"
    elseif came_later() and settled(obs, s.inn) and select(2, fitting_town(obs)) and way_off(obs) then
      why = string.format("gives nothing to one of %d", obs.level)
    elseif came_later() and settled(obs, s.inn) and (quests_at(obs, s.inn.entry) == 0 or s.barren and quests_at(obs, s.inn.entry) <= #(obs.quests or {})) and
           (select(2, town_by_quests(obs)) or 0) > quests_at(obs, s.inn.entry) then
      -- None there, or some by the data and none done (Kerbel, Varbel and Varzin at Tarren Mill: one or two by the data,
      -- none done in one to three hours; Varmir did four in under two, from the Undercity, 26 Dec). Each move is to a town
      -- with more, so it ends. And only where there is no more to be had than we hold already: with twenty at Camp Mojache
      -- and none done in a stretch it is not the town (four left it for Gadgetzan's twenty-one, 26 Dec).
      why = string.format("has %d quests for one of %d%s", quests_at(obs, s.inn.entry), obs.level, s.barren and ", and none got done" or "")
    elseif not watch.OWNER[s.inn.name] and type(s.inn.moved) ~= "number" and not s.inn.onward then   -- (a house moved to is meant, below)
      local later = came_later()
      local r = later and not s.home_done and town_by_quests(obs) or not (later and s.home_done) and residents_town(obs) or
                not s.home_done and fitting_town(obs)      -- one never reached is chosen afresh
      if r and r.entry ~= s.inn.entry then why = "is not the residents' town (" .. inn_name(r.entry) .. " is)" end
    end
    if why then
      wb.log(string.format("resident: %s %s: a home there instead", s.inn.name, why))
      s.inn, s.home_done, s.bound, s.arrived, s.barren, s.stretch = nil, nil, nil, nil, nil, nil      -- arrived: else no look round for quests there
      keep_inn(nil)
      if rally then rally.about = nil end
    end
  end
  -- A home taken before creature names were known is named by its entry
  -- ("2352"), and rally's refuge and flee's lines say so: named again when known.
  if s.inn and (not s.inn.name or string.match(s.inn.name, "^%d+$")) then
    local named = inn_name(s.inn.entry)
    if named and not string.match(named, "^%d+$") then s.inn.name = named keep_inn(s.inn) end
  end
  turned_back(obs)
  if s.inn then return onward(obs, s.inn) or s.inn end
  if obs.dead or obs.ghost then return nil end
  if s.off or s.off_failed and ride.resting(obs) then return nil end      -- failed: the ride is asked for again after its rest
  s.off_failed = nil
  -- Ground of our level first: at 50 one quest is left in Quel'Thalas, among creatures of 5 to 20 (Varmir).
  local fits, nothing = fitting_town(obs)
  if nothing then
    s.off = way_off(obs)
    if s.off then
      wb.log(string.format("resident: no ground for level %d here: to the %s, %.0f yd", obs.level, s.off.name, apart(obs, s.off.from)))
      return nil
    end
    if ride.resting(obs) then s.off_failed = true return nil end
  end
  local n = town_by_quests(obs)
  if n then wb.log(string.format("resident: %d quests for one of %d start at %s", quests_at(obs, n.entry), obs.level, inn_name(n.entry))) end
  n = n or residents_town(obs) or fits
  if not n then
    for _, c in ipairs(wb.services(INNKEEPER, 0, 8) or {}) do
      if c.distance <= TOWN and ours(obs, c.faction, inn_name(c.entry)) then n = c break end
    end
  end
  if not n then return nil end
  s.inn = { entry = n.entry, map = obs.map, x = n.x, y = n.y, z = n.z, name = inn_name(n.entry), faction = n.faction }
  s.inn_checked = CHECK
  keep_inn(s.inn)
  wb.log(string.format("resident: my town's inn is %s at %d %.0f %.0f %.0f", s.inn.name, s.inn.map, s.inn.x, s.inn.y, s.inn.z))
  return s.inn
end

-- Moving house (Thrall, 24 Dec): a resident whose town was closed to it for more than
-- half of the last three hours makes the inn a leave sent it to its home: the town it
-- has, its bind and its homecoming are that inn's from then on. Never more than once in
-- six hours, so nobody goes to and fro. "Closed" is life.lua's leave on from our own inn
-- (memory.life.leave.from), counted a minute at a time in ten-minute buckets by the wall
-- clock; the count is in memory, so a restart begins it again, and the time of the last
-- move is kept with the inn (k.resident.inn.moved), so the six hours hold across one.
local SHUT_WINDOW, SHUT_BUCKET = 10800, 600       -- seconds: three hours, in ten-minute buckets
local SHUT_HALF = 90                              -- minutes of the three hours

-- A town we cannot reach (Thrall, 25 Dec; the owner: a resident need not keep living where it
-- cannot): not bound there yet, and every way to it refused for an hour, four times or more,
-- without coming 500 yd nearer. Merbel, 34, was refused Southshore from Searing Gorge all
-- night and from Northshire after. Then it leaves as from a closed town (life.lua picks one
-- of ours that suits its level, and another when there is no way to that), marked `no_way`;
-- once it stands there, that inn is its home (move_house). Counted by the wall clock, in
-- memory; an hour with no refusal begins it anew.
local NO_WAY_FOR, NO_WAY_TIMES, NO_WAY_GAP, NEARER = 3600, 4, 3600, 500     -- seconds, times, seconds, yards
local function no_way_home(obs, inn)
  local s = store()
  if type(obs.time) ~= "number" or obs.map ~= inn.map then return end
  local d, c = apart(obs, inn), s.no_way
  if type(c) ~= "table" or type(c.at) ~= "number" or type(c.last) ~= "number" or type(c.n) ~= "number" or type(c.d) ~= "number" or
     c.inn ~= inn.entry or obs.time < c.last or obs.time - c.last > NO_WAY_GAP or d < c.d - NEARER then
    s.no_way = { inn = inn.entry, at = obs.time, last = obs.time, n = 1, d = d }
    return
  end
  c.last, c.n = obs.time, c.n + 1
  if c.n < NO_WAY_TIMES or obs.time - c.at < NO_WAY_FOR then return end
  if type(inn.moved) == "number" and obs.time >= inn.moved and obs.time - inn.moved < MOVE_REST then return end
  memory.life = type(memory.life) == "table" and memory.life or {}
  local L = memory.life.leave
  if type(L) == "table" and type(L.till) == "number" and obs.tick < L.till and obs.tick >= L.till - 14400 then return end
  memory.life.leave = { till = obs.tick + 14400, map = obs.map, from = inn.name, no_way = true }
  wb.log(string.format("resident: no way to %s, %.0f yd off, for %.0f minutes (%d tries): to another town of ours", inn.name, d, (obs.time - c.at) / 60, c.n))
  s.no_way = nil
end

local function move_house(obs, inn)
  if type(obs.time) ~= "number" or obs.tick % 240 ~= 0 then return nil end
  local s = store()
  local L = type(memory.life) == "table" and memory.life.leave
  local now = math.floor(obs.time / SHUT_BUCKET)
  s.shut = type(s.shut) == "table" and s.shut or {}
  local minutes = 0
  for bucket, n in pairs(s.shut) do
    if type(bucket) ~= "number" or type(n) ~= "number" or bucket > now or now - bucket >= SHUT_WINDOW / SHUT_BUCKET then
      s.shut[bucket] = nil
    else
      minutes = minutes + n
    end
  end
  if type(L) ~= "table" or L.from ~= inn.name or L.map ~= inn.map then return nil end
  if not L.no_way then
    s.shut[now] = (s.shut[now] or 0) + 1
    minutes = minutes + 1
  end
  local to = L.to
  if (minutes <= SHUT_HALF and not L.no_way) or L.there ~= true or type(to) ~= "table" or not (to.entry and to.x and to.y and to.z and to.name) then return nil end
  if to.entry == inn.entry or obs.map ~= to.map or apart(obs, to) > 200 or obs.dead or obs.ghost then return nil end
  if type(inn.moved) == "number" and obs.time >= inn.moved and obs.time - inn.moved < MOVE_REST then return nil end
  if not ours(obs, to.faction, to.name) then return nil end
  wb.log(L.no_way and string.format("resident: no way to %s: moving house to %s", inn.name, to.name)
         or string.format("resident: %s was closed to us %d of the last 180 minutes: moving house to %s", inn.name, minutes, to.name))
  s.inn = { entry = to.entry, map = to.map, x = to.x, y = to.y, z = to.z, name = to.name, faction = to.faction, moved = obs.time }
  s.inn_checked, s.bound, s.home_done, s.home_kept, s.shut = CHECK, nil, true, nil, nil
  keep_inn(s.inn)
  memory.life.leave = nil                         -- Home is here now: nothing to be away from.
  if rally then rally.about = nil end
  return s.inn
end

-- A leave from our own town is on (life.lua, memory.life.leave) and there is somewhere to
-- go: nothing of the town's brings us back to it. Wynnus, told to stay away, went to the
-- post, stood its watch and died twice beside Southshore in three minutes; Mernus, 6,159 yd
-- off and sick, took the hearthstone back to it (25 Dec 06:21, 06:56). With nowhere to go
-- (to = false and no ride, or three towns tried and no way to the last) it lives at home as
-- before. The end of the hour is life.lua's to say: there it clears the leave, or renews it
-- when the town is still held, and our steps come before it (Rexxar, #830). So a leave
-- whose hour is up still counts until life.lua has had its tick.
local function leaving(obs, inn)
  local L = type(memory.life) == "table" and memory.life.leave
  if type(L) ~= "table" or type(L.till) ~= "number" or obs.tick < L.till - 14400 then return false end
  if L.from ~= inn.name or L.map ~= inn.map then return false end
  if type(L.to) == "table" and obs.map == L.map then
    if apart(obs, L.to) <= 300 then L.reached = L.to.name end
    if L.there == true and (L.tries or 0) >= 3 and L.reached ~= L.to.name then return false end
  end
  return L.to ~= false or (memory.life.ride and true or false)
end

-- Arrived where the leave sent us, then back by our own town all the same (a hearthstone
-- pressed as the last way out, a match that set us down here): sent off again, once in ten
-- minutes. life.lua takes a leave that has arrived as done.
local BACK, BACK_REST = 500, 2400                 -- yards, ticks
local function off_again(obs, inn)
  local L = memory.life.leave
  if L.there ~= true or type(L.to) ~= "table" or obs.dead or obs.ghost or obs.in_combat or obs.map ~= inn.map then return end
  if apart(obs, inn) > BACK or apart(L.to, inn) < 2 * BACK then return end
  if type(L.back) == "number" and obs.tick >= L.back and obs.tick - L.back < BACK_REST then return end
  L.back, L.there, L.via_done = obs.tick, nil, nil
  wb.log(string.format("resident: back by %s with the leave on: off to %s again, %.0f yd", inn.name, tostring(L.to.name), apart(obs, L.to)))
end

-- Where a run goes (rally's refuge): our town's inn while it is within FAR; farther
-- off, the nearest inn of our side if it is nearer. In 20:25-21:25 (23 Dec) 62 run
-- calls began over 1,000 yd from home, residents questing near Arathi running back
-- to Southshore or Tarren Mill; 26 died.
local FAR = 800
local function refuge(o)
  local home = town(o)
  local away = math.huge
  if home and home.map == o.map then away = math.sqrt((o.x - home.x) ^ 2 + (o.y - home.y) ^ 2) end
  if home and away <= FAR then return home end
  local best
  for _, c in ipairs(wb.services(INNKEEPER, 0, 8) or {}) do
    if c.distance and ours(o, c.faction, inn_name(c.entry)) and (not best or c.distance < best.distance) then best = c end
  end
  if best and best.distance < away then
    return { entry = best.entry, map = o.map, x = best.x, y = best.y, z = best.z, name = inn_name(best.entry), faction = best.faction }
  end
  return home
end

-- Whether the hearthstone already takes us to the inn: nil when the harness
-- cannot say (a build before wb.home), and then the server's word on our bind is taken.
local function at_home(inn)
  if not wb.home then return nil end
  local map, x, y = wb.home()
  return map ~= nil and map == inn.map and apart({ x = x, y = y }, inn) < BOUND
end

-- Make the inn our home: walk there, speak to the innkeeper, once. True while it uses the tick.
-- No way on foot to a town never lived in, and the stone's home is another place: the stone, at once. Varbel (50) set
-- out from Tirisfal and lay an hour in the Western Plaguelands, killed four times, every way out "not taken"; the
-- stone in its bags led back to where the safe road begins (26 Dec). Not one who has moved house: it left that place.
local STONE, STONE_SPELL = 6948, 8690
local function stone_back(obs, inn, why)
  local s = store()
  -- (home_done is no sign of having lived there: homecoming sets it when it gives the walk up, too.)
  if type(inn.moved) == "number" or not (wb.home and wb.use_item) or obs.in_combat then return false end
  local map, x, y = wb.home()
  if not (map and x and y) or map == obs.map and apart(obs, { x = x, y = y }) <= TOWN then return false end
  if wb.cooldown and (wb.cooldown(STONE_SPELL) or 0) > 0 then return false end
  if wb.mounted and wb.mounted() == true then wb.dismount() end
  for _, item in ipairs(wb.items and wb.items() or obs.items or {}) do
    if item.entry == STONE then
      if obs.moving then wb.stop() end
      wb.log("resident: " .. (why or string.format("no way to %s from here: the hearthstone to our old home first", inn.name)))
      s.stoned = obs.tick;
      (rawget(wb, "resident_use_item") or wb.use_item)(item.guid)      -- past guard_hearth: this is the way to our town
      return true
    end
  end
  return false
end

local function settle(obs, inn)
  local s = store()
  -- Ten seconds' cast and the trip, as when sick (convalesce).
  if s.stoned then
    if obs.tick >= s.stoned and obs.tick - s.stoned < 60 and not obs.in_combat then return true end
    s.stoned, s.wait = nil, nil
  end
  if s.turned and not obs.in_combat and not obs.dead and not obs.ghost then
    s.turned = nil
    if stone_back(obs, inn, "the hearthstone to " .. inn.name) then return true end
  end
  if s.bound or not wb.bind then return false end     -- A build with no wb.bind: the life goes on unbound.
  if at_home(inn) then
    s.bound = true
    wb.log("resident: home is " .. inn.name)
    return false
  end
  if obs.in_combat or obs.dead or obs.ghost or (s.wait and obs.tick < s.wait) then return false end
  -- What the last bind came to.
  for _, e in ipairs(obs.errands) do
    if e.kind == "bind" and e.id ~= s.seen then
      if e.stage == "sent" then return true end
      s.seen = e.id
      if e.stage == "done" and s.asked and at_home(inn) == nil then
        s.bound = true
        wb.log("resident: bound at " .. inn.name .. " (the server says so)")
        return false
      elseif e.stage == "failed" then
        wb.log("resident: the innkeeper would not bind us, code " .. tostring(e.code))
        s.wait = obs.tick + RETRY
        return false
      end
    end
  end
  if s.asked and obs.tick - s.asked < 40 then return true end      -- The answer takes a moment.
  for _, unit in ipairs(obs.units) do
    if unit.entry == inn.entry and not unit.dead then
      if unit.distance > 4 then
        if not obs.moving then wb.approach(unit.guid, 3) end
      else
        if obs.moving then wb.stop() end
        s.asked = obs.tick
        wb.bind(unit.guid)
      end
      return true
    end
  end
  -- Off Teldrassil there is only the ship (travel.sail); Valnus walked to the edge of the tree and gave up (26 Dec).
  if not (inn.map == 1 and inn.x > 8000) and travel.sail and travel.sail(obs) then return true end
  local state = travel.to(obs, inn, 10)
  if state == "going" then return true end
  wb.log("resident: no way to the inn (" .. tostring(state) .. ")")
  s.wait = obs.tick + RETRY
  if state ~= "there" and stone_back(obs, inn) then return true end
  -- Chosen by level, never lived in, and no way there from where the stone lets us out: the next best town.
  if state ~= "there" and type(inn.moved) ~= "number" and (came_later() or not watch.OWNER[inn.name]) then
    s.unreached = s.unreached or {}
    s.unreached[inn.entry] = true
    local other = town_by_quests(obs) or fitting_town(obs)
    if other then
      wb.log(string.format("resident: no way to %s: %s instead", inn.name, inn_name(other.entry)))
      s.inn, s.home_done, s.arrived, s.wait, s.no_way = nil, nil, nil, nil, nil
      keep_inn(nil)
      return true
    end
    s.unreached = nil                          -- all tried: from the first again
  end
  if state == "there" then s.no_way = nil else no_way_home(obs, inn) end     -- "there": its keeper is out of sight.
  return false
end

-- Coming home: from wherever it woke (the brawl field), to its town, and a
-- look round the town's quest givers there, before life.lua has the days.
-- life.lua would earn on the field first: broken gear, no money. Quests pay
-- better. True while it uses the tick; a fight or death leaves it to life.lua.
local SURVEY = 960         -- Ticks (four minutes) to gather the town's quests.
local function homecoming(obs, inn)
  local s = store()
  if s.home_done or obs.in_combat or obs.dead or obs.ghost then return false end
  for _, unit in ipairs(obs.units) do
    if unit.targeting_me and unit.hostile and not unit.dead then return false end
  end
  if not s.arrived then
    local state = travel.to(obs, inn, 25)
    if state == "going" then return true end
    s.arrived = obs.tick
    if state ~= "there" then
      wb.log("resident: no way home (" .. tostring(state) .. ")")
      s.home_done = true
      keep_home(inn)
      return false
    end
    wb.log("resident: home in " .. inn.name)
    memory.life = memory.life or {}
    memory.life.surveyed = memory.life.surveyed or {}
    memory.life.surveyed[inn.name] = obs.level      -- life.lua need not look round again.
  end
  if obs.tick - s.arrived < SURVEY and quest.survey(obs, travel.to, { map = inn.map, x = inn.x, y = inn.y, z = inn.z }, 100) then
    return true
  end
  s.home_done = true
  keep_home(inn)
  wb.log(string.format("resident: looked round %s, %d quests taken", inn.name, #obs.quests))
  return false
end

-- The post: at the town's mailbox, list the inbox and take each mail that
-- holds money or things, one at a time, logging every receipt. A take whose
-- answer is unclear is never sent again as it was: the inbox is listed again
-- (a read) and only what it still shows is taken. Then mail is asked about
-- every ten minutes while in town. True while it uses the tick.
local MAILBOX = 19         -- Game object type.
local POST_CHECK = 2400    -- Ticks between asking the server whether mail waits.
local function receipt(obs, id)
  for _, e in ipairs(obs.errands) do
    if e.id == id then return e end
  end
end
local function post(obs, inn)
  if not (wb.mail_list and wb.mail_take and wb.mail) then return false end
  if inn.map and inn.map ~= obs.map then return false end      -- our mailbox is over the sea
  local s = store()
  local p = s.post
  if not p then
    p = { due = true, takes = 0, skip = {} }
    s.post = p
  end
  for _, o in ipairs(obs.objects or {}) do          -- The nearest mailbox seen in town is the town's.
    if o.type == MAILBOX and apart(o, inn) < 150 and (not p.box or o.distance < 5) then
      p.box = { guid = o.guid, map = obs.map, x = o.x, y = o.y, z = o.z }
    end
  end
  if obs.in_combat or obs.dead or obs.ghost then return false end
  for _, unit in ipairs(obs.units) do
    if unit.targeting_me and unit.hostile and not unit.dead then return false end
  end
  local in_town = apart(obs, inn) < 300
  if not p.due then
    if in_town and wb.mail_waiting and wb.mail_waiting() then p.due, p.takes = true, 0 end
    if in_town and wb.mail_check and obs.tick - (p.checked or -POST_CHECK) >= POST_CHECK then
      p.checked = obs.tick
      wb.mail_check()
    end
    if not p.due then return false end
  end
  if p.wait and obs.tick < p.wait then return false end
  if not p.box then
    -- The observation keeps only the nearest objects: by a busy inn (Southshore's
    -- chairs and fires) the mailbox drops out. Round the inn at 25 yards, eight
    -- steps, looking; none on the way round: none to use here.
    if apart(obs, inn) > 40 and not p.round then return false end
    p.round = p.round or 0
    while p.round < 8 do
      local a = p.round * math.pi / 4
      local spot = { map = inn.map, x = inn.x + 25 * math.cos(a), y = inn.y + 25 * math.sin(a), z = inn.z }
      local state = travel.to(obs, spot, 5)
      if state == "going" then return true end
      p.round = p.round + 1
    end
    wb.log("resident: no mailbox seen round " .. inn.name)
    p.due, p.wait, p.round = false, obs.tick + POST_CHECK, nil
    return false
  end
  if p.pending then                                 -- An answer awaited.
    local e = receipt(obs, p.pending.id)
    local age = obs.tick - p.pending.at
    if e and e.stage == "sent" and age < 40 then return true end
    if not e and age < 8 then return true end
    local what = p.pending.what
    wb.log(string.format("resident: mail %s: errand %d %s%s", what, p.pending.id, e and e.stage or "no receipt",
                         e and e.code ~= 0 and (" code " .. e.code) or ""))
    p.pending = nil
    if what == "list" then
      p.listed = e and e.stage == "done"
      if not p.listed then p.due, p.wait = false, obs.tick + 480 return false end
    else
      if not (e and e.stage == "done") then p.skip[p.taking] = (p.skip[p.taking] or 0) + 1
      elseif p.parcel then supply.taken(obs, p.parcel) end
      p.parcel = nil
      p.listed = false                               -- Whatever came of it, see the inbox again.
    end
  end
  if travel.distance(obs, p.box) > 4 then
    local state = travel.to(obs, p.box, 3)
    if state == "going" then return true end
    wb.log("resident: no way to the mailbox (" .. tostring(state) .. ")")
    p.due, p.wait = false, obs.tick + POST_CHECK
    return false
  end
  if obs.moving then wb.stop() return true end
  if not p.listed then
    local ok, id = wb.mail_list(p.box.guid)
    if not ok then wb.log("resident: mail list refused: " .. tostring(id)) p.due = false return false end
    p.pending = { id = id, at = obs.tick, what = "list" }
    return true
  end
  -- The next mail worth taking: money or things, no charge, room for the things, not refused twice.
  for _, m in ipairs(wb.mail() or {}) do
    local things = #(m.items or {})
    -- A charge only for a parcel that answers an order of ours (supply.lua:
    -- sender, thing, count, no dearer than agreed) and that the purse can pay.
    local ours = m.cod > 0 and supply.ours(m) ~= nil
    local paid = m.cod == 0 or (ours and m.cod <= (obs.money or 0))
    if ours and not paid then                -- Said once per parcel: ours, but the purse is short.
      p.short = p.short or {}
      if not p.short[m.id] then
        p.short[m.id] = true
        wb.log(string.format("post: a parcel of ours from %s, %d c due, purse %d c: left", tostring(m.sender), m.cod, obs.money or 0))
      end
    end
    if (m.money > 0 or things > 0) and paid and things <= obs.free_slots and (p.skip[m.id] or 0) < 2 and p.takes < 12 then
      local ok, id = wb.mail_take(p.box.guid, m.id)
      if not ok then wb.log("resident: mail take refused: " .. tostring(id)) p.due = false return false end
      p.takes, p.taking, p.parcel = p.takes + 1, m.id, m     -- supply.taken: a parcel, or a lot from the auction house
      p.pending = { id = id, at = obs.tick, what = string.format("take %d (%s, %d c, %d things)", m.id, m.subject or "", m.money, things) }
      return true
    end
  end
  wb.log(string.format("resident: post done, money %d", obs.money))
  p.due, p.listed, p.checked = false, false, obs.tick
  return false
end

-- The hearthstone takes us to wb.home(). Until that is our own town's inn, a
-- press of it strands us a continent away (Barmir, 22 Dec, Northshire). life.lua
-- and travel.lua press it when trapped or dying again and again; here those
-- presses are not made until home is the inn. But one refused for twenty
-- minutes within 800 yd (a death and the walk back are some 600) has no other way out, and any home is better: Merbel
-- (34, on the road to Southshore) stood among level 47 in the Searing Gorge
-- from 03:59 to past 09:25 on 25 Dec and died there again and again.
-- Installed once for each load, always over the original.
local HEARTHSTONE = 6948
local STRANDED = 4800
local guarded = false
local function stranded(s, now)
  local r = s.refused_stone
  -- Half an hour without a refusal: we were not stuck in between.
  if type(r) ~= "table" or type(r.at) ~= "number" or type(r.last) ~= "number" or r.map ~= now.map or
     now.tick < r.last or now.tick - r.last > 7200 or apart(now, r) > 800 then
    s.refused_stone = { at = now.tick, last = now.tick, map = now.map, x = now.x, y = now.y }
    return false
  end
  r.last = now.tick
  return now.tick - r.at >= STRANDED
end
local function guard_hearth()
  if guarded or not wb.use_item then return end
  guarded = true
  wb.resident_use_item = rawget(wb, "resident_use_item") or wb.use_item
  wb.use_item = function(guid, ...)
    if in_dungeon_run then return wb.resident_use_item(guid, ...) end      -- the party's stone, and `memory` is the party's then
    local s = store()
    if not (s.bound or (s.inn and at_home(s.inn))) then
      for _, item in ipairs(memory.shown and memory.shown.items or {}) do
        if item.guid == guid and item.entry == HEARTHSTONE then
          if memory.shown.x and memory.shown.y and stranded(s, memory.shown) then
            s.refused_stone = nil
            wb.log("resident: no way out of here for twenty minutes: the hearthstone, though home is not " .. (s.inn and s.inn.name or "our town"))
            return wb.resident_use_item(guid, ...)
          end
          if not s.hearth_said or (memory.shown.tick or 0) - s.hearth_said > 240 then
            s.hearth_said = memory.shown.tick
            wb.log("resident: not the hearthstone: home is not " .. (s.inn and s.inn.name or "our town") .. " yet")
          end
          return nil, "home is not our town yet"
        end
      end
    end
    return wb.resident_use_item(guid, ...)
  end
end

-- Fit for a battleground: alive, whole gear, room in the bags.
-- Resurrection Sickness: three-quarters of our strength gone for up to ten
-- minutes. life.lua sits it out where it stands, which on Joel's stream looked
-- like a character stuck at the graveyard. A person walks back to town and
-- sees to things: so to the inn, the errands there (sell, mend, drink), and
-- then a wait at the inn. Whatever attacks us on the way is life.lua's to fight.
-- On foot only from within WALK of the inn; farther off, the hearthstone if it is
-- ready, else life.lua's sit-out by the spirit healer. 23 Dec, 20:21-23:15: deaths
-- in fights begun while sick rose from ~16 to 48 per 40 minutes, residents at a
-- quarter strength walking 2 km home through Hillsbrad's farmers and bears
-- (Zulzin, a mage of 31, six in 40 minutes to creatures of 23-26).
local SICKNESS = 15007
local WALK = 400
local HEARTH_SPELL = 8690
local function sick(obs)
  for _, a in ipairs(obs.auras or {}) do if a.spell == SICKNESS then return true end end
  return false
end

local function sickness_left(obs)
  for _, a in ipairs(obs.auras or {}) do if a.spell == SICKNESS then return a.remaining or 0 end end
  return 0
end

-- Everything held: wb.items() has no limit; obs.items stops at 64 (Thrall,
-- 24 Dec: Nixwick could not find the pick it carried). Once a tick.
local holdings_obs, holdings_list
local function holdings(obs)
  if not wb.items then return obs.items or {} end
  -- One wb.items() a tick between the files: the first to ask leaves the list on the
  -- observation as obs.held, the others take it (Muradin, #647; about 100 us a call).
  if type(obs.held) == "table" then return obs.held end
  if holdings_obs ~= obs then
    local all = wb.items()
    if type(all) ~= "table" then return obs.items or {} end
    holdings_obs, holdings_list = obs, all
  end
  obs.held = holdings_list
  return holdings_list
end

-- The hearthstone home, once, bound there and the stone ready.
local function hearth(obs, c, inn, why)
  local s = store()
  if c.hearth_done or not (s.bound or at_home(inn)) or (wb.cooldown and (wb.cooldown(HEARTH_SPELL) or 0) > 0) then return false end
  for _, item in ipairs(holdings(obs)) do
    if item.entry == HEARTHSTONE then
      if obs.moving then wb.stop() end
      wb.log("resident: sick, " .. string.format(why, apart(obs, inn)) .. ": the hearthstone")
      wb.use_item(item.guid)
      c.hearthed = obs.tick
      return true
    end
  end
  return false
end

-- Home far off: an inn of our side, or a guard in sight, within WALK (Thrall: a
-- companion waits where people are, not alone by the spirit healer). The way is
-- travel's to find; refused, it waits by the healer. `shut`: our own inn while a leave
-- from it is on: neither it nor a guard of its town.
local function nearby(obs, shut)
  local best
  for _, c in ipairs(wb.services(INNKEEPER, 0, 8) or {}) do
    if c.distance and c.distance <= WALK and ours(obs, c.faction, inn_name(c.entry)) and (not best or c.distance < best.distance) and
       not (shut and c.x and apart(c, shut) < 300) then
      best = { x = c.x, y = c.y, z = c.z, map = obs.map, distance = c.distance, name = inn_name(c.entry) }
    end
  end
  if best then return best end
  local g = life.nearest_guard and life.nearest_guard(obs)
  if g and g.guid and g.distance <= WALK and not (shut and apart(g, shut) < 300) then
    return { x = g.x, y = g.y, z = g.z, map = obs.map, distance = g.distance, name = "a guard" }
  end
  return nil
end

-- To pass the time while sick in town: a line in the water near by (fishing.lua, Malfurion).
-- The homebodies only (days.lua, a fifth of us) until it is seen how it goes. How far to the
-- water and for how long are fishing.lua's own. The errands come first; nothing is spent
-- that the smith or a lesson will want. True when it used the tick. Counted for the log: the
-- ticks with nothing else to do, and those fished, so that it shows where no water is near.
-- Of the first 16 waits (26 Dec) none was fished: they had never learnt it. Where there is water by the inn, the
-- first lesson and a pole are fetched (fishing.lesson), no further than the errands go from here, then back.
local ERRANDS_REACH = 900
local function pastime(obs, c, away, home)
  if away or fishing.on() or days.temperament(obs.guid).name ~= "homebody" then return false end
  c.idle = (c.idle or 0) + 1
  local o = { left = sickness_left(obs), keep = put_by(obs), safe = function(p) return not quest.deadly(obs, p) end }
  local lesson = { near = ERRANDS_REACH, keep = o.keep, safe = o.safe }
  if c.lesson then
    if fishing.lesson(obs, lesson) then return true end
    c.lesson, c.back = nil, true
  end
  if c.back then
    if travel.to(obs, home, 25) == "going" then return true end
    c.back = nil
  end
  c.fishing = fishing.may(obs, o) and fishing.hobby(obs, o) or nil
  local water = type(memory.fishing) == "table" and memory.fishing.hobby
  if type(water) == "table" and not c.fishing then
    c.dry = water.none and "no water by it" or water.spot and (water.able == false and "no lesson or no pole" or c.dry or "water by it, but not now") or c.dry
    if water.spot and not water.able and fishing.lesson(obs, lesson) then c.lesson = true return true end
  end
  if c.fishing then c.fished = (c.fished or 0) + 1 end
  return c.fishing or false
end

local function convalesce(obs, inn, away)
  local s = store()
  if not sick(obs) then
    local c = s.sick
    s.sick = nil
    tavern.leave(obs)
    if c and (c.fishing or c.lesson) then fishing.stop(obs) end
    if c and c.idle then
      wb.log(string.format("resident: well again: %.0f s with nothing to do, %.0f of them fishing%s", c.idle / 4, (c.fished or 0) / 4,
                           not c.fished and c.dry and ": " .. c.dry .. ", " .. (c.near and c.near.name or inn.name or "the inn") or ""))
    end
    return false
  end
  if obs.in_combat or obs.dead or obs.ghost then tavern.pause(obs) if s.sick then s.sick.sat = nil end return false end
  for _, unit in ipairs(obs.units) do
    if unit.targeting_me and unit.hostile and not unit.dead then tavern.pause(obs) if s.sick then s.sick.sat = nil end return false end
  end
  if not s.sick then
    s.sick = { at = obs.tick }
    if not away and (not inn.map or inn.map == obs.map) and apart(obs, inn) <= WALK then
      wb.log(string.format("resident: sick: home to %s to wait it out, %.0f yd", inn.name or "the inn", apart(obs, inn)))
    end
  end
  local c = s.sick
  if c.no_way then return false end              -- life.lua sits it out where it is, as before.
  if c.hearthed then                             -- Ten seconds' cast and the trip home.
    if obs.tick - c.hearthed < 60 then return true end
    c.hearthed, c.hearth_done = nil, true
    if apart(obs, inn) < 60 and (not inn.map or inn.map == obs.map) then c.arrived = obs.tick end
  end
  if not c.arrived then
    local far = away or (inn.map and inn.map ~= obs.map) or apart(obs, inn) > WALK     -- a leave on: home is no place to wait
    if far and not away and not c.near and hearth(obs, c, inn, "home %.0f yd off") then return true end
    if far and not c.near then
      c.near = nearby(obs, away and inn or nil)
      if c.near then
        wb.log(string.format("resident: sick, home %.0f yd off: to %s, %.0f yd, to wait it out", apart(obs, inn), c.near.name, c.near.distance))
      end
    end
    -- A leave on and nothing else near: home by the stone all the same, to wait in the inn. Of those who waited where they
    -- were 48 of 100 were killed before the sickness passed (441 times), of those who took the stone home though players had
    -- killed them near a town within the hour 15 (1,156 times; Rexxar's count of all logs to 27 Dec). Zagbel sat it out
    -- four times that evening among trolls and died eight times in 47 minutes; its stone was ready at the first of them.
    -- Well again it is sent off anew (off_again). Within WALK on foot, so that the stone is not spent on a few steps: the
    -- healer of Tarren Mill sets one down 57 yd from the inn. Who walked home so soon after such deaths: 15 of 100 too
    -- (1,373 times; nearer to home than those who waited, so part of it is the distance).
    if away and not c.near and (not inn.map or inn.map == obs.map) and apart(obs, inn) <= WALK then
      far = false
      if not c.walk then
        c.walk = true
        wb.log(string.format("resident: sick, away for the hour and nothing else near: home to %s all the same, %.0f yd", inn.name or "the inn", apart(obs, inn)))
      end
    end
    if far and away and not c.near and hearth(obs, c, inn, "away for the hour and nothing else near, home %.0f yd off") then return true end
    local dest = c.near or inn
    local state = (far and not c.near) and "far" or travel.to(obs, dest, c.near and 8 or 25)
    if state == "going" then return true end
    -- No way on foot (2021-12-22: 4 of the first 6 were "stuck" at once): the
    -- hearthstone, as a person would, once it is bound here and the stone is ready.
    if state ~= "there" and state ~= "far" and (not away or c.walk) and hearth(obs, c, inn, "no way home on foot") then return true end
    if state ~= "there" then
      c.no_way = true
      local left = sickness_left(obs)
      if away then
        wb.log(string.format("resident: sick, away from %s for the hour and no inn or guard to go to (%s): waiting here, %.0f s of sickness left", inn.name or "home", tostring(state), left))
      elseif state == "far" then
        wb.log(string.format("resident: sick, home %.0f yd off, no hearthstone ready and nothing of ours within %d yd: waiting by the spirit healer, %.0f s of sickness left", apart(obs, inn), WALK, left))
      else
        wb.log(string.format("resident: sick, and no way to %s (%s): waiting here, %.0f s of sickness left", dest.name or "the inn", tostring(state), left))
      end
      return false
    end
    c.arrived = obs.tick
  end
  -- Not with the line out: the errands would walk off with every catch to sell it.
  if not (c.fishing or c.lesson or c.back) and errands.step(obs, quest.keep(obs), ERRANDS_REACH) then tavern.pause(obs) c.sat = nil return true end
  if pastime(obs, c, away, c.near or inn) then tavern.pause(obs) c.sat = nil return true end
  -- An inn, not "a guard": a drink of its own coppers, a chair by the others. No chair free for two seconds: the floor.
  local at = c.near or inn
  if at.x and at.name ~= "a guard" then
    if tavern.step(obs, at, put_by(obs)) then c.sat, c.stood = nil, obs.tick return true end
    if c.stood and obs.tick - c.stood < 8 then return true end
  end
  if obs.moving then wb.stop() c.sat = nil end
  -- Seated while it waits (Thrall, for the stream: a wait must not read as a
  -- character stuck). The server stands us up on a move or a hit: sit again.
  if not c.sat and rawget(wb, "sit") then wb.sit() c.sat = obs.tick end
  if not c.told then
    c.told = true
    wb.log(string.format("resident: at %s till the sickness passes (%.0f s on the way, %.0f s left)", c.near and c.near.name or "the inn", (obs.tick - c.at) / 4, sickness_left(obs)))
  end
  return true
end

-- Fit for a battleground: nothing worn is broken, looked at on the gear itself. The errands'
-- own word (errands.broken, .ragged) is only as new as their last turn: Mugfay, woken by a
-- spirit healer and waiting there sick, joined a queue in that tick with it from before the two
-- deaths, and came out with six pieces broken and 79 silver (26 Dec). Of 36 found in rags
-- right after a match in three days, 25 had waited so in the hour before. One that cannot pay
-- goes on questing, which is what earns it (days.lua ends the stretch).
local function fit(obs)
  if obs.dead or obs.ghost or memory.bags_full then return false end
  for _, item in ipairs(obs.items or {}) do if item.worn and class.broken(item) then return false end end
  return true
end

-- The towns a resident may leave for while its own is held (life.lua leave_zone reads
-- side.towns, #677): the inns of our own side on this map, by the game's own data, each
-- with the levels of the creatures round it (wb.ground_levels, eight points 300 yd out),
-- so one of 35 is sent to Refuge Pointe before Sentinel Hill. Only on the harness's word
-- of whose an inn is (wb.friendly): without it an enemy's inn would pass. Where the ground's
-- levels are not known (a capital) the town fits nobody, so it comes after every town that
-- does and is still not ruled out. No inn further than FAR_TOWN: leave_zone sets no limit
-- to the walk. Built only while a leave is on (memory.life.leave; Rexxar: nobody else
-- reads it, and it is up to 128 calls in a tick), then once in ten minutes and on a new
-- map. With one hub alone a resident found "no other town of ours"
-- and stood by the closed ground (24 Dec, 97 deaths in an hour round the two towns).
local TOWNS_EVERY = 2400
local FAR_TOWN = 3500           -- yards: Southshore to Refuge Pointe is 2,000, Tarren Mill to Hammerfall 2,750
-- Never one to leave for: Lard's at Revantusk. The straight way ends on the shelf above the
-- village, and 25 of 27 sent there on 25 Dec were turned back. There is a way round by the
-- coast (Vokfay walked it), but it is 5,000 yd from Hammerfall and 6,200 from Tarren Mill,
-- ten to fifteen minutes of the hour, and the way back out has the same trap.
local NOT_FOR_LEAVE = { [14731] = true }
local known = { map = nil, at = nil, list = nil }
local function towns(obs)
  if not (rawget(wb, "friendly") and wb.services) then return nil end
  if type(memory.life) ~= "table" or type(memory.life.leave) ~= "table" then return nil end
  if known.list and known.map == obs.map and obs.tick >= known.at and obs.tick - known.at < TOWNS_EVERY then return known.list end
  local list = {}
  for _, c in ipairs(wb.services(INNKEEPER, 0, 16) or {}) do
    if c.x and c.y and c.faction and (c.distance or 0) <= FAR_TOWN and not NOT_FOR_LEAVE[c.entry] and wb.friendly(c.faction) then
      local low, high = ground_round(obs, c)
      list[#list + 1] = { name = inn_name(c.entry), entry = c.entry, faction = c.faction, map = obs.map, x = c.x, y = c.y, z = c.z,
                          from = low and math.max(1, low - 2) or 81, to = high and high + 3 or 80 }
    end
  end
  known.map, known.at, known.list = obs.map, obs.tick, list
  return list
end

-- The other side's inn beside ours (side.theirs, for life.lua's witness): a death nearer
-- to it than home is no reason to leave home. Southshore and Tarren Mill are 840 yd
-- apart, and a resident killed three times at the enemy's door would leave a town nobody
-- holds (Thrall, 25 Dec). From watch.lua's list of such towns, not from wb.services: the
-- client leaves out of that whoever is hostile to us, so asking it for their inns gave none,
-- ever (Malfurion, 25 Dec).
local function theirs(inn)
  local e = inn and watch.ENEMY[inn.name]
  return e and { { name = e.name, map = inn.map, x = e.x, y = e.y } } or nil
end

-- A leave from our town is on: the ground by the other side's town beside it is closed to us
-- too, once for each hour of it. life.lua closes 1,500 yd round our own inn only, and the
-- players that hold it come from the other: Tolsyn (39), sent to Aerie Peak and arrived, went
-- hunting 657 yd from Tarren Mill's inn and died seven times in the hour (25 Dec). Never so
-- far that the town we were sent to lies in it: Aerie Peak is 1,217 yd from that inn.
local BESIDE, THEIR_GROUND = 1500, 1000           -- yards
local function close_theirs(obs, inn)
  local L = memory.life.leave
  local to = L.to
  if L.no_way or type(to) ~= "table" or not (to.x and to.y) or L.theirs == L.till or obs.map ~= inn.map or obs.tick >= L.till then return end
  for _, foe in ipairs(theirs(inn) or {}) do
    -- (quest.lua's closed ground is a square: the greater of the two offsets counts.)
    local r = math.min(THEIR_GROUND, math.max(math.abs(to.x - foe.x), math.abs(to.y - foe.y)) - 100)
    if apart(inn, foe) <= BESIDE and r > 0 then
      L.theirs = L.till
      quest.contest(obs, foe.x, foe.y, r, L.till - obs.tick)
      wb.log(string.format("resident: away from %s: %.0f yd round %s closed too", inn.name, r, tostring(foe.name)))
    end
  end
end

-- life.lua's map for one resident: its own town, for every level, and home for every race;
-- and, with obs, the towns to leave for and the other side's inn beside ours.
local function side(inn, obs)
  local place = { name = inn.name, map = inn.map, x = inn.x, y = inn.y, z = inn.z, from = 1, to = 80 }
  return { hubs = { place }, towns = obs and towns(obs) or nil, theirs = obs and theirs(inn) or nil,
           home = setmetatable({}, { __index = function() return place end }) }
end

-- Gear by order (supply.lua): a number for a piece we would put on, else nil.
-- Judged by combat.lua's own dressing, so we buy only what we will wear.
local function gear_gain(obs, entry)
  local f = wb.item and wb.item(entry)
  if not (f and combat.fits and combat.fits(obs, f)) then return nil end
  if errands.betters and not errands.betters(obs, entry) then return nil end      -- the rule that dresses us, bags included
  local better = combat.upgrade(obs, { entry = entry, quality = f.quality, inventory_type = f.inventory_type }, f.quality == 1)
  return better and math.max(f.item_level or 1, 1) or nil
end

-- Herbalism (182) and Alchemy (171) both known.
local function both_trades()
  local h, a = false, false
  for _, k in ipairs(wb.skills and wb.skills() or {}) do
    if k.id == 182 then h = true elseif k.id == 171 then a = true end
  end
  return h and a
end

-- An alchemist's working time (see below), or `ahead` seconds before it: two half hours
-- of every three. Which one is free goes by the name (the sum of its letters), so
-- that a third or so of the alchemists live while the others brew, and the battlegrounds
-- never lose all of them at once (thirteen of them, nine healers, 24 Dec; Malfurion).
-- No list: it holds for whoever is switched on later. It was one half hour of two until
-- healing potions sold out: the residents who looked were 376 short of them, and ordered
-- 102 in the hour (25 Dec, 19:00).
local function brewing_time(obs, ahead)
  if not obs.time then return false end
  local sum = 0
  for _, byte in ipairs({ string.byte(string.lower(wb.name or ""), 1, -1) }) do sum = sum + byte end
  local slot = math.floor((obs.time + (ahead or 0)) / 1800) + sum
  -- And the seconds until the free half hour begins.
  return slot % 3 ~= 0, 1800 - obs.time % 1800 + ((slot + 1) % 3 ~= 0 and 1800 or 0)
end

-- One who lived for battlegrounds alone and is an ordinary resident from today (the owner, 26 Dec:
-- "Convert them"): what it brought along, written once and never again (k.resident.converted), so
-- that the rankings count only what is earned as a resident. The honor of before it may spend on gear
-- (the owner, later that day), so what it earned since is told by wb.honor().earned and the kills,
-- never by the purse less `honor`.
-- Kills and honor where the client can say (wb.honor); else at the first login with one that can,
-- and then `counted` is that later moment. The date comes with the word ("converted 1798304625",
-- unix seconds): a policy has no calendar, obs.time counts from the machine's start. `clock` is
-- that count at the same moment, played the seconds of life so far.
-- A dungeon five that becomes residents ("joined <unix seconds>", the owner, 26 Dec: Husdan's) comes the same way, with
-- two differences: all it has it earned, so it may be a parent like any other, and its last orders as a party are done
-- with (`assigned`, `ordered`: party.lua would ask to be placed at that dungeon again).
local function converted(obs, now, party)
  local s = store()
  if not now and s.converted_done or not (wb.keep and wb.kept) or type(obs) ~= "table" or not obs.time then return end
  local k = wb.kept() or {}
  local r = type(k.resident) == "table" and k.resident or {}
  local c = type(r.converted) == "table" and r.converted or nil
  if not c and not now then s.converted_done = true return end
  -- No parent yet (genes.lua): said in the life's own record, which lineage.lua writes.
  local own = lineage.record()
  if party then k.assigned, k.ordered = nil, nil end
  local joined = party or c and c.joined
  if not joined and type(own) == "table" and type(own.life) == "table" and not own.life.converted then own.life.converted = c and c.at or now end
  local had = c ~= nil
  c = c or { joined = party or nil, at = now, clock = math.floor(obs.time), played = rawget(wb, "played") and wb.played() or nil, level = obs.level, money = obs.money }
  local h = not c.kills and rawget(wb, "honor") and wb.honor()
  if type(h) == "table" and h.kills then c.kills, c.honor, c.counted = h.kills, h.honor, c.at + math.max(0, math.floor(obs.time) - (c.clock or obs.time)) end
  if had and not c.counted then s.converted_done = not rawget(wb, "honor") return end      -- nil before we are in the world: asked again
  s.converted_done = c.kills ~= nil or not rawget(wb, "honor")
  if had and not h then return end
  r.converted, k.resident = c, r
  s.later = nil
  wb.keep(k)
  wb.log(string.format("resident: converted at level %d with %d copper, %s kills and %s honor before", c.level or 0, c.money or 0, tostring(c.kills or "unknown"), tostring(c.honor or "unknown")))
end

-- Before the first walk to a town further off than TOWN: the mail that waits is fetched at the nearest inn of ours
-- nearer than that town, then errands has its turn, with lessons however far. Valdan (50) walked half an hour from
-- Stormwind to Southshore with nothing, found 2 gold in the mail there and turned back at once for a trainer in
-- Ironforge (26 Dec). True while it uses the tick; "wait" while the walk home may not begin and life has the tick.
local function before_leaving(obs, inn)
  local s = store()
  if s.home_done or s.set_out or s.arrived then return false end
  if obs.map ~= inn.map then return false end
  if obs.in_combat or obs.dead or obs.ghost then return "wait" end
  for _, unit in ipairs(obs.units) do
    if unit.targeting_me and unit.hostile and not unit.dead then return "wait" end
  end
  local working = type(memory.errands) == "table" and memory.errands.job
  if not working and s.mail_at == nil and apart(obs, inn) <= TOWN then s.set_out = true return false end
  if s.mail_at == nil then
    if not (wb.mail_check and wb.mail_waiting) then s.mail_at = false
    else
      if not s.asked_mail then s.asked_mail = obs.tick wb.mail_check() end
      if obs.tick - s.asked_mail < 8 then return true end      -- as long as post() waits for an answer
      s.mail_at = false
      if wb.mail_waiting() then
        for _, c in ipairs(wb.services(INNKEEPER, 0, 64) or {}) do      -- the nearest first
          if ours(obs, c.faction, inn_name(c.entry)) and c.entry ~= inn.entry and c.distance < apart(obs, inn) then
            s.mail_at = { entry = c.entry, map = obs.map, x = c.x, y = c.y, z = c.z, name = inn_name(c.entry) }
            wb.log(string.format("resident: mail waits: to %s first, %.0f yd", s.mail_at.name, c.distance))
            break
          end
        end
      end
    end
  end
  if s.mail_at then
    if not s.mail_there then
      local state = travel.to(obs, s.mail_at, 25)
      if state == "going" then return true end
      s.mail_there = state == "there"
      if not s.mail_there then s.mail_at = false return true end
    end
    if post(obs, s.mail_at) then return true end
    s.mail_at, s.post = false, nil           -- the next post is the home town's
  end
  if errands.step(obs, quest.keep(obs), 900) then return true end
  if type(memory.errands) == "table" and memory.errands.job then return "wait" end      -- hurt on a trip: life rests us
  if obs.tick % 4 ~= 0 then return true end                 -- errands looks for work on every fourth tick only
  s.set_out = true
  wb.log(string.format("resident: ready: to %s, %.0f yd, with %d copper", inn.name, apart(obs, inn), obs.money or 0))
  return false
end

local function steps(obs)
  (artisan.guard or fishing.guard)(obs)   -- the fishing pole is no weapon: away with it in a fight, or when the hour is over
  if memory.resting then return "resting" end
  -- What an alchemist does not sell, in the off half hour too, looked at every five seconds.
  if artisan.keeps and (obs.tick % 20 == 0 or not memory.artisan) then artisan.keeps(obs) end
  watch.tell(obs)                         -- Tells others we are on watch, even while eating or fighting.
  if class.taming(obs) then return "taming" end      -- A step or a press breaks Tame Beast's channel.
  local s = store()
  if not s.checked then                    -- Once: what this harness build lacks of what the world files call.
    s.checked = true
    local missing = {}
    for _, f in ipairs({ "home", "bind", "services", "creature", "xp", "spawns", "quest_givers", "quest_poi", "path", "sellers",
                         "item_sources", "object_spawns", "vendor_stock", "trainer_spells", "transports" }) do
      if not wb[f] then missing[#missing + 1] = f end
    end
    if #missing > 0 then wb.log("resident: this harness has no wb." .. table.concat(missing, ", wb.")) end
  end
  -- The flag is ours to raise: enemies of the other town can be fought, and fight us.
  if not s.flagged_at or obs.tick - s.flagged_at > 240 or obs.tick < s.flagged_at then
    wb.set_pvp(true)
    s.flagged_at = obs.tick
  end
  memory.shown = obs
  if not s.converted_done then converted(obs) end
  guard_hearth()
  closed.step(obs)                           -- Ground closed to us, over a restart (closed_kept.lua).
  lineage.step(obs)                          -- The life's record: counts only, changes nothing.
  pcall(rest_note.step, obs)                 -- What a rogue's rest begins and ends with: a line in the log, for a while.
  if artisan.air and artisan.air(obs) then return "air" end      -- in the water after a plant: up for air, and out of it
  -- A trade window for a potion we ordered (supply.lua, Malfurion): his before
  -- water's (combat.upkeep), which would answer any trade. False when the
  -- window is not about an order of ours.
  if enchants.hand(obs, memory.artisan) then return "enchant_trade" end
  if supply.hand(obs) then return "potion_trade" end
  if in_field(obs) then                         -- In a match: nothing of the town's here.
    days.step(obs, open_fields(obs), fit(obs))
    return "in_field"
  end
  local travelling = far_lessons.step(obs, function(o) return ALLIANCE_RACE[o.race] and "alliance" or "horde" end)
  if off_the_map(obs) then return "ride" end      -- before a town is asked for: on the water there is none
  -- Between Stormwind and Ironforge on foot, by the Deeprun tunnel (travel.lua, Muradin): the road goes through the
  -- Burning Steppes and is refused, so Barmir never got out of Stormwind and Fendan not to its riding trainer
  -- (25 Dec). The Alliance's only: its doors are in the two cities. On its map every tick is travel.tunnel's, but
  -- for a battleground's invitation, which does not wait six minutes.
  travel.tunnels = ALLIANCE_RACE[obs.race] or false
  if obs.map == TUNNEL and s.home_done then
    local brews = memory.artisan and memory.artisan.on and both_trades() and (brewing_time(obs) or brewing_time(obs, 300))
    days.step(obs, open_fields(obs), fit(obs) and not brews and not on_trip())
  end
  if travel.tunnel(obs) then return "tunnel" end
  -- A brawl on a named ground (brawl_ground.lua, Saurfang): whoever is called and free goes, and until it is over every
  -- tick is its. The reasons here are what we do not break off for it.
  if include("brawl_ground").step(obs, function()
    local r = store()
    return (travelling or on_trip() or memory.errands and memory.errands.far) and "on a trip" or (r.buying or r.selling) and "at the auction house" or
           memory.artisan and memory.artisan.on and both_trades() and brewing_time(obs) and "at an alchemist's work" or nil
  end) then return "brawl" end
  -- Ganked: a call to our own, and every one of us answers when free (rally.lua
  -- keeps the caps and the level floor). Outmatched even so: home to the inn's guards.
  rally.defends = true
  rally.refuge = refuge
  local inn = town(obs)
  if inn then inn = move_house(obs, inn) or inn end
  -- Home done before #538 loaded, so never kept: written once a process.
  local r0 = store()
  if inn and r0.home_done and not r0.home_kept then r0.home_kept = true keep_home(inn) end
  if inn and not (rally.about and rally.about.town == inn.name) then   -- For the watch's rota (watch.lua).
    local t = days.temperament(obs.guid)
    rally.about = { town = inn.name, keen = t.name == "soldier" or t.name == "duelist" }
  end
  rally.shun = inn and leaving(obs, inn) and inn or nil      -- a leave on: no call draws us back
  local answering = rally.step(obs)
  -- Our own call says run: flee before anything of the town's (an answer to
  -- another's call is dropped in rally.step). In 16:17-16:57, 17 run calls never
  -- reached life's flee: answering, settling, walking to a quest giver (Rexxar).
  local own = memory.rally and memory.rally.run
  if own and not obs.dead and not obs.ghost then
    if life.flee(obs, inn and side(inn) or { hubs = {}, home = {} }) then return "flee" end
  end
  if answering then return "answering" end
  if obs.tick % 8 == 0 then travel.beware(obs, not obs.ghost and quest.shun(obs, memory.life and memory.life.foe) or nil) end
  -- On the way to a trainer over the sea or home from it: all of it is errands' and life's. No match is joined; and off our
  -- own map life is given no town, or it would ride home to it before the lessons.
  if travelling then
    if s.home_done then days.step(obs, open_fields(obs), false) end
    life.decide(obs, inn and inn.map == obs.map and side(inn, obs) or { hubs = {}, home = {} })
    return "far lessons"
  end
  -- A leave from our town on: no binding, market, post, sickbed, homecoming or watch there
  -- (Thrall, 25 Dec). What is half done at the mailbox or the auctioneer is finished first.
  local away = inn and leaving(obs, inn) or false
  if away then off_again(obs, inn) close_theirs(obs, inn) end
  local first = inn and not away and before_leaving(obs, inn)
  if first == true then return "before leaving" end
  if inn and not away and not first and settle(obs, inn) then return "settle" end
  -- Potions by order from our artisans (supply.lua, Malfurion): looked at in
  -- town every ten seconds; it never takes the tick. Kept back: the repair and
  -- the next lesson, where errands can say.
  -- At most one new order an hour each (Thrall: 90 Alliance residents could
  -- otherwise ask one artisan faster than his stock); an open order and a no
  -- are supply.lua's own limits besides.
  local r = store()
  -- The auction house (market.lua, Malfurion): a lot at the buyout, never above
  -- eight times the vendor's price, from an auctioneer within 400 yd. Every
  -- tick while a purchase is under way, even once it has walked us from the inn.
  if inn and (r.buying or (not away and by_inn(obs, inn))) then
    local keep = put_by(obs)
    r.buying = market.buy(obs, { mana = 5, heal = 5, keep = keep, share = 0.2, gear = function(entry) return gear_gain(obs, entry) end,
      uses = function() return include("uses").list(obs, errands.uses(obs)) end }, function(o, place, within)
      local st = travel.to(o, place, within)
      if st == "planning" then return "going" end
      return (st == "there" or st == "going") and st or "stuck"
    end) or nil
    if r.buying then return "market" end
  end
  -- And what we have no use for, put up there (the owner, 26 Dec: "There is nothing on AH"): in whatever city we are, by
  -- an auctioneer within 400 yd, once in half an hour.
  -- An artisan does it in its own hours (market.stall), unless "artisan market off" was said.
  local trades_on = memory.artisan and memory.artisan.on
  if trades_on and memory.artisan.market == nil then memory.artisan.market = true end
  if obs.time and obs.tick % 40 == 0 then market.news(obs) end
  if not trades_on and not away and not on_trip() and not obs.in_combat and obs.time and (r.selling or obs.tick % 40 == 0) then
    local wares
    r.selling = market.stand(obs, { keep = put_by(obs), food = errands.provision,
      junk = function(item) wares = wares or quest.keep(obs) return errands.junk(obs, item, wares) end,
      better = function(entry) return errands.betters(obs, entry, true) ~= nil end }, function(o, place, within)
      local st = travel.to(o, place, within)
      if st == "planning" then return "going" end
      return (st == "there" or st == "going") and st or "stuck"
    end) or nil
    if r.selling then return "market" end
  end
  if inn and obs.tick % 40 == 0 and by_inn(obs, inn) and obs.time and
     not (r.ordered and obs.time >= r.ordered and obs.time - r.ordered < 3600) then
    local keep = put_by(obs)
    local before = memory.supply and memory.supply.orders and #memory.supply.orders or 0
    supply.want(obs, { heal = 5, mana = 5, keep = keep, gear = function(entry) return gear_gain(obs, entry) end })
    if (memory.supply and memory.supply.orders and #memory.supply.orders or 0) > before then r.ordered = obs.time end
  end
  -- An enchant on what we wear, from an enchanter at work near by (enchants.lua, Malfurion): it comes to us, so we
  -- stand where we ordered it, six minutes at most. One an hour.
  if inn and not away and by_inn(obs, inn) and obs.time and not obs.in_combat then
    if obs.tick % 40 == 20 then enchants.want(obs, { keep = put_by(obs), share = 0.2, meet = { map = obs.map, x = obs.x, y = obs.y, z = obs.z } }) end
    if enchants.waiting(obs) then
      if obs.moving then wb.stop() end
      return "enchanter"
    end
  end
  if inn and (not away or (r.post and r.post.pending)) and post(obs, inn) then return "post" end
  if inn and convalesce(obs, inn, away) then return "convalesce" end
  if inn and not away and not store().home_done and not first then
    quest.see(obs)                         -- What the town holds is remembered on the way (life.lua does it after).
    if homecoming(obs, inn) then return "homecoming" end
  end
  -- On watch this shift: at the inn door or on the road, answering calls first.
  -- With no town (a leave on, a trip, or an alchemist's half hour) watch.step only stands down, so another takes the
  -- post: Gorfay stood three shifts running through the whole of its half hour (25 Dec).
  local alchemist = memory.artisan and memory.artisan.on and both_trades()
  -- One who fishes (fishing.lua, "fish on") has its own hour, every other one; an alchemist only in its free half hour.
  local fishes, fishing_left = fishing.time(obs)
  if alchemist and brewing_time(obs) then fishes = false end
  local free = not away and not on_trip() and not (alchemist and brewing_time(obs)) and not fishes
  -- Dressed before the watch: life.lua's look through the bags (combat.upkeep) is not reached while on one, and a new
  -- shift may follow the last. Merdan (51) stood by the inn with a chest piece of 567 armour in the bags and one of 235
  -- on, from 15:18:31 until the watch let go, after 15:33 (27 Dec).
  if inn and store().home_done and not memory.resting and not obs.in_combat and combat.gear_up(obs) then return "dressing" end
  if inn and store().home_done and not memory.resting and watch.step(obs, free and inn or nil, rally) then return "watch" end
  -- No battleground is joined or entered in an alchemist's half hour, nor in the five minutes before it: both of
  -- them lost most of one to matches (24 Dec). A match under way is played out.
  local brews = alchemist and (brewing_time(obs) or brewing_time(obs, 300))
  if store().home_done and days.step(obs, open_fields(obs), fit(obs) and not brews and not fishes and not on_trip()) then return "days" end
  if fishes and store().home_done and not obs.in_combat and not on_trip() then
    if not fishing.busy(obs) and combat.upkeep(obs) then return "upkeep" end
    if fishing.step(obs, { left = fishing_left, keep = put_by(obs), safe = function(p) return not quest.deadly(obs, p) end }) then return "fishing" end
  end
  -- An alchemist's spare time (artisan.lua, Malfurion): picks, brews, sells,
  -- out of town too. Only once both trades are learnt (trades.lua) and the
  -- character is switched on ("artisan on"); never in a fight; only when fit
  -- (errands for full bags go to life); and one half hour in three is free,
  -- so life still has quests, lessons and repairs. Eating and drinking first:
  -- artisan.step does not rest us.
  -- Broken gear is no hindrance to picking and brewing, and they are what pays for the smith: without them Gorfay and
  -- Fenbel, with 1s 86c and 46c, stood idle from the restart on (26 Dec). artisan_work.lua goes to a smith itself
  -- once there is a silver, and does not fight in such gear.
  local working, left = brewing_time(obs)
  local able = not (obs.dead or obs.ghost or memory.bags_full)
  if not obs.in_combat and able and working and both_trades() and not on_trip() then
    if combat.upkeep(obs) then return "upkeep" end
    if artisan.step(obs, {}, left) then return "artisan" end
  end
  life.decide(obs, inn and side(inn, obs) or { hubs = {}, home = {} })
  return "life"
end

-- Called to a dungeon, or in one: out of a battleground's queue, or an invitation would hold a seat
-- that nobody takes. A match under way is played out.
local function out_of_queues(obs)
  if obs.tick % 8 ~= 0 or in_field(obs) or not (include("company").on() or chance.on()) then return end
  for _, f in ipairs(obs.battlefields or {}) do
    if f.status == "queued" or f.status == "invited" then
      wb.log("resident: out of the queue, a dungeon calls")
      wb.bg_leave(f.type)
    end
  end
end

-- In a dungeon with four more the whole tick is the party's, as in alliance.lua and horde.lua. Without this
-- each run a resident was called to was over in its first tick (29 Dec, 00:08 to 00:28: 25 of 25). True: it had the tick.
local function dungeon(obs)
  if memory.resting or in_field(obs) or not chance.on() then return false end
  local c = memory.company
  if store().runs_driven ~= true then
    store().runs_driven = true
    -- Begun before this file drove any: its five went home long ago.
    if type(c) == "table" and type(c.run) ~= "table" then
      wb.log("resident: a dungeon run that nobody drove is put away")
      chance.drop()
      return false
    end
  end
  memory.shown = obs
  lineage.step(obs)
  in_dungeon_run = true
  local ok, why = pcall(chance.tick, obs)
  in_dungeon_run = false
  if not ok then error(why, 0) end
  return true
end

-- While our own call says run, which step took each tick: a line when it changes
-- (Thrall, 23 Dec: so calls with no flee line are seen, not inferred).
function decide(obs)
  unreleased.step(obs)
  out_of_queues(obs)
  if dungeon(obs) then return end
  -- Emotes (emotes.lua, Jaina, #669): a cheer, a wave, a joke in town. It never takes the
  -- tick and presses no spell; a fault in it is said once and costs no tick either.
  local fine, why = pcall(emotes.tick, obs)
  if not fine and memory.emotes_fault ~= tostring(why) then
    memory.emotes_fault = tostring(why)
    wb.log("resident: emotes: " .. tostring(why))
  end
  -- On a flight path (travel.lua, Muradin, #730): the server carries us and nothing is
  -- pressed, no walk begun, no call answered. A fault in it is said once and costs no tick.
  local asked, up = pcall(travel.flying or function() return false end, obs)
  if not asked and memory.flying_fault ~= tostring(up) then
    memory.flying_fault = tostring(up)
    wb.log("resident: travel.flying: " .. tostring(up))
  end
  -- Nor is a call answered from the air: Gilsyn took one over Arathi, set down at Refuge
  -- Pointe and flew straight back for it, 860 copper and too late (25 Dec 04:51).
  rally.aloft = asked and up and true or false
  if asked and up then return end
  -- A look back at the camera that films us (glance.lua). A fault in it is said once and costs no tick.
  local well, looking = pcall(glance.step, obs)
  if not well and memory.glance_fault ~= tostring(looking) then
    memory.glance_fault = tostring(looking)
    wb.log("resident: glance: " .. tostring(looking))
  end
  if well and looking then return end
  local took = steps(obs)
  local r = memory.rally
  local id = r and r.run and r.call and r.call.id
  local s = store()
  if id then
    if s.run_took ~= id .. " " .. tostring(took) then
      s.run_took = id .. " " .. tostring(took)
      wb.log(string.format("resident: our run call %s: the tick went to %s", id, tostring(took)))
    end
  else
    s.run_took = nil
  end
end

function on_input(text)
  -- "trade alchemist" / "trade none": a character's trade, kept by trades.lua
  -- (Muradin, #478) in wb.kept(), so it outlasts a restart.
  local trades = include("trades")
  if trades.input and trades.input(text) then return end
  if far_lessons.input(text) then return end
  if include("outland").input(text) then return end                            -- "outland on", "outland off"
  if glance.input(text) then return end                                        -- "glance now", "glance 20", "glance off"
  if include("brawl_ground").input(text) then return end                 -- "brawl <map> <x> <y> <z> ...", "brawl off"
  if fishing.input(text) then return end                                       -- "fish on", "fish off", "fish now"
  if string.match(text, "^artisan ") and artisan.input(text) then return end   -- "artisan on", "artisan purse 1500", ...
  if text == "rest" then
    memory.resting = true
    wb.stop()
    wb.stop_attack()
  elseif text == "go" then
    memory.resting = nil
  elseif text == "wind down" then              -- Before a restart: matches under way end, no new ones.
    days.wind_down(true)
  elseif text == "battlegrounds" then
    days.wind_down(false)
  elseif string.match(text, "^skip ") then        -- "skip Warsong Gulch 60" (minutes); "skip none"
    local name, minutes = string.match(text, "^skip (.-) (%d+)$")
    local now = memory.shown and memory.shown.tick or 0
    if text == "skip none" then
      if memory.resident then memory.resident.skip = nil end
      wb.log("resident: every battleground open")
    elseif name and named_field(name) then
      memory.resident = memory.resident or {}
      memory.resident.skip = { name = name, from = now, till = now + tonumber(minutes) * 240 }
      wb.log(string.format("resident: skipping %s for %d minutes", name, tonumber(minutes)))
    else
      error("skip: no battleground " .. tostring(name) .. " (or no minutes)")
    end
  elseif text == "why" then
    life.why()
  elseif text == "forget" then
    memory.quest, memory.life = nil, nil
  elseif string.match(text, "^converted %d+$") then      -- "converted $(date +%s)". From today a resident: what it brought along is written down, once.
    if not memory.shown then error("converted: nothing seen yet, once more in a moment") end
    converted(memory.shown, tonumber(string.match(text, "%d+")))
  elseif string.match(text, "^joined %d+$") then         -- the same for one of a dungeon five
    if not memory.shown then error("joined: nothing seen yet, once more in a moment") end
    converted(memory.shown, tonumber(string.match(text, "%d+")), true)
    -- Out of the old party: in one, no training trip begins (errands.lua, trades.free). Desfay (25) left Orgrimmar
    -- with 3 gold and none of the lessons it came for (26 Dec).
    if #(memory.shown.party or {}) > 0 and wb.leave_party then wb.leave_party() end
  elseif string.match(text, "^companions %d+ %a") then   -- "companions <minutes together> <name> ...": from the party's own log
    local own, minutes = lineage.record(), tonumber(string.match(text, "%d+"))
    if not own then error("companions: no record yet, once more in a moment") end
    own.record.friends = type(own.record.friends) == "table" and own.record.friends or {}
    for name in string.gmatch(string.match(text, "^companions %d+ (.*)$"), "%a+") do
      if name ~= wb.name then own.record.friends[name] = math.max(own.record.friends[name] or 0, minutes) end
    end
    wb.log("resident: companions of before, " .. minutes .. " minutes together: " .. string.match(text, "^companions %d+ (.*)$"))
  elseif text == "days" then
    days.say(memory.shown)
  elseif text == "where" then
    local s = store()
    local map, x, y, z
    if wb.home then map, x, y, z = wb.home() end
    wb.log(string.format("resident: inn %s, bound=%s, home %s %s %s %s", s.inn and s.inn.name or "none", tostring(s.bound),
                         tostring(map), tostring(x), tostring(y), tostring(z)))
  else
    error("unknown input: " .. text)
  end
end

function on_invite(name) if chance.invite(name) then return end include("band").invited(name) end
function on_message(peer, text)
  if chance.message(peer, text) then return end
  if rally.heard(peer, text) then return end
  if watch.heard(peer, text) then return end
  if include("water").heard(peer, text) then return end
  if enchants.heard(peer, text) or supply.heard(peer, text) then return end
  include("band").heard(peer, text)
  for _, f in ipairs(fields) do if f.play.heard then f.play.heard(peer, text) end end
end

-- For a policy that holds this one as a half (raider.lua, Uther and Tirion, 24 Dec): the
-- same four, returned from include("resident"). Run as a policy, the return is ignored.
return { decide = decide, on_input = on_input, on_invite = on_invite, on_message = on_message }
