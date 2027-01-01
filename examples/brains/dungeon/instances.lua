-- Data, not behavior: where each instance is and what stands in it, in level
-- order, and who plays in which party. Positions are spawn points and area
-- triggers from the game's own tables.
--
--   outside  the map the entrance is on; `door` is inside its portal,
--            `meet` a few steps short of it
--   exit     a point inside the portal on the way out
--   stops    where to go, in order. `boss` is the creature whose death (or
--            absence) finishes the stop.
--   levels   whom it suits; with them the residents' board has a row for it by
--            itself (world/dungeon_rows.lua). `quests`: whoever holds one of them
--            is asked first. `untried` (in `outside`): only for a party told to. `team = "raid"`: the raid team's alone, no row
local M = {}

M.instances = {
  rfc = {
    name = "Ragefire Chasm", map = 389, land = "horde",   -- its door is in Orgrimmar
    outside = { map = 1, door = { x = 1818, y = -4427, z = -18 }, meet = { x = 1813.5, y = -4418.6, z = -18.6 } },
    -- The Alliance's way (crossing.lua; the owner, 2026-12-26: both sides do
    -- both). From Ratchet on foot, 3,343 yards by the client's map. Published
    -- spawns that would notice a level 29 on it: two up to yard 2,298 (of 8 and
    -- 11), then from yard 2,373, before Orgrimmar's gate, guards of 75 all the
    -- way to the door. Undressed at yard 2,298, dressed inside. NOT WALKED YET.
    across = { alliance = { bare = { x = 1130.7, y = -4352.0, z = 25.6 }, hearth_out = { above = -1000 } } },
    exit = { x = 2.6, y = 0, z = -16 },
    stops = {
      { boss = 11517, name = "Oggleflint", x = -147.5, y = 38.7, z = -38.8 },
      { boss = 11520, name = "Taragaman the Hungerer", x = -244.7, y = 150.1, z = -18.7 },
      { boss = 11518, name = "Jergosh the Invoker", x = -376.8, y = 209.2, z = -21.8 },
      { boss = 11519, name = "Bazzalan", x = -384.9, y = 146.0, z = 7.8 },
    },
  },
}

-- The Wailing Caverns a second time, for what the first visit leaves: the
-- Disciple of Naralex by the entrance walks to Naralex once the four
-- fanglords are dead (Anacondra, Cobrahn, Pythas, Serpentis), the cavern's
-- beasts come for him on the way, and Mutanus the Devourer rises at its
-- end (Thrall, 2026-12-25: mastery wants the walk and Mutanus; after the
-- first visit ends by the hearthstone, the walk back in). No levels: it is
-- never chosen by level: the leader goes on to it by itself after a run
-- of "wc" in which the four died, the party kept formed (a party formed
-- again gets a new copy), and comes back to "wc" after it. His way and
-- Naralex's place from the server's waypoints; the word chosen is his
-- first plain one. Not yet walked by one of ours.
M.instances.wcd = {
  name = "Wailing Caverns: the Disciple's walk", map = 43,
  keep_copy = true,   -- the second visit: no reset before it
  after = "wc", needs = { 3671, 3669, 3670, 3674 },   -- the row before it, and who must have died in that run
  outside = { map = 1, door = { x = -753.6, y = -2212.8, z = 16.5 }, meet = { x = -740.1, y = -2214.2, z = 16.1 } },
  exit = { x = -172.2, y = 139.0, z = -72 },
  hearth_out = { inn = { horde = { map = 1, x = -407.1, y = -2645.2, z = 96.3 }, alliance = { map = 1, x = -1050.0, y = -3664.8, z = 24.0 } } },
  stops = {
    { talk = 3678, follow = true, till = 3654, name = "the Disciple of Naralex's walk", x = -120.9, y = 132.8, z = -79.3 },
    { boss = 3654, name = "Mutanus the Devourer", x = 114.6, y = 235.9, z = -96.0 },
  },
}

M.instances.wc = {
  levels = { 17, 24 },   -- the levels it suits: a fallback when the assigned one cannot be reached
  name = "Wailing Caverns", map = 43,
  outside = { map = 1, door = { x = -753.6, y = -2212.8, z = 16.5 }, meet = { x = -740.1, y = -2214.2, z = 16.1 } },
  exit = { x = -172.2, y = 139.0, z = -72 },
  -- From the upper level (Serpentis, Verdan: above z -60) there is no way on
  -- foot to the exit, and no clear drop was found (2026-12-25: twelve
  -- landings tried against the instance's model). Thrall's ruling: out by
  -- the hearthstone, then the walk back in. Below that height, the exit.
  -- The inn each side binds at before a run, so that the stone lands the
  -- five together and near (2026-12-25: a five hearthed out to the Sepulcher,
  -- Ratchet and Tarren Mill). The Crossroads' innkeeper (3934) for the Horde,
  -- 540 yards from the door; Ratchet's (6791) for the Alliance, 1,480.
  hearth_out = { above = -60, inn = { horde = { map = 1, x = -407.1, y = -2645.2, z = 96.3 }, alliance = { map = 1, x = -1050.0, y = -3664.8, z = 24.0 } } },
  stops = {
    { boss = 3671, name = "Lady Anacondra", x = 15.3, y = 297.2, z = -87.7 },
    -- `round`: he swims up and down between -64 319 and -56 94, 526 yards
    -- there and back (published waypoints of spawn 27368), and is waited for.
    { boss = 3653, name = "Kresh", x = -64.4, y = 319.1, z = -106.7, round = true },
    { boss = 3669, name = "Lord Cobrahn", x = -151.1, y = 414.4, z = -72.6 },
    { boss = 3670, name = "Lord Pythas", x = 36.8, y = -241.1, z = -79.5 },
    { boss = 3674, name = "Skum", x = -285.6, y = -313.0, z = -69.2 },
    -- Lord Serpentis and Verdan the Everliving stand on a level reached by a
    -- hop the walking map has no link for (issue 13): wb.jump, from where
    -- the map a party can walk ends, down to the west end of that level's
    -- island of mesh, a yard and a half inside its edge: 6.5 yards across
    -- and 5.9 down (Thrall, from the mesh, 2026-12-24; not yet jumped by one
    -- of ours). From the landing the map has a whole way to both. No way
    -- back up by this hop. Still out: the Disciple of Naralex's walk and
    -- Mutanus the Devourer, and a way from that level to the exit.
    { name = "the jump to the upper level", x = -293.1, y = 0.3, z = -57.9, jump = { x = -288.3, y = 4.7, z = -63.8 } },
    { boss = 3673, name = "Lord Serpentis", x = -120.2, y = -24.6, z = -28.6 },
    { boss = 5775, name = "Verdan the Everliving", x = -81.9, y = 32.3, z = -31.0 },
  },
}

-- `land`: the side whose ground the door stands on. The other side gets in
-- too (the owner, 2026-12-26: both do both); it only has no town there, so it
-- shops before the way, goes home by the hearthstone, and shops there.
M.instances.dm = {
  land = "alliance",   -- Westfall
  levels = { 17, 26 },   -- the levels it suits: a fallback when the assigned one cannot be reached
  name = "The Deadmines", map = 36,
  outside = { map = 0, door = { x = -11208.5, y = 1685.3, z = 25.8 }, meet = { x = -11208.3, y = 1672.5, z = 24.7 } },
  -- The Horde's way (crossing.lua; the owner, 2026-12-26: both sides do both).
  -- From Grom'gol on foot, 3,430 yards by the client's map. Published spawns that
  -- would notice a level 24 on it: from yard 326 (a raptor, 35-36) to yard
  -- 1,279 (a basilisk, 31-32), nine; beyond it one of 20 and one of 18, and no
  -- guard. Undressed at yard 299, dressed at 1,351. NOT WALKED YET.
  across = { horde = { by = { x = -12441.3, y = 215.0, z = 31.3 }, bare = { x = -12213.8, y = 190.2, z = 6.2 }, dress = { x = -11196.0, y = 258.4, z = 31.4 },
                       hearth_out = { above = -1000 } } },
  exit = { x = -14.4, y = -393.4, z = 62.5 },
  stops = {
    { boss = 644, name = "Rhahk'Zor", x = -192.9, y = -448.2, z = 54.4 },
    { boss = 642, name = "Sneed's Shredder", x = -289.5, y = -513.0, z = 49.7 },
    { boss = 1763, name = "Gilnid", x = -177.4, y = -574.5, z = 19.3 },
    { name = "the gunpowder", take = 5397, from = 17155, x = -106.4, y = -617.3, z = 13.8 },
    { name = "the cannon", use = 5397, on = 16398, opens = 16397, x = -107.6, y = -659.7, z = 7.2 },
    { boss = 646, name = "Mr. Smite", x = -22.8, y = -797.3, z = 20.4 },
    { boss = 645, name = "Cookie", x = -67.6, y = -853.7, z = 17.1 },   -- the ship's cook
    { boss = 647, name = "Captain Greenskin", x = -59.6, y = -820.1, z = 41.6 },
    { boss = 639, name = "Edwin VanCleef", x = -87.4, y = -819.9, z = 39.3 },
  },
}

-- Bosses from creature.sql and creature_template.sql (unique elites of map
-- 230), in the order of the usual way round: the Ring of Law, the Detention
-- Block, the Black Forge, then Shadowforge City and the Imperial Seat. The
-- door is area trigger 1466 as walked through on 2026-12-22.
-- Razorfen Kraul (about 24-34), for the Horde party once Wailing Caverns
-- was below it (level 26, 2026-12-23). Door, exit and the arrival points from
-- areatrigger_teleport 244/242 and AreaTrigger.dbc; bosses from their spawns.
-- Plain kills, no scripts. The order follows the usual way round and is
-- unchecked until a run has walked it. Rares left out: Earthcaller Halmgar and
-- Blind Hunter. (Roogug is none: he stands there every day, and was missing
-- here until 2026-12-26.)
M.instances.rfk = {
  levels = { 29, 38 },   -- the levels it suits: a fallback when the assigned one cannot be reached
  name = "Razorfen Kraul", map = 47,
  -- The door checked against the client's trigger data (Thrall, 2026-12-24
  -- 23:2x): trigger 244, map 1, a sphere of 8 yards at this spot. Not yet
  -- walked by one of ours; the stops inside are still as written.
  outside = { map = 1, door = { x = -4456.7, y = -1656.0, z = 86.1 }, meet = { x = -4464.9, y = -1666.2, z = 81.9 } },
  exit = { x = 1936.4, y = 1534.5, z = 86.9 },
  stops = {
    { boss = 4424, name = "Aggem Thorncurse", x = 2082.3, y = 1463.5, z = 73.2 },
    { boss = 4428, name = "Death Speaker Jargba", x = 2146.4, y = 1411.2, z = 74.0 },
    { boss = 6168, name = "Roogug", x = 2143.0, y = 1581.6, z = 80.4 },
    { boss = 4420, name = "Overlord Ramtusk", x = 2203.1, y = 1640.1, z = 85.9 },
    { boss = 4422, name = "Agathelos the Raging", x = 1994.4, y = 1976.4, z = 63.3 },
    { boss = 4421, name = "Charlga Razorflank", x = 2190.4, y = 1864.3, z = 79.1 },
  },
}

