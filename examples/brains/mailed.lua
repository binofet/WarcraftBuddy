-- FOR NOW: gold and things kept in these four's own mailboxes, which a fault in
-- supply.lua took out on 24 Dec (#444). Not theirs to spend, use up, eat, sell
-- or throw away until their owner says whether it goes back; then this file
-- goes, with its few callers.
--
--   local mailed = include("mailed")
--   mailed.count(entry)   -- how many of a thing we hold back
--   mailed.LIST           -- [item] = count and copper, by character in lower case
local M = {}

M.LIST = {
  -- Mageroyal, Stranglekelp, Empty Vial, Bruiseweed; and the Minor Mana and
  -- Lesser Healing Potions, most of them brewed with those vials before the hold.
  arlen = { copper = 1212800, [785] = 20, [3820] = 20, [3371] = 20, [2453] = 20, [2455] = 8, [858] = 7 },
  mira = { copper = 1168500, [414] = 2, [814] = 2, [1529] = 1, [2287] = 1, [2723] = 1, [2776] = 2, [4340] = 1, [4470] = 1, [4982] = 1,
           [6530] = 2, [7847] = 5, [7848] = 5, [11137] = 1 },
  rook = { copper = 1165700, [5199] = 1 },
  nixwick = { copper = 375500 },
}

function M.ours() return type(wb.name) == "string" and M.LIST[string.lower(wb.name)] or nil end
function M.count(entry)
  local m = M.ours()
  return m and m[entry] or 0
end

return M
