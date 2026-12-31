-- A Horde character living in the world on its own: quests, trainers, bags,
-- enemy players. The behavior is life.lua's; this file is the Horde's map.
--
--   brain = lua:examples/brains/world/horde.lua
--   wb ctl <name> brain input rest | go | why | forget

memory = memory or {}
local life = include("life")
-- Every one of us may ride, under the stall rule (life.lua), now that Dunbel
-- has ridden the Undercity-Orgrimmar zeppelin both ways and earned 3,818 xp/h
-- at the Crossroads against 1,300 in Silverpine (Thrall, 23 Dec). The
-- lines to Grom'gol have had their watched rides too (26 Dec, ride.lua).
include("ride").allow = true
include("ride").side = "horde"
local quest = include("quest")
quest.far_work = true          -- with nothing nearer to do, to work up to 4,000 yd off
local travel = include("travel")

-- Towns with quests, and the levels they are for. Every one was checked to be
-- walkable from the starting zone on its map.
local side = {
  -- One who has left a place by a ride or a leave binds at the first inn of the
  -- new place (life.lua, M.moved).
  moves_house = true,
  faction = "horde",
  home = {
    [2] = { map = 1, x = -618, y = -4251, z = 38 }, [8] = { map = 1, x = -618, y = -4251, z = 38 },
    [6] = { map = 1, x = -2917, y = -257, z = 52 }, [5] = { map = 0, x = 1676, y = 1678, z = 121 },
    [10] = { map = 530, x = 10349, y = -6357, z = 33 },
  },
  hubs = {
    { name = "Razor Hill", map = 1, x = 340, y = -4686, z = 16, from = 5, to = 12 },
    { name = "Sen'jin Village", map = 1, x = -825, y = -4920, z = 19, from = 5, to = 10 },
    { name = "Bloodhoof Village", map = 1, x = -2321, y = -378, z = -9, from = 5, to = 12 },
    { name = "Brill", map = 0, x = 2267, y = 245, z = 34, from = 5, to = 12 },
    { name = "Falconwing Square", map = 530, x = 9490, y = -6830, z = 16, from = 5, to = 12 },
    { name = "Fairbreeze Village", map = 530, x = 8730, y = -6650, z = 70, from = 7, to = 14 },
    { name = "The Crossroads", map = 1, x = -440, y = -2640, z = 96, from = 10, to = 20 },
    { name = "The Sepulcher", map = 0, x = 500, y = 1610, z = 126, from = 10, to = 20 },
    { name = "Tranquillien", map = 530, x = 7580, y = -6800, z = 87, from = 10, to = 20 },
    -- Past 15: innkeepers' places from the spawn data, each walkable from the
    -- Crossroads or the Sepulcher (Sun Rock and Freewind are not, in one route).
    { name = "Ratchet", map = 1, x = -1050, y = -3665, z = 24, from = 15, to = 22 },
    { name = "Camp Taurajo", map = 1, x = -2376, y = -1996, z = 97, from = 16, to = 25 },
    { name = "Splintertree Post", map = 1, x = 2342, y = -2567, z = 103, from = 19, to = 28 },
    -- From the Undercity by Silverpine, not over the Alterac foothills (Dunnus,
    -- 21, died twice to Syndicate of 36 on the straight way).
    { name = "Tarren Mill", map = 0, x = -6, y = -942, z = 57, from = 19, to = 30,
      -- On the road west, at the Silverpine border. The point before this one
      -- (153 1090, in Silverpine) could not be walked to from the town: the
      -- client's route to it runs over the Alterac foothills, and travel.lua
      -- refused it (Duntok, 25 Dec 01:43). Routed offline with `wb route`:
      -- town to here 1,805 yd through the Hillsbrad lowlands; here to
      -- Zapetta's tower 3,209 yd by the Silverpine road.
      -- `north_of`: for places north of x 0 only (Silverpine, Tirisfal), not
      -- for Hammerfall, Kargath or the rest to the south.
      -- `first`: 280 yd west of the town, for those coming from the south,
      -- whose route to the road point would run through Southshore (guards
      -- of 45). Routed offline: from (-863, -1483) to it 1,100 yd by (-512,
      -- -1024); it to the road point 1,509 yd through the lowlands.
      via = { map = 0, x = -512, y = 702, z = 90, north_of = 0, first = { map = 0, x = -151, y = -695, z = 67 } } },
    -- The list ended at 30: Dunnus and Dundan, 31, had no town at all (24
    -- Dec). Innkeeper Adegwa's place (9501) from the spawn data; the next
    -- zone on this map, east of Hillsbrad by Thoradin's Wall.
    { name = "Hammerfall", map = 0, x = -912, y = -3525, z = 73, from = 30, to = 40 },
    -- More places for 25 to 45 (Thrall, 24 Dec; the owner: the game has many
    -- places for any level, nobody has to live where it is held). Each an
    -- innkeeper's place of ours with a vendor and a wind rider master, from
    -- the spawn data: Abeqwa 11116, Sikewa 11106, Thulbek 5814, Shul'kar
    -- 9356, Karakul 6930. far: a long way from the rest; life.lua walks to
    -- one only within 8,000 yd, and until the client can fly (wb.taxi) the
    -- others stay listed and unreached.
    { name = "Freewind Post", map = 1, x = -5478, y = -2460, z = 89, from = 25, to = 35, far = true },
    -- `road`: the road from Stonetalon into Desolace. The straight way from the middle of the land ends on a ledge at
    -- -1177 618, over Mulgore (24 walks between midnight and 08:20 on 27 Dec; Laxhil alone seven). To the road, and from
    -- it to the village, the route is whole (offline) from Mulgore, the Crossroads, Camp Taurajo, Splintertree and
    -- Freewind Post, and from the ledge itself.
    { name = "Shadowprey Village", map = 1, x = -1593, y = 3150, z = 47, from = 30, to = 40, far = true, road = { map = 1, x = -25, y = 1762, z = 134 } },
    { name = "Grom'gol Base Camp", map = 0, x = -12434, y = 212, z = 2, from = 30, to = 40, far = true },
    -- Kargath and Stonard from the level at which the middle one of the creatures within
    -- 1,000 yd (40 and 41, published spawns) is one we would still pull (quest.lua, reach:
    -- three over us). From 35 on Dundan had Kargath for a home and was killed there four times
    -- in seventy minutes, by creatures of 43 to 47 and a player (26 Dec). The other towns fit.
    { name = "Kargath", map = 0, x = -6650, y = -2149, z = 245, from = 37, to = 45, far = true },
    { name = "Stonard", map = 0, x = -10487, y = -3259, z = 21, from = 38, to = 45, far = true },
  },
}

