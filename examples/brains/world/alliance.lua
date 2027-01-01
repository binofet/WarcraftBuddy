-- An Alliance character living in the world on its own, from level 1 up. The
-- behavior is life.lua's, shared with the Horde; this file is the Alliance's map.
--
--   brain = lua:examples/brains/world/alliance.lua
--   wb ctl <name> brain input rest | go | forget

memory = memory or {}
local life = include("life")
local travel = include("travel")
travel.faction = "alliance"           -- whose enemies wb.ground_levels counts on a route
local quest = include("quest")
local class = include("class")
local emotes = include("emotes")
local chance = include("dungeon/chance")
local abroad = include("abroad")              -- the fives' journey to Ratchet, for the Wailing Caverns
abroad.allow = true

-- Where each race begins, and towns with quests for the levels they are for.
-- A town is only tried when it is on this map.
local side = {
  faction = "alliance",          -- life.lua: whose enemies wb.ground_levels counts (it defaults to the Horde)
  moves_house = true,            -- life.lua: after a ride or a leave the first inn of the new place is home
  home = {
    [1] = { map = 0, x = -8933, y = -136, z = 83 },
    [3] = { map = 0, x = -6230, y = 330, z = 383 }, [7] = { map = 0, x = -6230, y = 330, z = 383 },
    [4] = { map = 1, x = 10311, y = 832, z = 1326 }, [11] = { map = 530, x = -4085, y = -13750, z = 74 },
  },
  all_hubs = {
    { name = "Goldshire", map = 0, x = -9465, y = 65, z = 56, from = 5, to = 11 },
    { name = "Kharanos", map = 0, x = -5605, y = -480, z = 397, from = 5, to = 11 },
    { name = "Dolanaar", map = 1, x = 9823, y = 966, z = 1308, from = 5, to = 11 },
    { name = "Azure Watch", map = 530, x = -4185, y = -12510, z = 45, from = 5, to = 11 },
    -- Next, by their innkeepers (brain input inns). Auberdine is reached
    -- only by boat: hidden from those still on Teldrassil (see decide).
    { name = "Auberdine", map = 1, x = 6407, y = 516, z = 8, from = 10, to = 20, mainland = true },
    { name = "Sentinel Hill", map = 0, x = -10653, y = 1167, z = 35, from = 10, to = 20 },
    { name = "Thelsamar", map = 0, x = -5378, y = -2974, z = 323, from = 10, to = 20 },
    { name = "Blood Watch", map = 530, x = -2059, y = -11897, z = 46, from = 10, to = 20 },
    { name = "Lakeshire", map = 0, x = -9224, y = -2157, z = 64, from = 15, to = 25 },
    { name = "Darkshire", map = 0, x = -10516, y = -1161, z = 28, from = 19, to = 30 },
    { name = "Menethil Harbor", map = 0, x = -3828, y = -832, z = 10, from = 20, to = 30 },
    -- On foot from Menethil (3,100 yd, through the Thandol Span): past 30
    -- there was no place on this map within a walk. No inn there; the place
    -- is the gryphon master's, Cedrik Prose 2835, from the spawn data.
    { name = "Refuge Pointe", map = 0, x = -1240, y = -2514, z = 22, from = 30, to = 40 },
    -- More places for 30 to 45 (Thrall, 24 Dec; added by Rexxar with the
    -- Horde's in horde.lua): an innkeeper's place with a vendor and a gryphon
    -- or hippogryph master, from the spawn data: Lyshaerya 11103, Janene
    -- 6272, Skindle 6807. far: life.lua walks to one only within 8,000 yd;
    -- until the client can fly the others stay listed and unreached. Booty
    -- Bay is neutral ground, so last. mainland: not handed to those still on
    -- Teldrassil, who have no way off on foot (Muradin).
    { name = "Nijel's Point", map = 1, x = 256, y = 1254, z = 192, from = 30, to = 40, far = true, mainland = true },
    { name = "Theramore Isle", map = 1, x = -3616, y = -4471, z = 14, from = 35, to = 45, far = true, mainland = true },
    { name = "Booty Bay", map = 0, x = -14458, y = 495, z = 15, from = 35, to = 45, far = true },
  },
}

-- Our own characters, who share a purse by post (errands.lua).
-- Boats by ride.lua: for all of ours, once both of the Draenei's boats were
-- ridden and watched (25 Dec); who may ride is set in decide, by where one stands.
travel.tunnels = true                        -- Stormwind and Ironforge on foot: decide hands map 369 to travel.tunnel.
include("ride").side = "alliance"            -- ride.route takes only our side's routes and "both"
include("trades").mines = true             -- some of ours take up Mining (trades.lua)
include("trades").picks, include("trades").markets = true, true      -- a craft for whoever has a place free, and the auction house (workshop.lua)
include("errands").family = { "Elnbel", "Elndan", "Elnfay", "Elngor", "Elnhil", "Elnmir", "Elnnus", "Elnsyn", "Elntok", "Elnzin" }

-- Teldrassil has no way off on foot: from there, no mainland town.
local island_hubs = {}
for _, hub in ipairs(side.all_hubs) do
  if not hub.mainland then island_hubs[#island_hubs + 1] = hub end
end

local lineage, birth = include("lineage"), include("birth")
lineage.every = 10                            -- minutes between writes of a life's record: there are 1,500 of us

-- The fishing pole is no weapon: away with it in a fight, in a dungeon, or when the fishing is over
-- (company.lua's callers fish). Only for one who has fished: the file is not loaded for the rest.
local fished
local function weapon_back(obs)
  if fished == nil then
    local k = wb.kept and wb.kept()
    fished = type(k) == "table" and k.fishing ~= nil
  end
  if fished or type(memory.fishing) == "table" then include("fishing").guard(obs) end
end

-- On a hand-in trip (quest.lua) that ends on Teldrassil, for as long as quest.lua lets one last: an hour. A taker less
-- than a trip away is a goal only: Fonmir (25), with 6344 for Rut'theran itself, came and was shipped back every five
-- minutes (27 Dec, 05:25 to 06:25; five more with it). quest.lua drops a goal that is paid or has no way.
local function pays_here(obs)
  local q = type(memory.quest) == "table" and memory.quest or {}
  local t, g = q.trip, q.goal
  if type(g) == "table" and g.complete == true and type(g.x) == "number" and type(g.y) == "number" and travel.island(g) then
    for _, held in ipairs(obs.quests or {}) do if held.id == g.quest and held.complete and not held.failed then return true end end
  end
  -- `long`: how many ticks its own file lets the trip last.
  local function here(trip, long)
    return type(trip) == "table" and type(trip.x) == "number" and type(trip.y) == "number" and type(trip.at) == "number" and
           obs.tick >= trip.at and obs.tick - trip.at < long and travel.island(trip)
  end
  -- A class trip (class_trip.lua) likewise: six druids flew in for their teacher in Darnassus 102 times by 27 Dec,
  -- and were shipped off the second they were set down.
  local class_trip = type(memory.class_trip) == "table" and memory.class_trip.trip
  return here(t, 14400) or here(class_trip, 9600)
end

function decide(obs)
  weapon_back(obs)
  lineage.step(obs)                           -- The life's record (Tirion): counts only, changes nothing.
  include("unreleased").step(obs)       -- Held dead by the server while our client says alive: a release asked for (Tirion). It takes no tick.
  -- In a dungeon with four more (company.lua called them): the whole tick is the
  -- party's, unless an order holds us.
  if not memory.resting and chance.on() then memory.shown = obs abroad.sign(obs) chance.tick(obs) return end
  if class.taming(obs) then return end      -- Any step or press breaks the Tame Beast channel.
  emotes.tick(obs)                           -- A bit of character (#669): never takes the tick, and keeps its own limits.
  if travel.flying(obs) then return end      -- A flight path carries us: nothing to press till it sets us down.
  side.hubs = include("outland").hubs(obs) or travel.island(obs) and island_hubs or side.all_hubs
  -- Not from Teldrassil: its one way off is travel.sail's (the Moonspray), and no
  -- pier of ride.lua's can be walked to from there.
  include("ride").allow = not travel.island(obs)
  memory.shown = obs                         -- Before resting: an order given while held sees where we are.
  if memory.resting then return end
  if birth.step(obs, lineage.record()) then return end      -- A child's first two minutes (Tirion); nobody else's.
  if travel.homing(obs) then return end      -- The hearthstone or a teleport being cast, or the ride out of Moonglade: a step breaks it.
  if travel.tunnel(obs) then return end      -- Between Stormwind and Ironforge, on a map no other file knows.
  -- An ordered walk (input "to x y z"): a watched first flight. Out of a
  -- fight only; it ends there, stuck, or after ten minutes.
  local w = memory.walk
  if type(w) == "table" and not obs.in_combat and not obs.dead and not obs.ghost then
    local how = obs.tick >= w.at and obs.tick - w.at < 2400 and w.map == obs.map and travel.to(obs, w, 10) or "over"
    if how == "going" then return end
    wb.log(string.format("ordered walk to %.0f %.0f: %s", w.x, w.y, tostring(how)))
    memory.walk = nil
  end
  if obs.tick % 8 == 0 then travel.beware(obs, not obs.ghost and quest.shun(obs, memory.life and memory.life.foe) or nil) end
  -- Teldrassil's own quests end about level 11; past that, Darkshore.
  -- One who has come back to buy its mount in Darnassus stays till that is done; one with a finished quest to
  -- hand in here likewise: Nenmir (33) flew to Rut'theran for one in Darnassus 49 times in four hours, and
  -- took the Moonspray back each time (27 Dec; Rexxar).
  if (travel.island(obs) and obs.level >= 12 and not include("mount").bound(obs) and not pays_here(obs)) or (memory.travel and memory.travel.sail) or (wb.riding and wb.riding()) then
    local crossing = memory.travel and memory.travel.sail
    if travel.sail(obs) then return end
    -- Set down on the mainland: Teldrassil is a place left (life.moved), and
    -- Auberdine's inn is home. A crossing given up on the island is not one.
    -- Nor is that of one of 20 and over, who had been back for its mount.
    if crossing and not memory.travel.sail and not travel.island(obs) and obs.level < 20 then
      life.side = side           -- life.decide sets it, and has not run since a reload at sea.
      life.moved(obs, "Teldrassil")
    end
  end
  side.hubs = abroad.step(obs, side.hubs) or side.hubs
  life.decide(obs, side)
  if obs.tick % 240 == 0 and wb.xp then
    local have, need = wb.xp()
    wb.log(string.format("xp level=%d have=%d need=%d", obs.level, have or 0, need or 0))
  end
end

function on_input(text)
  if text == "errands" then
    if memory.shown then include("errands").explain(memory.shown) end
  elseif text == "purse" then
    -- What the family purse knows: mailboxes, debts, whether we ask or wait.
    local p = memory.errands and memory.errands.post or {}
    local boxes, owed = 0, {}
    for _ in pairs(p.boxes or {}) do boxes = boxes + 1 end
    for name, d in pairs(p.owed or {}) do owed[#owed + 1] = name .. "=" .. d.copper end
    wb.log(string.format("purse: %d mailboxes, owed {%s}, asking %s, expect %s, gave %s, tick %s",
      boxes, table.concat(owed, " "), tostring(p.asking), tostring(p.expect), tostring(p.gave),
      tostring(memory.shown and memory.shown.tick)))
    for _, b in pairs(p.boxes or {}) do wb.log(string.format("purse: mailbox %d %.0f %.0f", b.map, b.x, b.y)) end
  elseif text == "rest" then
    memory.resting = true
    wb.stop()
    wb.stop_attack()
  elseif text == "go" then
    memory.resting = nil
  elseif text == "forget" then
    memory.quest, memory.life = nil, nil
  elseif include("company").input(text, memory.shown) then   -- "stay_out 45": no new company for 45 min (company.lua)
  elseif include("outland").input(text) then       -- "outland on", "outland off"
  elseif include("over_sea").input(text) then      -- "sea trips on", "sea trips off": as in horde.lua
  elseif life.input(text) then                     -- "seen towns last on", "seen towns last off": likewise
  elseif include("trades").input(text) then        -- "trade jewelcrafting": as residents have it
  elseif text == "why" then               -- What it makes of each creature in view.
    local kinds = quest.prey(memory.shown)
    for _, u in ipairs(memory.shown.units) do
      wb.log(string.format("why %s %d lvl %d %.0fyd wanted=%s fair=%s npc=%d flags=%d dyn=%d", u.name or "?", u.entry, u.level,
        u.distance, tostring(kinds[u.entry]), tostring(quest.fair(memory.shown, u)), u.npc_flags, u.unit_flags, u.dynamic_flags))
    end
  elseif text == "inns" then               -- Every friendly innkeeper on this map: where the towns are.
    for _, n in ipairs(wb.services(0x10000, 0, 60) or {}) do
      wb.log(string.format("inn %s %d at %d %.0f %.0f %.0f, %.0f yd", wb.creature_name(n.entry) or "?", n.entry,
                           memory.shown.map, n.x, n.y, n.z, n.distance))
    end
  elseif string.find(text, "^route ") then  -- "route x y z cx cy": how near the way there passes to cx cy.
    local n = {}
    for v in string.gmatch(text, "-?[%d.]+") do n[#n + 1] = tonumber(v) end
    local r, why = wb.path(n[1], n[2], n[3])
    local near = math.huge
    for _, p in ipairs(r and r.points or {}) do near = math.min(near, math.sqrt((p[1] - n[4]) ^ 2 + (p[2] - n[5]) ^ 2)) end
    -- The last point says where the way really ends: on a pier's deck, or down in the water.
    local last = r and r.points[#r.points]
    wb.log(r and string.format("route %.0f yd, %d points, partial=%s, nearest point %.0f yd, ends at %.1f %.1f %.1f", r.length, #r.points,
                               tostring(r.partial), near, last and last[1] or 0, last and last[2] or 0, last and last[3] or 0)
           or "route: " .. tostring(why))
  elseif text == "ride" or text:match("^ride %d+$") then   -- A ride now (ride.lua), to that map: a watched first ride.
    wb.log(include("life").ride_now(memory.shown, tonumber(text:match("%d+"))))
  elseif string.find(text, "^off ") then    -- "off x y z": step off a transport there (a watched ride's far pier).
    local n = {}
    for v in string.gmatch(text, "-?[%d.]+") do n[#n + 1] = tonumber(v) end
    local ok, why = wb.alight(n[1], n[2], n[3])
    wb.log(ok and string.format("off the transport at %.1f %.1f %.1f", n[1], n[2], n[3]) or ("cannot step off: " .. tostring(why)))
  elseif text == "air" then                -- The flight nodes we know (travel.lua), nearest first.
    local known, rows = memory.travel and memory.travel.air and memory.travel.air.known or {}, {}
    for id, n in pairs(known) do
      rows[#rows + 1] = { id = id, n = n, d = n.map == memory.shown.map and math.sqrt((n.x - memory.shown.x) ^ 2 + (n.y - memory.shown.y) ^ 2) or math.huge }
    end
    table.sort(rows, function(a, b) return a.d < b.d end)
    wb.log(string.format("air: %d nodes known", #rows))
    for _, r in ipairs(rows) do
      wb.log(string.format("air: %d %s map %d at %.0f %.0f %.0f, %.0f yd", r.id, tostring(r.n.name), r.n.map, r.n.x, r.n.y, r.n.z, r.d))
    end
  elseif string.find(text, "^to ") then     -- "to x y z": walk there now by travel.to, which flies when it can.
    local n = {}
    for v in string.gmatch(text, "-?[%d.]+") do n[#n + 1] = tonumber(v) end
    if not (n[1] and n[2] and n[3] and memory.shown) then error("to x y z") end
    memory.walk = { map = memory.shown.map, x = n[1], y = n[2], z = n[3], at = memory.shown.tick }
    wb.log(string.format("ordered walk to %.0f %.0f %.0f", n[1], n[2], n[3]))
  else
    error("unknown input: " .. text)
  end
end

-- Who groups with whom is band.lua's.
function on_invite(name) if chance.invite(name) then return end include("band").invited(name) end
-- A mage's "water yes" first: unheard, each asker waited twenty seconds and went to a vendor (25 Dec, 45 of 45).
function on_message(peer, text) if chance.message(peer, text) or include("supply").heard(peer, text) then return end if include("water").heard(peer, text) then return end include("band").heard(peer, text) include("errands").heard(peer, text) end
