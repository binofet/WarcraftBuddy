-- Data, not behavior: the raid's people and the raid instances. Positions are
-- spawn points and area triggers from the game's own tables.
local instances = include("dungeon/instances")
local M = {}

-- A raid is some of the fives of dungeon/instances.lua, in the order of
-- `tanks`: the first tank leads and holds the boss; each tank's five follows.
-- Told to each member: "raid <key>". The two twenties are the forty in halves,
-- each with four tanks and four healers. `place`: where it is bound, until it
-- stands in another; `need`: with fewer the leader does not go in unless told.
M.rosters = {
  forty = { place = "mc", need = 35, tanks = { "maldan", "vendan", "hoxdan", "gardan", "tibdan", "sevdan", "nordan", "paxdan" } },
  first = { place = "aq", need = 18, tanks = { "maldan", "vendan", "gardan", "paxdan" } },
  second = { place = "aq", need = 18, tanks = { "tibdan", "hoxdan", "sevdan", "nordan" } },
}
local PRIESTS = { "malmir", "venmir", "tibmir", "sevmir" }
local PALADINS = { "hoxmir", "normir", "paxdan" }   -- Kings on all; Might; Wisdom (raid/buffs.lua)

M.tanks, M.members, M.role, M.fives, M.priests, M.paladins, M.healers = {}, {}, {}, {}, {}, {}, {}
M.everyone = {}      -- all of every roster, by name
for _, roster in pairs(M.rosters) do
  for _, tank in ipairs(roster.tanks) do for _, name in ipairs(instances.party_of(tank) or {}) do M.everyone[name] = true end end