-- Razorfen Downs, both sides (Thrall, 2026-12-25: the next rows before the
-- parties reach them). Door and way out are area triggers 442 and 444, each
-- place inside its sphere; bosses and gong from the published world data, every
-- leg asked of the walking map beforehand. The gong is rung three times: ten
-- Tomb Fiends, four Tomb Reavers, then Tuten'kash, who walks to below it; it
-- cannot be clicked again until each wave is dead (lever.lua, `brings`).
-- What stands inside is 34 to 37, every boss 37. From 35, so that at 36 the
-- Cathedral and Uldaman come before it (next.lua). Left out: Ragglesnout, who
-- is rare, and Belnistrasz's quest. Not walked by a party yet.
M.instances.rfd = {
  levels = { 37, 44 },   -- its elites are 34 to 36, its bosses 37
  name = "Razorfen Downs", map = 129,
  outside = { map = 1, door = { x = -4661.6, y = -2531.3, z = 83.1 }, meet = { x = -4650.0, y = -2515.0, z = 82.1 }, unchecked = true },
  exit = { x = 2593.5, y = 1117.0, z = 52.5 },
  stops = {
    { name = "the gong of Tuten'kash", click = 148917, brings = 7355, x = 2550.0, y = 860.0, z = 51.4 },
    { boss = 7355, name = "Tuten'kash", x = 2515.7, y = 854.8, z = 47.7 },
    { boss = 7357, name = "Mordresh Fire Eye", x = 2466.6, y = 671.4, z = 63.5 },
    { boss = 8567, name = "Glutton", x = 2468.7, y = 1006.8, z = 23.8 },
    { boss = 7358, name = "Amnennar the Coldbringer", x = 2403.4, y = 960.9, z = 55.1 },
  },
}

