-- The Alliance's way back to the Scarlet Monastery from Southshore's inn by
-- named places (Thrall, 2026-12-25 14:03; dga had come home to Northshire by
-- the stone, 11,800 yards off): bound at the inn once set down there, then
-- place by place to the door, never the straight way over Alterac.
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local INN, NORTHSHIRE = { x = -857.1, y = -570.8, z = 11.2 }, { x = -8950, y = -132, z = 83 }
local said, me, goal, home, orders, whole
local function has(t) for _, s in ipairs(said) do if string.find(s, t, 1, true) then return s end end end
local function base(at, opt)
  opt = opt or {}
  said, orders, me, goal, home, whole = {}, {}, { x = at.x, y = at.y, z = at.z }, nil, opt.home or INN, true
  for k in pairs(inc) do inc[k] = nil end
  wb = setmetatable({ name = "Degdan", log = function(s) said[#said + 1] = s end,
    path = function(a, b, c) if whole then return { points = { { a, b, c } }, length = 1000, partial = false } end return { points = { { me.x, me.y, me.z } }, length = 9, partial = true } end,
    move_to = function(a, b, c)
      goal = { x = a, y = b, z = c }
      local l = orders[#orders]
      if not l or math.abs(l.x - a) > 1 or math.abs(l.y - b) > 1 then orders[#orders + 1] = goal end
      return true
    end,
    home = function() return 0, home.x, home.y, home.z, 0 end, bind = function() home = INN return true end,
    step = function() return true end, stop = function() goal = nil end, approach = function() return true end,
    spellbook = function() return {} end, spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end,
    spawns = function() return {} end, combo_points = function() return 0 end, cooldown = function() return 0 end, mounted = function() return false end,
  }, { __index = function() return none end })
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance " .. (opt.key or "smlib"))
  memory.shop, memory.woke = false, "used"
  for k, v in pairs(opt.memory or {}) do memory[k] = v end
end
local function run(from, ticks, opt)
  opt = opt or {}
  for t = from, from + ticks do
    if goal then
      local dx, dy = goal.x - me.x, goal.y - me.y
      local d = math.sqrt(dx * dx + dy * dy)
      if d <= 10 then me, goal = { x = goal.x, y = goal.y, z = goal.z }, nil else me = { x = me.x + dx / d * 10, y = me.y + dy / d * 10, z = goal.z } end
    end
    if opt.each then opt.each(t) end
    memory.now = t / 4
    local party = {}
    for i, n in ipairs({ "Degmir", "Degzan", "Degvar", "Degbel" }) do
      party[i] = { name = n, guid = string.format("%016X", 0x500 + i), unit = 100 + i, in_view = true, online = true, distance = 3, x = me.x + 1, y = me.y, z = me.z,
                   health = 900, max_health = 900, power = 900, max_power = 900, power_type = 0, level = 33, dead = false }
      on_message(string.lower(n), "hi 1 dps 0 0 0 1 0 0 - 0 1000 - 0 - 0.0 -")
    end
    decide({ tick = t, time = t / 4, guid = "0000000000000401", map = 0, x = me.x, y = me.y, z = me.z, facing = 0, health = 900, max_health = 900, power = 100,
             max_power = 100, power_type = 1, base_mana = 0, level = 33, class = 1, race = opt.race or 1, money = 10000, free_slots = 20, items = {},
             units = math.abs(me.x - INN.x) + math.abs(me.y - INN.y) < 40 and { { guid = "f130000930000001", name = "Innkeeper Anderson", npc_flags = 66177, distance = 3, dead = false,
               health = 100, max_health = 100, hostile = false, unit_flags = 0, x = INN.x, y = INN.y, z = INN.z, level = 30 } } or {},
             objects = {}, party = party, errands = {}, presses = {}, auras = {}, in_combat = false, moving = goal ~= nil, move_remaining = 0, dead = false, ghost = false })
    if opt.till and opt.till() then return t end
  end
end
local BY = include("instances").instances.smlib.hearth_out and include("instances").instances.smlib.hearth_out.inn.alliance.by or {}
local meet = include("instances").instances.smlib.outside.meet
local function by_order()   -- the named places ordered, in turn, then the door
  local n = 0
  for _, o in ipairs(orders) do
    if n < #BY then if math.abs(o.x - BY[n + 1].x) < 1 then n = n + 1 elseif math.abs(o.x - meet.x) < 60 then return false, n end end
  end
  return #BY == 4 and n == #BY, n
end
local function here() return math.sqrt((me.x - meet.x) ^ 2 + (me.y - meet.y) ^ 2) < 40 end
local function trail() local t = {} for i, o in ipairs(orders) do if i < 9 then t[i] = string.format("%.0f %.0f", o.x, o.y) end end return table.concat(t, ", ") .. " | " .. table.concat(said, " | ", math.max(1, #said - 6)) end

-- 1. Home at the inn, standing there: the four places in turn, then the door.
base(INN)
run(1001, 1500, { till = here })
local ok, n = by_order()
expect(ok and here(), "from the inn: by the four places to the door", n .. " | " .. trail())
expect(has("leg 1 of 5") and has("leg 5 of 5") and not has("NO WHOLE WAY") and not has("PLACE US"), "every leg named with the planner's word, no placement asked", trail())
-- 2. Home in Northshire, at the Monastery's door: no trip there on foot; set
-- down at the inn in the same run: bound there, and back by the road.
base(meet, { home = NORTHSHIRE })
run(1001, 40, { till = function() return has("no trip") end })
expect(has("no trip"), "unbound at the Monastery: no trip to the inn on foot", trail())
me, goal, orders = { x = INN.x + 5, y = INN.y, z = INN.z }, nil, {}
run(1100, 1700, { till = function() return home == INN and here() end })
ok, n = by_order()
expect(home == INN and has("home is now the inn") and ok and here(), "set down at the inn: bound, then by the road to the door", tostring(home == INN) .. " " .. tostring(n) .. " | " .. trail())
-- 3. Midway, a restart (memory gone): on from there, not back.
base({ x = 100, y = 1050, z = 80 })
run(1001, 1000, { till = here })
expect(orders[1] and math.abs(orders[1].x - BY[2].x) < 1 and here(), "taken up midway: on to the next place, not back", trail())
-- 4. A fight draws them 90 yards back past a named place: not back a leg.
base({ x = BY and BY[1] and BY[1].x or 0, y = BY[1] and BY[1].y or 0, z = 85 })
run(1001, 40, { till = function() return orders[1] end })
me, goal, orders = { x = me.x - 10, y = me.y - 90, z = 85 }, nil, {}
run(1010, 12)
expect(orders[1] and BY[2] and math.abs(orders[1].x - BY[2].x) < 1, "90 yards back after a fight: still on the leg begun", trail())
-- 5. Set down at the inn again from the last leg (the stone): the road anew.
base({ x = 2600, y = 0, z = 60 })
run(1001, 40, { till = function() return orders[1] end })
me, goal, orders = { x = INN.x, y = INN.y, z = INN.z }, nil, {}
run(1010, 60)
expect(orders[1] and BY[1] and math.abs(orders[1].x - BY[1].x) < 1, "home by the stone from the last leg: the road from its start", trail())
-- 6. A leg with no whole way: said once with both ends, walked all the same.
base(INN)
whole = false
run(1001, 60)
do
  local c = 0
  for _, s in ipairs(said) do if string.find(s, "NO WHOLE WAY", 1, true) then c = c + 1 end end
  expect(c == 1 and has("to -543 613 85"), "a leg not whole: said once, both ends named", c .. " | " .. trail())
end
-- 7. The Horde has no such road; nor does a place far off it.
base(INN)
run(1001, 60, { race = 2 })
expect(not has("the road, leg"), "a Horde leader: no road", trail())
base(NORTHSHIRE)
run(1001, 60)
expect(not has("the road, leg"), "in Northshire: not on the road, as before", trail())
-- 8. Memory of another shape: no error, as fresh.
base(INN, { memory = { road = "x", inn_far = {} } })
run(1001, 60)
expect(orders[1] and BY[1] and math.abs(orders[1].x - BY[1].x) < 1, "memory of another shape: as fresh", trail())
base(INN, { memory = { road = { inn = INN.x, leg = 9, x = INN.x, y = INN.y } } })
run(1001, 60)
expect(orders[1] and BY[1] and math.abs(orders[1].x - BY[1].x) < 1, "a leg that is not on the list: as fresh", trail())
-- 9. The other three wings use the same road.
for _, k in ipairs({ "smgy", "smarm", "smcath" }) do
  base(INN, { key = k })
  run(1001, 60)
  expect(orders[1] and BY[1] and math.abs(orders[1].x - BY[1].x) < 1, k .. ": the same road", trail())
end
if bad > 0 then error("failed: " .. bad) end