end
local function fill(list, from)
  for k in pairs(list) do list[k] = nil end
  for _, v in ipairs(from) do list[#list + 1] = v end
end
-- Who is in the roster of that name? The tables stay the same ones: others hold them.
function M.take(key)
  local roster = M.rosters[key]
  if not roster then return false end
  local members, priests, paladins, healers = {}, {}, {}, {}
  for k in pairs(M.role) do M.role[k] = nil end
  for k in pairs(M.fives) do M.fives[k] = nil end
  for i, tank in ipairs(roster.tanks) do
    local five = instances.party_of(tank)
    M.fives[i] = five
    for slot, name in ipairs(five or {}) do
      members[#members + 1] = name
      M.role[name] = slot == 1 and "tank" or slot == 2 and "healer" or "damage"
      if slot == 2 then healers[#healers + 1] = name end
    end
  end
  for _, name in ipairs(PRIESTS) do if M.role[name] then priests[#priests + 1] = name end end
  for _, name in ipairs(PALADINS) do if M.role[name] then paladins[#paladins + 1] = name end end
  fill(M.tanks, roster.tanks) fill(M.members, members) fill(M.priests, priests) fill(M.paladins, paladins) fill(M.healers, healers)
  M.roster, M.leader, M.need, M.place = key, roster.tanks[1], roster.need, roster.place
  return true
end
M.take("forty")

-- Which half is a group of, going by its names? Nil for the forty, and for too few to tell.
function M.half(name, names)
  for key, roster in pairs(M.rosters) do
    if key ~= "forty" then
      local mine, n, others = {}, 0, false
      for _, tank in ipairs(roster.tanks) do for _, who in ipairs(instances.party_of(tank) or {}) do mine[who] = true end end
      for who in pairs(names) do
        if mine[who] then n = n + 1 elseif M.everyone[who] then others = true end
      end
      if mine[name] and n >= 10 and not others then return key end
    end
  end
end

-- Those that stand up again unless the whole pack falls within about ten
-- seconds: worn down evenly, the healthiest first (Core Hound, five a pack).
-- High Priest Thekal and his two zealots: each stands up again after ten seconds
-- while another lives.
M.together = { [11671] = true, [14509] = true, [11347] = true, [11348] = true }

-- Taken off before any healing: Impending Doom, two thousand after ten seconds
-- (five fell to it together ten seconds after Lucifron was dead).
-- And Gehennas' Curse: three quarters less healing.
-- Shazzrah's: twice the magic damage taken. Geddon's Ignite Mana: the mana
-- burns away and the health with it.
M.deadly = { [19702] = true, [19716] = true, [19713] = true, [19659] = true }

-- A boss's own magic that priests and shamans take off him (Shazzrah's Magic
-- Grounding: less magic damage taken).
M.strip = { [19714] = true }

-- On us while we stand where it burns: out at once, no second look.
M.ground = { ["Rain of Fire"] = true, ["Flamestrike"] = true, ["Poison Cloud"] = true, ["Toxic Vapors"] = true }
-- Whose body poisons the ground where he fell, and how long: Lord Kri, 2,000 a second within 8 yards for 120 seconds (Toxic
-- Vapors 25786, the client's spell data), and a stride of two.
M.rots = { [15511] = { yards = 10, ticks = 480 } }

-- He watches whoever has this (Bloodlord Mandokir's Threatening Gaze).
M.watched = { [24314] = true }

-- On one of us, and it is to stay: Poisonous Blood, or Hakkar drinks and is healed.
-- And Delusions of Jin'do: only who has it sees his shades, and can kill them.
-- And Wyvern Sting (26180, Princess Huhuran): taken off it burns for 3,000 (the guides).
M.keep = { [24321] = true, [24306] = true, [26180] = true }
M.sons = { [11357] = true }            -- kept by a tank until it is time (raid/blood.lua)
M.seen_alone = { [14986] = true }      -- struck by whoever sees it (Shade of Jin'do)

-- On one of us, and it bursts among all near (Living Bomb): away from the rest.
-- Burning Adrenaline (Vaelastrasz) kills whoever has it after 20 s and bursts too.
-- A number: carried away only when so many seconds are left. Vaelastrasz's burns
-- for twenty and doubles what its bearer does, and he is a race.
-- Plague (22997, an Anubisath Guardian's): forty seconds, and all about its bearer suffer.
M.bomb = { [20475] = true, [18173] = 7, [23620] = 7, [22997] = true, [26556] = true }      -- 26556: the same of an Anubisath Defender (Temple of Ahn'Qiraj)
-- No bosses, but each stamps (War Stomp 24375: 15 yards about him by the client's spell data, 15.1 the farthest
-- blow of a record) and stuns whom it strikes: three Death Talon Wyrmguards stamped in the same moment, eight
-- seconds in, 1,155 to 2,311 a blow, and eleven of ours beside them were dead or stunned; the wipe of 30 Dec 21:00.
-- While two or more of a kind live, only the tanks who hold them stand within so many yards (15 and a stride of two).
M.stamps = { [12460] = 17 }
-- Woken with a shot from where we stand, though no boss: walked up to, those three did not stir until the leader
-- was six yards from them, and he was dead two seconds later, 45 yards from the raid (the same pull).
-- And the pack by Firemaw's corner, a Technician, a Spellbinder, a Warlock: walked up to past the devices that slow us, they had
-- the leader dead ten and nine seconds after they woke, far before all who heal (1 Jan 2027 23:06:32, 23:23:11).
M.shot_at = { [12460] = true, [13996] = true, [12457] = true, [12459] = true }
M.kept = { [22997] = true, [26556] = true }      -- not carried off by who has a foe on him: he would bring it along

-- A boss's own fire about him while he stands (Inferno), and his last (Armageddon):
-- nobody within so many yards.
M.burst = { [19695] = 24, [20478] = 30, [25698] = 30, [25699] = 30 }      -- 25699 is what lands of 25698 (a record of 25 Dec 12:39)
-- Who spins, and how far their blades reach: ten yards by the client's spell data (26084, 26686), and a stride of two.
-- The mark is on them for as long as they spin: fifteen seconds on Sartura, eight on her guards. A blow a second.
M.spinners = { [15516] = 12, [15984] = 12, [15249] = 12 }
M.spins = { [26083] = true, [26038] = true }
-- No bosses, but these burst when they are nearly dead: an Anubisath Guardian (Ruins of
-- Ahn'Qiraj, Explode 25698) killed fourteen of us in one moment (24 Dec 15:25). Under a tenth of
-- his health nobody but his tank stays within so many yards, the tank until the burst shows on him.
-- From the client's spell data: the mark (25698) stands on him seven seconds, he is stunned, then
-- 25699 strikes for about 4,690 within 20 yards.
-- The Defenders of the Temple (15277) carry the same powers under other numbers (the guides): four of eight, drawn anew each pull.
M.dying = { [15355] = 30, [15277] = 30 }
-- Pulled only while no other foe is within so many yards of him: a second Guardian on his round
-- joined after 24 s, and both called Warriors, eleven in a minute (24 Dec 15:35).
M.alone = { [15355] = 60, [15277] = 60 }
-- By an aura on him: how far behind the tanks the others stand. His Thunderclap reaches 25 yards
-- and did more than all else, his Shadow Storm strikes those who stand far off.
-- By the cast itself, where no aura tells: Shadow Storm strikes only those beyond melee.
-- The hive's Stinger Charge (25190, 25191) likewise: 59,156 in 32 charges on those who stood back,
-- more than all the wasps' blows, and sixteen dead in a minute (25 Dec 12:09).
-- And the Guardian's "Periodic Shadow Storm" (2148), which he casts as the fight begins, nine
-- seconds before his first storm: in those seconds his Meteor, shared among those it lands on,
-- fell on two and three who stood back and killed them (5,977 and 2,765; four dead in one second
-- at 12:09:14 and six at 12:11:18, 25 Dec).
M.close = { [26546] = true, [26555] = true, [25190] = true, [25191] = true, [2148] = true }
-- The kind of one who carries one power of several (the Anubisath Guardians), known by his first
-- cast and said once: where those who stand back go for it. `in`: to our place (it strikes those
-- far off, or is shared among those it lands on). `out`: that many yards back (it strikes about him).
M.kind = {
  [26546] = { name = "Shadow Storm", go = "in" }, [26555] = { name = "Shadow Storm", go = "in" },
  [24340] = { name = "Meteor", go = "in" },
  [8732] = { name = "Thunderclap", out = 27 },
  -- And by what he casts as the fight begins. The first cast decides, and one with a Meteor as
  -- well cast that before his first Thunderclap: all were called in, he struck them for 43,587
  -- in 67 claps of twenty-five yards, and the half was gone (25 Dec 13:00). So those who stand
  -- back stand back together, and each of the two clumps shares the Meteor that falls on it.
  [2834] = { name = "Thunderclap", out = 27 },
  [22997] = { name = "Plague", out = 27 }, [26556] = { name = "Plague", out = 27 },
  [26554] = { name = "Thunderclap", out = 27 }, [26558] = { name = "Meteor", go = "in" },
}
M.stand_off = { ["Periodic Thunderclap"] = 27, ["Periodic Shadow Storm"] = 0 }

-- A boss's rage that Tranquilizing Shot ends, by spell: Magmadar's is called
-- Enrage in this client, not Frenzy (11:14, 23 Dec 2026: no hunter pressed).
-- Flamegor's and Chromaggus' are called so too (23342, 23128).
-- Hakkar's (24318) by his script, 60 seconds in; whether the shot ends it is not yet seen.
-- Frenzy (8269: half again the damage, 60% faster): Ayamiss low, if it is this one. Her blows on
-- her tank came four in 0.8 seconds at 9%, 330 to 740 each, and it died at 5% with three healers
-- by it (25 Dec 05:36); the aura itself is not yet seen: the leader logs her auras under 30%.
M.calmed = { [19451] = true, [23342] = true, [23128] = true, [24318] = true, [8269] = true, [26051] = true }      -- the last: Princess Huhuran's

-- Killed before the others with them (Flamewaker Healer). And no rain of fire
-- or ice on those who turn it back, and who is it that stops at which shield.
-- And Death Talon Hatchers: left for last among 74 whelps, their Flamestrike
-- burned 30 of the raid to death in 50 seconds (19:08).
-- Jin'do's Powerful Healing Ward and Brain Wash Totem; the larva that eats whom Ayamiss paralysed.
-- These two look at nobody, so no count of who fights us had them: eight totems and
-- every ward stood untouched, 10,000 health for him each three seconds (24 Dec 10:55).
-- And the four totems Nefarian's call makes of our shamans' (14662 to 14666: seen in our recording of 31 Dec 06:58).
M.idle = { [14987] = true, [15112] = true, [14662] = true, [14663] = true, [14664] = true, [14666] = true, [15555] = true }      -- the larva goes for whom Ayamiss paralysed, not seen here yet
-- The wasps of the Ruins before the stingers: whom a wasp has marked (Catalyst) a stinger's charge
-- costs 3,500 instead of 1,500, and a wasp has half a stinger's health.
-- (15247, a Qiraji Brainwasher: takes one of ours, 26079, and burns mana, 26046, by the client's spell data.)
M.first = { [15247] = true, [15630] = true, [15325] = true, [15236] = true, [15355] = true, [15527] = true, [11663] = true, [12468] = true, [14987] = true, [15112] = true, [15555] = true,
  [14662] = true, [14663] = true, [14664] = true, [14666] = true,
  -- A Blackwing Warlock: his Rain of Fire (19717) is cast in no time, so nobody breaks it, and burns ten yards for six seconds.
  -- Two of them did 130,000 of it to 38 of us in 22 seconds, struck last of their pack (Firemaw's corner, 1 Jan 2027 23:23).
  [12459] = true }
M.guarded = { [11663] = true, [11664] = true }
-- Whose fire bursts on everybody close to them, and how far off is safe: Majordomo's Elites, Blast Wave,
-- ten yards. Six of those who fight at arm's length fell within four seconds (25 Dec 22:40:36).
M.blasts = { [11664] = 13 }
M.shields = { ["Magic Reflection"] = "magic", ["Damage Shield"] = "blades" }

-- Casts that are always broken, whoever is fought: the priests about Sulfuron
-- heal each other. And who breaks one: spell, from how far.
-- Drain Life: a Blood Drinker mends 4,200 a second of it, a quarter of its health (Zul'Gurub).
M.broken = { ["Dark Mending"] = true, ["Great Heal"] = true, ["Drain Life"] = true }     -- the second: Jeklik, and Thekal's zealot
M.breaks = { [1] = { { "Shield Bash", 5 }, { "Pummel", 5 } }, [4] = { { "Kick", 5 } }, [7] = { { "Wind Shear", 24 }, { "Earth Shock", 19 } },
             [8] = { { "Counterspell", 29 } }, [2] = { { "Hammer of Justice", 9 } } }

-- Who fills with our mana and bursts when he is full (Obsidian Eradicator, Temple of Ahn'Qiraj). From the client's
-- spell data: Shock Blast (26458) costs 24,000 and does 6,563 to 8,437 to all within 40 yards; his Drain Mana (25671)
-- takes 500 from each it lands on, up to sixteen by the guides, so one cast may fill a third: out from two thirds on.
-- Warlocks take it out of him again (raid/prophet.lua). Not seen in play yet.
M.mana = { [15262] = { ruins = "mana", out = 43, from = 0.66 } }

-- Held by a tank and let be while their master lives (Core Rager).
-- `aside`: how far from where their master is fought they are held.
M.aside = 40      -- his Trust reaches 30 (20553)
-- What piles up on a boss's tank, and at how many another takes him.
-- Kurinnaxx' Mortal Wound: less and less healing, a new one every eight to ten seconds.
-- Shadow of Ebonroc: every blow at who has it heals him, eight seconds.
M.swap = { ["Magma Splash"] = 5, ["Shadow of Ebonroc"] = 1, ["Burning Adrenaline"] = 1, ["Mortal Wound"] = 4 }
M.leave = { [11672] = true }

-- These burst as they die (Firesworn): one at a time, no rain on them all.
M.apart = { [12099] = true }

-- These left a tank rooted as they died (Gurubashi Berserker): said in the log.
M.binds = { [11352] = true }

-- Fire does nothing to these (Flame Imp, Firesworn).
M.fireproof = { [12143] = true, [11669] = true, [12099] = true }

-- Worn against fire by whoever carries them: item, slot. And the potion drunk
-- when a big fire pack or a fire boss is on us.
M.fire_gear = { { 16309, 1 }, { 12905, 14 }, { 17982, 10 }, { 18398, 11 } }
M.fire_potion = 13457
-- And where nothing burns (no fire aura in M.instances), in its place: stamina.
M.cool_gear = { { 19871, 1 }, { 13397, 14 }, { 13373, 10 }, { 18522, 11 } }

-- A stop's marks: `clear`, so many yards short of him we stand and kill what
-- walks by or stands about before going in, but what is within `own` yards of
-- him (40 unless told), which comes with him; `before`, where his tank waits for the others to be in place; `roams`, he walks about: taken
-- where he comes by, and waited for at his place; `wide`, spells
-- and healing from so far off, and no blow while he is at one who is no tank; `fire`, he burns the ground; `fears`; `still`, once alone he
-- is fought as he stands, nobody goes round behind him.
-- A voice, not an enemy (Nefarian's Troops); the trolls in Jin'do's pit, back every twenty seconds.
-- And the Temple's small Scarabs and Scorpions (15316, 15317): fetching one brought a Defender on us, the raid 140 yards
-- back already at the place for it (1 Jan 2027, 08:22:56). Who comes by himself is struck all the same.
M.never = { [15316] = true, [15317] = true, [15514] = true, [15505] = true, [14459] = true, [14826] = true }
M.instances = {
  mc = {
    name = "Molten Core", map = 409, lava = true,
    -- Nearly all that hurts here is fire (Fire Nova, 500 to everyone near an
    -- imp): this one keeps the raid's fire resistance up.
    aura = { hoxmir = "Fire Resistance Aura" },
    -- Trigger 3529, the window beside Lothos Riftwaker inside Blackrock
    -- Mountain. We cannot take it: the walkable ground ends 22 yards short and
    -- the last step is a jump (five stood there, 23 Dec 2026 09:08).
    outside = { map = 0, door = { x = -7512.2, y = -1034.8, z = 177.2 }, meet = { x = -7538.5, y = -1063.5, z = 181.0 } },
    -- Trigger 2886, the Molten Bridge at the far end of Blackrock Depths,
    -- twenty yards across: whoever is near it walks in.
    bridge = { map = 230, door = { x = 1098.0, y = -466.5, z = -103.0 }, back = { x = 1118.0, y = -461.5, z = -102.8 } },
    arrive = { x = 1091.9, y = -467.0, z = -105.1 },
    -- Hot coals in the floor of Majordomo's room: walked over on the way to the
    -- chest, and all forty were dead in seven seconds (15:20).
    avoid = { { 736.7, -1176.6, 17 } },
    exit = { x = 1115.2, y = -463.0, z = -95.0 },
    stops = {
      { boss = 12118, name = "Lucifron", still = true, x = 1037.0, y = -986.3, z = -181.5 },
      { boss = 11982, name = "Magmadar", fire = true, fears = true, x = 1144.6, y = -1020.5, z = -185.7 },
      -- Two Flamewakers with him, and he rains fire on where people stand.
      { boss = 12259, name = "Gehennas", fire = true, still = true, x = 898.1, y = -545.9, z = -203.4 },
      -- Eight Firesworn with him; each bursts where it dies.
      { boss = 12057, name = "Garr", still = true, clear = 90, x = 691.0, y = -498.4, z = -214.3 },
      -- Walks about. Living Bomb on one of us, Inferno about himself.
      { boss = 12056, name = "Baron Geddon", still = true, clear = 90, own = 20, roams = true, hot = true, burst = 24, x = 747.5, y = -981.7, z = -178.4 },
      -- Alone. Blinks into the raid and bursts there, 30 yards about him and
      -- the body of whoever is hit (19712); his tank fetches him.
      { boss = 12264, name = "Shazzrah", still = true, clear = 90, own = 20, wide = 35, sweep = { x = 655, y = -812, z = -208 }, x = 587.3, y = -802.0, z = -205.2 },
      -- Four priests with him, who heal: they first.
      { boss = 12098, name = "Sulfuron Harbinger", still = true, clear = 90, own = 25, x = 601.1, y = -1179.1, z = -195.9 },
      -- Two Core Ragers with him, whole again at half: held, not killed; they die with him.
      { boss = 11988, name = "Golemagg", still = true, clear = 90, own = 27, quake = 0.11, quake_reach = 21, x = 793.2, y = -998.3, z = -206.8 },
      -- There once the seven are dead. He is not killed: he gives up when his
      -- eight are, four who heal (first) and four Elites.
      { boss = 12018, name = "Majordomo Executus", still = true, clear = 90, own = 40, yields = { [11663] = true, [11664] = true }, eight = 8,
        x = 759.5, y = -1173.4, z = -119.0 },
      -- Majordomo, beaten, waits by the lava: spoken to, he calls Ragnaros, who
      -- can be struck half a minute later. He stands in the lava and stays there:
      -- the raid goes to him.
      { boss = 11502, name = "Ragnaros", still = true, rooted = true, talk = 12018, hot = true, wide = 31,
        -- Wrath: 1,000 and a throw within 25 yards; with nobody at him, 6,000 on
        -- his tank every four seconds: two tanks stay up, at the nearest ground.
        -- His blows throw people 10 to 40 yards, and round most of him that is
        -- into the lava, from which no way leads back (14:56: Maldan, both to
        -- the east and the south of him). To the west and south-west (185 to 250
        -- degrees) the ground goes back 60 yards: everybody is there.
        body = { x = 838.3, y = -831.5 }, arc = { z = -229.0, clumps = {
          -- His Might: 2,000 to all within 20 yards of one with mana, whom he
          -- picks. Four clumps that far from one another and from the tanks;
          -- the last, behind, healers only.
          { at = 187, off = 31, "maltok", "malsyn", "vensyn", "venbel", "malbel", "norsyn", "normir" },
          { at = 225, off = 32.7, "gartok", "garsyn", "garbel", "paxtok", "paxsyn", "sevsyn", "garmir" },
          { at = 263, off = 29, "tibbel", "hoxtok", "tibtok", "sevtok", "norbel", "malmir" },
          { at = 206, off = 50, "venmir", "paxmir", "tibmir", "sevmir", "hoxmir" } } },
        wait = { x = 796.5, y = -861.0, z = -229.0 },     -- 51 yards: he goes for whoever is within about 35
        stand = { x = 830.4, y = -840.8, z = -230.0 },   -- where the ground ends, 13 yards from him: a blow reaches (14:47)
        rim = { { { x = 830.4, y = -840.8, z = -230.0 }, { x = 833.3, y = -840.2, z = -230.0 }, { x = 835.7, y = -841.2, z = -230.0 } },
                { { x = 830.4, y = -840.8, z = -230.0 }, { x = 833.3, y = -840.2, z = -230.0 }, { x = 835.7, y = -841.2, z = -230.0 } } },
        x = 848.9, y = -812.9, z = -229.6 },
      -- What Majordomo leaves, where he was fought: opened by the leader, rolled for as any loot.
      { boss = -1, chest = true, name = "the Cache of the Firelord", x = 764.3, y = -1191.3, z = -119 },
    },
  },
  bwl = {
    name = "Blackwing Lair", map = 469,
    dry_door = true,      -- no fire potion at its door: it lasts two minutes and nobody burns by then
    -- Worn in here by whoever carries one, and nowhere else (cloak.lua): Shadow Flame's burn, 1,750 a second
    -- for ten, killed the tank in all three tries at Firemaw (27 Dec).
    cloak = 15138,
    dark = true,      -- Shadow Flame is shadow: the priests' prayer against it
    -- The hall before Broodlord burns, he does and the three after him: two, should one fall.
    aura = { hoxmir = "Fire Resistance Aura", normir = "Fire Resistance Aura" },
    -- No way in on foot yet: nobody outside is sent anywhere. The place where one
    -- comes in (-7673 -1107) is also the way out: nobody gathers there (15:42).
    out = { x = -7673.0, y = -1107.0 },
    outside = { map = -1, door = { x = 0, y = 0, z = 0 }, meet = { x = 0, y = 0, z = 0 } },
    arrive = { x = -7640.0, y = -1080.0, z = 408.7 },
    -- Set down here instead once the way up is clear: each gathers at the nearer of the two.
    -- Fifty yards behind the ramp, round the corner: a Hatcher walks down to its
    -- top, and four times it found us there drinking (00:50, 01:07, 01:29, 01:31).
    arrive_too = { x = -7540.0, y = -953.0, z = 428.2 }, exit = { x = -7672.6, y = -1107.2, z = 396.6 },
    -- The hall above the stairs beyond Firemaw: six packs, their casters at the top and in sight of each other. We ran
    -- up to them, a second pack joined, and 23 of them had all forty dead in 38 seconds; of the damage a third each was
    -- the Technicians' bombs and the Warlocks' Rain of Fire (27 Dec 21:49). Fought at the west side of the room below,
    -- where nothing of that hall is in sight (`wb sights` to eight places in it): who casts has to come down to us.
    -- `low`: the whelps' hall lies at 440 and the ramp at 428, this room at 449. `hidden`: all but the leader stay there
    -- while he fetches, and nobody goes up (ruins.lua).
    open = { { x = -7440.0, y = -915.0, wide = 68, low = 445, hidden = true, anchor = { x = -7512.0, y = -980.0, z = 449.2 } },
             -- The two packs by Firemaw's corner come back within 18 minutes, and with him dead his stop no longer says where they are
             -- met: on our way the fourteen killed fourteen (2 Jan 2027 01:23). Here the same ones had killed nobody (00:17).
             -- `high`: Chromaggus' room lies over there at 477.
             { x = -7535.0, y = -1050.0, wide = 30, low = 445, high = 460, anchor = { x = -7589.0, y = -1063.0, z = 449.2 } } },
    stops = {
      -- Grethok and two guards at the orb first; then the eggs (raid/orb.lua)
      -- while mages, warriors and dragonkin come in from eight places; then he.
      { boss = 12435, name = "Razorgore the Untamed", still = true, x = -7613.1, y = -1026.5, z = 413.9, orb = {
          at = { x = -7615.0, y = -1027.0, z = 413.9 },
          -- The eggs gone, he is held down in the hall, thirty yards from those who heal and shoot (his stomp).
          tank = { x = -7590.0, y = -1052.0, z = 408.7 }, back = { x = -7613.1, y = -1026.5, z = 413.9 },
          -- No pets: a hand with one gets no answer. Two take turns, the others stand in.
          hands = { "maltok", "vensyn", "garsyn", "tibbel", "norbel", "ventok", "sevbel", "hoxsyn", "tibsyn" },
          keepers = { "vendan", "hoxdan", "gardan", "tibdan", "paxdan" },
          guards = { [12557] = true, [14456] = true },
          eggs = {
            { -7549.5, -1070.0, 408.5 }, { -7554.4, -1061.5, 408.5 }, { -7563.1, -1088.7, 413.4 }, { -7564.9, -1058.9, 408.5 }, { -7566.0, -1045.9, 408.5 },
            { -7568.3, -1097.7, 413.4 }, { -7568.6, -1086.6, 413.4 }, { -7569.4, -1079.7, 413.4 }, { -7572.5, -1095.0, 413.4 }, { -7576.9, -1083.7, 413.4 },
            { -7577.8, -1036.0, 408.5 }, { -7578.6, -1089.9, 413.4 }, { -7579.5, -1051.5, 408.2 }, { -7580.8, -1067.3, 408.5 }, { -7584.7, -1075.8, 408.5 },
            { -7586.4, -1024.4, 408.5 }, { -7588.8, -1053.8, 408.2 }, { -7592.4, -1010.8, 408.5 }, { -7592.4, -1035.7, 408.2 }, { -7594.4, -1102.9, 408.5 },
            { -7597.5, -1094.5, 408.5 }, { -7599.0, -1044.8, 408.2 }, { -7601.1, -1077.1, 408.2 }, { -7604.4, -1060.2, 408.2 }, { -7609.9, -1035.1, 408.5 },
            { -7611.6, -1020.3, 413.4 }, { -7618.1, -1069.3, 408.5 }, { -7619.8, -1058.9, 408.5 }, { -7626.7, -1011.7, 413.4 }, { -7628.3, -1044.6, 408.5 },
          } } },
      -- Lies there at 30% of his health and is spoken to: a minute of speech, then
      -- he goes for whoever spoke. A race: Burning Adrenaline on one of us every
      -- 15 seconds, two with mana and then his tank (M.bomb).
      { boss = 13020, name = "Vaelastrasz the Corrupt", talk = 13020, x = -7498.0, y = -1016.0, z = 408.7,
        -- His breath took seventeen at once (16:35), and no taunt holds him: all but his tank wait on his
        -- flank before he is pulled (raid.lua, `staged`). His tank sets out from `from` and holds him where
        -- they meet: walked back with him unstruck, and he went for the first who healed (17:06).
        from = { x = -7526.0, y = -1012.0, z = 408.8 }, stand = { x = -7497.0, y = -1015.0, z = 408.7 }, wait = { x = -7494.0, y = -983.0, z = 408.8 },
        -- The other tanks strike from the side away from the raid: he turns to one of them the moment the
        -- first is dead, and his next breath took eighteen (17:26). That one goes to the first one's place: his
        -- tail then points past the raid, not at it.
        -- Two posts, by turns: seven on one spot shared every breath and Cleave, and all fell in thirty seconds (17:41).
        flank = { x = -7490.0, y = -1027.0, z = 408.8 }, flank2 = { x = -7503.0, y = -1024.0, z = 408.8 },
        -- Whoever burns goes here at once, behind him and well off everyone, and fights on from there:
        -- they die of it sooner than its twenty seconds, and nine died of one (17:20).
        -- The next one burns before the last is dead, and the one's end was the other's (17:32): two places.
        burn = { x = -7470.0, y = -1000.0, z = 408.8 }, burn2 = { x = -7466.0, y = -1028.0, z = 408.8 },
        -- His first Cleave comes ten seconds after he is met, just as the blades ran past his tank: three dead of
        -- it in each of three tries. They come after it.
        blades = 22 },
      -- A place on the way: the two packs on the ramp are fought before the hall of whelps and devices.
      { boss = -2, name = "the top of the ramp", x = -7540.0, y = -953.0, z = 428.2 },
      -- At the end of a hall where 160 whelps come back every half minute: no rest and no fetching on
      -- the way, the raid walks on and fights what comes (raid.lua, `march`: from the first yard to so near him).
      { boss = 12017, name = "Broodlord Lashlayer", careful = true, under_second = true, x = -7574.0, y = -1034.0, z = 449.2, march = { x = -7540.0, y = -953.0, z = 428.2, near = 50,
          -- The small ones, who come back as fast as they fall: walked through, not stood for (45 yards in nine minutes, 18:35).
          small = { [14022] = true, [14023] = true, [14024] = true, [14025] = true } },
        -- What slows all who walk there; a rogue switches one off for half a minute to two.
        device = 179784, wide = 23, edge = 27, passer = 11983,
        -- The three whose twenty yards cover where those who mend and cast stand, all beyond his Blast Wave: each
        -- a rogue's for the whole fight. They come back within two minutes, and with them on a Frostbolt took
        -- 4.5 s and not 2.5, a Flash of Light 2.6 and not 1.45 (25 Dec 19:05, down to 38%).
        -- Where the three stand: off his Blast Wave, and in sight and reach of theirs (the first two of
        -- -7620 -1076, -7628 -1095 and -7638 -1081, the third of -7596 -1080).
        quiet = { { x = -7624, y = -1087 }, { x = -7628, y = -1082 }, { x = -7596, y = -1094 } },
        -- His tank has the room's north-west corner at its back (he throws it off, and half his anger is gone
        -- with it), sixty yards from where he stands: east of him are eight more, and fought at his own place they
        -- came as well, 90,000 of fire in fifteen seconds (20:58). The raid south of him, off his cleave and his
        -- Blast Wave (20 yards all round, 2700 to each: thirty stood in it, 20:00). No taunt takes him; until all are there nobody goes to him.
        -- Twenty-five yards farther west than before: Firemaw turns at -7534 -1036 every hundred seconds, 48
        -- yards from the old place (-7582 -1041), and on his third pass he did not turn but walked into
        -- the fight: Shadow Flame, seventeen dead in two seconds (24 Dec 18:43). Now 77 and 100 yards from his turn.
        before = { x = -7610.0, y = -1066.0, z = 449.3 }, stand = { x = -7606.0, y = -1062.0, z = 449.3 }, wait = { x = -7614.0, y = -1097.0, z = 449.2 } },
      -- Firemaw walks a round and turns at -7534 -1036, seventy-seven yards from where Broodlord was
      -- held, once in a hundred seconds (seen from there on 24 Dec). So he is his own `passer`: all in
      -- their places in Broodlord's room first, and fetched when his round brings him within `near_us`
      -- of the tank's place, coming. With the place of that night 109: he turned 76 from it and 46 from where the tank waits; the tank runs
      -- seven yards a second and he walks five (raid-maldan.log, 27 Dec 03:36 to 03:38), so in the 6.6
      -- seconds the tank needs he walks 33, and they meet at the turn. At 82 he had turned and was gone.
      -- The raid waits east of the place Broodlord was held, not south: ahead of him on his way in thirty-two
      -- died in four seconds, 36 degrees off his heading (27 Dec 03:55:01).
      -- That place has no wall nearer than twenty-seven yards (`wb sight`): each Wing Buffet throws the tank
      -- thirty, he follows and turns, and his Shadow Flame takes those he passes (lost at 44%, 04:07).
      -- The corner at -7610 -1036 was worse (79%, 04:19): its wall is north-west, he comes in from the east, and
      -- the tank was thrown west along it. Wanted: a wall straight behind the tank on the line he comes by.
      -- That is the corner at -7571 -1025 (27 Dec, `wb sight` and `wb route` over all 1,013 floor points): of
      -- a throw along his line and up to thirty degrees to either side nothing is left, for the wall is there.
      -- `aside` lies 68 yards from his round and beyond his breath all the way in; `wait`, 32 yards from it, is
      -- 120, 102 and 83 degrees off him if he stops 5, 8 or 12 yards short of the tank, and the way there 96,
      -- 82 and 70. No one place is safe for both.
      -- near_us 50: he turns 39 from the corner, and in the three seconds left the tank is within a shot's thirty.
      -- hot: his Flame Buffet (23341) did 437,000 of some 640,000 to us in five minutes twenty, every fire potion left in the bags
      -- (2 Jan 2027 00:20 to 00:25). tight: the wall is at his tank's back at the place itself; two yards beside it, at -7572 -1027,
      -- there is none for 39 yards by `wb sight`, and his wing beat threw our first tank 37. 1.7: the floor ends at -7571.7 -1026.1, 1.3 from it.
      { boss = 11983, name = "Firemaw", breath = 22539, flame = 22682, hot = true, tight = 1.7, careful = true, passer = 11983, near_us = 50, shot = true, x = -7606.0, y = -1085.0, z = 449.2,
        march = { x = -7540.0, y = -953.0, z = 428.2, near = 50, small = { [14022] = true, [14023] = true, [14024] = true, [14025] = true } },
        before = { x = -7571.0, y = -1025.0, z = 449.3 }, stand = { x = -7571.0, y = -1025.0, z = 449.3 },
        turn = { x = -7534.0, y = -1036.0 }, aside = { x = -7601.0, y = -1070.0, z = 449.2 }, wait = { x = -7574.0, y = -1052.0, z = 449.3 },
        -- Not seen from where he stands (wb.sight from -7574 -1029 over a grid of four yards, 27 Dec 21:22): 56 yards from
        -- him, 32 from `wait`. At twelve: the first of us died at the fifteenth (21:15:00), and the way there takes one more.
        hide = { x = -7586.0, y = -1082.0, z = 449.2, spell = 23341, at = 12 } },
      -- On to the drakes above: three places on the way there (`wb route` from his corner to Ebonroc, 310 yards),
      -- so that what stands beside it is fought from a known place. Who is there: the public spawn list.
      { boss = -3, name = "the laboratories", x = -7509.3, y = -1002.7, z = 449.1 },
      { boss = -4, name = "the stairs", x = -7481.6, y = -929.1, z = 458.7 },
      -- The middle of the hall, 60 yards from where Ebonroc turns.
      { boss = -5, name = "the hall below the drakes", x = -7446.0, y = -912.0, z = 465.5 },
      -- Ebonroc walks from -7358 -994 down into this hall and turns at -7414 -963 (public waypoints). His tank stands
      -- in the hall's east corner, 30 yards from that turn: of a throw in any direction from 330 to 90 degrees nothing
      -- is left within 2 to 4 yards (`wb sights`, 27 Dec), and he comes along 41 to 53. near_us 45: at -7418 -977, the
      -- point before his turn, he is 43 from the tank. `wait` is 114 degrees off him once he stands, 34 yards from the
      -- tank. `flank`: the other tanks in the same pocket. At Firemaw they stood behind him, on our side: one took him
      -- over there, was thrown 36 yards into us, he turned after it, and twelve died of one breath (27 Dec 21:30:31).
      { boss = 14601, name = "Ebonroc", breath = 22539, flame = 22682, careful = true, passer = 14601, near_us = 45, shot = true, x = -7436.0, y = -924.0, z = 465.5,
        before = { x = -7391.0, y = -943.0, z = 465.5 }, stand = { x = -7391.0, y = -943.0, z = 465.5 },
        flank = { x = -7390.0, y = -944.5, z = 465.5 }, wait = { x = -7424.0, y = -936.0, z = 465.5 },
        -- Until he is fetched we wait 45 yards from his turn; three Wyrmguards live beside the corner and come first.
        turn = { x = -7414.0, y = -963.0 }, aside = { x = -7436.0, y = -924.0, z = 465.5 },
        -- Each of the three at a place of its own, 18 to 36 yards from the next, and the raid 28 to 32 from all of them:
        -- their stamp reaches 15 (`stamps`, above); 42 and more from Ebonroc's turn. The ground by `wb route`.
        guards = { entry = 12460, at = { { x = -7436.0, y = -924.0, z = 465.5 }, { x = -7448.0, y = -938.0, z = 465.3 }, { x = -7430.0, y = -906.0, z = 465.3 } },
          back = { x = -7460.0, y = -908.0, z = 465.5 } } },
      -- Flamegor stands still at the hall's upper end (public spawn list), 97 yards from Ebonroc's corner by `wb route`, and
      -- comes down the same last stretch (-7407 -968 to -7391 -943). So Ebonroc's places serve: we wait in the hall, and
      -- the leader goes up to where he `lies`, wakes him with a shot and is back at the corner before him. His rage is
      -- shot away (calmed, above). Not yet tried: how far he strikes our leader on the way.
      { boss = 11981, name = "Flamegor", breath = 22539, flame = 22682, careful = true, near_us = 45, shot = true, x = -7436.0, y = -924.0, z = 465.5,
        lies = { x = -7407.9, y = -1031.0, z = 477.4 },
        before = { x = -7391.0, y = -943.0, z = 465.5 }, stand = { x = -7391.0, y = -943.0, z = 465.5 },
        flank = { x = -7390.0, y = -944.5, z = 465.5 }, wait = { x = -7424.0, y = -936.0, z = 465.5 },
        aside = { x = -7436.0, y = -924.0, z = 465.5 } },
      -- Chromaggus is shut in a pen at the room's north-west corner (public spawn list); a lever at its south-west one opens
      -- it (public object list, 179148). Held beside the room's own door, all others twelve yards from him.
      { boss = 14020, name = "Chromaggus", careful = true, near_us = 45, shot = true, x = -7464.0, y = -1052.0, z = 476.7,
        -- Three more Wyrmguards stand before the room's door (public spawn list). Met as any pack on the way they had our
        -- first tank dead three seconds after they were on it (30 Dec 22:50:26). Held 21, 23 and 42 yards apart in the hall
        -- outside, 28 to 49 from where they stand, the raid 26 to 34 from each; ground and sight by `wb route`, `wb sights`.
        guards = { entry = 12460, first = true, at = { { x = -7420.0, y = -1030.0, z = 477.2 }, { x = -7402.0, y = -1044.0, z = 477.2 }, { x = -7426.0, y = -1010.0, z = 477.2 } },
          back = { x = -7400.0, y = -1010.0, z = 477.2 } },
        lies = { x = -7515.3, y = -1029.6, z = 476.7 }, lever = { entry = 179148, gate = 179116, x = -7510.0, y = -1092.0, z = 476.6 },
        before = { x = -7470.0, y = -1044.0, z = 476.8 }, stand = { x = -7470.0, y = -1044.0, z = 476.8 },
        wait = { x = -7464.0, y = -1052.0, z = 476.7 }, aside = { x = -7464.0, y = -1052.0, z = 476.7 },
        -- No wall helps: all thirty-nine stood behind the pillar at the room's door, which `wb sights` calls blind to him,
        -- and his first breath struck all thirty-nine (30 Dec 23:34:03). So nobody leaves off for it. He had 38,413 of
        -- 1,831,958 left in that try. `hot`: Incinerate, 1,500 to 5,600 on each every minute. `sand`: raid/pen.lua.
        -- `weak`: raid/school.lua. `keeps`: no blow of his halves his holder's threat, as Broodlord's does.
        hot = true, breaths = true, sand = true, keeps = true,
        weak = { [22277] = "fire", [22278] = "frost", [22279] = "shadow", [22280] = "nature", [22281] = "arcane" } },
      -- Nefarian: Lord Victor Nefarius on his throne (public spawn list and object list) is spoken to, sends waves from two
      -- doors, and comes himself when 42 of them are dead (the guides). `waves`: where those are met, twelve yards before
      -- the throne and beside it. `aside`: behind the throne, whose front looks to 33 degrees (public object list); raid/throne.lua.
      -- `stand`: 58 yards out before the throne, so that he looks away from us on it; `wait` is 40 from there, as far as
      -- a heal reaches and about as far from him as his roar (35, Spell.dbc 22686), for he stands on our side of his tank. All of it ground by `wb route`. Not yet tried.
      -- `untaunted`: a dozen taunts turned nothing (31 Dec 06:20:41).
      { boss = 11583, name = "Nefarian", talk = 10162, careful = true, keeps = true, untaunted = true, breath = 22539, flame = 22682, fears = true, roar = 22686,
        x = -7552.0, y = -1237.3, z = 476.9,
        waves = { all = 42, stand = { x = -7576.0, y = -1253.5, z = 480.0 }, wait = { x = -7589.0, y = -1255.0, z = 481.2 } },
        stand = { x = -7540.0, y = -1227.5, z = 477.4 }, wait = { x = -7573.0, y = -1250.5, z = 479.5 },
        -- At a fifth of his health all who fell in his waves get up again as bones, and where they fell was where all of us
        -- then stood (-7573 -1250): 49 rose in one second, 43 of them within twelve yards of here, two and three mages
        -- were dead in as many seconds and his tanks after them (31 Dec 08:08:35 and 08:27:36). So all but the tanks go
        -- to `off_bones`, thirty yards from it, and the tanks he does not need wait on it. He lost 0.4% a second there: `at` is ten
        -- seconds before, `leave` twenty-five. Not from the start: as all walked over there his first breath struck 23 of
        -- us, for five and two in the tries before, and his tank was dead 39 seconds after he landed (08:42:25).
        off_bones = { x = -7562.0, y = -1268.6, z = 476.9 },
        bones = { entry = 14605, at = 0.24, leave = 0.30, rain = 0.213, wall = 0.208, x = -7575.0, y = -1240.0, z = 477.0 },
        aside = { x = -7592.5, y = -1264.5, z = 481.2 } },
    },
  },
  -- The two for twenty. Places are the spawn points, what the bosses do is from
  -- the public AzerothCore scripts: nobody has stood here yet. What a boss needs
  -- that this policy cannot do is said at his stop as "NOT BUILT".
  zg = {
    name = "Zul'Gurub", map = 309, aura = {},
    outside = { map = 0, door = { x = -11915.8, y = -1236.4, z = 96.2 }, meet = { x = -11916.3, y = -1208.4, z = 92.3 } },
    -- Where one comes in is ten yards from the way out: gathered eighteen yards further in.
    arrive = { x = -11916.5, y = -1248.5, z = 92.5 }, exit = { x = -11917.0, y = -1221.0, z = 97.6 },
    stops = {
      -- Each of the five priests dead takes a strength from Hakkar.
      -- Four cobras by him. His Holy Wrath (23979) springs from his tank to the next, up to fifty, each
      -- 1.3 times the last: thirteen who healed and shot stood fourteen yards behind and died of one (08:08).
      -- So they stand off from the first (`packed`: so far behind where he is brought, his cobras up or not).
      -- At half he is a snake: all anger forgotten, and a cloud of poison where he stands, ten seconds.
      { boss = 14507, name = "High Priest Venoxis", wide = 24, packed = 26, stays = true, cloud = { yards = 8, ticks = 44 }, x = -12029.8, y = -1707.9, z = 39.4 },
      -- Flies first, six bats every half minute; at half she lands, all anger forgotten: fear, and a
      -- heal every 25 seconds, broken (M.broken).
      { boss = 14517, name = "High Priestess Jeklik", fears = true, x = -12291.9, y = -1380.1, z = 144.9 },
      -- A minute as a troll, a minute as a spider: her webs take her tank's anger away and she charges one with mana.
      { boss = 14510, name = "High Priestess Mar'li", x = -12326.5, y = -1577.1, z = 133.6 },
      -- Bloodlord Mandokir comes down when this one is dead, and not before.
      { boss = 11391, name = "the Vilebranch Speaker", x = -12196.3, y = -1948.4, z = 130.4 },
      -- Watches one of us: M.watched.
      { boss = 11382, name = "Bloodlord Mandokir", x = -12196.3, y = -1948.4, z = 130.4 },
      { boss = 14509, name = "High Priest Thekal", x = -11700.8, y = -1998.9, z = 62.4 },
      -- Only once the Gong of Bethekk is struck. Her Mark calls panthers to whoever has it.
      -- Prowlers (15101) come every six seconds without end, fifteen a side: she first, they when four
      -- and more are up. At 30 seconds she vanishes for nearly a minute; they keep coming.
      { boss = 14515, strike = 180526, small = { [15101] = true }, name = "High Priestess Arlokk", x = -11569.2, y = -1627.9, z = 41.3 },
      -- Not needed for Hakkar. Shades that only the bewitched see: that one kills them (M.seen_alone).
      -- Who stands about comes first: nine of them, 99 yards off, joined in when he was fought by the pit (24 Dec).
      { boss = 11380, clear = 75, own = 25, small = { [14986] = true }, name = "Jin'do the Hexxer", x = -11515.8, y = -1275.5, z = 79.7 },
      -- Every 90 seconds he drinks from up to twenty of us, and is healed by all who do not carry
      -- Poisonous Blood (M.keep). A Son of Hakkar (11357) leaves a cloud of it where he falls; two
      -- are back after a minute. One is fetched and killed among us in time (raid/blood.lua).
      { boss = 14834, name = "Hakkar", blood = { every = 90, son = 11357, cloud = 14989, aura = 24321, fetchers = { "malbel", "paxsyn", "tibtok", "sevsyn", "hoxtok" },
          -- Only the eastern one: the raid comes up that way and clears it. (The other: -11836 -1597 40.8.)
          posts = { { x = -11740.1, y = -1587.8, z = 40.8 } } },
        -- Below 52 he goes home whole: held on his platform, flat for 36 yards about him (53 to 55), and never led down the ramps.
        -- The pack at the head of the western ramp walks across his platform: it came into the fight at
        -- 80 seconds and killed two tanks (24 Dec 11:58). Along the southern edge to it, before him.
        clear = 60, own = 14, sweep = { x = -11812.0, y = -1688.0, z = 53.2 },
        stand = { x = -11781.0, y = -1667.0, z = 53.1 }, wait = { x = -11774.0, y = -1683.0, z = 53.0 }, x = -11787.4, y = -1649.3, z = 54.1 },
    },
  },
  aq = {
    name = "Ruins of Ahn'Qiraj", map = 509, aura = {}, thrifty = true,
    walk_back = true,      -- a ghost walks in at the door and stands up there (29 and 30 Dec)
    -- Ossirian's field, where the Anubisath Guardians walk: fought on the ramp we came up by.
    open = { { x = -9320.0, y = 1920.0, wide = 130, anchor = { x = -9152.0, y = 2090.7, z = 47.0 } } },
    -- Below the ledge at the field's ramp lies twenty yards of ground the walking map joins to
    -- nothing; a step aside from the ledge lands on it, and three stood there seven minutes
    -- (25 Dec 01:18). The slope between can be walked: two plain steps, and from the second the
    -- walking map has a whole way again. (The second landing at 59.7 was refused from 54.5, a wall
    -- in the way; at 60.5 it took, and both who stood there walked on to the raid, 01:36.)
    ways_out = { { x = -9170, y = 2038, within = 25, steps = { { x = -9166.5, y = 2045.5, z = 54.5 }, { x = -9162.0, y = 2054.5, z = 60.5 } } } },
    apart = true,      -- apart: every pack is fought back where we came from, packs on their rounds joined three fights of four
    outside = { map = 1, door = { x = -8424.9, y = 1508.7, z = 32.0 }, meet = { x = -8405.0, y = 1494.0, z = 24.7 } },
    arrive = { x = -8446.6, y = 1522.8, z = 31.9 }, exit = { x = -8419.6, y = 1504.3, z = 31.7 },
    stops = {
      -- raid/ruins.lua does what each `ruins` names. None of it seen in play yet (24 Dec 2026).
      -- Sand traps under one of us, five seconds before they burst. Enraged from 30%.
      { boss = 15348, name = "Kurinnaxx", still = true, ruins = "trap", x = -8822.2, y = 1625.8, z = 19.8 },
      -- Seven officers with their men, one lot after another, then he. Whichever lot is met calls
      -- the next when it is dead, or after two minutes: Lieutenant General Andorov (15471) need not be
      -- spoken to. His Thundercrash takes half of everyone's health, and all anger is forgotten.
      -- He comes by himself after the last lot. Held where the lots are met: 45 yards farther west
      -- two Qiraji Gladiators came into it, 50,000 health each (24 Dec 14:42).
      { boss = 15341, name = "General Rajaxx", comes = true, thrift = 0.4, clear = 105, own = 8,
        lots = { [15391] = true, [15392] = true, [15389] = true, [15390] = true, [15386] = true, [15388] = true, [15385] = true },
        -- Eighteen yards farther from the rim in the north-east (about -8960 1585, 25 high): his
        -- Thundercrash threw ten of twenty up there, whence no way leads down, two healers among
        -- them, and four tanks died in a minute (24 Dec 16:01).
        stand = { x = -9000.0, y = 1545.0, z = 22.3 }, wait = { x = -8980.0, y = 1548.0, z = 21.6 }, x = -9129.7, y = 1602.5, z = 26.5 },
      -- Drinks our mana from nothing; when his is full, he bursts. Stone every 90 seconds, with three
      -- Mana Fiends: they dead, he wakes. Mana Burn and Drain Mana hold it down.
      -- clear: a Flesh Hunter that walks about came to one of us who had stepped out of his burst, at 72
      -- seconds; it took what we had against him and struck more than he (27 Dec 00:03, all dead, he at
      -- 33%). Fought 49 yards from his place (-8841 2211), stepped out 49 more (ruins.lua ERUPTS): from
      -- 75 short of him, whatever is within 85 of there comes first.
      { boss = 15340, name = "Moam", still = true, ruins = "mana", race = 90, clear = 75, x = -8845.5, y = 2260.1, z = 21.5 },      -- race: his mana fills in ninety seconds
      -- Runs after one of us, faster and faster. An egg (15514) broken beside him by us takes 7% of
      -- his health, until 20%: then his shell is off and he is fought like any other.
      { boss = 15370, name = "Buru the Gorger", still = true, ruins = "eggs", x = -9236.0, y = 1234.1, z = -63.7 },
      -- In the air until 70%: only bows and spells reach. Then all anger is forgotten.
      -- via: the map has no whole way to her from the way in; the partial one ends in the hive at
      -- -9333 1382, 409 yards short, and a half walked to that dead end (25 Dec 04:20). By the field
      -- and the island at its far side, where plain steps (ways_out) carry on.
      -- clear, as before Moam: a pack of five (three Wasps, two Stingers) stood 83 yards from her and 47
      -- from us, came in the same second as she and did about half of all we took in seventy seconds; seven
      -- were dead before she was at half, all at 18% (30 Dec 01:29:19 to 01:33:34). Before both wins it had
      -- been killed first, at -9612 1622 (25 Dec).
      { boss = 15369, name = "Ayamiss the Hunter", air = 0.71, steady = true, race = 60, clear = 75, x = -9719.6, y = 1514.8, z = 27.6,
        via = { x = -9170, y = 2038, z = 50, name = "the field" } },
      -- Too strong for any tank until a crystal (object 180619) is used beside him, and again when it
      -- wears off. One of the runners uses them, his tank leads him from one to the next.
      { boss = 15339, name = "Ossirian the Unscarred", still = true, escort = true, look = { x = -9406, y = 1880, z = 85.6 }, ruins = "crystals", runners = { "malbel", "paxsyn", "tibtok", "sevsyn", "hoxtok", "ventok", "paxbel", "tibsyn", "sevbel", "hoxsyn" },
        stand = { x = -9407.7, y = 1960.2, z = 85.6 }, wait = { x = -9388.4, y = 1940.2, z = 85.6 }, x = -9502.8, y = 2042.7, z = 105.3 },
    },
  },
  -- For forty. Places are the published spawn points and `wb route` between them, what is hard from the players' guides
  -- and the client's own spell data. First rules, for a first look on 31 Dec 2026: nobody has fought here yet.
  temple = {
    name = "Temple of Ahn'Qiraj", map = 531, aura = {},
    -- The door's box begins a hand's breadth before its gate, and the client counts one as in two yards deeper only, behind
    -- it: Tibdan's ghost stood there for good (31 Dec 2026, 14:59). Until the client is mended nobody comes in on foot.
    closed = true,
    apart = true,      -- packs of four Sentinels twenty yards from one another, and three Eradicators on their rounds
    sheep = true,      -- True Fulfillment (785) takes one of ours for 20 s, with three times the damage: a mage holds it
    broken = { ["Arcane Explosion"] = true },      -- Skeram's (26192): a second's cast, about 430 to all within 30 yards
    outside = { map = 1, door = { x = -8230.4, y = 2005.3, z = 129.9 }, meet = { x = -8243.0, y = 1987.0, z = 129.1 } },
    -- One comes in at -8231 2011, seven yards from the way out: gathered 23 yards further in.
    arrive = { x = -8222.0, y = 2032.0, z = 130.2 }, exit = { x = -8231.3, y = 2003.6, z = 129.9 },
    -- Set down here instead once Skeram is dead and the way down is walked: in the tunnel, before the hall of the Guardians.
    arrive_too = { x = -8574.0, y = 2010.7, z = 36.6 },
    -- The hall of the Vekniss Guardians. Their Impale (26025) throws all within ten yards: tanks and blades came down fifty
    -- to ninety yards off, on every side, among the next packs; six more joined in 75 seconds and 39 were dead in 90
    -- (31 Dec 2026, 15:41:46). Fought in the tunnel we come by, twenty yards wide between its walls: who is thrown there
    -- stays in it. Those of the hall's far side at its near end, with all behind us dead.
    open = { { x = -8400.0, y = 1990.0, wide = 80, anchor = { x = -8505.0, y = 2005.5, z = 20.1 } },
             { x = -8335.0, y = 1885.0, wide = 45, anchor = { x = -8436.0, y = 2012.5, z = 17.5 } },
             -- The last ones, on the way down to Sartura: fought where they stood, one of us was thrown on into her room, and
             -- she and her guards were in it after 39 seconds (31 Dec 2026, 16:05:20). Back in the hall, over ninety yards from her room.
             -- `hidden`: a tank who went up with the leader was thrown sixty yards into her room, and she came again (16:19:16).
             { x = -8352.0, y = 1815.0, wide = 60, hidden = true, anchor = { x = -8405.0, y = 1945.0, z = 3.5 } },
             -- Those on the way to Lord Kri: the first pack from the tunnel's far side, the two before his room at the ramp's
             -- foot, round the corner. Where the first one stood the corridor runs straight to his room: a tank was thrown 125 yards
             -- up it and lay 25 from Vem, and the three came (1 Jan 2027, 06:05:26). `reach`: how far from that place the leader may
             -- be at the pull; from 178 and 181 yards it held (25 Dec).
             { x = -8585.0, y = 1965.0, wide = 40, anchor = { x = -8505.0, y = 2005.5, z = 20.1 } },
             { x = -8628.0, y = 2102.0, wide = 30, hidden = true, reach = 180, anchor = { x = -8559.0, y = 1954.0, z = 5.2 } },
             { x = -8546.0, y = 2122.0, wide = 30, hidden = true, reach = 180, anchor = { x = -8559.0, y = 1954.0, z = 5.2 } },
             -- The field of the Anubisath Defenders: those of us who stand back from a Thunderclap went 27 yards back, to the
             -- next of them, and two clapped together (527,000 in all, the raid lost; 1 Jan 2027, 08:11:40). At the hall's head,
             -- 190 yards from where they walk. `reach`: that far he is led.
             { x = -8855.0, y = 1505.0, wide = 75, reach = 220, anchor = { x = -8697.0, y = 1650.0, z = -82.8 } } },
    stops = {
      -- Goes from one platform to another, forgets who had him, and at 75, 50 and 25% two images of him stand there too
      -- (the guides): `images`, the one from before stays the target.
      { boss = 15263, name = "The Prophet Skeram", still = true, images = true, clear = 75, own = 20, x = -8340.5, y = 2083.0, z = 125.8 },
      -- With three guards, dead before her (the least health first); she and they spin (data.spinners) and go for whom they like.
      { boss = 15516, name = "Battleguard Sartura", clear = 75, x = -8302.5, y = 1657.7, z = -29.8,
        -- Three Guardians stand in the hall north of the way: first, or whoever is thrown there wakes them.
        via = { x = -8412.0, y = 2032.0, z = 10.3, always = true, name = "the hall north of the way" } },
      -- Three who fight as one: Lord Kri, Princess Yauj and Vem. From the guides: he first, for he poisons us all (25812), then
      -- she, then Vem; so it comes of itself, the least health first. Nobody stays where he fell (M.rots). Her fear (26580)
      -- reaches 45 yards, for 8 seconds, and her Great Heal (two seconds of casting, 75,000) is broken. Her brood comes as she
      -- dies. `clear`: fear drives us about, and the packs of Guardians stand 69 to 99 yards from him.
      { boss = 15511, name = "Lord Kri", clear = 100, x = -8566.9, y = 2177.2, z = -4.0 },
      { boss = 15543, name = "Princess Yauj", clear = 100, fears = true, small = { [15621] = true }, x = -8588.0, y = 2174.2, z = -4.1 },
      { boss = 15544, name = "Vem", clear = 100, x = -8598.5, y = 2165.3, z = -4.0 },
      -- His worms (15630) rage 20 seconds after they come, six times the blow (26662): all on them at once (data.first).
      -- He carries one of us at a time to where four Hatchlings come up, and wounds his tank deeper with each stroke
      -- (data.swap). The way to him is full of Drones: many and weak, for the mages' storms (`small`), their Soldiers first.
      -- They stand up again 25 seconds after they fall (the public spawn list), all 152: 218 were killed in the tunnel's
      -- first eighty yards in fifteen minutes and the raid had not come one step further (31 Dec 2026, 16:45 to 17:00).
      -- So it is a march, as before Broodlord: no rest and no fetching on the way.
      { boss = 15510, name = "Fankriss the Unyielding", clear = 60, march = { x = -8200.0, y = 1658.2, z = -29.3, down = true, near = 50, small = { [15300] = true, [15962] = true } }, x = -8085.4, y = 1196.7, z = -92.0 },
      -- With him dead his tunnel is a march all the same, to a place beyond his chamber where nobody stands within ninety yards.
      { boss = -6, name = "the way beyond Fankriss", x = -8188.8, y = 1261.9, z = -90.8,
        march = { x = -8200.0, y = 1658.2, z = -29.3, down = true, near = 9, small = { [15300] = true, [15962] = true } } },
      -- From the guides: her rage is shot away (M.calmed), nobody wakes who sleeps of her sting (M.keep: 3,000 to whom it is taken
      -- from), no taunt turns her. At 30% she rages for good (26068) and every two seconds strikes the nearest fifteen for 1,500
      -- to 2,500 (26052). `draught`: the potion against that, drunk at a third of her health, some four seconds before at our
      -- 7,600 a second (Sartura and her guards, 31 Dec); until then nobody drinks another, the server gives one a fight.
      { boss = 15509, name = "Princess Huhuran", clear = 75, untaunted = true, draught = { item = 13458, aura = 17546, at = 0.33 },
        -- Her Noxious Poison (26053) takes all about the one it strikes: see raid/ring.lua. Spells reach 30: on a ring of 32 nine of fifteen
        -- stepped in to cast and were sent out again, 75% of the time on their feet and nothing cast (1 Jan 2027, third try).
        apart = { healers = 18, others = 25 }, aspect = "Aspect of the Wild",
        x = -8515.8, y = 1693.7, z = -90.5 },
      -- Five Anubisath Defenders walk about before the Emperors' hall: one at a time (M.alone). This place lies behind the last.
      { boss = -7, name = "the head of the Emperors' stairs", x = -8911.0, y = 1385.0, z = -101.0 },
    },
  },
}
return M
