-- What each kind of pet eats, and what kind of food each item is.
-- Made from the game's CreatureFamily.dbc (food mask) and AzerothCore's
-- item_template (FoodType). A drink is not food to any of them.
local M = {}

-- By food item: 1 meat, 2 fish, 3 cheese, 4 bread, 5 fungus, 6 fruit.
M.KIND = {}
for kind, list in ipairs({
  { -- meat
    117, 723, 724, 729, 731, 733, 769, 1015, 1017, 1081, 2287, 2672, 2673, 2677, 2679, 2680, 2681, 2684, 2685,
    2687, 2886, 2888, 2924, 3173, 3220, 3404, 3662, 3664, 3667, 3712, 3726, 3727, 3728, 3729, 3730, 3731, 3770,
    3771, 4457, 4599, 4739, 5051, 5465, 5467, 5469, 5470, 5471, 5472, 5474, 5477, 5478, 5479, 5480, 6890, 7097,
    8952, 9681, 11444, 12037, 12184, 12202, 12203, 12204, 12205, 12208, 12209, 12210, 12212, 12213, 12214,
    12215, 12217, 12223, 12224, 13851, 17119, 17222, 18045, 19223, 19224, 19304, 19305, 19306, 19995, 20074,
    20424, 21023, 21235, 22644, 22645, 23495, 23676, 24105, 27635, 27636, 27651, 27655, 27657, 27658, 27659,
    27660, 27668, 27669, 27671, 27674, 27677, 27678, 27681, 27682, 27854, 29292, 29451, 30610, 31673, 32762,
    32763, 32764, 32765, 32766, 32767, 33454, 34125, 34736, 34747, 34748, 34749, 34750, 34751, 34752, 34754,
    34755, 34756, 34757, 34758, 35794, 35953, 40202, 40358, 40359, 41729, 42779, 42994, 42995, 42997, 43001,
    43005, 43009, 43010, 43011, 43012, 43013, 44072, 44953
  },
  { -- fish
    787, 1326, 2675, 2682, 4592, 4593, 4594, 4603, 4655, 5095, 5468, 5476, 5503, 5504, 5525, 5526, 5527, 6038,
    6289, 6290, 6291, 6303, 6308, 6316, 6317, 6361, 6362, 6458, 6887, 7974, 8364, 8365, 8957, 8959, 12206,
    12216, 12238, 13546, 13754, 13755, 13756, 13758, 13759, 13760, 13888, 13889, 13893, 13927, 13928, 13929,
    13930, 13931, 13932, 13933, 13934, 13935, 15924, 16766, 16971, 19996, 21071, 21072, 21153, 21217, 21552,
    24477, 27422, 27425, 27429, 27435, 27437, 27438, 27439, 27661, 27662, 27663, 27664, 27665, 27666, 27667,
    27858, 29452, 30155, 33048, 33052, 33053, 33451, 34759, 34760, 34761, 34762, 34763, 34764, 34765, 34766,
    34767, 34768, 34769, 35951, 36782, 37452, 39691, 41800, 41801, 41802, 41803, 41805, 41806, 41807, 41808,
    41809, 41810, 41812, 41813, 41814, 42942, 42993, 42996, 42998, 42999, 43000, 43268, 43571, 43572, 43646,
    43647, 43652, 44049, 44071
  },
  { -- cheese
    414, 422, 1707, 2070, 3665, 3927, 8932, 12218, 17406, 27857, 29448, 30458, 33443, 35952, 44607, 44608, 44749
  },
  { -- bread
    1113, 1114, 1487, 2683, 3666, 4540, 4541, 4542, 4544, 4601, 5349, 8075, 8076, 16169, 17197, 19696, 20857,
    21254, 22019, 22895, 23160, 27855, 28486, 29394, 29449, 30816, 30817, 33449, 35950, 44609
  },
  { -- fungus
    3448, 4604, 4605, 4606, 4607, 4608, 8948, 24008, 24539, 27859, 28112, 29453, 33452, 35947, 41751
  },
  { -- fruit
    4536, 4537, 4538, 4539, 4602, 4656, 5057, 8950, 8953, 11950, 16168, 19994, 21030, 21031, 21033, 24072,
    27856, 29393, 29450, 35948, 35949, 37252, 40356, 42432, 43087
  },
}) do for _, entry in ipairs(list) do M.KIND[entry] = kind end end

