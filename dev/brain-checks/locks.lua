-- Locked doors and restarts, against a stand-in for the harness.
-- 1. A rogue asked to pick a lock reads its Lockpicking: short, it says so and
--    uses nothing; enough, it walks there and uses the lock (Pick Lock is cast
--    by wb.use_object).
-- 2. Joel's leader at the Giant Doors in Blackrock Depths, no lever near them:
--    after trying the door it asks the party's rogue to pick the Shadowforge
--    Lock; told the rogue's skill is short, it goes on past that stop instead
--    of ending the run (21:38: the run ended there, the party stood).
-- 3. A restart inside: the kept stop and bosses are taken up, and what else is
--    kept (own_bars) survives the leader's writes.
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

-- 1. The rogue.
local camp
local function rogue(value)
  fresh("Rook") skill = value memory = {}
  camp = include("camp")
  expect(camp.heard("Joel", "pick 161460 615.6 -49.8 -60.1 250"), "a pick request is heard", "")
  for tick = 1, 4 do camp.pick(body(tick, 700, -100)) end            -- far off: walks
  local o = body(5, 614, -48)
  local lock = {} for k, v in pairs(LOCK) do lock[k] = v end
  lock.distance = 2
  o.objects = { lock }
  for tick = 5, 8 do o.tick = tick camp.pick(o) end                 -- there: uses it
