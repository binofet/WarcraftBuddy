-- Data, not behavior: where each instance is and what stands in it, in level
-- order, and who plays in which party. Positions are spawn points and area
-- triggers from the game's own tables.
--
--   outside  the map the entrance is on; `door` is inside its portal,
--            `meet` a few steps short of it
--   exit     a point inside the portal on the way out
--   stops    where to go, in order. `boss` is the creature whose death (or
--            absence) finishes the stop.
local M = {}

M.instances = {
  rfc = {
    name = "Ragefire Chasm", map = 389,
    outside = { map = 1, door = { x = 1818, y = -4427, z = -18 }, meet = { x = 1813.5, y = -4418.6, z = -18.6 } },
    exit = { x = 2.6, y = 0, z = -16 },
    stops = {
      { boss = 11517, name = "Oggleflint", x = -147.5, y = 38.7, z = -38.8 },
      { boss = 11520, name = "Taragaman the Hungerer", x = -244.7, y = 150.1, z = -18.7 },
      { boss = 11518, name = "Jergosh the Invoker", x = -376.8, y = 209.2, z = -21.8 },
      { boss = 11519, name = "Bazzalan", x = -384.9, y = 146.0, z = 7.8 },
    },
  },
}

M.instances.wc = {
  name = "Wailing Caverns", map = 43,
  outside = { map = 1, door = { x = -753.6, y = -2212.8, z = 16.5 }, meet = { x = -740.1, y = -2214.2, z = 16.1 } },
  exit = { x = -172.2, y = 139.0, z = -72 },
  stops = {
    { boss = 3671, name = "Lady Anacondra", x = 15.3, y = 297.2, z = -87.7 },
    { boss = 3653, name = "Kresh", x = -64.4, y = 319.1, z = -106.7 },
    { boss = 3669, name = "Lord Cobrahn", x = -151.1, y = 414.4, z = -72.6 },
    { boss = 3670, name = "Lord Pythas", x = 36.8, y = -241.1, z = -79.5 },
    { boss = 3674, name = "Skum", x = -285.6, y = -313.0, z = -69.2 },
    -- Lord Serpentis (-120.2 -24.6 -28.6) and Verdan the Everliving (-81.9 32.3
    -- -31.0) stand on a level reached by a jump the navmesh has no link for
    -- (issue 13). Out until a party can jump; without them there is no Mutanus.
  },
}

M.instances.dm = {
  name = "The Deadmines", map = 36,
  outside = { map = 0, door = { x = -11208.5, y = 1685.3, z = 25.8 }, meet = { x = -11208.3, y = 1672.5, z = 24.7 } },
  exit = { x = -14.4, y = -393.4, z = 62.5 },
  stops = {
    { boss = 644, name = "Rhahk'Zor", x = -192.9, y = -448.2, z = 54.4 },
    { boss = 642, name = "Sneed's Shredder", x = -289.5, y = -513.0, z = 49.7 },
    { boss = 1763, name = "Gilnid", x = -177.4, y = -574.5, z = 19.3 },
    { name = "the gunpowder", take = 5397, from = 17155, x = -106.4, y = -617.3, z = 13.8 },
    { name = "the cannon", use = 5397, on = 16398, opens = 16397, x = -107.6, y = -659.7, z = 7.2 },
    { boss = 646, name = "Mr. Smite", x = -22.8, y = -797.3, z = 20.4 },
    { boss = 647, name = "Captain Greenskin", x = -59.6, y = -820.1, z = 41.6 },
    { boss = 639, name = "Edwin VanCleef", x = -87.4, y = -819.9, z = 39.3 },
  },
}

-- The first member leads and tanks.
M.parties = {
  { "ragdan", "ragmir", "ragtok", "ragsyn", "ragbol", instance = "wc" },
  { "degdan", "degmir", "degzan", "degvar", "degbel", instance = "dm" },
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
