-- Who joins a fight late, on whom, and where the anchor stood: counted per
-- run (late_joins, late_fights) and said per joiner. Deadmines fight 68
-- (01:35): neighbours from their own spawns joined 39-69 s in; the healer died.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

local said, told, used, moves, kept, skill = {}, {}, {}, {}, nil, 0
local none = function() end
local function fresh(name)
  said, told, used, moves = {}, {}, {}, {}
  for k in pairs(inc) do inc[k] = nil end
  wb = setmetatable({
    name = name,
    log = function(t) said[#said + 1] = t end,
    tell = function(to, text) told[#told + 1] = to .. " " .. text end,
    use_object = function(guid) used[#used + 1] = guid return true end,
    move_to = function(x, y, z) moves[#moves + 1] = { x = x, y = y, z = z } return true end,
    approach = function(guid) moves[#moves + 1] = { guid = guid } return true end,
    skills = function() return { { id = 633, name = "Lockpicking", value = skill, max = 300 } } end,
    keep = function(t) kept = t return true end,
    kept = function() return kept end,
    spellbook = function() return {} end, spell_count = function() return 0 end,
    services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end,
  }, { __index = function() return none end })
end
local function said_has(text) for _, t in ipairs(said) do if string.find(t, text, 1, true) then return t end end end

local LOCK = { guid = "F110000000003C67", entry = 161460, name = "The Shadowforge Lock", type = 10, ready = true, x = 615.6, y = -49.8, z = -60.1 }
local function body(tick, x, y, map)
  return { tick = tick, time = tick / 4, guid = "0000000000000300", map = map or 230, x = x, y = y, z = -60.1, facing = 0,
           health = 900, max_health = 900, power = 100, max_power = 100, power_type = 3, level = 56, class = 4,
           money = 10000, free_slots = 20, items = {}, units = {}, party = {}, errands = {}, presses = {}, auras = {}, objects = {},
           in_combat = false, moving = false, move_remaining = 0, dead = false, ghost = false }
end


fresh("Joel") kept = {}
memory = {}
assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
local DOOR = { guid = "F110000000003CD8", entry = 157923, name = "Giant Doors", type = 0, ready = true, x = 723.1, y = -105.9, z = -71.5 }
local function at_door(tick)
  local o = body(tick, 720.7, -104.4)
  o.class, o.power_type, o.max_power, o.power = 1, 1, 100, 0
  o.moving, o.facing = false, math.atan2(DOOR.y - o.y, DOOR.x - o.x)
  local door = {} for k, v in pairs(DOOR) do door[k] = v end
  door.distance = math.sqrt((DOOR.x - o.x) ^ 2 + (DOOR.y - o.y) ^ 2)
  o.objects = { door }
  local names = { "Arlen", "Mira", "Rook", "Nixwick" }
  local classes = { 5, 8, 4, 9 }
  for i, n in ipairs(names) do
    o.party[i] = { name = n, guid = string.format("%016X", 0x300 + i), unit = i, in_view = true, online = true, distance = 3,
                   x = o.x - 2, y = o.y, z = o.z, health = 900, max_health = 900, power = 900, max_power = 900,
                   power_type = classes[i] == 4 and 3 or 0, level = 56, dead = false }
    o.units[i] = { guid = o.party[i].guid, name = n, class = classes[i], is_player = true, hostile = false, dead = false,
                   x = o.x - 2, y = o.y, z = o.z, distance = 3, health = 900, max_health = 900 }
  end
  return o
end
-- The blows themselves are the class library's: not what this checks.
local cb = include("combat")
cb.fight, cb.upkeep = function() return true end, function() return false end
memory.woke, memory.inside, memory.phase = "used", true, "ready"
memory.run = { n = 1, at = 0, last_fight = 0, pulls = 5, down = {} }
memory.stop, memory.since = 2, 1000
local function goblin(guid, name, x, target, hp)
  return { guid = guid, entry = 622, name = name, hostile = true, dead = false, is_player = false,
           x = x, y = -100, z = -60, distance = math.abs(x - 900), health = hp or 1500, max_health = 1500, level = 20,
           unit_flags = 0, npc_flags = 0, target = target, in_combat = true, moving = false, speed = 0, facing = 0 }
end
local arlen
for tick = 1, 140 do
  local o = at_door(tick + 1000)
  o.x, o.y, o.z = 900, -100, -60
  o.in_combat = tick <= 120
  for i, m in ipairs(o.party) do
    m.x, m.y, m.z = 902, -100, -60 o.units[i].x, o.units[i].y, o.units[i].z = 902, -100, -60
    if m.name == "Arlen" then arlen = m.guid end
  end
  o.objects = {}
  if tick <= 120 then o.units[5] = goblin("F130000000000A01", "Goblin Engineer", 903, o.guid) end
  if tick >= 60 and tick <= 120 then o.units[6] = goblin("F130000000000A02", "Goblin Craftsman", 915, arlen) end
  decide(o)
end
local joined
for _, t in ipairs(said) do if string.find(t, "joined: Goblin Craftsman", 1, true) then joined = t end end
expect(joined and string.find(joined, "on arlen", 1, true) and string.find(joined, "anchor", 1, true), "a late joiner is said with whom it came on and the anchor", joined or table.concat(said, " | "))
expect(memory.run.late_joins == 1 and memory.run.late_fights == 1, "one late joiner, one fight with any",
       tostring(memory.run.late_joins) .. " " .. tostring(memory.run.late_fights) .. " | " .. table.concat(said, " | "))

-- Running: a goblin at 20% going away from all of us is said; one at 20%
-- chasing a member 57 yards off is not.
local function chase(away)
  fresh("Joel") kept = {}
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  local cb = include("combat")
  cb.fight, cb.upkeep = function() return true end, function() return false end
  memory.woke, memory.inside, memory.phase = "used", true, "ready"
  memory.run = { n = 1, at = 0, last_fight = 0, pulls = 5, down = {} }
  memory.stop, memory.since = 2, 1000
  for tick = 1, 40 do
    local o = at_door(tick + 1000)
    o.x, o.y, o.z, o.in_combat = 900, -100, -60, true
    for i, m in ipairs(o.party) do
      m.x, m.y, m.z = 902, -100, -60 o.units[i].x, o.units[i].y, o.units[i].z = 902, -100, -60
      if m.name == "Rook" and not away then m.x = 955 + tick * 0.5 o.units[i].x = m.x end
    end
    o.objects = {}
    local x = away and (910 + tick) or (957 + tick * 0.5)
    local g = goblin("F130000000000A03", "Goblin Engineer", x, o.guid, 300)
    g.moving = true
    o.units[5] = g
    decide(o)
  end
  for _, t in ipairs(said) do if string.find(t, "running: Goblin Engineer", 1, true) then return true end end
  return false
end
expect(chase(true), "a goblin at 20% going away from all of us: running", "")
expect(not chase(false), "a goblin at 20% chasing a member far off: not running", "")

-- A straggler's fight: a foe on Rook, fifty yards from the tank, counted once
-- and said.
fresh("Joel") kept = {}
memory = {}
assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
cb = include("combat")
cb.fight, cb.upkeep = function() return true end, function() return false end
memory.woke, memory.inside, memory.phase = "used", true, "ready"
memory.run = { n = 1, at = 0, last_fight = 0, pulls = 5, down = {} }
memory.stop, memory.since = 2, 1000
for tick = 1, 40 do
  local o = at_door(tick + 1000)
  o.x, o.y, o.z, o.in_combat = 900, -100, -60, true
  local rook
  for i, m in ipairs(o.party) do
    m.x, m.y, m.z = 902, -100, -60 o.units[i].x, o.units[i].y, o.units[i].z = 902, -100, -60
    if m.name == "Rook" then m.x, m.distance, rook = 950, 50, m.guid o.units[i].x, o.units[i].distance = 950, 50 end
  end
  o.objects = {}
  o.units[5] = goblin("F130000000000A01", "Goblin Engineer", 903, o.guid)
  o.units[6] = goblin("F130000000000A04", "Druid of the Fang", 953, rook)
  decide(o)
end
local alone = 0
for _, t in ipairs(said) do if string.find(t, "alone: rook fighting Druid of the Fang, 50 yards from the tank; rook at 950 -100, tank at 900 -100", 1, true) then alone = alone + 1 end end
expect(alone == 1 and memory.run.alone_fights == 1, "a member fighting alone 50 yards off: said once, counted",
       tostring(memory.run.alone_fights) .. " | " .. table.concat(said, " | "))

-- The straggler says what keeps it: Rook, fifty yards behind, in stealth.
fresh("Rook") kept = {}
memory = {}
assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
local myguid
wb.spell = function(id) if id == 1784 then return { name = "Stealth", auras = {} } end return nil end
wb.auras = function(g) if g == myguid then return { { spell = 1784 } } end return {} end
for tick = 1, 44 do
  local o = at_door(tick + 1000)
  myguid = o.guid
  o.party = { { name = "Joel", guid = "0000000000000999", unit = 1, in_view = true, online = true, distance = 50,
                x = o.x + 50, y = o.y, z = o.z, health = 900, max_health = 900, power = 0, max_power = 100, power_type = 1, level = 56, dead = false } }
  o.units = { { guid = "0000000000000999", name = "Joel", class = 1, is_player = true, hostile = false, dead = false,
                x = o.x + 50, y = o.y, z = o.z, distance = 50, health = 900, max_health = 900 } }
  o.moving, o.move_remaining = true, 48
  o.loot = { stage = "done" }   -- a loot long finished: not looting
  decide(o)
end
local behind
for _, t in ipairs(said) do if string.find(t, "behind: 50 yards from the leader, walking", 1, true) and string.find(t, "in stealth", 1, true) and string.find(t, "; at ", 1, true) and string.find(t, ", leader at ", 1, true) then behind = t end end
expect(behind ~= nil, "a member far behind says what keeps it", table.concat(said, " | "))

-- A member whose walk is many times the way to the leader stops and walks
-- the leader's trail (dgh 04:33: 1100 yards to go, leader 40 yards off).
fresh("Rook") kept = {}
memory = {}
assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
local stopped = 0
wb.stop = function() stopped = stopped + 1 end
local here_now
wb.path = function(x, y, z)
  local d = here_now and math.sqrt((x - here_now.x) ^ 2 + (y - here_now.y) ^ 2) or 0
  return { points = {}, length = d * 1.1 }
end
local base
for tick = 1, 70 do
  local o = at_door(tick + 2000)
  base = base or { x = o.x, y = o.y }
  o.x, o.y = base.x, base.y
  -- The leader walks east from us, 1 yard a tick, to 40 yards; then stands.
  local lx = base.x + math.min(tick, 40)
  o.party = { { name = "Joel", guid = "0000000000000999", unit = 1, in_view = true, online = true, distance = lx - base.x,
                x = lx, y = base.y, z = o.z, health = 900, max_health = 900, power = 0, max_power = 100, power_type = 1, level = 56, dead = false } }
  o.units = { { guid = "0000000000000999", name = "Joel", class = 1, is_player = true, hostile = false, dead = false,
                x = lx, y = base.y, z = o.z, distance = lx - base.x, health = 900, max_health = 900 } }
  o.loot = { stage = "done" }
  memory.now = o.time
  on_message("Joel", string.format("st ready %d %.1f %.1f %.1f none %.1f %.1f %.1f none 0 0", o.map, lx, base.y, o.z, lx, base.y, o.z))
  if tick > 50 then o.moving, o.move_remaining = true, 1100 end
  here_now = o
  decide(o)
end
local long = said_has("long way: 1100 yards to go for a leader 40 yards off (asked: approach the leader, in view at")
local last = moves[#moves]
expect(long and stopped > 0 and last and last.x and last.x > base.x and last.x <= base.x + 40 and math.abs(last.y - base.y) < 1,
       "a walk of 1100 yards to a leader 40 yards off: stopped, and the leader's trail walked instead",
       tostring(long) .. " stopped " .. stopped .. " last " .. (last and (tostring(last.x) .. " " .. tostring(last.y) .. " " .. tostring(last.guid)) or "none") ..
       " base " .. base.x .. " | " .. table.concat(said, " | "))
-- A walk of about the way to the leader is left alone.
fresh("Rook") kept = {}
memory = {}
assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
for tick = 1, 60 do
  local o = at_door(tick + 3000)
  o.party = { { name = "Joel", guid = "0000000000000999", unit = 1, in_view = true, online = true, distance = 40,
                x = o.x + 40, y = o.y, z = o.z, health = 900, max_health = 900, power = 0, max_power = 100, power_type = 1, level = 56, dead = false } }
  o.units = { { guid = "0000000000000999", name = "Joel", class = 1, is_player = true, hostile = false, dead = false,
                x = o.x + 40, y = o.y, z = o.z, distance = 40, health = 900, max_health = 900 } }
  o.loot = { stage = "done" }
  memory.now = o.time
  on_message("Joel", string.format("st ready %d %.1f %.1f %.1f none %.1f %.1f %.1f none 0 0", o.map, o.x + 40, o.y, o.z, o.x + 40, o.y, o.z))
  o.moving, o.move_remaining = true, 55
  decide(o)
end
expect(not said_has("long way"), "a walk of 55 yards to a leader 40 yards off: left alone", table.concat(said, " | "))

-- No short way onto the leader's trail (the ship after VanCleef): stand, and
-- say so, rather than walk the long way.
fresh("Rook") kept = {}
memory = {}
assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
local stops = 0
wb.stop = function() stops = stops + 1 end
wb.path = function() return { points = {}, length = 900 } end
local base2
for tick = 1, 70 do
  local o = at_door(tick + 4000)
  base2 = base2 or { x = o.x, y = o.y }
  o.x, o.y = base2.x, base2.y
  local lx = base2.x + math.min(tick, 40)
  o.party = { { name = "Joel", guid = "0000000000000999", unit = 1, in_view = true, online = true, distance = lx - base2.x,
                x = lx, y = base2.y, z = o.z, health = 900, max_health = 900, power = 0, max_power = 100, power_type = 1, level = 56, dead = false } }
  o.units = { { guid = "0000000000000999", name = "Joel", class = 1, is_player = true, hostile = false, dead = false,
                x = lx, y = base2.y, z = o.z, distance = lx - base2.x, health = 900, max_health = 900 } }
  o.loot = { stage = "done" }
  memory.now = o.time
  on_message("Joel", string.format("st ready %d %.1f %.1f %.1f none %.1f %.1f %.1f none 0 0", o.map, lx, base2.y, o.z, lx, base2.y, o.z))
  if tick > 50 then o.moving, o.move_remaining = true, 1100 end
  decide(o)
end
expect(said_has("long way: no short way onto the leader's trail; standing until the leader is near") and stops > 0,
       "no short way onto the leader's trail: stands and says so", "stops " .. stops .. " | " .. table.concat(said, " | "))

if bad > 0 then error("failed: " .. bad) end