end
rogue(100)
expect(#used == 0 and told[1] == "joel lock 161460 short 100 250", "Lockpicking 100 of 250: says so, uses nothing", told[1])
rogue(280)
expect(#moves > 0 and moves[1].x == 615.6, "Lockpicking 280: walks to the lock", #moves)
expect(#used == 1 and used[1] == LOCK.guid, "and uses it", #used)

-- 2. Joel's leader at the Giant Doors.
fresh("Joel") kept = { own_bars = true } skill = 0
memory = {}
assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
memory.woke, memory.inside, memory.phase = "used", true, "walk"
memory.run = { n = 1, at = 0, last_fight = 0, down = { [9319] = true, [9025] = true, [9018] = true } }
memory.stop = 4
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
-- As the leader walking into it records it (that part is unchanged).
memory.door = { guid = DOOR.guid, entry = DOOR.entry, name = DOOR.name, tried = {}, x = 720.7, y = -104.4, z = -60.1,
                back = { x = 700, y = -104.4, z = -60.1 } }
local asked
for tick = 1, 200 do
  decide(at_door(tick))
  for _, t in ipairs(told) do if string.find(t, "^rook pick 161460 ") then asked = t end end
  if asked then break end
end
expect(said_has("trying Giant Doors") == nil, "the leader does not press the Giant Doors: their lock stands elsewhere", table.concat(said, " | "))
expect(asked ~= nil, "no lever near: it asks Rook to pick the Shadowforge Lock", table.concat(told, " | ") .. " || " .. table.concat(said, " | "))
on_message("Rook", "lock 161460 short 100 250")
for tick = 201, 210 do decide(at_door(tick)) end
expect(memory.stop == 5 and said_has("going on past stop 4") ~= nil, "Rook's skill is short: on past stop 4, not the end of the run",
       tostring(memory.stop) .. " " .. table.concat(said, " | "))

-- 2b. Walking past the known shut door toward Angerforge (stop 7), who is not
-- behind it: the stop stands (22:06: four stops skipped in two seconds).
memory.stop, memory.door, memory.seek, memory.await = 7, nil, nil, nil
for tick = 211, 220 do
  local o = at_door(tick)
  o.moving = true
  decide(o)
end
expect(memory.stop == 7, "a shut door passed on the way to Angerforge skips nothing", tostring(memory.stop) .. " " .. (said[#said] or ""))

-- 3. A restart inside: memory gone, the kept stop and bosses taken up.
local k = kept
expect(k and k.own_bars == true, "what else was kept survives the leader's writes", k and tostring(k.own_bars))
fresh("Joel") kept = { own_bars = true, dungeon = { instance = "brd", map = 230, stop = 6, n = 1, down = { 9319 } } }
memory = {}
assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
for tick = 1, 20 do decide(at_door(tick + 400)) end
expect(memory.stop == 6 and memory.run.down[9319] == true, "after a restart inside: stop 6, Grebmar down",
       tostring(memory.stop) .. " " .. table.concat(said, " | "))
expect(said_has("taken up after a restart at stop 6") ~= nil, "and it says so", table.concat(said, " | "))

-- 3b. A reload mid-run (memory kept, no woke yet: the code that sets it just
-- loaded), and a kept run already finished: neither is taken up later. dga,
-- 00:02: a reload at 22:14 inside left woke "inside"; the next run's start,
-- an hour on, took up the run finished at 23:10 (stop 9 of 8) and ended.
fresh("Joel") kept = { own_bars = true, dungeon = { instance = "brd", map = 230, stop = 99, n = 1, down = { 9319 } } }
memory = { run = { n = 1, at = 5, last_fight = 5, down = {} }, stop = 4 }
assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
decide(at_door(500))
expect(memory.woke == "outside", "a reload with a run in memory is not a wake inside", tostring(memory.woke))
fresh("Joel") kept = { own_bars = true, dungeon = { instance = "brd", map = 230, stop = 99, n = 1, down = { 9319 } } }
memory = {}
assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
for tick = 1, 20 do decide(at_door(tick + 600)) end
expect(said_has("taken up") == nil and memory.stop < 99, "a kept run past its last stop is not taken up", tostring(memory.stop) .. " " .. table.concat(said, " | "))

-- 3c. Joel's warrior keeps tonight's run (stop 10; Bael'Gar, Angerforge,
-- Argelmach, Flamelash down). No instance id or clock tells a reset BRD from
-- it, so the world does: one of those bosses alive means a new instance.
local JOEL = function() return { own_bars = true, dungeon = { instance = "brd", map = 230, stop = 10, n = 1, down = { 8983, 9016, 9033, 9156 } } } end
fresh("Joel") kept = JOEL()
memory = {}
assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
for tick = 1, 20 do decide(at_door(tick + 700)) end
expect(memory.stop == 10, "taken up at stop 10", tostring(memory.stop))
for tick = 21, 30 do
  local o = at_door(tick + 700)
  o.units[5] = { guid = "F13000000000232F", entry = 9016, name = "Bael'Gar", hostile = true, dead = false, is_player = false,
                 x = o.x + 60, y = o.y, z = o.z, distance = 60, health = 9000, max_health = 9000, level = 57,
                 unit_flags = 0, npc_flags = 0, target = "0000000000000000", in_combat = false, moving = false, speed = 0, facing = 0 }
  decide(o)
end
expect(memory.stop == 1 and next(memory.run.down) == nil and said_has("Bael'Gar stands alive: a new instance") ~= nil,
       "a boss kept as down, alive: a new instance, the run afresh", tostring(memory.stop) .. " " .. table.concat(said, " | "))
expect(kept.dungeon == nil and kept.own_bars == true, "the kept run dropped, own_bars kept", tostring(kept.dungeon) .. " " .. tostring(kept.own_bars))

-- A minute outside, alive: the kept run is abandoned; own_bars stays.
fresh("Joel") kept = JOEL()
memory = {}
assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
for tick = 1, 300 do
  local o = at_door(tick + 900)
  o.map, o.time = 0, tick / 4
  decide(o)
end
expect(kept.dungeon == nil and kept.own_bars == true, "a minute outside, alive: the kept run dropped, own_bars kept",
       tostring(kept.dungeon) .. " " .. tostring(kept.own_bars))


-- 3d. Kept as out on a supply trip (dga Gnomeregan 09:00: out to mend at
-- stop 4 of 4): a minute outside does not drop it, and a restart in town
-- takes it up on the way back in, though we woke outside.
fresh("Joel") kept = JOEL() kept.dungeon.out = true
memory = {}
assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
for tick = 1, 300 do
  local o = at_door(tick + 1900)
  o.map, o.time = 0, tick / 4
  decide(o)
end
expect(type(kept.dungeon) == "table" and kept.dungeon.stop == 10, "kept as out on a trip: a minute outside does not drop it", tostring(kept.dungeon))
for tick = 301, 330 do decide(at_door(tick + 1900)) end
expect(memory.stop == 10 and said_has("taken up") ~= nil, "woke outside, kept as out on a trip: taken up at stop 10 on the way in",
       tostring(memory.stop) .. " " .. table.concat(said, " | "))

-- 4. The warrior's ghost above Blackrock Mountain's portal, the way down ending
-- where it stands (22:55): after three minutes no nearer, the spirit healer.
fresh("Joel") kept = {}
memory = {}
assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
memory.woke = "used"
local healer_walk = 0
wb.spawns = function(e) if e == 6491 then return { { x = -6863, y = -1537, z = 242 } } end return {} end
wb.move_to = function(x, y) if x == -6863 then healer_walk = healer_walk + 1 end moves[#moves + 1] = { x = x, y = y } return true end
for tick = 1, 800 do
  local o = body(tick, -7189.3, -960.0, 0)
  o.z, o.class, o.ghost, o.dead = 251.3, 1, true, true
  o.corpse = { x = -7178.8, y = -970.0, z = 246.6, same_map = true, distance = 15, wait = 0 }
  decide(o)
end
expect(said_has("to the spirit healer") ~= nil and healer_walk > 0, "a ghost three minutes no nearer goes to the spirit healer",
       table.concat(said, " | "))

if bad > 0 then error("failed: " .. bad) end