-- Our own characters, who share a purse by post (errands.lua): money any of
-- them earned, mailed to one too poor to mend its gear.
local azeroth = side.hubs
include("ride").stones = side.hubs     -- way points to a tower beyond one route
include("errands").family = { "Dundan", "Dunmir", "Duntok", "Dunsyn", "Dunbel", "Dungor", "Dunzin", "Dunfay", "Dunnus", "Dunhil" }

-- A dungeon with four more of ours, called together by company.lua: while a run is on
-- the character is the party's (dungeon/chance.lua), as in alliance.lua.
local chance = include("dungeon/chance")
local company = include("company")
company.marches = true                  -- to the Deadmines, for whoever dares
include("trades").mines = true          -- some of ours take up Mining (trades.lua)
include("trades").picks, include("trades").markets = true, true      -- a craft for whoever has a place free, and the auction house (workshop.lua)
function on_invite(name) if chance.invite(name) then return end include("band").invited(name) end
-- A call for help when players attack one of us, and an answer to another's
-- (rally.lua, as the residents have it: 44 calls in the hour they killed
-- ours thirteen times, two or three coming to each).
local rally = include("rally")
-- A mage's "water yes" too: unheard, each asker waited twenty seconds and went to a vendor (25 Dec).
function on_message(peer, text) if chance.message(peer, text) or include("supply").heard(peer, text) then return end if rally.heard(peer, text) or include("water").heard(peer, text) then return end include("band").heard(peer, text) include("errands").heard(peer, text) include("quest").heard(peer, text) end

local lineage, birth = include("lineage"), include("birth")
lineage.every = 10                      -- minutes between writes of a life's record: there are 1,500 of us

