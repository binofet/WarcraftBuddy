-- Whether guards of the other side stand about a place (town_guards.lua).
--
--   include("guarded").at(map, x, y, "horde" | "alliance")
--
-- The square of 50 yards it lies in and those round it, as wb.ground_levels looks. That one gives a level only, and guards
-- of 45 are none too strong for one of 47: Vokfay (47, Horde) earned the money for its broken gear at the edge of Southshore,
-- and its guards and a player killed it twice in 22 minutes (27 Dec, 19:36 and 19:58).
local M = {}
local sets
function M.at(map, x, y, side)
  if not sets then
    sets = {}
    for s, maps in pairs(include("town_guards")) do
      sets[s] = {}
      for m, list in pairs(maps) do
        sets[s][m] = {}
        for _, n in ipairs(list) do sets[s][m][n] = true end
      end
    end
  end
  local here = sets[side] and sets[side][map]
  if not here then return false end
  local n = 10000 * (math.floor(x / 50) + 1000) + math.floor(y / 50) + 1000
  for i = -1, 1 do for k = -1, 1 do if here[n + 10000 * i + k] then return true end end end
  return false
end
return M
