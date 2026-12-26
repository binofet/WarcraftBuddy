-- The rogue's way unseen, with twenty-four in view: the same answer as when
-- each is asked at each yard, and far from the tick's budget (Ragdan,
-- 2026-12-26 11:50:24, "instruction budget exceeded" in stealth_sight.lua).
local M = assert(loadfile(BRAINS .. "/dungeon/stealth_sight.lua"))()
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local seed = 7
local function rnd(n) seed = (seed * 1103515245 + 12345) % 2147483648 return seed / 2147483648 * n end
local function slow(list, from, way, level)
  local a = from
  for _, b in ipairs(way) do
    local n = math.max(1, math.ceil(math.sqrt((b.x - a.x) ^ 2 + (b.y - a.y) ^ 2)))
    for i = 0, n do
      local p = { x = a.x + (b.x - a.x) * i / n, y = a.y + (b.y - a.y) * i / n }
      for _, u in ipairs(list) do if not u.dead and M.sees(u, p, level) then return u, p end end
    end
    a = b
  end
end
local asked, sees = 0, M.sees
local differ, seen, most, all = 0, 0, 0, 0
for round = 1, 200 do
  local list = {}
  for i = 1, 24 do list[i] = { x = rnd(80) - 40, y = rnd(80) - 40, z = 0, facing = rnd(6.28), level = 33 + math.floor(rnd(4)), reach = 1.5, dead = rnd(10) < 1 } end
  local from, way = { x = rnd(80) - 40, y = rnd(80) - 40 }, { { x = rnd(80) - 40, y = rnd(80) - 40 }, { x = rnd(80) - 40, y = rnd(80) - 40 } }
  if round % 20 == 0 then way[1] = { x = from.x, y = from.y } end
  local u, p = M.seen(list, from, way, 35)
  local v, q = slow(list, from, way, 35)
  if v then seen = seen + 1 end
  if u ~= v or p and (p.x ~= q.x or p.y ~= q.y) then differ = differ + 1 end
  local quick = M.seen
  local function cost() asked, M.sees = 0, function(...) asked = asked + 1 return sees(...) end
    M.way(list[1], { x = 35, y = 5, z = 0 }, { x = list[1].x, y = list[1].y, z = 0 }, 35, 3, list) M.sees = sees return asked end
  most = most + cost()
  M.seen = slow
  all = all + cost()
  M.seen = quick
end
expect(differ == 0 and seen > 20, "200 crowds: the same one sees it, at the same place", differ .. " differ, " .. seen .. " seen")
expect(most * 5 < all, "and a search asks less than a fifth of what asking all at each yard does", most .. " against " .. all)
if bad > 0 then error("failed: " .. bad) end
