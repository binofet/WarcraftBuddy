-- The dungeon rows of company.lua's board, made from dungeon/instances.lua: an
-- instance with levels has its row by existing (the owner, 28 Dec: no fixed lists.
-- The rows written by hand ended at 39, and nobody above could be called at all).
--
--   rows.add(open)              -- a row for each instance, side and land that `open` has none for yet
--   rows.meet(w, side, obs)     -- where its five meets; nil: nowhere on this map
--   rows.way(w, side, obs)      -- true: the way in is whole and fit for our level; false and why; nil: planned yet
--
-- Not for one: without levels, `cut_off`, `untried` (nobody has been there yet: only a party told to), or `team` (the raid team's alone).
-- `land`: its door is in that side's own city or country, so that side's only.
-- Levels, door and quests are the instance's. No quest is needed (`unasked`), nor on the rows
-- written by hand. Behind a door whose key lies elsewhere (`key_from`) one who has it calls (`key`).
-- Where the five meets: the inn the instance names (hearth_out.inn), else, of the inns
-- that take our side in (town_quests.lua, by the game's own data), the one nearest the
-- door. With `across` and nothing to undress for (crossing.lua: the ship, then our own
-- land) there is a second row, for those on the far side: the inn nearest that ship.
local M = {}
local INNKEEPER = 0x10000
local TRAP = 14731              -- Lard's at Revantusk: 25 of 27 were turned back above it (resident.lua)
local function flat(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end

-- The dock on the near side of the ship that sets down at `by`, on `map`: of all that come over
-- the sea the one whose pier lies nearest (Auberdine has the draenei's boat and Stormwind's).
local function dock(map, by, side)
  local best, least
  for _, r in ipairs(by and include("ride").ROUTES or {}) do
    if r.side == side or r.side == "both" then
      for _, way in ipairs({ { r.a, r.b }, { r.b, r.a } }) do
        local from, to = way[1], way[2]
        local d = to.map == map and from.map ~= map and flat(to, by)
        if d and (not least or d < least) then best, least = from, d end
      end
    end
  end
  return best
end

local function covered(open, key, side)
  for _, w in pairs(open) do
    if w.dungeon == key and not w.journey and (w.side == "both" or w.side == side) and not w.land then return true end
  end
  return false
end

-- A row's number: under nought, as a march's, and the same for everybody: the first boss
-- it has, and the land. (Its map would not do: the Monastery's four wings share one.)
local function number(row, over)
  for _, s in ipairs(row.stops or {}) do if s.boss then return -(s.boss * 10 + (over and 1 or 0)) end end
end

-- What opens the door of an instance: the item its `key_from` has us take.
local function key_of(all, row)
  local from = row.outside.key_from and all[row.outside.key_from]
  for _, s in ipairs(from and from.stops or {}) do if s.take then return s.take end end
end

function M.add(open)
  local all = include("dungeon/instances").instances or {}
  for _, w in pairs(open) do
    if w.dungeon and not w.journey and not w.march then w.unasked = true end
  end
  for key, row in pairs(all) do
    local out = row.outside
    if type(row.levels) == "table" and type(out) == "table" and out.door and out.meet and not out.cut_off and not out.untried and not row.team then
      for _, over in ipairs({ false, true }) do
        local sides, from, n = {}, nil, 0
        for _, side in ipairs({ "alliance", "horde" }) do
          local a = type(row.across) == "table" and row.across[side]
          local ship = over and type(a) == "table" and a.by and not a.bare and not a.dress and dock(out.map, a.by, side)
          if (not row.land or row.land == side) and not covered(open, key, side) and (not over or ship) and (not from or not over or ship.map == from) then
            sides[side], n = over and ship or true, n + 1
            from = over and ship.map or out.map
          end
        end
        local id = number(row, over)
        if n > 0 and id and not open[id] then
          local also = {}
          for _, q in ipairs(row.quests or {}) do also[q] = true end
          open[id] = { dungeon = key, name = row.name or key, unasked = true, land = from, sides = sides, over = over or nil,
                       side = n == 2 and "both" or sides.horde and "horde" or "alliance", low = row.levels[1], high = row.levels[2], players = 5,
                       also = also, key = key_of(all, row), mends = true, reach = math.huge, gather = 9600, silent = 3600,
                       at = { map = out.map, x = out.door.x, y = out.door.y, z = out.door.z } }
        end
      end
    end
  end
end

local function instance(w) return (include("dungeon/instances").instances or {})[w.dungeon] end
local function named(w, side)
  local h = instance(w).hearth_out
  local inn = type(h) == "table" and type(h.inn) == "table" and h.inn[side]
  return type(inn) == "table" and inn.map == w.land and inn or nil
end

local inns = {}                 -- "<row> <side>": the inn, once we have stood on its map
function M.meet(w, side, obs)
  local key = w.dungeon .. w.land .. side
  if inns[key] then return inns[key] end
  if not (w.sides and w.sides[side]) then return nil end
  local best = not w.over and named(w, side) or nil
  if not best then
    -- The list is of the map we stand on. Elsewhere: that map, and no place on it.
    if obs.map ~= w.land then return { map = w.land, x = 0, y = 0, z = 0 } end
    local near, least = w.over and w.sides[side] or w.at, nil
    local ours = include("town_quests")[side] or {}
    for _, n in ipairs(rawget(wb, "services") and wb.services(INNKEEPER, 0, 64) or {}) do
      local d = ours[n.entry] and n.entry ~= TRAP and flat(n, near)
      if d and (not least or d < least) then best, least = n, d end
    end
  end
  if not best then return nil end
  inns[key] = { map = w.land, x = best.x, y = best.y, z = best.z }
  return inns[key]
end

-- From the meeting to the door, asked of the planner before anybody is called: Blackrock Depths
-- and, for the Horde, Gnomeregan have no whole way there (the offline map, 28 Dec), and Aerie Peak's
-- to the Monastery leads through ground of 57. By the places the instance names, leg by leg.
local ways = {}
function M.way(w, side, obs)
  if w.over then return true end                     -- over the sea: that way is the instance's own (`across`)
  local at = M.meet(w, side, obs)
  if not at or at.map ~= obs.map then return false, "no inn of ours" end
  if not rawget(wb, "path_from") then return true end
  local key = w.dungeon .. side .. obs.level
  local k = ways[key]
  if not k then k = { leg = 1 } ways[key] = k end
  if k.ok ~= nil then return k.ok, k.why end
  local stops = { at }
  local inn = named(w, side)
  for _, p in ipairs(inn and inn.by or {}) do stops[#stops + 1] = p end
  stops[#stops + 1] = instance(w).outside.meet
  -- A dive on the way (the Sunken Temple's flooded stairs): its two ends are stops, and between them we swim.
  local dive = k.dive
  if dive then table.insert(stops, #stops, dive.out) table.insert(stops, #stops, dive.into) end
  if dive and k.leg == #stops - 2 then k.leg = k.leg + 1 end
  local a, b = stops[k.leg], stops[k.leg + 1]
  local way, why = wb.path_from(a.x, a.y, a.z, b.x, b.y, b.z)
  if not way and why == "planning" then return nil end
  if (not way or way.partial) and not dive and k.leg == #stops - 1 then
    for _, g in ipairs(include("travel").gaps or {}) do
      if g.dive and g.map == obs.map and flat(g.into, b) <= (g.reach or 0) then k.dive = g return nil end
    end
  end
  if not way or way.partial then
    k.ok, k.why = false, string.format("no whole way from %.0f %.0f to %.0f %.0f", a.x, a.y, b.x, b.y)
    return k.ok, k.why
  end
  local x, y, high = include("travel").hottest({ map = obs.map, x = a.x, y = a.y, level = obs.level, race = obs.race }, way.points, b)
  if x then
    k.ok, k.why = false, string.format("ground of level %d on the way, at %.0f %.0f", high, x, y)
    return k.ok, k.why
  end
  k.leg = k.leg + 1
  if k.leg >= #stops then k.ok = true return true end
  return nil
end

return M
