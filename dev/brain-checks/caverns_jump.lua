-- A walk to a stop that gets no nearer is given up after thirty seconds,
-- whether the body stands or paces (dgh in Shadowfang Keep, 2026-12-23
-- 13:40 and 15:49: the body flipped between two floors, the route left
-- jumping from 36 to 55 yards every three seconds, ten minutes each time).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, kept, told, used, cast = {}, nil, {}, {}, {}
local none = function() end
local SPELLS = { [118] = "Polymorph", [12975] = "Last Stand", [2054] = "Heal" }
local function base(name, extra)
  said, kept, told, used, cast = {}, nil, {}, {}, {}
  local t = {
    name = name,
    log = function(s) said[#said + 1] = s end,
    keep = function(k) kept = k return true end, kept = function() return kept end,
    spellbook = function() return {} end, spell_count = function() return 0 end,
    services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end,
    creature = function() return { type = 7, rank = 1 } end,
    combo_points = function() return 0 end, cooldown = function() return 0 end, mounted = function() return false end,
    move_to = function() return true end, approach = function() return true end,
    tell = function(to, s) told[#told + 1] = to .. ": " .. s end,
    use_item = function(g) used[#used + 1] = g end,
    cast = function(id, g) cast[#cast + 1] = SPELLS[id] or id end,
    spell = function(id)
      return SPELLS[id] and { name = SPELLS[id], cost = 0, cost_percent = 0, power_type = 0, cooldown = 0, cast_time = 0, range = 30, range_min = 0,
                              range_friend = 0, effects = { 0, 0, 0 }, points = { 0, 0, 0 }, auras = { 0, 0, 0 }, targets = { 0, 0, 0 } } or nil
    end,
  }
  for k, v in pairs(extra or {}) do t[k] = v end
  wb = setmetatable(t, { __index = function() return none end })
  for k in pairs(inc) do inc[k] = nil end
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance stocks")
  memory.woke, memory.inside = "used", true
end
local function has(text) for _, s in ipairs(said) do if string.find(s, text, 1, true) then return s end end end
local function obs_of(tick, guid, class, extra)
  local o = { tick = tick, time = tick / 4, guid = guid, map = 34, x = 0, y = 0, z = 0, facing = 0,
              health = 900, max_health = 900, power = 300, max_power = 1000, power_type = class == 1 and 1 or 0, base_mana = 300,
              level = 25, class = class, money = 10000, free_slots = 20, items = {}, units = {}, party = {}, errands = {}, presses = {},
              auras = {}, objects = {}, in_combat = true, moving = false, move_remaining = 0, dead = false, ghost = false }
  for k, v in pairs(extra or {}) do o[k] = v end
  return o
end



-- The Wailing Caverns' upper level (Lord Serpentis, Verdan the Everliving)
-- is reached by a jump the walking map has no link for: a stop with jump =
-- the landing. The leader walks to the stop, jumps (wb.jump), waits at the
-- landing; each member, the leader over, walks to the take-off and jumps.
local FROM, TO = { x = -293.1, y = 0.3, z = -57.9 }, { x = -288.3, y = 4.7, z = -63.8 }
local jumps, refuse = {}, nil
local function start(name)
  jumps = {}
  base(name, { jump = function(x, y, z) jumps[#jumps + 1] = { x = x, y = y, z = z } if refuse then return false, refuse end return true end })
  on_input("instance wc")
  memory.woke, memory.inside = "used", true
  memory.run = { n = 1, at = 0, last_fight = 0, pulls = 20, kills = 30, down = { [3671] = true, [3653] = true, [3669] = true, [3670] = true, [3674] = true } }
  memory.phase, memory.on_map, memory.arrived = "walk", 43, 0
end
local data = include("instances")
local JUMP
for i, st in ipairs(data.instances.wc.stops) do if st.jump then JUMP = i end end
expect(JUMP and data.instances.wc.stops[JUMP + 1] and data.instances.wc.stops[JUMP + 1].name == "Lord Serpentis", "the Caverns: a jump stop, then Lord Serpentis", tostring(JUMP))
local function leader(tick, at, moving, far)
  local o = obs_of(50000 + tick, "0000000000000156", 1, { map = 43, x = at.x, y = at.y, z = at.z, in_combat = false, moving = moving or false, level = 21 })
  for i, n in ipairs({ "Ragmir", "Ragtok", "Ragsyn", "Ragbol" }) do
    local d = far and i == 2 and far or 3
    o.party[i] = { name = n, guid = string.format("%016X", 0x400 + i), unit = 100 + i, in_view = true, online = true, distance = d,
                   x = at.x - d, y = at.y, z = at.z, health = 900, max_health = 900, power = 1500, max_power = 1500, power_type = 0, level = 21, dead = false }
  end
  decide(o)
end
-- 1. At the take-off, standing: the jump is asked, to the landing.
start("Ragdan") memory.stop = JUMP
for t = 1, 6 do leader(t, FROM) end
expect(#jumps == 1 and jumps[1].x == TO.x and jumps[1].z == TO.z and memory.stop == JUMP, "at the take-off: one jump asked, to the landing", #jumps .. " stop " .. tostring(memory.stop) .. " | " .. table.concat(said, " | "))
-- 2. Landed, one of us 10 yards off: waited for; all near: the stop is done.
for t = 7, 40 do leader(t, TO, false, 10) end
expect(memory.stop == JUMP and has("waiting for the others"), "landed, one not over: waited for", tostring(memory.stop) .. " | " .. table.concat(said, " | "))
leader(41, TO)
expect(memory.stop == JUMP + 1 and has("all over"), "all over: on to the next stop", tostring(memory.stop) .. " | " .. table.concat(said, " | "))
-- 3. Refused five times: said with the reason, and on without it.
start("Ragdan") memory.stop = JUMP refuse = "too far to jump: 6.4 yards"
for t = 1, 120 do leader(t, FROM) end
expect(#jumps == 5 and has("no jump at the jump to the upper level (too far to jump: 6.4 yards)") and memory.stop == JUMP + 1,
       "refused five times: said with the reason, on without it", #jumps .. " | " .. table.concat(said, " | "))
refuse = nil
-- 4. Not yet at the take-off: walked to, no jump.
start("Ragdan") memory.stop = JUMP
local walked
wb.move_to = function(x, y, z) walked = { x = x, y = y } return true end
for t = 1, 6 do leader(t, { x = -300, y = -40, z = -58 }) end
expect(#jumps == 0 and walked and math.abs(walked.x - FROM.x) < 0.5, "40 yards short: walked to the take-off, no jump", #jumps .. " " .. tostring(walked and walked.x))
-- 4b. A yard short and still walking: the walk ends on the take-off itself,
--     nothing stops it (the Slave Pens' bridge, 2026-12-26 06:27: the leader
--     stopped seven tenths of a yard short, the deck in the way of the jump).
local SHORT = { x = FROM.x - 1, y = FROM.y, z = FROM.z }
local halts = 0
start("Ragdan") memory.stop = JUMP
wb.stop = function() halts = halts + 1 end
for t = 1, 6 do leader(t, SHORT, true) end
expect(halts == 0 and #jumps == 0, "a yard short, walking: neither stopped nor jumped", halts .. " stops, " .. #jumps .. " jumps")
-- 4c. Refused a yard short: onto the take-off before the next try.
start("Ragdan") memory.stop = JUMP refuse = "Coilfang_Draenei.wmo is in the way, 2.2 yd along"
walked = nil
wb.move_to = function(x, y, z) walked = { x = x, y = y } return true end
for t = 1, 6 do leader(t, SHORT) end
expect(#jumps == 1 and walked and walked.x == FROM.x and walked.y == FROM.y, "refused a yard short: onto the take-off itself", #jumps .. " " .. tostring(walked and walked.x))
refuse = nil
-- 5. A kept record of another shape: no error.
start("Ragdan") memory.stop = JUMP memory.jumping = "x"
expect(pcall(leader, 1, FROM), "memory.jumping of another shape: no error", "")
-- 6. A member, the leader at the landing: to the take-off, then the jump.
local function member(tick, at, lead)
  local o = obs_of(60000 + tick, "0000000000000401", 5, { map = 43, x = at.x, y = at.y, z = at.z, in_combat = false, moving = false, level = 21 })
  o.party[1] = { name = "Ragdan", guid = "0000000000000156", unit = 100, in_view = true, online = true, distance = field_gap(at, lead),
                 x = lead.x, y = lead.y, z = lead.z, health = 900, max_health = 900, power = 50, max_power = 100, power_type = 1, level = 21, dead = false }
  memory.now = o.time
  on_message("Ragdan", string.format("st ready 43 %.1f %.1f %.1f none %.1f %.1f %.1f none 0 0 0", lead.x, lead.y, lead.z, lead.x, lead.y, lead.z))
  decide(o)
end
function field_gap(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end
start("Ragmir")
walked = nil
wb.move_to = function(x, y, z) walked = { x = x, y = y } return true end
for t = 1, 4 do member(t, { x = -300, y = -30, z = -60 }, TO) end
expect(#jumps == 0 and walked and math.abs(walked.x - FROM.x) < 0.5, "a member, the leader over: walks to the take-off", #jumps .. " " .. tostring(walked and walked.x) .. " | " .. table.concat(said, " | "))
for t = 5, 8 do member(t, FROM, TO) end
expect(#jumps == 1 and jumps[1].x == TO.x, "a member at the take-off: jumps after him", #jumps .. " | " .. table.concat(said, " | "))
-- 6b. A member refused a yard short: onto the take-off itself too.
start("Ragmir") refuse = "Coilfang_Draenei.wmo is in the way, 2.2 yd along"
walked = nil
wb.move_to = function(x, y, z) walked = { x = x, y = y } return true end
for t = 1, 4 do member(t, SHORT, TO) end
expect(#jumps == 1 and walked and walked.x == FROM.x, "a member refused a yard short: onto the take-off itself", #jumps .. " " .. tostring(walked and walked.x))
refuse = nil
-- 7. A member, the leader not at a landing: no jump.
start("Ragmir")
for t = 1, 6 do member(t, FROM, { x = -300, y = -12, z = -58 }) end
expect(#jumps == 0, "the leader not over: no jump", #jumps)
-- 8. The leader standing at the take-off, about to jump: we wait our turn.
start("Ragmir")
for t = 1, 6 do member(t, { x = FROM.x - 3, y = FROM.y, z = FROM.z }, FROM) end
expect(#jumps == 0, "the leader at the take-off: not before him", #jumps)

-- 9. A deep one (the Slave Pens' bridge, 48.5 yards: 66% of full health by
-- the server's rule, the hop upward counted): not before we would live.
local over = include("over_jump")
expect(math.abs(over.fall({ z = 56.9 }, { z = 8.4 }) - 0.66) < 0.01, "what the fall from the bridge costs", over.fall({ z = 56.9 }, { z = 8.4 }))
expect(over.fall(FROM, TO) == 0, "six yards cost nothing", over.fall(FROM, TO))
local BRIDGE
for i, st in ipairs(data.instances.slave.stops) do if st.jump then BRIDGE = i end end
local TOP, LAND = data.instances.slave.stops[BRIDGE], data.instances.slave.stops[BRIDGE].jump
local function pens(name)
  start(name)
  on_input("instance slave")
  memory.woke, memory.inside, memory.stop = "used", true, BRIDGE
  memory.on_map = 547
end
local function boss(tick, at, health)
  local o = obs_of(70000 + tick, "0000000000000156", 1, { map = 547, x = at.x, y = at.y, z = at.z, in_combat = false, health = health, max_health = 900, level = 63 })
  for i, n in ipairs({ "Ourmir", "Ourtok", "Oursyn", "Ourbel" }) do
    o.party[i] = { name = n, guid = string.format("%016X", 0x400 + i), unit = 100 + i, in_view = true, online = true, distance = 3,
                   x = at.x - 3, y = at.y, z = at.z, health = 900, max_health = 900, power = 1500, max_power = 1500, power_type = 0, level = 63, dead = false }
  end
  decide(o)
end
pens("Ourdan")
for t = 1, 40 do boss(t, TOP, 580) end
expect(#jumps == 0 and memory.stop == BRIDGE, "64% health on the bridge: no jump", #jumps .. " | " .. table.concat(said, " | "))
for t = 41, 60 do boss(t, TOP, 880) end
expect(#jumps >= 1 and jumps[1].z == LAND.z, "whole again: he jumps", #jumps .. " | " .. table.concat(said, " | "))
-- 9b. Into the pool below: no place of the fall is taken for dry ground, nor
--     the bridge we came from (2026-12-26 06:40:31: "out of the water: 15 s
--     standing in it, to the ground at -196 -402 20", all ten, two minutes).
pens("Ourdan")
wb.swimming = function() return false end
wb.water = function(_, _, z) return z < 8.5 and 5.2 or nil end
boss(0, TOP, 880)
for t = 1, 3 do if #jumps == 0 then boss(t, TOP, 880) end end
expect(#jumps == 1 and memory.ground == nil, "he jumps: the bridge is no ground to go back to", #jumps .. " " .. tostring(memory.ground and memory.ground.z))
for t = 1, 9 do boss(3 + t, { x = TOP.x + (LAND.x - TOP.x) * t / 10, y = TOP.y, z = TOP.z - 4.8 * t }, 880) end
expect(memory.ground == nil, "in the air: no dry ground noted", tostring(memory.ground and memory.ground.z))
for t = 13, 120 do boss(t, LAND, 880) end
expect(not has("out of the water") and memory.stop == BRIDGE + 1, "in the pool: he waits there for the others, and on", memory.stop .. " | " .. table.concat(said, " | "))
boss(121, { x = LAND.x, y = LAND.y, z = 20 }, 880) boss(122, { x = LAND.x, y = LAND.y, z = 20 }, 880)
expect(memory.ground and memory.ground.z == 20, "standing dry again: noted as ever", tostring(memory.ground and memory.ground.z))
pens("Ourdan") memory.leaping = "x"
expect(pcall(boss, 1, TOP, 880), "memory.leaping of another shape: no error", "")
-- 10. Back to life at the door, the next boss behind the jump: that jump once more, once.
local function ways(x, y, z)
  if math.abs(x - TOP.x) < 1 and math.abs(y - TOP.y) < 1 then return { length = 700, partial = false, points = {} } end
  return { length = 300, partial = true, points = {} }
end
local DOOR = { x = 100, y = -150, z = 0 }
pens("Ourdan")
wb.path = ways
memory.stop = BRIDGE + 1
for t = 1, 160 do boss(t, DOOR, 900) end
expect(memory.stop == BRIDGE and has("that jump once more"), "back at the door: the jump once more", memory.stop .. " | " .. table.concat(said, " | "))
pens("Ourdan")
wb.path = ways
memory.stop, memory.jump_again = BRIDGE + 1, BRIDGE
for t = 1, 160 do boss(t, DOOR, 900) end
expect(not has("that jump once more"), "sent back to it already and not landed: not again", table.concat(said, " | "))
-- 11. A member back at the door alone, the leader below and out of view.
local function late(tick, at, health)
  local o = obs_of(80000 + tick, "0000000000000401", 5, { map = 547, x = at.x, y = at.y, z = at.z, in_combat = false, level = 63, health = health or 900, max_health = 900 })
  o.party[1] = { name = "Ourdan", guid = "0000000000000156", unit = 100, in_view = false, online = true, distance = 9999,
                 x = 18, y = -448, health = 900, max_health = 900, power = 50, max_power = 100, power_type = 1, level = 63, dead = false }
  memory.now = o.time
  on_message("Ourdan", "st ready 547 18.0 -448.0 3.0 none 18.0 -448.0 3.0 none 0 0 0")
  decide(o)
end
pens("Ourmir")
wb.path = ways
walked = nil
wb.move_to = function(x, y, z) walked = { x = x, y = y } return true end
for t = 1, 8 do late(t, DOOR) end
expect(walked and math.abs(walked.x - TOP.x) < 0.5, "a member back at the door, the leader below: to the take-off", tostring(walked and walked.x) .. " | " .. table.concat(said, " | "))
for t = 9, 14 do late(t, TOP, 580) end
expect(#jumps == 0, "at 64% it does not jump to its death", #jumps)
for t = 15, 20 do late(t, TOP) end
expect(#jumps >= 1 and jumps[1].x == LAND.x, "and jumps after him", #jumps .. " | " .. table.concat(said, " | "))
for t = 21, 24 do late(t, LAND) end
expect(memory.behind_jump == nil, "landed: no longer behind it", tostring(memory.behind_jump))

if bad > 0 then error("failed: " .. bad) end
