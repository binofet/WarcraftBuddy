-- Idle in deep water: after fifteen seconds standing in it out of a fight,
-- back to the last place we stood on the ground (dgh Blackfathom Deeps
-- 2026-12-24 03:20-03:24: five deaths with no fight in one spot in the water;
-- the client cannot read our breath yet).
SWIM, MOVED, BREATH, BED = false, nil, nil, false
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
    path = path or function() return { length = 10, points = 2 } end, swimming = function() return SWIM end, water = function(x) if DEEP and x < -360 then return 9, -56, -65 end end, breath = function() if BREATH and (SWIM or BED) then return BREATH[1], BREATH[2] end end,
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
local function run(swim_from, ticks, combat, dived)
  base("Ragsyn")
  memory.woke, memory.on_map, memory.arrived = "used", 48, 0
  on_input("instance bfd")
  MOVED = nil
  for t = 1, ticks do
    SWIM = t >= swim_from
    local m = member(40000 + t, SWIM and -373 or -340, SWIM and -65 or -60)
    m.in_combat = combat or false
    if t == swim_from then memory.dived = dived end
    memory.now = m.time
    on_message("Ragdan", string.format("st walk 48 -370.0 220.0 -65.0 none -370.0 220.0 -65.0 none 0 0 0"))
    decide(m)
  end
end
-- 1. On the ground for a while, then twenty seconds idle in deep water: back to the ground.
run(11, 100)
expect(has("out of the water: 15 s standing in it, to the ground at -340 220 -60") and MOVED and MOVED.x == -340,
       "fifteen seconds idle in deep water: back to the ground, said", table.concat(said, " | "))
