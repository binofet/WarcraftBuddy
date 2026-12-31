-- Several who stamp together, each held by a tank at a place of its own, farther from the next than their stamp
-- reaches, and everybody else behind, out of all their reach. Three Death Talon Wyrmguards were brought to a raid that
-- stood in one clump: their first stamp struck 34, the second 30, and forty were dead in 41 seconds (30 Dec 21:09).
-- The guides say so too: parted, and as far from the raid as can be.
--   guards.of(stops, anchor)     the row's `guards` whose first place is the leader's place now, or nil
--   guards.post(g, rank)         where one stands: the second and third tank at theirs, all others at `back`
--   guards.spot(g, foes, holds, tanks, guid)   the place of the one with this guid
--   guards.tank(g, obs, foes, holds, tanks, act)   a tank whose own one looks at another: from its place, a taunt
--   guards.renew(g, obs, tank, act)   while they are fetched a healer lays what heals over time on one of the three
local M = {}

function M.of(stops, anchor)
  for _, s in ipairs(anchor and anchor.x and stops or {}) do
    local g = s.guards
    if g and (anchor.x - g.at[1].x) ^ 2 + (anchor.y - g.at[1].y) ^ 2 < 9 then return g end
  end
end

-- The one of them nearest the first place who lives, or nil.
function M.next(g, foes)
  local best, least
  for _, u in ipairs(foes) do
    if u.entry == g.entry and not u.dead and u.x then
      local d = (u.x - g.at[1].x) ^ 2 + (u.y - g.at[1].y) ^ 2
      if d < 45 ^ 2 and (not least or d < least) then best, least = u, d end      -- 45: the reach of a pack's pull
    end
  end
  return best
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

-- All three stayed on the one who woke them and he was dead two seconds after they reached him, stunned, before the
-- second tank's first taunt, 3.2 seconds after their first blow (30 Dec 21:21): each takes its own as it comes, from
-- its own place. A taunt reaches 30 yards. And behind its shield's wall from the moment its own is there.
local WALL = { "Shield Wall", "Divine Protection", "Barkskin" }
local TAUNT = { "Taunt", "Growl", "Hand of Reckoning" }
-- Whose each is, reckoned by every tank for itself from what all of them see: his at whom he looks, one to each; then
-- his to whom the leader gave him; then the first tank who lives and has none. By the leader's word alone two tanks
-- called back each other's, and with the leader dead one of the three was nobody's for a hundred seconds, with four
-- tanks alive (30 Dec 21:41:43 to 21:43:22). `living(name)`: his guid if he lives, else nil.
function M.deal(entry, foes, holds, tanks, living)
  local list, of, has, by_guid = {}, {}, {}, {}
  for _, u in ipairs(foes) do if u.entry == entry and not u.dead then list[#list + 1] = u end end
  table.sort(list, function(a, b) return a.guid < b.guid end)
  for _, name in ipairs(tanks) do local guid = living(name) if guid then by_guid[guid] = name end end
  for _, u in ipairs(list) do
    local name = u.target and by_guid[u.target]
    if name and not has[name] then of[u.guid], has[name] = name, true end
  end
  for _, u in ipairs(list) do
    local name = not of[u.guid] and holds and holds[u.guid]
    if name and not has[name] and living(name) then of[u.guid], has[name] = name, true end
  end
  for _, u in ipairs(list) do
    for _, name in ipairs(of[u.guid] and {} or tanks) do
      if not has[name] and living(name) then of[u.guid], has[name] = name, true break end
    end
  end
  return of, #list
end

function M.tank(g, obs, foes, holds, tanks, act)
  local mine
  local of, n = M.deal(g.entry, foes, holds, tanks, act.living)
  for _, u in ipairs(foes) do if of[u.guid] == act.me then mine = u end end
  if not mine then return false end
  if mine.target == obs.guid then
    local w = memory.guard_wall
    if n > 1 and mine.distance < 12 and not (w and obs.tick >= w and obs.tick - w < 400) then
      for _, name in ipairs(WALL) do
        if act.known(name) and act.press(obs, name) then memory.guard_wall = obs.tick wb.log("APART: behind " .. name) break end
      end
    end
    return false
  end
  local spot = M.spot(g, foes, of, tanks, mine.guid)
  if not spot then return false end
  if mine.distance <= 29 then
    for _, name in ipairs(TAUNT) do
      if act.known(name) and act.press(obs, name, mine.guid) then wb.log(string.format("APART: %s at mine, %.0f yards off", name, mine.distance)) break end
    end
  end
  if mine.distance < 8 then return false end
  if not act.near(obs, spot, 3) then act.go(obs, spot) else act.stand(obs) end
  return true
end

local OVER_TIME = { [5] = "Renew", [11] = "Rejuvenation" }
function M.renew(g, obs, tank, act)
  local name = OVER_TIME[obs.class]
  if not name or not tank or tank.dead or (tank.distance or 99) > 38 or not act.known(name) or act.aura(tank.guid, name) then return false end
  return act.press(obs, name, tank.guid) and true or false
end

return M
