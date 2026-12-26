-- How many slots a bag has, and which of a character's bags wants changing.
-- The sizes are the published ones (item_template: class 1, subclass 0, for
-- anything; no quivers, no bags for one trade or for soul shards).
--
-- With all four bag places taken a bigger bag lay among the others for good:
-- 2026-12-25 21:33, the Horde and the Alliance 24s passed on every roll with
-- "bags full", four pouches of six on, bags of eight and ten carried.
local SIZES = {
  [4] = { 20474, 22976, 23389 },
  [6] = { 184, 805, 828, 2082, 2115, 4238, 4496, 4930, 4957, 5081, 5571, 5572, 5762, 6756, 22571 },
  [8] = { 806, 855, 856, 965, 1537, 2657, 3233, 3298, 3343, 3568, 4240, 4241, 4498, 5573, 5574, 5603, 5763, 6754,
    11845, 23852 },
  [10] = { 804, 857, 918, 930, 931, 932, 933, 1470, 1724, 1729, 3352, 4245, 4497, 5575, 5576, 5764, 5765, 6446 },
  [12] = { 1623, 1652, 1725, 3762, 4499, 4981, 10050, 10051, 16057, 38145 },
  [14] = { 1685, 3914, 9587, 11324, 14046, 19291, 30744 },
  [16] = { 4500, 4501, 10683, 10959, 11742, 14155, 20400, 21841, 22233 },
  [18] = { 13330, 14156, 17966, 19914, 21843, 22679, 27680 },
  [20] = { 1977, 21876, 34067, 34845, 35516, 41599, 50317 },
  [22] = { 38082, 41600, 43345, 49295, 50316 },
  [24] = { 51809 },
  [36] = { 23162 },
}
local M = {}
local size
function M.size(entry)
  if not size then
    size = {}
    for n, list in pairs(SIZES) do for _, e in ipairs(list) do size[e] = n end end
  end
  return entry and size[entry]
end

local function on(item) return item.bag == 255 and (item.slot or -1) >= 19 and item.slot <= 22 end

-- The bags worn, how many, and the smallest of them whose size we know.
local function worn(items, but)
  local n, least = 0, nil
  for _, item in ipairs(items) do
    if on(item) then
      n = n + 1
      local s = M.size(item.entry)
      if s and item.slot ~= but and (not least or s < M.size(least.entry)) then least = item end
    end
  end
  return n, least
end

-- With four on: the loose bag to put on and the bag to take off for it, the
-- biggest first. Never the one it lies in. The server moves what is in the
-- old one over by itself (its SwapItem).
function M.swap(items)
  local best, off
  for _, item in ipairs(items) do
    local s = item.inventory_type == 18 and not on(item) and M.size(item.entry)
    if s and (not best or s > M.size(best.entry)) then
      local n, least = worn(items, item.bag)
      if n == 4 and least and M.size(least.entry) < s then best, off = item, least end
    end
  end
  return best, off
end

-- With four on: a loose bag no bigger than any of them, for the vendor.
function M.spare(items)
  local n, least = worn(items)
  if n < 4 or not least then return nil end
  for _, item in ipairs(items) do
    local s = item.inventory_type == 18 and not on(item) and (item.sell_price or 0) > 0 and M.size(item.entry)
    if s and s <= M.size(least.entry) then return item end
  end
end

return M