-- By creature family: the kinds it eats.
M.DIET = {
  [1] = { [1] = true }, -- Wolf
  [2] = { [1] = true, [2] = true }, -- Cat
  [3] = { [1] = true }, -- Spider
  [4] = { [1] = true, [2] = true, [3] = true, [4] = true, [5] = true, [6] = true }, -- Bear
  [5] = { [1] = true, [2] = true, [3] = true, [4] = true, [5] = true, [6] = true }, -- Boar
  [6] = { [1] = true, [2] = true }, -- Crocolisk
  [7] = { [1] = true, [2] = true }, -- Carrion Bird
  [8] = { [2] = true, [4] = true, [5] = true, [6] = true }, -- Crab
  [9] = { [4] = true, [5] = true, [6] = true }, -- Gorilla
  [11] = { [1] = true }, -- Raptor
  [12] = { [3] = true, [4] = true, [5] = true, [6] = true }, -- Tallstrider
  [20] = { [1] = true }, -- Scorpid
  [21] = { [2] = true, [4] = true, [5] = true, [6] = true }, -- Turtle
  [24] = { [1] = true, [5] = true, [6] = true }, -- Bat
  [25] = { [1] = true }, -- Hyena
  [26] = { [1] = true, [2] = true }, -- Bird of Prey
  [27] = { [2] = true, [3] = true, [4] = true }, -- Wind Serpent
  [30] = { [1] = true, [2] = true, [6] = true }, -- Dragonhawk
  [31] = { [1] = true }, -- Ravager
  [32] = { [2] = true, [6] = true }, -- Warp Stalker
  [33] = { [3] = true, [4] = true, [5] = true, [6] = true }, -- Sporebat
  [34] = { [1] = true, [5] = true }, -- Nether Ray
  [35] = { [1] = true }, -- Serpent
  [37] = { [3] = true, [4] = true, [5] = true, [6] = true }, -- Moth
  [38] = { [1] = true }, -- Chimaera
  [39] = { [1] = true }, -- Devilsaur
  [41] = { [1] = true, [5] = true }, -- Silithid
  [42] = { [3] = true, [4] = true, [5] = true }, -- Worm
  [43] = { [3] = true, [4] = true, [5] = true, [6] = true }, -- Rhino
  [44] = { [3] = true, [4] = true, [5] = true, [6] = true }, -- Wasp
  [45] = { [1] = true }, -- Core Hound
  [46] = { [1] = true, [2] = true }, -- Spirit Beast
}

-- What one tick of a meal gives (ten ticks a meal), by the food's item level
-- against the pet's own level: AzerothCore's Pet::GetCurrentFoodBenefitLevel
-- (read by Thrall, 24 Dec). Tough Jerky (item level 5) gives a pet of 11
-- half a meal and a pet of 20 nothing, though the press succeeds: pets
-- "fed" and still at 0. Unknown levels count as a whole meal.
function M.benefit(level, food_level)
  if not level or not food_level then return 35000 end
  if level <= food_level + 5 then return 35000 end
  if level <= food_level + 10 then return 17000 end
  if level <= food_level + 14 then return 8000 end
  return 0
end

-- Would a pet of this family and level eat it? nil when we cannot say.
-- The server takes no food more than fourteen levels below the pet.
function M.eats(family, level, entry, food_level)
  local kind = M.KIND[entry]
  if not kind then return false end
  if level and food_level and food_level + 14 < level then return false end
  local diet = family and M.DIET[family]
  if not diet then return nil end
  return diet[kind] == true
end

return M
