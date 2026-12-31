-- Several who stamp together, each held by a tank at a place of its own, farther from the next than their stamp
-- reaches, and everybody else behind, out of all their reach. Three Death Talon Wyrmguards were brought to a raid that
-- stood in one clump: their first stamp struck 34, the second 30, and forty were dead in 41 seconds (30 Dec 21:09).
-- The guides say so too: parted, and as far from the raid as can be.
--   guards.of(stops, anchor)     the row's `guards` whose first place is the leader's place now, or nil
--   guards.post(g, rank)         where one stands: the second and third tank at theirs, all others at `back`
--   guards.spot(g, foes, holds, tanks, guid)   the place of the one with this guid
local M = {}

function M.of(stops, anchor)
  for _, s in ipairs(anchor and anchor.x and stops or {}) do
    local g = s.guards
    if g and (anchor.x - g.at[1].x) ^ 2 + (anchor.y - g.at[1].y) ^ 2 < 9 then return g end
  end
end

function M.post(g, rank) return rank and rank > 0 and g.at[rank] or g.back end

-- By the tank who had him first, and kept when another takes him over: so no two are led to one place.
function M.spot(g, foes, holds, tanks, guid)
  local spots = memory.guard_spots
  if type(spots) ~= "table" then spots = {} memory.guard_spots = spots end
  if spots[guid] then return g.at[spots[guid]] end
  local list, taken = {}, {}
  for _, u in ipairs(foes) do
    if u.entry == g.entry and not u.dead then
      if spots[u.guid] then taken[spots[u.guid]] = true elseif holds and holds[u.guid] then list[#list + 1] = u.guid end
    end
  end
  table.sort(list)
  for pass = 1, 2 do
    for _, one in ipairs(list) do
      if not spots[one] then
        local n
        for i, name in ipairs(tanks) do if name == holds[one] then n = i end end
        if pass == 2 or not n or n > #g.at or taken[n] then n = nil end
        if pass == 2 then for i = #g.at, 1, -1 do if not taken[i] then n = i end end end
        if n then spots[one], taken[n] = n, true end
      end
    end
  end
  return g.at[spots[guid] or 0]
end

return M
