-- A shop stop behind a portal of the town (dg4a, 2026-12-25 13:49:48: the
-- mage's trainer below Stormwind's mage tower): the leader goes in by the
-- portal, on to the next stop out again by the other, a member after him; a
-- portal that does not take us is let be, and the stop left out as before.
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local JENNEA, NEXT = { x = -8990, y = 863, z = 29.6 }, { x = -8900, y = 780, z = 90 }
local said, me, goal, carried, broken, approached
-- Two pieces of ground: the cellar below, everything else above.
local function below(z) return z < 45 end
local function plan(fz, x, y, z)
  if below(fz) == below(z) then return { points = { { x, y, z } }, length = 50, partial = false } end
  return { points = { { x + 24, y, 60 } }, length = 500, partial = true }
end
local function base(name, x, y, z)
  said, me, goal, carried, approached = {}, { x = x, y = y, z = z }, nil, 0, 0
  for k in pairs(inc) do inc[k] = nil end
  wb = setmetatable({ name = name, log = function(s) said[#said + 1] = s end,
    path = function(a, b, c) return plan(me.z, a, b, c) end, path_from = function(_, _, c, d, e, f) return plan(c, d, e, f) end,
    move_to = function(a, b, c) if below(me.z) == below(c) then goal = { x = a, y = b, z = c } end return true end,
    step = function() return true end, stop = function() goal = nil end, approach = function() approached = approached + 1 return true end,
    spellbook = function() return {} end, spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end,
    spawns = function() return {} end, combo_points = function() return 0 end, cooldown = function() return 0 end, mounted = function() return false end,
  }, { __index = function() return none end })
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance stocks")
  memory.woke = "used"
end
local function has(t) for _, s in ipairs(said) do if string.find(s, t, 1, true) then return s end end end
local inside
local function walk(per)
  if goal then
    local dx, dy, dz = goal.x - me.x, goal.y - me.y, goal.z - me.z
    local d = math.sqrt(dx * dx + dy * dy)
    if d <= per then me, goal = { x = goal.x, y = goal.y, z = goal.z }, nil else me = { x = me.x + dx / d * per, y = me.y + dy / d * per, z = me.z + dz / d * per } end
  end
  if broken then return end
  for i, p in ipairs({ { -9017.1, 877, 148.6, -9018.6, 887.7, 29.6 }, { -9020.4, 889.1, 29.6, -9015.8, 874.9, 148.6 } }) do
    local now = math.abs(me.x - p[1]) < 1.5 and math.abs(me.y - p[2]) < 1.5 and math.abs(me.z - p[3]) < 3
    if now and inside ~= i then me, goal, carried = { x = p[4], y = p[5], z = p[6] }, nil, carried + 1 inside = 3 - i return end
    if not now and inside == i then inside = nil end
  end
end
local function run(from, ticks, each)
  for t = from, from + ticks do
    walk(2)
    local o = { tick = t, time = t / 4, guid = "0000000000000401", map = 0, x = me.x, y = me.y, z = me.z, facing = 0, health = 900, max_health = 900, power = 100, max_power = 100,
                power_type = 1, base_mana = 0, level = 24, class = 1, money = 10000, free_slots = 20, items = {}, units = {}, party = {}, errands = {}, presses = {}, auras = {},
                objects = {}, in_combat = false, moving = goal ~= nil, move_remaining = 0, dead = false, ghost = false }
    for i, n in ipairs({ "Nusbel", "Delzin", "Joxfay", "Bexhil" }) do
      o.party[i] = { name = n, guid = string.format("%016X", 0x500 + i), unit = 100 + i, in_view = true, online = true, distance = 3, x = me.x + 1, y = me.y, z = me.z,
                     health = 900, max_health = 900, power = 900, max_power = 900, power_type = 0, level = 24, dead = false }
    end
    if each and each(o) == "stop" then return t end
    decide(o)
  end
end
local function list() return { x = JENNEA.x, y = JENNEA.y, z = JENNEA.z, map = 0, made_gap = 900, after = { x = NEXT.x, y = NEXT.y, z = NEXT.z, map = 0, made_gap = 900 } } end

-- 1. The leader: in, trade a while, and out to the next stop.
base("Guxdan", -8900, 800, 90)
memory.shop = list()
local reached
run(1001, 900, function(o) if not reached and math.abs(o.x - JENNEA.x) < 12 and math.abs(o.y - JENNEA.y) < 12 and o.z < 35 then reached = true end
  if type(memory.shop) ~= "table" then return "stop" end end)
expect(reached and has("in by the portal of Stormwind's mage tower") and has("through the portal"), "the leader: in by the portal, to the trainer", table.concat(said, " | "))
expect(carried == 2 and me.z > 80 and has("out by the portal"), "and out again to the next stop", carried .. " z " .. me.z .. " | " .. table.concat(said, " | "))
expect(not has("PLACE US") and not has("left out"), "nothing asked, nothing left out", table.concat(said, " | "))

-- 2. The portal does not take us: let be, the stop left out, on to the next.
base("Guxdan", -8900, 800, 90)
broken = true
memory.shop = list()
run(1001, 900, function() if type(memory.shop) ~= "table" then return "stop" end end)
expect(has("does not take us") and has("left out") and not has("PLACE US"), "a portal that does not take us: let be, the stop left out", table.concat(said, " | "))
broken = false

-- 3. A member in sight of the leader, who is below: by the portal, not
--    straight at him.
base("Delzin", -8950, 820, 95)
run(1001, 500, function(o)
  o.guid, o.class, o.power_type = "0000000000000402", 8, 0
  local dx, dy, dz = JENNEA.x - o.x, JENNEA.y - o.y, JENNEA.z - o.z
  local d = math.sqrt(dx * dx + dy * dy + dz * dz)
  o.party[1] = { name = "Guxdan", guid = "0000000000000401", unit = 1, in_view = true, online = true, distance = d, x = JENNEA.x, y = JENNEA.y, z = JENNEA.z, health = 900, max_health = 900,
                 power = 0, max_power = 100, power_type = 1, level = 24, dead = false, is_leader = true }
  o.units[1] = { guid = "0000000000000401", name = "Guxdan", is_player = true, hostile = false, dead = false, class = 1, level = 24, distance = d, x = JENNEA.x, y = JENNEA.y, z = JENNEA.z,
                 health = 900, max_health = 900 }
  memory.orders = { time = o.time, tick = o.tick, map = 0, phase = "travel", shop = true, x = JENNEA.x, y = JENNEA.y, z = JENNEA.z }
  memory.heard = { guxdan = { time = o.time, map = 0, role = "tank" } }
end)
expect(carried == 1 and me.z < 45, "a member: after the leader by the portal", carried .. " z " .. me.z .. " | " .. table.concat(said, " | "))

-- 4. Memory of another shape, and no travel.lua at all: as before, no error.
base("Guxdan", -8900, 800, 90)
memory.shop, memory.gap_walk, memory.gap_let = list(), "x", 7
local ok, err = pcall(run, 1001, 40)
expect(ok and carried == 0, "memory of another shape: no error", err)
base("Guxdan", -8900, 800, 90)
inc["world/travel"] = {}
memory.shop = list()
run(1001, 40)
expect(has("left out"), "no gap_to: the stop left out", table.concat(said, " | "))
if bad > 0 then error("failed: " .. bad) end