-- Maraudon, both sides, by the orange side (area trigger 3133; out by 3131):
-- one round of eight bosses, about 8,100 yards by the walking map, which goes
-- down into Zaetar's Grave from here without the Scepter of Celebras. Rotgrip
-- lives in the water there. What stands inside is 42 to 46, the bosses 44 to
-- 48. Left out: Meshlok, who is rare. Not walked by a party yet.
M.instances.mara = {
  levels = { 45, 54 },   -- at 56 its lower bosses, of 44, give nothing any more
  quests = { 7028, 7029, 7041, 7044, 7064, 7065, 7067, 7068, 7070 },
  name = "Maraudon", map = 349,
  outside = { map = 1, door = { x = -1482.0, y = 2617.6, z = 75.7 }, meet = { x = -1461.0, y = 2614.0, z = 76.5 }, unchecked = true },
  -- Of ours of 45 to 54 seventy stood in the Eastern Kingdoms and nine on Kalimdor (28 Dec, 23:10): over by the ship
  -- (crossing.lua), then on foot by the places of `road` (road.lua), as from so far the planner sees no whole way.
  -- Each leg is whole by the client's map, 11,600 yards for the Horde, about 13,000 for the Alliance. The Horde go by
  -- Sun Rock Retreat, the Alliance keep 140 yards from its guards (published spawns). NOT WALKED YET.
  across = {
    horde = { by = { x = 1331, y = -4649, z = 54 }, road = { map = 1, x = 1331, y = -4649, z = 54, by = { { x = 966, y = 924, z = 105 } } } },
    alliance = { by = { x = 6420.4, y = 822.8, z = 6.2 }, road = { map = 1, x = 6420.4, y = 822.8, z = 6.2,
                 by = { { x = 2720, y = -400, z = 108 }, { x = 1403, y = 1410, z = 125 }, { x = 484, y = 1708, z = 25 } } } },
  },
  -- With it dead its Shardlings are gone too: four kills of four, 29 December 2026 (residents' fives, at 10:53:25,
  -- 11:51:59, 13:44:11 and 14:41:19): the fight was over within a second, up to seven of them in it.
  last_blow = { [12203] = "all" },
  exit = { x = 1007.0, y = -460.0, z = -43.3 },
  stops = {
    -- It makes a larva about every forty seconds (Ragdan's five, 29 December 2026), and by the players'
    -- comments on Wowhead (creature 13533) a click or a few on it ends that. Where it stands: the published
    -- spawns. On the way: 505 yards from the door, 294 on to Noxxion, both whole by the offline map.
    { name = "the Larva Spewer", click = 178559, stills = true, x = 937.8, y = -378.8, z = -50.3 },
    { boss = 13282, name = "Noxxion", x = 1130.4, y = -191.3, z = -80.0 },
    { boss = 12258, name = "Razorlash", x = 978.9, y = -10.2, z = -62.5 },
    { boss = 12236, name = "Lord Vyletongue", x = 748.9, y = -219.6, z = -47.7 },
    { boss = 12225, name = "Celebras the Cursed", x = 726.1, y = 78.0, z = -86.6 },
    { boss = 12203, name = "Landslide", x = 356.7, y = -185.5, z = -59.8 },
    { boss = 13601, name = "Tinkerer Gizlock", x = 134.9, y = -313.7, z = -173.6 },
    { boss = 13596, name = "Rotgrip", x = 42.1, y = -66.0, z = -196.4 },
    { boss = 12201, name = "Princess Theradras", x = 27.9, y = 83.2, z = -124.5 },
  },
}

-- Where the Alliance binds for the Monastery's four wings: Southshore, by
-- Innkeeper Anderson (creature 2352), the smith 40 yards off. No smith within
-- walking distance of the Monastery serves them, so they shop by the stone; from
-- Northshire that left 11,800 yards to come back (dga 2026-12-25 13:55).
-- `by`: the way back (road.lua). Asked of the offline map, each leg whole:
-- 1247, 1284, 1049, 1094 and 1923 yards, 6,600 in all; by the published
-- spawns the median level on it is 7 to 22, and no Horde town within 110
-- yards. (Straight: 4,290 yards, over Alterac's ogres of level 35 to 37 and
-- the Syndicate's of 39 and 40.)
local SOUTHSHORE = { map = 0, x = -857.1, y = -570.8, z = 11.2, by = {
  { x = -543.0, y = 613.0, z = 85.0 },     -- the road west, Hillsbrad into Silverpine
  { x = 497.6, y = 1257.7, z = 83.9 },     -- Silverpine, east of the Sepulcher
  { x = 1413.5, y = 887.7, z = 48.6 },     -- its north
  { x = 2301.8, y = 894.5, z = 53.7 },     -- Tirisfal, west of the Undercity
} }

-- The Scarlet Monastery's Graveyard, the first of four wings that share map
-- 189: each wing gets a row of its own, with its own door, way out and stops
-- (the owner's notes: the wings are not one instance). Bosses from the
-- reference spawn table; the three rares stand only on some days, and a stop
-- whose boss is not there is done (`rare = true`: the statistics page does
-- not ask for that boss in a full clear). Inside, every stop is a whole route from
-- where the portal sets us down (the offline map, 2026-12-25).
-- The two triggers are from the client's AreaTrigger.dbc and the public
-- teleport table (Thrall, 2026-12-25 01:22). In: trigger 45, a sphere of 8
-- yards at the door, setting down at 1688.99 1053.48 18.68. Out: trigger 602,
-- a sphere of 8 yards at 1687.6 1040.1 21.0 (the floor there is 18.8),
-- setting down outside at 2913.92 -802.40 160.33, which is the meeting place.
-- The other wings, for their rows when a party is due there:
--   Library   in 614 at 2859.7 -824.9 162.1 (8) -> 255.35 -209.09 18.68; out 608 at 253.6 -196.8 21.0 -> 2870.9 -820.16 160.33
--   Armory    in 612 at 2878.0 -839.3 163.0 (6) -> 1610.83 -323.43 18.67; out 606 at 1608.7 -309.0 20.8 -> 2884.45 -822.01 160.33
--   Cathedral in 610 at 2925.2 -820.5 161.6 (8) -> 855.68 1321.5 18.67; out 604 at 853.7 1308.1 19.7 -> 2906.14 -813.77 160.33
M.instances.smgy = {
  levels = { 26, 36 },
  name = "Scarlet Monastery: Graveyard", map = 189,
  outside = { map = 0, door = { x = 2924.4, y = -798.4, z = 160.3 }, meet = { x = 2913.9, y = -802.4, z = 160.3 } },
  exit = { x = 1687.6, y = 1040.1, z = 18.8 },
  hearth_out = { inn = { alliance = SOUTHSHORE } },
  stops = {
    { boss = 3983, name = "Interrogator Vishas", x = 1786.6, y = 1124.4, z = 7.6 },
    { boss = 6489, name = "Ironspine", rare = true, x = 1749.6, y = 1247.4, z = 18.2 },
    { boss = 6488, name = "Fallen Champion", rare = true, x = 1761.3, y = 1352.5, z = 21.3 },
    { boss = 6490, name = "Azshir the Sleepless", rare = true, x = 1851.0, y = 1392.8, z = 20.5 },
    { boss = 4543, name = "Bloodmage Thalnos", x = 1820.3, y = 1416.7, z = -7.9 },
  },
}

-- The Scarlet Monastery's Library, the second wing (the Graveyard clean on
-- 2026-12-25). Its own door, way out and stops on the shared map 189. In:
-- trigger 614, a sphere of 8 yards, setting down at 255.35 -209.09 18.68.
-- Out: trigger 608 at 253.6 -196.8 21.0 (the floor there is 18.8), setting
-- down outside at 2870.9 -820.16 160.33, the meeting place. Bosses from the
-- reference spawn table. The offline map: set-down to Loksey 178 yards, on
-- to Doan 373, back to the way out 469, each whole.
M.instances.smlib = {
  levels = { 29, 39 },
  name = "Scarlet Monastery: Library", map = 189,
  outside = { map = 0, door = { x = 2859.7, y = -824.9, z = 160.3 }, meet = { x = 2870.9, y = -820.2, z = 160.3 } },
  exit = { x = 253.6, y = -196.8, z = 18.8 },
  -- The Horde by the zeppelin from Orgrimmar to its own land (ride.lua's tower in
  -- Tirisfal); from there the offline map has the whole way to this door, 1,635
  -- yards. NOT WALKED YET.
  across = { horde = { by = { x = 2066.8, y = 290.2, z = 97.0 } } },
  hearth_out = { inn = { alliance = SOUTHSHORE } },
  -- Doan's Arcane Explosion, ten yards by the spell's own data: 35 hits for 5,554 in one
  -- fight, a healer of 842 health dead of it (dg4a-smlib-pk1, 2026-12-27 03:20:20).
  keep_off = { [6487] = 10 },
  stops = {
    { boss = 3974, name = "Houndmaster Loksey", x = 119.9, y = -260.9, z = 18.6 },
    { boss = 6487, name = "Arcanist Doan", x = 148.3, y = -428.7, z = 18.5 },
    -- Doan's Strongbox (object 103821) appears in his room when he falls and
    -- holds the Scarlet Key (item 7146), which the door to the Armory and
    -- the Cathedral wants. The first clean run walked out past it
    -- (2026-12-25 03:26: nobody carried the key). Taken by the leader; with
    -- the key already in the bags the stop is done at once.
    { name = "the Scarlet Key", take = 7146, from = 103821, x = 148.3, y = -428.7, z = 18.5 },
  },
}

-- The Armory: in by area trigger 612 (2878.0 -839.3, six yards) to 1610.8
-- -323.4 18.7; out by trigger 606 at 1608.7 -309.0 20.8. Its door in the
-- Monastery's hall is locked and wants the Scarlet Key (the Library's last
-- stop) or a rogue's 175: without either the party says so and does not go
-- in. Herod stands at the end; the map has a whole way to him, 534 yards.
-- Not yet run by one of ours.
M.instances.smarm = {
  levels = { 32, 42 },
  name = "Scarlet Monastery: Armory", map = 189,
  outside = { map = 0, door = { x = 2878.0, y = -839.3, z = 160.3 }, meet = { x = 2885.0, y = -822.0, z = 160.3 }, key_from = "smlib" },
  exit = { x = 1608.7, y = -309.0, z = 20.8 },
  hearth_out = { inn = { alliance = SOUTHSHORE } },
  stops = {
    { boss = 3975, name = "Herod", x = 1965.1, y = -431.6, z = 6.3 },
  },
}

-- The Cathedral, the Monastery's last wing (the Armory clean on 2026-12-25
-- 09:45). In: area trigger 610 at 2925.2 -820.5 (eight yards), setting down
-- at 855.7 1321.5 18.7; out by trigger 604 at 853.7 1308.1 19.7, setting
-- down outside at 2906.1 -813.8 160.3. Its door in the Monastery's hall is
-- locked like the Armory's and wants the Scarlet Key or a rogue's skill.
-- Bosses from the published spawn table, all three level 40:
--   High Inquisitor Fairbanks stands in a side room behind a Secret Door
--     (97700) that a Torch on the wall beside it (97701) opens.
--   Scarlet Commander Mograine in the chapel: on his pull every Scarlet of
--     the chapel within 80 yards of him still alive comes too (the
--     instance's own rule), so the chapel is cleared on the way to him. He
--     falls to one health and lies as dead; High Inquisitor Whitemane comes
--     out of her door, and at half her health sleeps the party and raises
--     him: both are fought again and both must die.
-- The map has a whole way from the set-down to Mograine, 372 yards, and to
-- Fairbanks's room, 403.
-- On 2026-12-26 05:12:48 the tank walked straight to Mograine with both side
-- aisles standing (sixteen of the forty-two): opened on, eight came at once,
-- all five dead. So the aisles are stops of their own, and he is not pulled
-- while any of the six kinds he calls stands (clear_first; not Whitemane nor
-- Fairbanks, who do not come and are within the 80 yards too). From aisle to
-- aisle by the nave: the straight way passes 9 to 14 yards from him.
M.instances.smcath = {
  levels = { 36, 44 },
  name = "Scarlet Monastery: Cathedral", map = 189,
  outside = { map = 0, door = { x = 2925.2, y = -820.5, z = 160.3 }, meet = { x = 2906.1, y = -813.8, z = 160.3 }, key_from = "smlib" },
  exit = { x = 853.7, y = 1308.1, z = 18.7 },
  hearth_out = { inn = { alliance = SOUTHSHORE } },
  clear_first = { [3976] = { yards = 80, calls = { [4540] = true, [4303] = true, [4302] = true, [4301] = true, [4300] = true, [4299] = true } } },
  stops = {
    { name = "the north aisle", x = 1140.0, y = 1446.0, z = 30.6, visit = true },
    { name = "the north aisle's end", x = 1160.0, y = 1446.0, z = 30.6, visit = true },
    { name = "the nave", x = 1110.0, y = 1399.0, z = 30.6, visit = true },
    { name = "the south aisle", x = 1140.0, y = 1352.0, z = 30.6, visit = true },
    { boss = 4542, name = "High Inquisitor Fairbanks", x = 1158.9, y = 1354.3, z = 30.4 },
    { name = "the nave again", x = 1110.0, y = 1399.0, z = 30.6, visit = true },
    { boss = 3976, name = "Scarlet Commander Mograine", x = 1153.9, y = 1398.4, z = 32.6 },
    { boss = 3977, name = "High Inquisitor Whitemane", x = 1202.1, y = 1399.1, z = 29.1 },
  },
}

-- Uldaman, for both sides after the Cathedral (Thrall, 2026-12-25: the next
-- rows before the parties reach them). By the front door in the Badlands, the
-- side toward Loch Modan: door and way out are area triggers 286 and 288, each
-- place inside its ten yards and on ground our walking map reaches; bosses and
-- altars from their spawns, every leg of the way asked of the map beforehand.
-- The Altar of the Keepers wakes four Stone Keepers, each the next one's
-- death; the first death opens the Temple Door (124367) down to Archaedas. His
-- altar wakes him; his death opens the Ancient Vault (124369). One user is
-- enough for either altar on this server. The doors 124368 and 141869 on that
-- way have no lock: opened by hand. The stone figures about him stand still
-- until he calls them, one every ten seconds, more at 70% and 40%.
-- Ironaya stands behind the Seal of Khaz'Mul (124372). The keystone before it
-- wants the Staff of Prehistoria (7733; lock 359), made of Revelosh's Shaft of
-- Tsol (7741) and the medallion in Baelog's Chest (7740), either used with both
-- in the bags (pieces.lua). Baelog and his two stand by the chest: a fight for
-- the Horde, the Alliance's own people. Places from their spawns, every leg
-- asked of the map; what any of them does in a fight is for our recordings.
-- From 36, as the Cathedral, which comes first (next.lua): what stands inside
-- is 35 to 40, the bosses 39 and 40. Not walked by a party yet.
M.instances.ulda = {
  levels = { 36, 45 },
  name = "Uldaman", map = 70,
  outside = { map = 0, door = { x = -6060.0, y = -2954.8, z = 210.0 }, meet = { x = -6073.0, y = -2957.0, z = 210.0 }, unchecked = true },
  exit = { x = -228.2, y = 40.0, z = -45.9 },
  opened_by = { [124367] = 4857, [124369] = 2748 },
  -- With him dead no more are woken. The guides say more, that all he called
  -- die with him (Icy Veins, Uldaman guide; Warcraft Tavern; Warcraft Wiki),
  -- and that is not so here: dga, 2026-12-26, he fell 12:24:22, two Warders
  -- never woke, but the one already up fought on and killed the tank 12:24:58.
  last_blow = { [2748] = true },
  -- The Vault Warders' Trample, on all within ten yards of each, every eight
  -- seconds: 154 hits in our recordings of both parties, 2026-12-26 19:31 to
  -- 19:35, all within ten yards but one just beyond; more than half of what
  -- the Warders dealt, and healer and casters stood in it. (aloof.lua)
  keep_off = { [10120] = 10 },
  pieces = { { 7741, 7740, makes = 7733 } },
  stops = {
    { boss = 6906, name = "Baelog", x = -353.0, y = 117.2, z = -44.4, side = "horde" },
    { boss = 6907, name = "Eric the Swift", x = -358.3, y = 118.9, z = -44.4, side = "horde" },
    { boss = 6908, name = "Olaf", x = -357.0, y = 132.1, z = -47.7, side = "horde" },
    { name = "the medallion in Baelog's Chest", take = 7740, from = 123329, unless = 7733, x = -353.0, y = 117.0, z = -44.4 },
    { boss = 6910, name = "Revelosh", x = -225.6, y = 161.2, z = -44.5 },
    { name = "the Keystone", click = 124371, with = 7733, opens = 124372, x = -234.7, y = 239.6, z = -49.9 },
    { boss = 7228, name = "Ironaya", x = -235.7, y = 309.6, z = -47.6 },
    { boss = 7206, name = "Ancient Stone Keeper", x = -38.4, y = 221.3, z = -48.4 },
    { boss = 7291, name = "Galgann Firehammer", x = -10.4, y = 414.7, z = -46.9 },
    { boss = 4854, name = "Grimlok", x = 56.7, y = 455.3, z = -41.0 },
    { name = "the Altar of the Keepers", click = 130511, opens = 124367, x = 104.8, y = 272.5, z = -26.5 },
    { name = "the Altar of Archaedas", click = 133234, opens = 124369, x = 96.5, y = 269.1, z = -52.1 },
    { boss = 2748, name = "Archaedas", x = 104.3, y = 272.3, z = -51.7 },
  },
}

-- Zul'Farrak (map 209), in the north-west of Tanaris. Entrance and exit from areatrigger 922 and
-- 924 of the published data, bosses from their spawns; each leg asked of the map and found whole.
-- The creatures inside are 43 to 45, the bosses 45 and 46: from 42, four below the bosses, as
-- Uldaman's row is to Archaedas. Zum'rah stands there a friend (faction 35) and turns on those who
-- come near. The first four were walked by both sides on 28 and 29 December 2026.
-- From the gong on not walked by a party yet; the order of things from the public guides
-- (almarsguides.com, warcraft.wiki.gg: Zul'Farrak, Sergeant Bly, Weegli Blastfuse, Gahz'rilla):
--   the gong brings Gahz'rilla. It wants no thing in the bags: its lock (99) is the Larva Spewer's,
--   struck open by hand, and the mallet is not needed since patch 3.0.8;
--   the Executioner at the top of the stair carries the key (8444) of the five cages (lock 420), and
--   one cage opened begins the fight on the stair: the trolls come up in waves, and we stay up there
--   ("not too far down"). Nekrum and Sezz'ziz come last;
--   then Weegli, one of the five set free, blows the End Door open when asked. Bly is not spoken
--   to: he and his turn on those who ask him for his rod;
--   Ukorz and Ruuzlu stand together behind that door.
-- Left out: Zerillis, Sandarr Dunereaver and Dustwraith, who are rare.
-- Five cages side by side with one lock, and any of them will do: from the right of them the way to the middle one leads
-- through its neighbour's door. (Huldan's five, 30 Dec 2026, 01:07:34: that neighbour shut "across our way", the cage given
-- up unasked, and the key in Soxnus's bag all the while.)
local CAGES = { [141070] = true, [141071] = true, [141072] = true, [141073] = true, [141074] = true }
M.instances.zf = {
  cells = CAGES,   -- opened at their own stop, never doors in our way
  -- "ends": his death ends the event, no boss comes and nobody blows the door (the published script; Ragdan's five, 30 Dec 2026).
  beside = { [7604] = "ends", [7605] = true, [7606] = true, [7607] = true, [7608] = true },   -- the captives, out of their cages
  levels = { 42, 51 },
  name = "Zul'Farrak", map = 209,
  -- By the client's Spell.dbc: the Lava Spout Totem (8265) burns for 65 within eight yards every three seconds, the Ward of
  -- Zum'rah (11087, 11088) calls a skeleton every five. By the published creature data they have a twentieth and a tenth of
  -- a common creature's health: a shot or two. A Servant of Antu'sul walks and bites, and is no planted thing.
  mends = { [6017] = "burns us", [7785] = "calls the dead" },
  planted = { [8156] = 0 },
  outside = { map = 1, door = { x = -6773.5, y = -2889.8, z = 15.1 }, meet = { x = -6796.5, y = -2890.8, z = 8.9 }, unchecked = true },
  exit = { x = 1190.4, y = 840.6, z = 13.4 },
  stops = {
    { boss = 7272, name = "Theka the Martyr", x = 1778.0, y = 859.7, z = 8.9 },
    { boss = 8127, name = "Antu'sul", x = 1815.9, y = 670.4, z = 15.0 },
    { boss = 7271, name = "Witch Doctor Zum'rah", x = 1912.2, y = 1016.1, z = 11.6 },
    { boss = 7795, name = "Hydromancer Velratha", x = 1698.2, y = 1210.7, z = 9.4 },
    { name = "the gong of Gahz'rilla", click = 141832, brings = 7273, x = 1650.9, y = 1171.9, z = 10.9 },
    { boss = 7273, name = "Gahz'rilla", x = 1650.9, y = 1171.9, z = 10.9 },
    { boss = 7274, name = "Sandfury Executioner", x = 1886.8, y = 1289.9, z = 46.0 },
    { name = "a cage of the captives", click = 141073, opens = 141073, like = CAGES, x = 1886.8, y = 1289.9, z = 46.0 },
    { boss = 7275, name = "Shadowpriest Sezz'ziz", comes = true, by = 7604, x = 1886.8, y = 1289.9, z = 46.0 },
    { boss = 7796, name = "Nekrum Gutchewer", comes = true, by = 7604, x = 1886.8, y = 1289.9, z = 46.0 },
    -- At the foot of the stair, 13 yards from where he stands when the waves are over (1878 1200). Not at 1877 1230: the
    -- client has two floors there, and no way led on from it. (30 December 2026: Vixdan 03:56:33 and Jixdan 05:56:35, asked
    -- from there, "30 yards off, no nearer after two approaches", the door shut; from 1880 1213, Jixdan 03:15:38, he went.)
    { talk = 7607, opens = 146084, says = "door", name = "Weegli Blastfuse and the End Door", x = 1880.0, y = 1213.0, z = 9.2 },
    { boss = 7267, name = "Chief Ukorz Sandscalp", x = 1727.5, y = 1017.4, z = 54.9 },
  },
}

-- The Temple of Atal'Hakkar, the Sunken Temple. Levels: the client's own table of dungeons (LFGDungeons.dbc: 45 to 55,
-- best from 47). Places: the published spawns and area triggers 446 and 448; every leg asked of the map. The way in is
-- through water (travel.lua, GAPS). Not yet walked by one of ours.
--   The statues: south, north, south-west, south-east, north-west, north-east (the public guides; "Atal'ai Statue",
--     warcraft.wiki.gg). The last brings Atal'alarion up in the pit below.
--   The six on the balcony: the sixth death opens the forcefield before Jammal'an.
--   Jammal'an: his whole room first, for the rest joins (the same guide, on the temple). He turns one of us for a while.
--   Every dragon still alive comes to the Shade's fight (the same guide, on the Shade): so each place where one stands is
--     a stop, the four drakes among them. Dreamscythe and Weaver show themselves once Jammal'an is dead.
-- Left out: the Avatar of Hakkar, who is called with the Egg of Hakkar only, a quest's.
local DRAGONS = { [5277] = true, [5280] = true, [5283] = true, [5291] = true, [8319] = true, [5719] = true, [5720] = true, [5721] = true, [5722] = true }
M.instances.st = {
  levels = { 47, 55 },
  name = "Sunken Temple", map = 109,
  -- (The door: inside trigger 446 of the client's AreaTrigger.dbc, middle -10162.7 -3998.7 -108, reach 11. -10175.1 -3995.2 is
  -- where the way out sets one down, 14 yards from it: Ragdan's five stood there from 10:26:32 on, 1 Jan 2027.)
  outside = { map = 0, door = { x = -10170.0, y = -3997.0, z = -113.6 }, meet = { x = -10188.0, y = -3991.5, z = -107.5 }, unchecked = true,
              untried = true },   -- nobody is called here, nor comes by choice, until a party told to has swum in and out
  -- From Grom'gol 4,784 yards to Stonard by the map, and nothing of 50 or more near it that would strike us.
  across = { horde = { by = { x = -12441.3, y = 215.0, z = 31.3 } } },
  hearth_out = { inn = { horde = { map = 0, x = -10487.4, y = -3257.1, z = 21.0 }, alliance = { map = 0, x = -10516.0, y = -1161.0, z = 28.0 } } },
  exit = { x = -308.3, y = 99.0, z = -131.6 },   -- where the ground ends: 8 yards from the middle of the trigger, which reaches 13
  opened_by = { [149431] = { 5712, 5713, 5714, 5715, 5716, 5717 } },
  -- Yards: the farthest of his room stands 74 from him; the farthest dragon of the Shade's end of the temple 147.
  clear_first = {
    [5710] = { yards = 75, calls = { [5263] = true, [5269] = true, [5271] = true, [5273] = true } },
    [5711] = { yards = 75, calls = { [5263] = true, [5269] = true, [5271] = true, [5273] = true } },
    [5709] = { yards = 148, calls = DRAGONS },
  },
  stops = {
    { name = "the south statue", click = 148830, stays = true, x = -515.6, y = 95.3, z = -148.7 },
    { name = "the north statue", click = 148831, stays = true, x = -419.8, y = 94.5, z = -148.7 },
    { name = "the south-west statue", click = 148832, stays = true, x = -491.4, y = 136.0, z = -148.7 },
    { name = "the south-east statue", click = 148833, stays = true, x = -491.5, y = 53.5, z = -148.7 },
    { name = "the north-west statue", click = 148834, stays = true, x = -443.9, y = 136.1, z = -148.7 },
    { name = "the north-east statue", click = 148835, stays = true, x = -443.4, y = 53.8, z = -148.7 },
    { boss = 8580, name = "Atal'alarion", x = -480.0, y = 97.0, z = -189.0 },
    { boss = 5712, name = "Zolo", x = -529.0, y = 130.0, z = -66.4 },
    { boss = 5713, name = "Gasher", x = -528.0, y = 59.0, z = -66.4 },
    { boss = 5714, name = "Loro", x = -467.0, y = 24.0, z = -66.4 },
    { boss = 5715, name = "Hukku", x = -406.0, y = 60.0, z = -67.0 },
    { boss = 5717, name = "Mijan", x = -406.0, y = 131.0, z = -66.7 },
    { boss = 5716, name = "Zul'Lor", x = -467.0, y = 166.0, z = -66.4 },
    { name = "the dragons' ring, south-west", x = -505.0, y = 160.0, z = -90.9, visit = true },
    { name = "the dragons' ring, south", x = -512.0, y = 124.0, z = -91.1, visit = true },
    { name = "the dragons' ring, west", x = -430.0, y = 160.0, z = -90.8, visit = true },
    { name = "the dragons' ring, north-west", x = -433.0, y = 124.0, z = -90.9, visit = true },
    { name = "the dragons' ring, north", x = -400.0, y = 95.0, z = -91.0, visit = true },
    { name = "the dragons' ring, the middle", x = -440.0, y = 73.0, z = -91.1, visit = true },
    { name = "the dragons' ring, north-east", x = -424.0, y = 17.0, z = -90.3, visit = true },
    { name = "the dragons' ring, south-east", x = -500.0, y = 60.0, z = -91.1, visit = true },
    { name = "the south passage", x = -543.0, y = 95.0, z = -90.8, visit = true },
    { name = "the south passage's end", x = -596.0, y = 92.0, z = -90.8, visit = true },
    { name = "before the prophet's room", x = -553.0, y = -68.0, z = -90.8, visit = true },
    { name = "the prophet's room, south-east", x = -485.0, y = -110.0, z = -90.7, visit = true },
    { name = "the prophet's room, north-east", x = -447.0, y = -112.0, z = -90.7, visit = true },
    { name = "the prophet's room, north-west", x = -447.0, y = -58.0, z = -90.7, visit = true },
    { name = "the prophet's room, south-west", x = -485.0, y = -58.0, z = -90.7, visit = true },
    { boss = 5711, name = "Ogom the Wretched", x = -426.0, y = -94.0, z = -88.1 },
    { boss = 5710, name = "Jammal'an the Prophet", x = -426.0, y = -86.0, z = -88.1 },
    { boss = 5721, name = "Dreamscythe", x = -453.0, y = 137.0, z = -90.3 },
    { boss = 5720, name = "Weaver", x = -459.0, y = 128.0, z = -91.2 },
    { name = "Hakkar's sanctum, the north side", x = -399.0, y = 209.0, z = -90.8, visit = true },
    { name = "Hakkar's sanctum, the north-west corner", x = -380.0, y = 260.0, z = -90.8, visit = true },
    { name = "Hakkar's sanctum, the altar", x = -480.0, y = 285.0, z = -90.4, visit = true },
    { name = "Hakkar's sanctum, the south-west corner", x = -556.0, y = 271.0, z = -90.8, visit = true },
    { name = "Hakkar's sanctum, the south side", x = -536.0, y = 203.0, z = -90.8, visit = true },
    { boss = 5719, name = "Morphaz", x = -668.0, y = 103.0, z = -90.8 },
    { boss = 5722, name = "Hazzas", x = -667.0, y = 81.0, z = -90.8 },
    { boss = 5709, name = "Shade of Eranikus", x = -658.0, y = -36.0, z = -90.8 },
  },
}

-- The Stockade (about 22-30), for the Alliance party once the Deadmines was
-- below it (level 25, 2026-12-23). Door, exit and arrival points from
-- areatrigger_teleport 101/503 and AreaTrigger.dbc; bosses from their spawns.
-- Plain kills: the long hall, then the west wing, then the east. Bruegal
-- Ironknuckle (a rare) left out.
-- Shadowfang Keep (about 18-26), for the Horde party once Razorfen Kraul
-- proved too much at 26 (2026-12-23). Door and exit from areatrigger 145/194
-- and AreaTrigger.dbc; bosses from their spawns. Every boss after Rethilgore
-- lies behind the Courtyard Door (18895), which Deathstalker Adamant (3849,
-- the Horde's prisoner) opens once spoken to: a `talk` stop. For the Alliance it
-- is Sorcerer Ashcrombe (3850) in the next cell, with the same words by the
-- published gossip; not yet seen by one of ours. If he does not,
-- the run says so and goes on to what it can reach. Fenrus's death opens
-- Arugal's way by itself. Unchecked until a run has walked it.
M.instances.sfk = {
  levels = { 22, 30 },   -- the levels it suits: a fallback when the assigned one cannot be reached
  name = "Shadowfang Keep", map = 33,
  outside = { map = 0, door = { x = -229.5, y = 1576.3, z = 78.9 }, meet = { x = -232.8, y = 1568.3, z = 76.9 }, unchecked = true },
  exit = { x = -231.0, y = 2105.1, z = 79.8 },
  stops = {
    { boss = 3914, name = "Rethilgore", x = -252.1, y = 2123.1, z = 81.2 },
    { talk = 3849, says = "door", opens = 18895, name = "free Deathstalker Adamant", x = -243.7, y = 2113.7, z = 81.3, cell = 18934,
      alliance = { talk = 3850, cell = 18936, name = "free Sorcerer Ashcrombe", x = -240.9, y = 2122.5, z = 81.3 } },
    { boss = 3886, name = "Razorclaw the Butcher", x = -202.6, y = 2258.0, z = 76.3 },
    { boss = 3887, name = "Baron Silverlaine", x = -275.3, y = 2297.4, z = 76.2 },
    { boss = 4278, name = "Commander Springvale", x = -222.6, y = 2259.4, z = 102.8 },
    { boss = 4279, name = "Odo the Blindwatcher", x = -236.7, y = 2146.1, z = 100.1 },
    { boss = 4274, name = "Fenrus the Devourer", x = -135.6, y = 2168.7, z = 128.8 },
    { boss = 3927, name = "Wolf Master Nandos", x = -120.7, y = 2162.0, z = 155.8 },
    { boss = 4275, name = "Archmage Arugal", x = -76.8, y = 2152.4, z = 155.8 },
  },
  -- Doors the instance opens on a death: door (its entry, or its name where
  -- the entry is not yet known) to the creature whose death opens it. Until
  -- then the door is no reason to give up a stop. (dgh, 2026-12-23 14:57:
  -- Arugal's Lair, shut until Nandos falls, cost Fenrus, Nandos and Arugal.)
  opened_by = { ["Arugal's Lair"] = 3927 },
  -- The three cells and the lever of each, by where they stand (published spawns,
  -- two to three yards apart). Each is opened only for who sits in it. (Degdan's
  -- five, 2026-12-27 09:06:05 to 09:19:29: the wolf's cell between, 18935, was
  -- taken for a door on the way, stayed shut, and Ashcrombe was passed over for it.)
  cells = { [18934] = 18900, [18935] = 101811, [18936] = 18901 },
}

-- Blackfathom Deeps, for the Horde party after its clean Shadowfang Keep run
-- (Thrall, 2026-12-23). The door on the Ashenvale shore: AreaTrigger.dbc 257
-- (radius 12). The server's arrival outside (areatrigger_teleport 259, 4247.7
-- 745.9) lies 11.9 yards from it, inside its radius, so the meeting place is
-- sixteen yards out along the same line. The exit inside, trigger 259
-- (radius 12), with arrival 257 fourteen yards from it. Bosses from their
-- spawns, in the way through. Left out: Baron Aquanis (comes from the Fathom
-- Stone, by a quest).
M.instances.bfd = {
  levels = { 20, 30 },   -- the levels it suits: a fallback when the assigned one cannot be reached
  name = "Blackfathom Deeps", map = 48,
  outside = { map = 1, door = { x = 4252.4, y = 757.0, z = -23.1 }, meet = { x = 4246.2, y = 742.2, z = -24.8 }, unchecked = true,
              -- Every walk from outside ends on the cliff at 4189 789 80
              -- until the walking map is mended there (Thrall, 2026-12-24 09:47).
              cut_off = "every walk to the door ends on the cliff above it, a gap in the walking map" },
  exit = { x = -148.6, y = 121.1, z = -33.4 },
  stops = {
    { boss = 4887, name = "Ghamoo-ra", x = -442.4, y = 211.8, z = -52.6 },
    { boss = 4831, name = "Lady Sarevess", x = -299.9, y = 413.8, z = -57.1 },
    { boss = 6243, name = "Gelihast", x = -412.7, y = 40.9, z = -48.1 },
    { boss = 12902, name = "Lorgus Jett", x = -622.4, y = -10.4, z = -22.8 },
    -- Under the hall, in water he cannot leave (published movement data: he
    -- swims and does not walk). `lure`, lure.lua: the shelf by the pool, half
    -- a yard above its surface (-31.8); the place at the surface beside it;
    -- the way in through the opening under the hall, its end sixteen yards
    -- from the nearest point of his round (waypoints of spawn 27402). Every
    -- line of it checked for walls against the building's own model. Out into
    -- the pool first: from the shelf's east end its corner is before the
    -- opening (Baxhil, 2026-12-26 04:51 to 05:03, five swims of no yard).
    { boss = 4830, name = "Old Serra'kis", x = -812.0, y = -102.0, z = -31.4,
      lure = { shore = { x = -812.0, y = -102.0, z = -31.4 }, fight = { x = -810.0, y = -106.0, z = -33.4 },
               way = { { x = -812.0, y = -111.0, z = -35.0 }, { x = -798.0, y = -134.0, z = -35.5 }, { x = -802.0, y = -158.0, z = -39.5 } } } },
    { boss = 4832, name = "Twilight Lord Kelris", x = -818.8, y = -155.6, z = -25.8 },
    -- The four fires about him, by any hand and in any order: each calls its
    -- wave from both ends of the hall, and all are fought before the next
    -- (lever.lua): "make sure you light one brazier at a time" (Icy Veins,
    -- Blackfathom guide). Softshells, servants, crustaceans and snapjaws, a
    -- kind to each fire; the door opens when the last wave is dead (Warcraft
    -- Wiki; dg4a, 2026-12-26 12:16:39).
    { name = "the first fire of Aku'mai", click = 21119, lit = true, x = -814.5, y = -168.0, z = -25.8 },
    { name = "the second fire of Aku'mai", click = 21121, lit = true, x = -822.5, y = -160.5, z = -25.8 },
    { name = "the third fire of Aku'mai", click = 21120, lit = true, x = -822.5, y = -168.0, z = -25.8 },
    { name = "the last fire of Aku'mai", click = 21118, lit = true, opens = 21117, x = -814.5, y = -160.5, z = -25.8 },
    { boss = 4829, name = "Aku'mai", x = -848.4, y = -453.9, z = -33.9 },
  },
}

M.instances.stocks = {
  land = "alliance",   -- its door is in Stormwind
  levels = { 22, 30 },   -- the levels it suits: a fallback when the assigned one cannot be reached
  name = "The Stockade", map = 34,
  outside = { map = 0, door = { x = -8761.8, y = 848.6, z = 87.8 }, meet = { x = -8764.8, y = 846.1, z = 87.5 }, unchecked = true },
  -- The Horde's way (crossing.lua; the owner, 2026-12-26: both sides do both).
  -- From Grom'gol on foot, 4,543 yards by the client's map. Published spawns
  -- within 60 yards of it of level 50 or more: none from yard 164 (Grom'gol's
  -- own) to yard 3,839 but a spirit healer; there, before Stormwind's gate, the
  -- first guards of 75, who notice a level 38 from 45 yards, and guards up to
  -- the door. Undressed at yard 3,780, dressed inside. NOT WALKED YET.
  across = { horde = { by = { x = -12441.3, y = 215.0, z = 31.3 }, bare = { x = -9195.9, y = 430.5, z = 91.6 }, hearth_out = { above = -1000 } } },
  exit = { x = 39.4, y = 0.8, z = -12.8 },
  stops = {
    { boss = 1696, name = "Targorr the Dread", x = 159.6, y = 1.3, z = -25.6 },
    { boss = 1666, name = "Kam Deepfury", x = 142.6, y = -71.9, z = -34.9 },
    { boss = 1717, name = "Hamhock", x = 105.5, y = -105.8, z = -35.1 },
    { boss = 1716, name = "Bazil Thredd", x = 89.6, y = -136.9, z = -33.9 },
    { boss = 1663, name = "Dextren Ward", x = 166.8, y = 134.8, z = -33.9 },
  },
}

-- Gnomeregan, for the Alliance party after its clean Stockade run (Joel,
-- 2026-12-23: "make sure we master every dungeon"). The front door in Dun
-- Morogh, AreaTrigger.dbc 324 (radius 10), arrival from areatrigger_teleport
-- 322; the exit inside, trigger 322 (radius 14), with arrival 324 twenty yards
-- from it. Bosses from their spawns, in the order of the way through.
-- Grubbis comes only with Emi Shortfuse's bomb event, and is left out.
M.instances.gnomer = {
  levels = { 24, 34 },   -- the levels it suits: a fallback when the assigned one cannot be reached
  name = "Gnomeregan", map = 90,
  -- Callers that bring many: not pulled while others stand within these
  -- yards of them; those cleared first (Thrall, 2026-12-24 11:45).
  not_foes = { [8035] = true },    -- Dark Iron Land Mine: stepped off, never the tank's; shot by those who shoot (mines.lua)
  lays = { [6212] = true },        -- Dark Iron Agent: a mine every fifteen seconds while it lives, so it dies first
  clear_first = { [7849] = 55 },   -- Mobile Alert System: the first joiners 10-14 s after the pull
  outside = { map = 0, door = { x = -5161.3, y = 939.6, z = 258.3 }, meet = { x = -5163.3, y = 927.6, z = 257.2 }, unchecked = true },   -- under the hill, by the lift (by_lift.lua)
  exit = { x = -312.2, y = -4.6, z = -148.7 },
  stops = {
    { boss = 7079, name = "Viscous Fallout", x = -471.4, y = 48.5, z = -208.0 },
    { boss = 6235, name = "Electrocutioner 6000", x = -552.0, y = 502.9, z = -216.7 },
    { boss = 6229, name = "Crowd Pummeler 9-60", x = -889.1, y = 360.7, z = -272.5 },
    { boss = 7800, name = "Mekgineer Thermaplugg", x = -531.3, y = 670.2, z = -325.2 },
    -- Last, on the way out: she stands 377 yards from the way we came in by.
    -- She walks to two tunnels and lays charges; ten ambushers come at her
    -- first, then four, then five, then Grubbis with Chomper. The blasts kill
    -- whoever is in the tunnels: "leave those tunnels" when she says so
    -- (Warcraft Wiki, Gnomeregan; blast.lua).
    { talk = 7998, follow = true, till = 7361, says = "ready", name = "Emi Shortfuse's charges", x = -514.9, y = -138.5, z = -152.4,
      blasts = { { x = -563.9, y = -118.2, r = 32 }, { x = -479.8, y = -86.9, r = 32 } } },
    { boss = 7361, name = "Grubbis", x = -520.9, y = -117.7, z = -156.1 },
  },
}

local SHADOWFORGE_LOCK = { entry = 161460, name = "The Shadowforge Lock", x = 615.6, y = -49.8, z = -60.1,
                           key = 11000, key_name = "the Shadowforge Key", pick = 250 }
M.instances.brd = {
  without = { alliance = "the Ring of Law, Hurley, Ribbly and Plugger", horde = "the Ring of Law, Hurley, Ribbly and Plugger" },   -- not written (next.lua)
  levels = { 52, 60 },   -- the levels it suits: a fallback when the assigned one cannot be reached
  name = "Blackrock Depths", map = 230,
    -- The Giant Doors (157923) on the way to Incendius open from the Shadowforge
    -- Lock, 112 yards off: Lock.dbc 680 takes the Shadowforge Key or Lockpicking 250.
    -- One use of it opens three doors (the lock's own script, smart_scripts.sql
    -- 161460): the Giant Doors, the body behind them (161462) and the one on the
    -- bridge (161516). The last two name no lock of their own.
    locks = { [157923] = SHADOWFORGE_LOCK, [161462] = SHADOWFORGE_LOCK, [161516] = SHADOWFORGE_LOCK },
    -- The Giant Doors are only the picture; what bars the way is the body behind
    -- them, 161462. The lock turns all three over, and the picture's resting state
    -- (it "starts open", its data 0) then reads as shut. (Maldan's five, 2026-12-28:
    -- the lock turned at 13:28:30, 161462 open from then on, and two bosses and the
    -- way to a third given up before the picture; the lock said "already open", 14:24:56.)
    hollow = { [157923] = true },
    -- The Lyceum, before Magmus: Anvilrage Reservists stand again as fast as
    -- they fall (22:55, one wipe). A group does not clear it: it kills the two
    -- Shadowforge Flame Keepers (9956), each dropping a Shadowforge Torch
    -- (11885, 94%), lights the two Shadowforge Braziers with it (lock 799: the
    -- torch in the bags), and the Golem Room doors to Magmus open.
    encounters = { lyceum = { kind = "gauntlet", name = "the Lyceum",
      before = { x = 1305, y = -322, z = -92 },          -- by the Lyceum door (170558), outside the hall
      area = { x = 1360, y = -450, r = 130 },
      targets = { [9956] = "Shadowforge Flame Keeper" },
      item = 11885, item_name = "Shadowforge Torch", need = 2,
      uses = { { entry = 174744, x = 1330.1, y = -508.9, z = -88.9 }, { entry = 174745, x = 1431.1, y = -508.9, z = -88.9 } },
      opens = { 170573, 170574 } } },
  outside = { map = 0, door = { x = -7176.6, y = -937.7, z = 170 }, meet = { x = -7190, y = -931, z = 168 } },
  exit = { x = 457.0, y = 48.4, z = -65.3 },   -- trigger 1472; 456.9 34.1 is only where the way in lands
  stops = {
    { boss = 9319, name = "Houndmaster Grebmar", x = 607.7, y = -174.8, z = -84.5 },
    { boss = 9025, name = "Lord Roccor", x = 615.5, y = -267.4, z = -83.6 },
    { boss = 9018, name = "High Interrogator Gerstahn", x = 310.6, y = -146.3, z = -70.3 },
    { boss = 9017, name = "Lord Incendius", x = 893.5, y = -267.1, z = -71.9 },
    { boss = 9056, name = "Fineous Darkvire", x = 963.3, y = -343.7, z = -71.7 },
    { boss = 9016, name = "Bael'Gar", x = 702.4, y = 184.5, z = -72.0 },
    { boss = 9033, name = "General Angerforge", x = 652.4, y = 21.4, z = -60.0 },
    { boss = 8983, name = "Golem Lord Argelmach", x = 846.8, y = 16.3, z = -53.6 },
    -- The bar's back door, the only way on (round_of_ale.lua). Six mugs by the guides; two to a
    -- time and the quest by quest_template.sql 4295; the places from creature.sql.
    { name = "a round for Private Rocknot", x = 891, y = -198, z = -43.6, opens = 170571,
      ale = { item = 11325, need = 6, each = 2, quest = 4295, to = 9503, seller = { entry = 9499, x = 888, y = -180, z = -43.6 },
              wait = { x = 870, y = -227, z = -43.6 } } },   -- Gardan stood there before the shut door, 28 December, 17:57
    -- On the ramp behind it, out of sight of the guests and 18 yards from the next enemies' places.
    { boss = 9502, name = "Phalanx", x = 880, y = -228.5, z = -44.8, behind = 170571, fight_at = { x = 880, y = -228.5, z = -44.8 } },
    { boss = 9156, name = "Ambassador Flamelash", x = 1009.8, y = -239.0, z = -61.3 },
    -- The Summoners' Tomb, across the only way to the Lyceum (challenge.lua). Doom'rel is counted for the
    -- Seven; while the far door has not been seen open he is a friend and left in peace. Places from the
    -- published tables (creature 9039, gameobject 170577, 169243).
    { challenge = 9039, opens = 170577, name = "the challenge to the Seven", x = 1281.1, y = -282.2, z = -78.1 },
    { boss = 9039, name = "Doom'rel", x = 1281.1, y = -282.2, z = -78.1, behind = 170577 },
    { chest = 169243, name = "the Chest of The Seven", x = 1265.5, y = -284.4, z = -78.2 },
    { boss = 9938, name = "Magmus", x = 1380.7, y = -659.3, z = -92.0 , encounter = "lyceum" },
    { boss = 9019, name = "Emperor Dagran Thaurissan", x = 1380.2, y = -831.6, z = -87.6 , encounter = "lyceum" },
  },
}

-- Doors from AreaTrigger.dbc (the trigger's centre) and areatrigger_teleport
-- (where the way out lands, outside: the meeting place); bosses are the
-- unique elites of each map in creature.sql and creature_template.sql, in the
-- usual order. `unchecked`: nobody of ours has walked that door yet. Bosses
-- behind an event or a key are left out and said so.

-- Blackrock Spire, lower part. The door is trigger 1468; the way out 1470.
-- Left out: Gizrul and Bijou (event), rare spawns (Bannok, Ghok, Crystal Fang,
-- the Spirestone lords, Burning Felguard).
M.instances.lbrs = {
  -- No `levels`: the Spires are Joel's; no party of ours falls back into them.
  name = "Lower Blackrock Spire", map = 229,
  outside = { map = 0, door = { x = -7518.2, y = -1239.1, z = 287.2 }, meet = { x = -7524.7, y = -1228.4, z = 287.2 }, unchecked = true },
  exit = { x = 73.5, y = -215.0, z = 52.4 },
  planted = { [175124] = 0 },   -- Rookery Egg: a trap by its type, there from the beginning
  hatched = { [10161] = true },   -- Rookery Whelp: out of those eggs, each breaks once
  stops = {
    { boss = 9196, name = "Highlord Omokk", x = -22.8, y = -300.7, z = 31.8 },
    { boss = 9236, name = "Shadow Hunter Vosh'gajin", x = -121.2, y = -482.2, z = 24.7 },
    { boss = 9237, name = "War Master Voone", x = -17.0, y = -459.1, z = -18.6 },
    { boss = 10596, name = "Mother Smolderweb", x = -135.5, y = -565.9, z = 10.2 },
    { boss = 10220, name = "Halycon", x = -193.9, y = -338.1, z = 64.5 },
    { boss = 9736, name = "Quartermaster Zigris", x = -190.5, y = -475.6, z = 87.4 },
    { boss = 9568, name = "Overlord Wyrmthalak", x = -22.6, y = -486.2, z = 90.8 },
  },
}

-- Blackrock Spire, upper part: the same door and map. The way up is shut
-- without the Seal of Ascension. Left out:
-- Solakar Flamewreath (event), Jed Runewatcher and Goraluk Anvilcrack (rare).
M.instances.ubrs = {
  -- No `levels`: the Spires are the owner's; no party of ours falls back into them.
  name = "Upper Blackrock Spire", map = 229,
  outside = { map = 0, door = { x = -7518.2, y = -1239.1, z = 287.2 }, meet = { x = -7524.7, y = -1228.4, z = 287.2 }, unchecked = true },
  exit = { x = 73.5, y = -215.0, z = 52.4 },
  planted = { [175124] = 0 },   -- Rookery Egg: a trap by its type, there from the beginning
  hatched = { [10161] = true },   -- Rookery Whelp: out of those eggs, each breaks once
  stops = {
    -- He hangs in chains until the altar before him is used; one is enough by the
    -- object's data. His seven Incarcerators come then, and he 67 seconds after them.
    -- (Vendan's five by hand, 2026-12-27 22:52:01 to 22:53:51, nobody dead; without it
    -- the leader waited beside him for "his round" and went on.)
    { name = "Emberseer's altar", click = 175706, wakes = 9816, x = 144.4, y = -278.0, z = 91.6 },
    { boss = 9816, name = "Pyroguard Emberseer", x = 144.4, y = -258.0, z = 96.4 },
    -- He looks on from above until five waves are dead, then sends Gyth and comes
    -- after him: held for on the arena's floor, where Vendan's five fought it
    -- (2026-12-27 23:18:34 to 23:24:37, nobody dead). comes.lua
    { boss = 10429, name = "Warchief Rend Blackhand", comes = true, x = 157.0, y = -436.0, z = 110.9 },
    { boss = 10430, name = "The Beast", x = 124.2, y = -563.8, z = 107.4 },
    { boss = 10363, name = "General Drakkisath", x = 36.5, y = -286.0, z = 111.0 },
  },
}

-- Scholomance. The door is trigger 2567; the way out 2568. The door on the
-- porch outside (174626) takes the Skeleton Key or Lockpicking 280. Darkmaster Gandling comes when the six
-- teachers are dead. Left out: Kirtonos (needs the Blood of Innocents), Lord
-- Blackwood (event).
M.instances.scholo = {
  team = "raid",   -- opened by the owner to the raid team only (27 Dec), as both Spires, which have no levels here
  levels = { 58, 60 },   -- the levels it suits: a fallback when the assigned one cannot be reached
  name = "Scholomance", map = 289,
  outside = { map = 0, door = { x = 1282.1, y = -2548.7, z = 85.4 }, meet = { x = 1275.1, y = -2552.0, z = 90.4 }, unchecked = true },
  exit = { x = 182.3, y = 126.4, z = 143.7 },
  stops = {
    { boss = 10503, name = "Jandice Barov", x = 268.2, y = 73.6, z = 95.9 },
    { boss = 11622, name = "Rattlegore", x = 137.1, y = 171.7, z = 96.0 },
    { boss = 10508, name = "Ras Frostwhisper", x = -25.1, y = 141.3, z = 83.9 },
    -- The Viewing Room, behind the door Rattlegore's key opens: they and their students are neutral until struck. The
    -- students first, then Marduk, then Vectus (the player guide named in rouse.lua). Where they stand: our own
    -- recording of 29 Dec 2026. The students' place is where the most of them are within sight.
    { name = "the students of the Viewing Room", rouse = { 10475 }, x = 121.0, y = 92.0, z = 101.4 },
    { boss = 10433, name = "Marduk Blackpool", rouse = { 10433, 10475 }, x = 150.4, y = 116.2, z = 104.7 },
    { boss = 10432, name = "Vectus", rouse = { 10432, 10475 }, x = 143.5, y = 99.1, z = 104.6 },
    { boss = 10507, name = "The Ravenian", x = 103.3, y = -1.7, z = 75.2 },
    { boss = 10901, name = "Lorekeeper Polkelt", x = 274.9, y = 1.3, z = 85.3 },
    { boss = 10502, name = "Lady Illucia Barov", x = 266.0, y = 0.9, z = 75.3 },
    { boss = 10504, name = "Lord Alexei Barov", x = 178.7, y = -91.0, z = 70.9 },
    { boss = 11261, name = "Doctor Theolen Krastinov", x = 182.2, y = -95.4, z = 85.3 },
    { boss = 10505, name = "Instructor Malicia", x = 86.7, y = -2.0, z = 85.3 },   -- the sixth of the teachers Gandling waits for
    { boss = 1853, name = "Darkmaster Gandling", x = 180.8, y = -5.4, z = 75.6 },
  },
}

-- Stratholme, the main gate (the living side): triggers 2216 and 2217, which
-- land at 3395 -3380. (Trigger 2214 is the service gate: walked 2026-12-23,
-- it lands at 3593 -3646 before the locked Service Entrance Gate.) No way out
-- is known on this side; the one listed, 2221, is behind the service gate. Left out: Hearthsinger
-- Forresten, Skul and Stonespine (rare), Balzaphon (event).
-- The way out is by the hearthstone, from anywhere: the only door out is the
-- service gate's (trigger 2221, `exit` below), through the undead streets
-- nobody has cleared. (Hoxdan's five, 2026-12-26 00:53: six bosses down and
-- nobody dead, then eight on the tank on the 590 yards to it.)
M.instances.strat = {
  levels = { 58, 60 },   -- the levels it suits: a fallback when the assigned one cannot be reached
  name = "Stratholme", map = 329,
  outside = { map = 0, door = { x = 3392.5, y = -3396.8, z = 143.1 }, meet = { x = 3370.0, y = -3387.0, z = 144.2 }, unchecked = true },
  hearth_out = { above = -1000 },
  exit = { x = 3584.8, y = -3632.1, z = 142.1 },
  stops = {
    { boss = 10516, name = "The Unforgiven", x = 3706.8, y = -3413.0, z = 132.1 },
    { boss = 10808, name = "Timmy the Cruel", x = 3624.6, y = -3188.0, z = 130.6, round = true,
      -- Unseen until none of these lives within 70 yards of his place, then he
      -- comes and walks a round (Icy Veins, Stratholme: "once all the Scarlet
      -- mobs in the Crusader's Square area are killed"): Crimson Guardsman,
      -- Conjuror, Initiate, Gallant.
      hidden_by = { 10418, 10419, 10420, 10424 },
      -- Measured, all our recordings to 27 December 2026: in the 50 in which he
      -- came, every one of them up to 68.7 yards from his place was dead before,
      -- and the next, at 79.9 yards, alive in all 50; the one at 68.7 was the last
      -- to fall in 48. In the one finished run without him it alone still lived.
      hidden_within = 70 },
    { boss = 11032, name = "Malor the Zealous", x = 3621.1, y = -3126.8, z = 135.7 },   -- alone in a side hall; heals himself under half
    { boss = 10997, name = "Cannon Master Willey", x = 3573.6, y = -2937.3, z = 125.1 },
    { boss = 10811, name = "Archivist Galford", x = 3456.0, y = -3103.4, z = 136.5 },
    { boss = 10812, name = "Grand Crusader Dathrohan", turns_into = 10813, x = 3415.8, y = -3044.5, z = 136.8 },   -- Balnazzar, under 40% health
  },
}

-- Stratholme, the service gate (the dead side): trigger 2214, the way out
-- 2221. The gate inside takes the Key to the City (12382) or Lockpicking 300. Baron Rivendare's door
-- opens when the three ziggurats are done; Ramstein comes before him.
M.instances.strat_ud = {
  levels = { 58, 60 },   -- the levels it suits: a fallback when the assigned one cannot be reached
  name = "Stratholme (service gate)", map = 329,
  outside = { map = 0, door = { x = 3237.5, y = -4060.6, z = 112.0 }, meet = { x = 3235.5, y = -4050.6, z = 108.5 } },
  exit = { x = 3584.8, y = -3632.1, z = 142.1 },
  stops = {
    { boss = 10435, name = "Magistrate Barthilas", x = 3663.2, y = -3619.1, z = 138.0 },
    { boss = 10436, name = "Baroness Anastari", x = 3855.3, y = -3715.8, z = 148.2 },
    { boss = 10437, name = "Nerub'enkan", x = 3855.0, y = -3528.8, z = 144.3 },
    { boss = 10438, name = "Maleki the Pallid", x = 4035.8, y = -3647.8, z = 135.7 },
    { boss = 10440, name = "Baron Rivendare", x = 4035.8, y = -3336.3, z = 115.1 },
  },
}

-- Hellfire Ramparts, the first of Outland (the owner, 2026-12-25: "some
-- Outlands/Frozen dungeon/raid specific programs, too"). From AzerothCore's
-- files: the door is areatrigger 4150 on Hellfire Peninsula (map 530), the
-- place we come out at its exit's target (4297), sixteen yards off; inside
-- we stand at -1355 1641. The walking map has a whole way from the entrance
-- to Gargolmar (408 yards), on to Omor, and from Omor to the last platform
-- (379 yards), and from each side's inn to the door (Honor Hold 630 yards,
-- Thrallmar 769).
-- The last stop is two: Vazruden the Herald circles overhead and cannot be
-- struck; his two Hellfire Sentries stand on the platform (-1373 1724 and
-- -1383 1712), and when both are dead Vazruden gets down and Nazan, his
-- drake, comes after. The stop is where the Sentries stand; they are foes
-- like any others. What Nazan leaves lies in a chest 75 yards on, his body
-- opens for nobody (ourdan-ramps-pk1, 2026-12-27 08:03:06 to 08:05:37: four
-- down, nobody dead, out past the chest; the loot of the last one not taken).
-- Not yet run by one of ours.
M.instances.ramps = {
  levels = { 59, 64 },
  name = "Hellfire Ramparts", map = 543,
  outside = { map = 530, door = { x = -365.6, y = 3087.6, z = -14.6 }, meet = { x = -360.7, y = 3071.9, z = -15.1 } },
  exit = { x = -1360.2, y = 1631.9, z = 68.4 },
  hearth_out = { inn = { horde = { map = 530, x = 190.9, y = 2610.9, z = 87.4 }, alliance = { map = 530, x = -708.9, y = 2739.1, z = 94.8 } } },
  stops = {
    { boss = 17306, name = "Watchkeeper Gargolmar", x = -1187.2, y = 1530.5, z = 68.5 },
    { boss = 17308, name = "Omor the Unscarred", x = -1122.3, y = 1718.4, z = 89.4 },
    { boss = 17537, name = "Vazruden", x = -1378.0, y = 1718.1, z = 82.9 },
    { boss = 17536, name = "Nazan", x = -1378.0, y = 1718.1, z = 82.9 },
    { name = "the Reinforced Fel Iron Chest", chest = 185168, x = -1427.0, y = 1770.0, z = 82.1 },
  },
}

-- The Blood Furnace (map 542), beside the Ramparts: in by area trigger 4152,
-- out by trigger 4147. The map has a whole way through: 565 yards to the
-- Maker, 284 to the lever, 58 to Broggok, 319 to Keli'dan, and from him 483
-- back to the exit through two doors that open when he is dead.
-- Broggok cannot be struck until his prisoners are: the lever before his door
-- opens four cells, one after the other, and with the last of them dead the
-- door opens and he comes. Keli'dan cannot be until his five channelers are
-- dead, and bursts (burst.lua). Places by the published
-- spawns; what they do by our own runs of 25 and 26 December 2026 (recordings
-- dg5a-bf-run1, dg5a-bf-pk1, dg5h-bf-pk1).
M.instances.bf = {
  levels = { 61, 65 },
  name = "The Blood Furnace", map = 542,
  outside = { map = 530, door = { x = -307.2, y = 3170.5, z = 29.6 }, meet = { x = -298.5, y = 3156.0, z = 31.9 } },
  exit = { x = 0.3, y = 27.5, z = -44.7 },
  hearth_out = { inn = { horde = { map = 530, x = 190.9, y = 2610.9, z = 87.4 }, alliance = { map = 530, x = -708.9, y = 2739.1, z = 94.8 } } },
  opened_by = { [181812] = 17381, [181823] = 17377, [181766] = 17377 },
  shut = { { entry = 181766, by = 17377, x = -3.0, y = -115.5 }, { entry = 181823, by = 17377, x = 260.4, y = -125.8 } },   -- his two doors to the exit (shut.lua)
  bursts = { [30940] = 33132 },   -- Burning Nova, then Fire Nova: five of them in our recordings (burst.lua)
  keep_off = { [17380] = 30 },    -- Broggok's Poison Bolt, 30 yards by the spell's own data; 129 hits in our two recordings, all but one within 28 (aloof.lua)
  clouds = { [30916] = { name = "Broggok Poison Cloud" } },   -- under him, twenty seconds apart in both our recordings; how long one lies is the spell\'s own data (mines.lua)
  -- The Shadowmoon Summoner calls a felhound and a seductress, once each: none
  -- of those in our three recordings called either a second time. So its call
  -- is stopped if we can, but it is not gone after for it.
  calls_once = { [17395] = true },
  stops = {
    { boss = 17381, name = "The Maker", x = 327.0, y = 138.0, z = 9.6 },
    { name = "the lever of Broggok's cells", click = 181982, opens = 181819, waves = true, x = 456.5, y = 56.0, z = 9.6 },
    { boss = 17380, name = "Broggok", waves = true, x = 455.0, y = -2.0, z = 9.6 },
    { boss = 17377, name = "Keli'dan the Breaker", x = 327.0, y = -86.0, z = -24.6 },
  },
}

-- The Slave Pens (map 547), in the Coilfang Reservoir under Zangarmarsh: in
-- by area trigger 4365, out by 4379. The door is in a cave reached only
-- through the lake, so a party is placed before it; it leaves by the
-- hearthstone (from Quagmirran no way on foot leads back) and stays bound
-- where it was, by its own shops.
-- By the walking map: 729 yards to Mennu. From him down to the water at
-- -66 -325, then a swim of 110 yards to the shore at -87 -438, the surface
-- clear all the way; from there 106 yards to Rokmar, and 560 on to the
-- walkway above Quagmirran. He lies in a pit 27 yards under it, and how one
-- gets down to him the maps do not say: the first run will show it.
-- From the published spawns; not yet run by one of ours.
M.instances.slave = {
  levels = { 62, 65 },
  name = "The Slave Pens", map = 547,
  -- How far what Mennu plants reaches, from Spell.dbc: the Corrupted Nova
  -- Totem's Fire Nova (33132) 15 yards, 2,313 to 2,687, five seconds after it
  -- is planted; the Tainted Earthgrab Totem's root (31983) 10; the Tainted
  -- Stoneskin Totem's (31986) is for him, and harms nobody.
  planted = { [18179] = 15, [18176] = 10, [18177] = 0 },
  mends = { [20208] = true },   -- Mennu's Healing Ward: 2,000 to 2,700 health for him every two seconds
  outside = { map = 530, door = { x = 744.0, y = 7012.0, z = -72.5 }, meet = { x = 719.5, y = 6999.3, z = -73.1 }, unchecked = true,
              cut_off = "the door is in a cave under the lake, reached only by diving" },
  exit = { x = 120.4, y = -142.0, z = -0.5 },
  hearth_out = { above = -1000, walk = true },
  stops = {
    { boss = 17941, name = "Mennu the Betrayer", x = 49.5, y = -380.2, z = 3.0 },
    -- Over the high bridge and down its left side, 48 yards: it costs about two
    -- thirds of full health. No other way: the lake between is closed and its
    -- far bank eight yards above the water (dg5h, 2026-12-26 05:15-05:27, both
    -- bosses behind it given up from the water). Measured on our map.
    -- The landing 15.7 yards out: nearer ones have the bridge's own deck in the
    -- way (`wb sights 547`, 92 places within 0.3 yards of the take-off: -191
    -- -404 is open from 85 of them, -198 -402 from all). 5.8 yards a second.
    { name = "the leap from the bridge", x = -182.7, y = -405.3, z = 56.9, jump = { x = -198.0, y = -402.0, z = 8.4 } },
    { boss = 17991, name = "Rokmar the Crackler", x = 18.3, y = -448.4, z = 3.1 },
    -- Area trigger 4295 (12.75 yards about here) calls him up out of his pit; he stops at -199 -706.
    { name = "Quagmirran's lair", x = -139.9, y = -753.1, z = 37.9, visit = true },
    { boss = 17942, name = "Quagmirran", x = -199.5, y = -705.6, z = 37.8 },
  },
}

-- The Underbog (map 546), the next cave in the Reservoir: in by area trigger
-- 4363, out by 4367. As at the Slave Pens a party is placed before the door and
-- goes home by the hearthstone (from the Black Stalker the walking map leads
-- to a ledge 21 yards above the entrance and no further).
-- By the walking map: 527 yards to Hungarfen, 501 on to the upper walkway of
-- the tank, where area trigger 4302 (ten yards about here) calls Ghaz'an up
-- out of the water. He climbs past the platform at 200 -472 and paces the
-- walkway beyond it, 245 to 266, -447 to -470, 81.4 high, until somebody
-- comes: seen in three films of 26 December, ten minutes each. (The stop
-- stood on the platform, sixty yards short, and he was not in sight from
-- there: every leader went down and swam after him at his published place.
-- 19:23:59: Ourdan's five among the Underbog Frenzies, all dead.) From the
-- platform down and across the tank's
-- surface (51) to a crack in its rim, and from the crack a fall of 28 yards
-- into the tunnel, 28% of full health; no other way: under the surface the
-- tank is closed all round (`wb sights 546`, stepped out from his spawn). The
-- landing is clear from every place within a yard of the take-off that is not
-- behind the rim. 390 yards from there to Swamplord Musel'ek, 291 to the last.
-- That one jumps into the water after Ghaz'an and through a crack in the wall
-- is also what Almar's Guides say. Places by the published spawns; not yet run
-- by one of ours, so nothing is said here of what its bosses do.
M.instances.ubog = {
  levels = { 64, 65 },
  name = "The Underbog", map = 546,
  outside = { map = 530, door = { x = 782.9, y = 6741.9, z = -72.5 }, meet = { x = 777.1, y = 6763.5, z = -72.1 }, unchecked = true,
              cut_off = "the door is in a cave under the lake, reached only by diving" },
  exit = { x = 4.0, y = -8.2, z = -2.8 },
  hearth_out = { above = -1000, walk = true },
  -- Hungarfen's mushrooms burst twenty seconds after he plants them, and each
  -- leaves spores about it for as long as the spell's own data say (20 s).
  -- They are ground, no creature: in no list of ours, so the mushroom's own cast
  -- tells of them (mines.lua). Every breath in them adds to a poison that goes on
  -- outside. (Ouldan's five, 2026-12-26 21:04:49 to 21:05:00, from the recording:
  -- the mage walked into one, out, and through two more to the dead boss; 1,072
  -- every two seconds, then 1,597, and dead five seconds after him.)
  clouds = { [34168] = { name = "Spore Cloud" } },
  stops = {
    { boss = 17770, name = "Hungarfen", x = -121.0, y = -389.0, z = 37.5 },
    { name = "Ghaz'an's walkway", x = 235.0, y = -379.3, z = 72.6, visit = true },
    { boss = 18105, name = "Ghaz'an", x = 256.3, y = -458.7, z = 81.4 },
    { name = "the leap through the crack", x = 335.5, y = -477.3, z = 52.1, jump = { x = 348.0, y = -475.5, z = 24.6 } },
    { boss = 17826, name = "Swamplord Musel'ek", x = 289.0, y = -122.0, z = 29.8 },
    { boss = 17882, name = "The Black Stalker", x = 143.0, y = 9.0, z = 27.0 },
  },
}

-- Mana-Tombs (map 557), in the ring of Auchindoun, Terokkar Forest: in by area
-- trigger 4405, out by 4401. The first door of Outland our parties can walk to:
-- by the walking map 4,900 yards from Thrallmar, 4,050 from Honor Hold, with a
-- town of each side on the way (Stonebreaker Hold, Allerian Stronghold). One way
-- through: 165 yards to Pandemonius, 335 on to Tavarok, 440 up to the Prince,
-- 930 back out. Places by the published spawns; not yet run by one of ours, so
-- nothing is said here of what its bosses do.
M.instances.tombs = {
  levels = { 65, 66 },   -- its creatures are 64 to 66: after the Underbog, which begins at 64
  name = "Mana-Tombs", map = 557,
  -- No going in without mana potions: Ouldan's five lost its last boss with a dry
  -- healer who carried none, run after run (our logs, 2026-12-27 to 09:08).
  mana_potions = true,
  outside = { map = 530, door = { x = -3068.1, y = 4942.8, z = -101.0 }, meet = { x = -3104.2, y = 4945.5, z = -101.5 }, unchecked = true },
  exit = { x = 13.0, y = 1.3, z = -0.9 },
  turns = { [18431] = true },   -- Ethereal Beacon: an Apprentice some twenty seconds on (our recording, turns.lua)
  stops = {
    { boss = 18341, name = "Pandemonius", x = -68.0, y = -118.9, z = -1.2 },
    { boss = 18343, name = "Tavarok", x = -321.7, y = -222.2, z = -0.8 },
    { boss = 18344, name = "Nexus-Prince Shaffar", x = -184.4, y = 9.3, z = 16.8 },
  },
}

-- The first member leads and tanks. `escort`: the others run dungeon/escort.lua
-- and say nothing over the bus; their party frames stand in for it. `once`:
-- one run and stop at the end, no reset (a player's own saved instance).
M.parties = {
  { "ragdan", "ragmir", "ragtok", "ragsyn", "ragbol", rest_at_once = true, one_wait_trial = true, instance = "wc",
    cleared = { "sfk", "smgy", "smlib", "smarm" },   -- before next.lua kept such a list
    but = { bfd = "Aku'mai and Old Serra'kis", gnomer = "Grubbis" } },   -- cleared, all but these; Razorfen Kraul was without Roogug
  { "degdan", "degmir", "degzan", "degvar", "degbel", rest_at_once = true, one_wait_trial = true, instance = "dm",
    -- Razorfen Kraul: theirs was without Roogug; whole by the Horde's five on 2026-12-26, and once by either side counts.
    cleared = { "dm", "stocks", "smgy", "smlib", "smarm", "rfk" }, but = { gnomer = "Grubbis" } },
  -- Three temporary fives borrowed from the born groups (the owner, 2026-12-24:
  -- Ragefire Chasm and the Wailing Caverns had no clean run). Each goes back
  -- to its born group after one clean full clear.
  { "husdan", "berbel", "berzin", "desfay", "bertok", instance = "rfc", cleared = { "rfc", "wc", "wcd" } },
  { "baxhil", "baxbel", "bonzin", "dorfay", "durtok", instance = "wc", cleared = { "wc", "wcd", "sfk" },
    but = { bfd = "Aku'mai and Old Serra'kis" } },
  { "guxdan", "nusbel", "delzin", "joxfay", "bexhil", rest_at_once = true, one_wait_trial = true, instance = "wc", cleared = { "wc", "wcd", "dm", "stocks" } },
  -- Two Outland fives, level 61 (the owner, 2026-12-25: Outland dungeons
  -- too): Alliance and Horde, warrior, priest, mage, hunter, warlock.
  { "ouldan", "oulmir", "oultok", "oulsyn", "oulbel", rest_at_once = true, one_wait_trial = true, instance = "ramps", cleared = { "ramps" } },
  { "ourdan", "ourmir", "ourtok", "oursyn", "ourbel", rest_at_once = true, one_wait_trial = true, instance = "ramps", cleared = { "ramps" } },
  { "joel", "arlen", "mira", "rook", "nixwick", instance = "brd", escort = true, once = true },
  -- The raid team's eight fives, level 60 (raid lead). `healer`: who heals, by
  -- name, where the class table says damage. `one_wait_trial` since 28 Dec 2026 (one_wait.lua):
  -- in 93 of their 99 standstills of ninety seconds and more from 27 Dec, 15:00, to 28 Dec,
  -- 02:20, a patrol was waited for, in 77 by two or more of the rules, one after another.
  { "maldan", "malmir", "maltok", "malsyn", "malbel", instance = "brd", raid = true, one_wait_trial = true },
  { "vendan", "venmir", "ventok", "vensyn", "venbel", instance = "strat", raid = true, one_wait_trial = true },
  { "hoxdan", "hoxmir", "hoxtok", "hoxsyn", "hoxbel", instance = "brd", raid = true, one_wait_trial = true },
  { "gardan", "garmir", "gartok", "garsyn", "garbel", instance = "strat", raid = true, one_wait_trial = true, healer = "garmir" },
  { "tibdan", "tibmir", "tibtok", "tibsyn", "tibbel", instance = "strat", raid = true, one_wait_trial = true },
  { "sevdan", "sevmir", "sevtok", "sevsyn", "sevbel", instance = "brd", raid = true, one_wait_trial = true },
  { "nordan", "normir", "nortok", "norsyn", "norbel", instance = "strat", raid = true, one_wait_trial = true },
  { "paxdan", "paxmir", "paxtok", "paxsyn", "paxbel", instance = "strat", raid = true, one_wait_trial = true, healer = "paxmir" },
}

M.roles = { [1] = "tank", [2] = "healer", [5] = "healer" }   -- by class; anyone else deals damage

function M.party_of(name)
  for _, party in ipairs(M.parties) do
    for _, member in ipairs(party) do
      if member == name then return party end
    end
  end
end

return M
