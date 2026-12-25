-- The search for ground not yet looked at (world/quest.lua, M.explore) among
-- hundreds of spawns over our level: the same place as by asking every one,
-- and at a cost that does not grow with cells times spawns.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local seed = 7
local function rnd(n) seed = (seed * 16807) % 2147483647 return seed % n end
local function world(kinds, near)
  inc = {}
  local spawns, all = {}, {}
  memory = { quest = nil }
  for e = 1, kinds do
    spawns[e] = {}
    for _ = 1, 24 do
      local p = { x = rnd(2200) - 1100, y = rnd(2200) - 1100, z = 0 }
      spawns[e][#spawns[e] + 1] = p all[#all + 1] = p
    end
  end
  wb = setmetatable({ name = "Rosgor", log = function() end, spawns = function(e) return spawns[e] or {} end }, { __index = function() return function() end end })
  local quest = include("quest")
  local o = { tick = 1000, map = 0, x = 13, y = -27, z = 5, level = 28, race = 2, class = 4, units = {}, objects = {}, quests = {}, items = {}, auras = {}, party = {}, health = 100, max_health = 100 }
  quest.searching(o)
  local q = memory.quest
  q.spots = {}
  for e = 1, kinds do q.spots[e] = { level = 38 } end
  return quest, o, q, all
end
-- What multiplied was the comparing of places; its math calls are counted.
local function count(f)
  local n, kept = 0, {}
  for _, name in ipairs({ "sqrt", "abs", "floor" }) do
    local real = math[name]
    kept[name] = real
    math[name] = function(x) n = n + 1 return real(x) end
  end
  local ok, got = pcall(f)
  for name, real in pairs(kept) do math[name] = real end
  assert(ok, got)
  return n, got
end
for _, kinds in ipairs({ 3, 12, 40 }) do
  local quest, o, q, all = world(kinds)
  local steps = count(function() return quest.explore(o, function() return "going" end, o, 1020) end)
  local best, least
  for i = -30, 30 do for j = -30, 30 do
    local x, y = (i + 0.5) * 40, (j + 0.5) * 40
    local out = math.sqrt((x - o.x) ^ 2 + (y - o.y) ^ 2)
    if out <= 1020 then
      local free = true
      for _, c in ipairs(all) do if math.sqrt((c.x - x) ^ 2 + (c.y - y) ^ 2) < 50 then free = false break end end
      if free and (not least or out * 1.8 < least) then best, least = { x = x, y = y }, out * 1.8 end
    end
  end end
  local l = q.look
  expect(best and l and math.abs((math.sqrt((l.x - o.x) ^ 2 + (l.y - o.y) ^ 2)) * 1.8 - least) < 0.01 or not best and not l,
    kinds * 24 .. " strong spawns: the nearest open cell", l and l.x)
  expect(steps < 40000, "in few sums: " .. steps, steps)
end
local quest, o, q = world(150)
local steps = count(function() return quest.explore(o, function() return "going" end, o, 1020) end)
expect(steps < 40000, "3,600 of them, hardly a cell open: " .. steps, steps)
if bad > 0 then error(bad .. " wrong") end
