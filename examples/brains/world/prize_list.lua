-- What is won at the arena, for level 80: the one place where prizes are named. world/prizes.lua reads it, and so does the screen's
-- card (dev/prize_cards.lua). Another list is another file: nothing else has to change, the words of the hosts are here too.
--
-- Everything is made by a craft, bound to nobody until it is worn, and asks for no trade of the wearer: the recipes are in the
-- client's Spell.dbc, the pieces in AzerothCore's published item list (28 December 2026). { a, h } = Alliance's, Horde's.
-- skill: only for who has that skill line (160 = two-handed maces).
-- not_for: names for the screen's card alone, which cannot look up a skill; the policy goes by the skill.
local CHEST = {
  [1] = { 47589, 47590 }, [2] = { 47589, 47590 }, [3] = { 47595, 47596 }, [4] = { 47599, 47600 }, [5] = { 47605, 47606 },
  [7] = { 47597, 47598 }, [8] = { 47603, 47604 }, [9] = { 47603, 47604 }, [11] = { 47602, 47601 },
}
local LEGS = { [1] = 49903, [2] = 49903, [3] = 49901, [4] = 49899, [5] = 49892, [7] = 49900, [8] = 49891, [9] = 49891, [11] = 49898 }
local BOOTS = { [1] = 49906, [2] = 49906, [3] = 49897, [4] = 49895, [5] = 49893, [7] = 49896, [8] = 49890, [9] = 49890, [11] = 49894 }
return {
  opening = "What it is all for: a new breastplate for steel, a new robe for fire, and for the last one standing a whole suit of armor, the crown, and a motorcycle!",
  steel = {
    who = "warriors and rogues", said = "They fight for the finest a smith and a leatherworker can make: a purple breastplate, and for a warrior the Titansteel Destroyer!",
    [1] = { CHEST[1], { 41257, skill = 160, not_for = { "Surdor" } } }, [4] = { CHEST[4] },
  },
  fire = {
    who = "mages and warlocks", said = "They fight for Merlin's Robe, the best a tailor can make!",
    [8] = { CHEST[8] }, [9] = { CHEST[9] },
  },
  all = {
    who = "everybody", said = "The last one standing gets robe or breastplate, legs and boots, all masterwork, and drives home on a motorcycle!",
    [1] = { CHEST[1], LEGS[1], BOOTS[1] }, [2] = { CHEST[2], LEGS[2], BOOTS[2] }, [3] = { CHEST[3], LEGS[3], BOOTS[3] },
    [4] = { CHEST[4], LEGS[4], BOOTS[4] }, [5] = { CHEST[5], LEGS[5], BOOTS[5] }, [7] = { CHEST[7], LEGS[7], BOOTS[7] },
    [8] = { CHEST[8], LEGS[8], BOOTS[8] }, [9] = { CHEST[9], LEGS[9], BOOTS[9] }, [11] = { CHEST[11], LEGS[11], BOOTS[11] },
  },
  -- On top for the last winner. The machine teaches its spell when used; it asks for level 40 and riding 150.
  horse = { { item = 44413, spell = 60424 }, { item = 41508, spell = 55531 } },
  crown = 23323,
  names = {
    [47589] = "the Titanium Razorplate", [47590] = "the Titanium Razorplate", [47595] = "the Dragonscale Breastplate", [47596] = "the Dragonscale Breastplate",
    [47599] = "the Knightbane Carapace", [47600] = "the Knightbane Carapace", [47605] = "the Royal Moonshroud Robe", [47606] = "the Royal Moonshroud Robe",
    [47597] = "the Nerubian Breastplate", [47598] = "the Nerubian Breastplate", [47603] = "Merlin's Robe", [47604] = "Merlin's Robe",
    [47601] = "the Lunar Eclipse Robes", [47602] = "the Lunar Eclipse Robes", [41257] = "the Titansteel Destroyer",
  },
}
