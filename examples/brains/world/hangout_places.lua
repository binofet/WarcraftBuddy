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
  city = 4000,           -- yards: from a starting place, a town with an auction house this near is taken before a nearer village
  wild = 750,            -- yards: with no inn nearer than this it is the wilds, no place to hang out in
  village = 6000,        -- yards: no inn farther than this

  -- Spots worth a visit that nothing the client sees would tell of (a fine
  -- view, a stage): { map = 0, x =, y =, z =, face = radians or nil, r = yards or nil }.
  -- With r, a circle of people about the point; without, one person there. Within `range` of where we hang out.
  spots = {},

  -- Slow walks through the town, for a client that can walk (wb.walk): from sight to sight, a
  -- stop at each to look about, then on. Sights are the banks, auction houses and inns, objects with one
  -- of these words in their names, and what is listed below.
  walk = {
    share = 0.7,                   -- how often a change of place is such a walk; after one, a rest
    alone = 0.35, two = 0.4,       -- how many go alone, and in twos; the rest in threes
    range = 350,                   -- yards about the place we hang out in
    leg = { 30, 350 },             -- yards from one sight to the next
    legs = { 3, 6 },               -- sights on one walk
    pause = { 8, 30 },             -- seconds at each
    fewest = 3,                    -- sights a place must have to be walked about in
    apart = 1.8,                   -- yards between two side by side
    words = { "Bridge", "Fountain", "Bank", "Auction", "XMasTree", "Christmas Tree" },
  },
  sights = {
    { map = 0, x = -8965, y = 510, z = 96 },          -- the bridge in the Valley of Heroes, Stormwind
  },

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
  -- Inside an inn, for who came to sit there (tavern.lua). A joke only with somebody near to hear it.
  tavern = {
    chair = { "drink", "drink", "joke", "laugh", "talk", "toast", "nod", "chuckle" },
    keeper = { "drink", "toast", "joke", "laugh", "cheer", "talk" },
    fire = { "talk", "joke", "laugh", "drink", "toast", "sing" },
    floor = { "drink", "drink", "joke", "laugh", "talk", "toast", "nod", "chuckle" },      -- no chair there: on the ground
  },
  acts = {
    chair = { "drink", "drink", "eat", "laugh", "talk", "nod", "toast", "chuckle" },
    keeper = { "drink", "toast", "laugh", "cheer", "talk", "thirsty" },
    fire = { "talk", "laugh", "drink", "eat", "nod", "sing", "yawn" },
    tree = { "cheer", "clap", "dance", "sing", "point", "laugh" },
    open = { "talk", "laugh", "wave", "dance", "cheer", "joke", "applaud", "flirt", "agree" },
    view = { "ponder", "point", "yawn", "think", "drink" },
    shore = { "ponder", "drink", "yawn", "think", "sing" },
    spot = { "talk", "laugh", "cheer", "dance" },
    sight = { "point", "ponder", "talk", "laugh", "nod", "flex", "wave", "bow" },
  },
}
