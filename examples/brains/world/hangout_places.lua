-- What world/hangout.lua goes by: every number, word and place in it is meant
-- to be tuned. A `brain reload` takes a change up.
return {
  -- The starting places, by map: they belong to the newborn. Whoever has time
  -- off inside one of these circles leaves for a town. x, y, yards.
  starts = {
    { map = 0, x = -8950, y = -132, r = 450 },        -- Northshire
    { map = 0, x = -6240, y = 331, r = 450 },         -- Coldridge Valley
    { map = 0, x = 1677, y = 1678, r = 450 },         -- Deathknell
    { map = 1, x = 10311, y = 832, r = 450 },         -- Shadowglen
    { map = 1, x = -618, y = -4252, r = 450 },        -- Valley of Trials
    { map = 1, x = -2918, y = -258, r = 450 },        -- Camp Narache
    { map = 530, x = -3962, y = -13931, r = 450 },    -- Ammen Vale
    { map = 530, x = 10350, y = -6357, r = 450 },     -- Sunstrider Isle
  },
  city = 4000,           -- yards: from a starting place, a town with a bank this near is taken before a nearer village
  village = 6000,        -- yards: no inn farther than this

  -- Spots worth a visit that nothing the client sees would tell of (a fine
  -- view, a stage): { map = 0, x =, y =, z =, face = radians or nil, r = yards or nil }.
  -- With r, a circle of people about the point; without, one person there. Within `range` of where we hang out.
  spots = {},

  range = 90,            -- yards about the place we hang out in
  stroll = 700,          -- yards: an inn this near is visited now and then
  strolls = 0.12,        -- how often a change of place is such a visit, or the way back from one
  stay = { 240, 780 },   -- seconds in one place
  first = 40,            -- seconds over which a crowd that arrived together leaves its one point

  -- How readily each kind of place is chosen, among those there are.
  weights = { chair = 5, fire = 3, keeper = 2, tree = 1, open = 2, view = 2, shore = 2, spot = 3 },
  -- Objects by a word in their names, for the kinds that are not told by their type.
  fires = { "Fire", "Blaze", "Brazier", "Grill", "Cooker" },
  trees = { "XMasTree", "Christmas Tree" },
  not_seats = { "Greatfather", "Barbershop" },
  circle = { fire = 3.2, keeper = 3.5, tree = 5, open = 2.2, spot = 3 },      -- yards from the middle
  company = { 3, 5 },    -- at most so many in one circle, some fewer
  sit = { fire = 0.6, open = 0.3, view = 0.6, shore = 0.8, tree = 0.2, spot = 0.4 },     -- how many of them sit down on the ground

  -- What one does there: the client's emotes. One person at most every
  -- `every` seconds, and longer in a crowd: `each` seconds for every person near.
  every = { 80, 200 },
  each = 14,
  acts = {
    chair = { "drink", "drink", "eat", "laugh", "talk", "nod", "toast", "chuckle" },
    keeper = { "drink", "toast", "laugh", "cheer", "talk", "thirsty" },
    fire = { "talk", "laugh", "drink", "eat", "nod", "sing", "yawn" },
    tree = { "cheer", "clap", "dance", "sing", "point", "laugh" },
    open = { "talk", "laugh", "wave", "dance", "cheer", "joke", "applaud", "flirt", "agree" },
    view = { "ponder", "point", "yawn", "think", "drink" },
    shore = { "ponder", "drink", "yawn", "think", "sing" },
    spot = { "talk", "laugh", "cheer", "dance" },
  },
}