function decide(obs)
  include("fishing").guard(obs)         -- a pole in hand is no weapon: away with it in a fight or when the fishing is over
  lineage.step(obs)                     -- The life's record (Tirion): counts only, changes nothing.
  include("unreleased").step(obs)       -- Held dead by the server while our client says alive: a release asked for (Tirion). It takes no tick.
  memory.shown = obs                      -- for the "errands" input
  if not memory.resting and chance.on() then company.sign(obs) chance.tick(obs) return end      -- the whole tick is the dungeon party's
  -- Emotes (Jaina's emotes.lua, #669; the owner asked for them): once a tick, before
  -- any return. It never takes the tick and does nothing without wb.emote.
  include("emotes").tick(obs)
  -- A flight path carries us (travel.lua, #730): nothing to press till it sets
  -- us down; the server refuses the presses anyway.
  -- rally.lua is told each tick (#798): its offers are made between ticks, from
  -- what we last saw, which aloft is where we took off. A resident took a
  -- call on a wind rider, landed and flew straight back for it.
  local aloft = travel.flying and travel.flying(obs) and true or false
  rally.aloft = aloft
  if aloft then company.aloft(obs) return end
  if memory.resting then return end
  if birth.step(obs, lineage.record()) then return end      -- A child's first two minutes (Tirion); nobody else's.
  if travel.homing(obs) then return end               -- The hearthstone or a teleport being cast: a step breaks it.
  if include("class").taming(obs) then return end     -- A step or a press breaks Tame Beast's channel.
  if travel.beware and obs.tick % 8 == 0 then travel.beware(obs, not obs.ghost and quest.shun(obs, memory.life and memory.life.foe) or nil) end
  rally.defends = not life.sick(obs)      -- sick, we answer no call: a quarter of our strength
  -- A leave from a town on (life.lua): no call draws us back to it (#838).
  local L = memory.life and memory.life.leave
  rally.shun = nil
  if type(L) == "table" and L.from and (L.to ~= false or memory.life.ride) then   -- with nowhere to go it stays, and helps
    for _, hub in ipairs(side.hubs) do if hub.name == L.from then rally.shun = hub break end end
  end
  local answering = rally.step(obs)
  -- Our own call says run: flee first (as resident.lua).
  if memory.rally and memory.rally.run and not obs.dead and not obs.ghost and life.flee(obs, side) then return end
  if answering then return end
  side.hubs = include("outland").hubs(obs) or azeroth
  life.decide(obs, side)
end

function on_input(text)
  if text == "rest" then
    memory.resting = true
    wb.stop()
    wb.stop_attack()
  elseif text == "go" then
    memory.resting = nil
  elseif text == "ride" or text:match("^ride %d+$") then
    wb.log(life.ride_now(memory.shown, tonumber(text:match("%d+"))))
  elseif text:match("^ride %d+ %-?%d+ %-?%d+$") then     -- To the dock nearest a place: "ride 0 -12441 215" is Grom'gol, also from the Undercity.
    local map, x, y = text:match("^ride (%d+) (%S+) (%S+)$")
    wb.log(life.ride_now(memory.shown, { map = tonumber(map), x = tonumber(x), y = tonumber(y) }))
  elseif text == "hobby on" or text == "hobby off" then      -- fishing: the lesson and the pole now, then wherever it waits sick
    wb.log(life.hobby(text:match("%a+$")))
  elseif text == "town" then                -- To the nearest town of our level, as just off a ride.
    if memory.life and memory.shown then memory.life.landed, memory.life.landed_said = memory.shown.tick, nil end
  elseif company.input(text, memory.shown) then    -- "stay_out 45": no new company for 45 min (company.lua)
  elseif include("trades").input(text) then        -- "trade tailoring", "prize 63742": as residents have it
  elseif include("outland").input(text) then       -- "outland on", "outland off"
  elseif include("over_sea").input(text) then      -- "sea trips on", "sea trips off"
  elseif life.input(text) then                     -- "seen towns last on", "seen towns last off"
  elseif text == "why" then
    life.why()
  elseif text == "errands" then           -- errands.lua's account of what it wants and why
    if memory.shown then include("errands").explain(memory.shown) end
  elseif text == "forget" then            -- Start again with nothing remembered of the world.
    memory.quest, memory.life = nil, nil
  else
    error("unknown input: " .. text)
  end
end
