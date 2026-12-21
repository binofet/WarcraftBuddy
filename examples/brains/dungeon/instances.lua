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

-- The first member leads and tanks.
M.parties = {
  { "ragdan", "ragmir", "ragtok", "ragsyn", "ragbel", instance = "rfc" },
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
