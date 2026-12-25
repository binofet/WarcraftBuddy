-- A ghost held on "rest" is not failing to reach the body: the three
-- minutes start afresh after a hold (dgh BFD 2026-12-24 04:13:30: four
-- ghosts held at the door, then on "go" all four set off for the spirit
-- healer at once).
SWIM, MOVED, BREATH = false, nil, nil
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
  wb = setmetatable({
    name = name, log = function(s) said[#said + 1] = s end, keep = function() return true end, kept = function() return nil end,
    spellbook = function() return {} end, spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end,
    spawns = function() return {} end, creature = function() return { type = 7, rank = 1 } end, cooldown = function() return 0 end,
    mounted = function() return false end, move_to = function() return true end, approach = function() return true end,
    path = path or function() return { length = 10, points = 2 } end, swimming = function() return SWIM end, breath = function() if BREATH and (SWIM or BED) then return BREATH[1], BREATH[2] end end,
    move_to = function(x, y, z) MOVED = { x = x, y = y, z = z } return true end, sight = function() return true end, spell = function() return nil end,
  }, { __index = function() return none end })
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
local function ghost(tick)
  local m = member(tick, 4256, -27)
  m.map, m.y, m.ghost, m.health = 1, 649, true, 1
  m.party[1].dead = true
  return m
end
local function start()
  base("Ragsyn")
  memory.woke, memory.on_map, memory.arrived = "used", 48, 0
  on_input("instance bfd")
  wb.move_to = function() return false, "no path: test" end
end
-- 1. Three minutes walking without getting nearer to a body at the door of
--    our instance: waiting there to be placed, said once, not the spirit
--    healer (dgh BFD 06:53, dga Gnomeregan 07:53); half an hour of it with
--    nobody placing us: the spirit healer after all.
start()
for t = 1, 1400 do local m = ghost(50000 + t) memory.now = m.time decide(m) end
local n_said = 0
for _, s in ipairs(said) do if string.find(s, "waiting here to be placed", 1, true) then n_said = n_said + 1 end end
expect(n_said == 1 and not has("to the spirit healer") and memory.died.healer == nil, "three minutes no nearer a body at our door: waiting to be placed, said once",
       n_said .. " | " .. table.concat(said, " | "))
for t = 1401, 8000 do local m = ghost(50000 + t) memory.now = m.time decide(m) end
expect(has("no nearer the body in half an hour, nobody placed us"), "half an hour and nobody placed us: the spirit healer", table.concat(said, " | "))
-- 1a. The walk ended and we stand, the door 108 yards off: waiting to be
--     placed after twenty seconds, not three minutes (dgh BFD 08:50, the cliff
--     above the door).
start()
for t = 1, 100 do local m = ghost(50000 + t) memory.now = m.time decide(m) end
expect(has("waiting here to be placed") and memory.died.healer == nil, "standing twenty seconds, the door far: waiting to be placed", table.concat(said, " | "))
-- 1d. Waiting to be placed, then placed (the ghost 100 yards on, by the
--     door): the wait is over, said; not asked again at once (Thrall, 10:01).
start()
for t = 1, 100 do local m = ghost(50000 + t) memory.now = m.time decide(m) end
said = {}
for t = 101, 140 do local m = ghost(50000 + t) m.x, m.y = 4252, 750 memory.now = m.time decide(m) end
expect(has("placed: the way to the body looked at afresh") and not has("waiting here to be placed"), "placed after asking: the wait over, not asked again at once",
       table.concat(said, " | "))
-- 1c. Walking on (moving) the same while: not yet.
start()
for t = 1, 100 do local m = ghost(50000 + t) m.moving = true memory.now = m.time decide(m) end
expect(not has("waiting here to be placed"), "still walking: not yet", table.concat(said, " | "))
-- 1b. A body out in the world, far from the door: the spirit healer after three minutes, as before.
start()
for t = 1, 740 do
  local m = ghost(50000 + t)
  m.corpse = { same_map = true, x = 3600, y = 649, z = -27, distance = 656 }
  memory.now = m.time decide(m)
end
expect(has("no nearer the body in three minutes"), "a body out in the world: the spirit healer after three minutes, as before", table.concat(said, " | "))
-- 2. Ten seconds, then held three minutes and more: on "go", not the spirit healer.
start()
for t = 1, 40 do local m = ghost(50000 + t) memory.now = m.time decide(m) end
on_input("rest")
on_input("go")
local m = ghost(50000 + 900) memory.now = m.time decide(m)
expect(not has("no nearer the body"), "held, then go: the walk to the body starts afresh", table.concat(said, " | "))
-- 3. A spirit healer chosen before the hold (memory of the old shape, no "seen"): dropped.
start()
for t = 1, 40 do local m = ghost(50000 + t) memory.now = m.time decide(m) end
memory.died.healer, memory.died.seen = 50040, nil
m = ghost(50900) memory.now = m.time decide(m)
expect(memory.died.healer == nil, "a spirit healer chosen before the hold: dropped", tostring(memory.died.healer))
if bad > 0 then error("failed: " .. bad) end
