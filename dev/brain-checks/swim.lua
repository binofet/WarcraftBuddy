-- A place in water that the way on foot falls short of: a straight swim
-- (dgh BFD 2026-12-24 04:01: "no nearer to Lady Sarevess ... going on
-- without it", 147 yards off in the lake). Client 441b460: wb.water, wb.swim_to.
SWIM, MOVED, BREATH, WATER, SWAM, SWIM_NO = false, nil, nil, true, nil, nil
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said = {}
local none = function() end
local function base(name, path)
  said = {}
  local t = {
    name = name, log = function(s) said[#said + 1] = s end, keep = function() return true end, kept = function() return nil end,
    spellbook = function() return {} end, spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end,
    spawns = function() return {} end, creature = function() return { type = 7, rank = 1 } end, cooldown = function() return 0 end,
    mounted = function() return false end, move_to = function() return true end, approach = function() APPROACHED = true return true end,
    path = path or function() return { length = 10, points = 2 } end,
    water = WATER and function(x, y, z) if x < -300 then return 9, -56, -65 end end or nil,
    swim_to = WATER and function(x, y, z) if SWIM_NO or (WALL_BELOW and z < -58) then return false, SWIM_NO or "a wall is in the way" end SWAM = { x = x, y = y, z = z } return true end or nil, swimming = function() return SWIM end, breath = function() if BREATH and SWIM then return BREATH[1], BREATH[2] end end,
    move_to = function(x, y, z) MOVED = { x = x, y = y, z = z } return true end, sight = function() return true end, spell = function() return nil end,
  }
  if not WATER then t.water, t.swim_to = nil, nil end
  wb = setmetatable(t, { __index = function() return none end })
  for k in pairs(inc) do inc[k] = nil end
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance sfk")
end
local function has(text) for _, s in ipairs(said) do if string.find(s, text, 1, true) then return s end end end
local function obs_of(tick, guid, map, x, y, z)
  return { tick = tick, time = tick / 4, guid = guid, map = map, x = x, y = y, z = z, facing = 0, health = 900, max_health = 900, power = 0,
           max_power = 100, power_type = 1, base_mana = 0, level = 26, class = 1, money = 10000, free_slots = 20, items = {}, units = {}, party = {},
           errands = {}, presses = {}, auras = {}, objects = {}, in_combat = false, moving = false, move_remaining = 0, dead = false, ghost = false }
end

local function member(tick, x, z)
  local m = obs_of(tick, "0000000000000158", 48, x, 220, z)
  m.party[1] = { name = "Ragdan", guid = "0000000000000156", unit = 255, in_view = true, online = true, distance = 5, x = x + 3, y = 220, z = z,
                 health = 900, max_health = 900, power = 0, max_power = 100, power_type = 1, level = 26, dead = false, is_leader = true }
  m.party_leader = "0000000000000156"
  return m
end
local function run(swim_from, ticks, combat)
  base("Ragsyn")
  memory.woke, memory.on_map, memory.arrived = "used", 48, 0
  on_input("instance bfd")
  MOVED = nil
  for t = 1, ticks do
    SWIM = t >= swim_from
    local m = member(40000 + t, SWIM and -373 or -340, SWIM and -65 or -60)
    m.in_combat = combat or false
    memory.now = m.time
    on_message("Ragdan", string.format("st walk 48 -370.0 220.0 -65.0 none -370.0 220.0 -65.0 none 0 0 0"))
    decide(m)
  end
end
local SHORT = function(x, y, z) return { length = 40, partial = true, points = { { -330, 220, -56 } } } end
local WHOLE = function(x, y, z) return { length = 40, partial = false, points = { { x, y, z } } } end
local function run(path, ticks, lx)
  base("Ragsyn", path)
  memory.woke, memory.on_map, memory.arrived = "used", 48, 0
  on_input("instance bfd")
  MOVED, SWAM, APPROACHED = nil, nil, nil
  for t = 1, ticks do
    local m = member(40000 + t, -325, -56)
    m.party[1].x, m.party[1].z, m.party[1].distance = lx or -400, -62, 75
    memory.now = m.time
    on_message("Ragdan", string.format("st walk 48 %.1f 220.0 -62.0 none %.1f 220.0 -62.0 none 0 0 0", lx or -400, lx or -400))
    decide(m)
  end
end
-- 1. The leader in the lake, the way on foot short of him: a swim, said.
run(SHORT, 12)
expect(SWAM and SWAM.x < -300 and has("swim: to "), "the way on foot short, the place in water: a swim, said", table.concat(said, " | "))
-- 2. A whole way on foot along the lake bed: swum all the same (dgh BFD
--    04:25:48: a whole route of 141 yards, and the leader stood).
run(WHOLE, 12)
expect(SWAM and has("swim: to "), "a whole way on foot to a place in deep water: swum", table.concat(said, " | "))
-- 3. The swim refused: walked toward its edge, the reason said once.
SWIM_NO = "the line leaves the water"
run(SHORT, 12)
expect(not SWAM and (MOVED or APPROACHED) and has("swim: not to ") and has("the line leaves the water"), "refused: walked on, the reason said", table.concat(said, " | "))
SWIM_NO = nil
-- 4. An older client (no wb.water): walked, no error.
WATER = false
local ok, err = pcall(run, SHORT, 12)
expect(ok and not SWAM and (MOVED or APPROACHED), "an older client: walked as before", tostring(err))
WATER = true
-- 5. At the swim's end: said once, with the breath.
run(SHORT, 12)
BREATH, SWIM = { 150, 180 }, true
local w = memory.swim
local m = member(40100, w.x, w.z) m.y = w.y
memory.now = m.time decide(m)
expect(has("swim: arrived at ") and has("breath 150 of 180 s"), "the swim's end said, with the breath", table.concat(said, " | "))
BREATH, SWIM = nil, false
-- 6. Values of another shape: no error.
run(SHORT, 2)
memory.swim, memory.swim_no = "x", 5
m = member(40200, -325, -56) memory.now = m.time
ok, err = pcall(decide, m)
expect(ok, "values of another shape: no error", tostring(err))
-- 7. The straight line refused for a wall, the place well under the surface
--    (dgh BFD 05:55:24, from the ledge to Ragdan's body): in at the surface
--    above it first.
WALL_BELOW = true
run(SHORT, 12)
expect(SWAM and SWAM.z > -58 and SWAM.x < -300 and has("in at the surface above it first"), "a wall in the straight line down: in at the surface above it",
       tostring(SWAM and SWAM.z) .. " | " .. table.concat(said, " | "))
WALL_BELOW = nil
if bad > 0 then error("failed: " .. bad) end