-- 1b. A wall dived under since: the ground on its other side is not gone back
-- to (Guxdan's five, 2026-12-26 15:23:30, before Lady Sarevess).
run(11, 100, false, { map = 48, from = { x = -345, y = 220, z = -60 }, to = { x = -373, y = 220, z = -65 } })
expect(not has("out of the water"), "the ground lies behind the wall we dived under: not back to it", table.concat(said, " | "))
run(11, 100, false, { map = 48, from = { x = -400, y = 220, z = -60 }, to = { x = -373, y = 220, z = -65 } })
expect(has("to the ground at -340 220 -60"), "ground on this side of it: back to it as ever", table.concat(said, " | "))
run(11, 100, false, 7)
expect(has("to the ground at -340 220 -60"), "memory of another shape: no error", table.concat(said, " | "))
-- 1a. The same, the leader dry five yards off and we breathing at the surface:
--     we stay by him (dg4h, Blackfathom 2026-12-25 20:32-20:36). He in deep
--     water too, or twenty yards off: back to the ground as before.
local function shallows(leader_x, gap)
  base("Ragsyn")
  wb.water = function(x) if x < -360 then return 3, -56, -59 end end
  memory.woke, memory.on_map, memory.arrived = "used", 48, 0
  on_input("instance bfd")
  MOVED = nil
  for t = 1, 100 do
    SWIM = t >= 11
    local m = member(40000 + t, SWIM and -363 or -340, -57)
    if SWIM then m.party[1].x, m.party[1].distance = leader_x, gap end
    memory.now = m.time
    on_message("Ragdan", string.format("st walk 48 %.1f 220.0 -57.0 none %.1f 220.0 -57.0 none 0 0 0", leader_x, leader_x))
    decide(m)
  end
end
shallows(-358, 5)
expect(not has("out of the water"), "the leader dry at five yards: we stay by him", table.concat(said, " | "))
shallows(-368, 5)
expect(has("out of the water: 15 s standing in it"), "he in deep water too: back to the ground", table.concat(said, " | "))
shallows(-343, 20)
expect(has("out of the water: 15 s standing in it"), "he dry, twenty yards off: back to the ground", table.concat(said, " | "))
-- 1b. The ground 3 yards straight above us: not gone to every tick, dropped
--     and said (dgh Blackfathom 13:19-14:16: an hour on "out of the water
--     to -783 -69 -30, 3 yards").
base("Ragsyn")
memory.woke, memory.on_map, memory.arrived = "used", 48, 0
on_input("instance bfd")
MOVED = nil
for t = 1, 100 do
  SWIM = t >= 11
  local m = member(40000 + t, -373, SWIM and -65 or -62)
  memory.now = m.time
  on_message("Ragdan", string.format("st walk 48 -370.0 220.0 -65.0 none -370.0 220.0 -65.0 none 0 0 0"))
  decide(m)
end
expect(has("not got onto from here") and memory.ground == nil, "the ground 3 yards above: dropped, said, going on", table.concat(said, " | "))
-- 2. Ten seconds only: nothing.
run(11, 50)
expect(not has("out of the water"), "ten seconds: not yet", table.concat(said, " | "))
-- 3. In a fight: never.
run(11, 100, true)
expect(not has("out of the water"), "in a fight: stays", table.concat(said, " | "))
-- 4. The breath timer read: the first reading said; under half of it out of
--    a fight, back to the ground at once, though moving.
BREATH = { 170, 180 }
run(11, 14)
expect(has("breath: 170 of 180 s") and not has("out of the water for air"), "the first reading said, nothing more with most of it left",
       table.concat(said, " | "))
BREATH = { 80, 180 }
run(11, 14)
expect(has("out of the water for air: 80 of 180 s left, to -340 220 -60") and MOVED and MOVED.x == -340, "half gone: to the ground",
       table.concat(said, " | "))
-- 5. In a fight: only under fifteen seconds.
BREATH = { 60, 180 }
run(11, 14, true)
expect(not has("for air"), "in a fight with a minute left: stays", table.concat(said, " | "))
BREATH = { 12, 180 }
run(11, 14, true)
expect(has("out of the water for air: 12 of 180 s left"), "in a fight with twelve seconds: out", table.concat(said, " | "))
-- 6. No ground known: straight up.
BREATH = { 12, 180 }
run(1, 4, true)  -- in the water from the first tick
expect(MOVED and MOVED.z == -65 + 15, "no ground known: up fifteen yards", MOVED and MOVED.z)
-- 7. A reading that holds at full while we stay under (dgh BFD 2026-12-24
--    03:52-03:53: four drowned about 185 s after their first "180 of 180"):
--    our own count from the dive, out at half of it out of a fight.
BREATH = { 180, 180 }
run(11, 11 + 300)
expect(not has("for air"), "held at full, 75 s under: not yet", table.concat(said, " | "))
run(11, 11 + 370)
expect(has("out of the water for air: 90 of 180 s left") and MOVED and MOVED.x == -340, "held at full, 92 s under: out by our own count",
       table.concat(said, " | "))
-- 8. In a fight, held at full: out with fifteen seconds of our count left.
run(11, 11 + 670, true)
expect(has("out of the water for air: 15 of 180 s left"), "in a fight, held at full: out by our own count", table.concat(said, " | "))
-- 9. On the lake bed (not swimming, the breath timer running: dgh BFD
--    2026-12-24 04:04-04:07): that is no ground; back to where we breathed.
BREATH = { 80, 180 }
base("Ragsyn")
memory.woke, memory.on_map, memory.arrived = "used", 48, 0
on_input("instance bfd")
MOVED = nil
for t = 1, 30 do
  SWIM, BED = false, t >= 11
  local m = member(40000 + t, BED and -373 or -340, BED and -65 or -60)
  memory.now = m.time
  on_message("Ragdan", "st walk 48 -370.0 220.0 -65.0 none -370.0 220.0 -65.0 none 0 0 0")
  decide(m)
end
expect(has("out of the water for air: 80 of 180 s left, to -340 220 -60") and MOVED and MOVED.x == -340,
       "on the lake bed with the timer running: back to where we breathed", table.concat(said, " | "))
-- 10. Standing at the last air point and still losing breath: the one before it.
BED = false
memory.airs = { { x = -300, y = 220, z = -55, map = 48 }, { x = -373, y = 220, z = -65, map = 48 } }
MOVED = nil
BED = true
local m = member(41000, -373, -65) memory.now = m.time decide(m)
expect(MOVED and MOVED.x == -300, "at the last air point, still under: the one before it", MOVED and MOVED.x)
BED = false
memory.airs = "x"
m = member(41001, -373, -65) memory.now = m.time
local ok, err = pcall(decide, m)
expect(ok, "a trail of another shape: no error", tostring(err))
-- 11. Not swimming, no breath timer, but deep water over us (the surface of
--     a lake, client 441b460): no ground kept there (dgh BFD 04:27).
BREATH = nil
DEEP = true
base("Ragsyn")
memory.woke, memory.on_map, memory.arrived = "used", 48, 0
on_input("instance bfd")
for t = 1, 30 do
  SWIM = false
  local m = member(40000 + t, t >= 11 and -373 or -340, t >= 11 and -56 or -60)
  memory.now = m.time
  on_message("Ragdan", "st walk 48 -370.0 220.0 -65.0 none -370.0 220.0 -65.0 none 0 0 0")
  decide(m)
end
expect(memory.ground and memory.ground.x == -340, "on the surface of deep water: no ground kept there", memory.ground and memory.ground.x)
DEEP = nil
-- 12. The way to that ground ends short from where we float, and is whole from
--     a spot by us: through the water to the spot first (afloat.lua; dg3h,
--     Blackfathom 2026-12-26 03:14).
do
  local swum
  local function short() return { length = 3, partial = true, points = { { -373, 220, -70 } } } end
  base("Ragsyn", short)
  wb.water = function(x) if x < -360 then return 9, -56, -80 end end
  wb.path_from = function(x) if x > -366 then return { length = 30, partial = false, points = { { -340, 220, -60 } } } end return short() end
  wb.swim_to = function(x, y, z) if x == -370 then return false, "a wall is in the way" end swum = { x = x, y = y, z = z } return true end
  memory.woke, memory.on_map, memory.arrived = "used", 48, 0
  on_input("instance bfd")
  MOVED = nil
  for t = 1, 100 do
    SWIM = t >= 11
    local m = member(40000 + t, SWIM and -373 or -340, SWIM and -57 or -60)
    memory.now = m.time
    on_message("Ragdan", "st walk 48 -370.0 220.0 -57.0 none -370.0 220.0 -57.0 none 0 0 0")
    decide(m)
  end
  expect(swum and swum.x > -366 and swum.x < -360 and has("from there it is whole"), "no whole way from here: to a spot of the water that has one, before walking",
         (swum and swum.x or "no swim") .. " " .. table.concat(said, " | "))
end
if bad > 0 then error("failed: " .. bad) end
