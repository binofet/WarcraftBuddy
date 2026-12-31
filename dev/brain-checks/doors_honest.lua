-- Locked doors are not clicked to see if they give. The server opens a door
-- or button on a plain use without checking its lock; the real client refuses
-- the click without the key. 22:30 and 22:43 in Blackrock Depths the leader
-- opened the Bar Door (key 11602) and the Lyceum (key 11000 or Lockpicking 250)
-- with bare clicks, keyless: now it says so and leaves what is behind them.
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

local function said_n(text) local n = 0 for _, t in ipairs(said) do if string.find(t, text, 1, true) then n = n + 1 end end return n end
local with_lock
local function scene(entry, name, held)
  fresh("Joel") kept = {}
  if with_lock then wb.lock = function(e) return with_lock[e] end end
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  wb.items = function() return held and { { entry = held, count = 1, guid = "4000000000000ABC" } } or {} end
  memory.woke, memory.inside, memory.phase = "used", true, "walk"
  memory.run = { n = 1, at = 0, last_fight = 0, pulls = 60, down = {} }
  memory.stop = 11
  local door = { guid = "F110000000000D00", entry = entry, name = name, type = 0, ready = true, x = 1311.5, y = -343.1, z = -92 }
  door.flags = DOOR_FLAGS
  memory.door = { guid = door.guid, entry = entry, name = name, x = door.x, y = door.y, z = door.z, at = 1, tried = {}, stop = 11 }
  for tick = 1, 40 do
    local o = at_door(tick + 100)
    o.x, o.y, o.z = 1312, -340, -92
    for i, m in ipairs(o.party) do m.x, m.y, m.z = 1313, -338, -92 o.units[i].x, o.units[i].y, o.units[i].z = 1313, -338, -92 end
    local c = {} for k, v in pairs(door) do c[k] = v end
    c.distance = 3
    o.objects = { c }
    decide(o)
  end
end

-- 1. The Lyceum, nobody with the key, no rogue's Lockpicking: not clicked.
scene(170558, "The Lyceum")
expect(#used == 0, "the Lyceum, keyless: never used", #used)
expect(said_n("The Lyceum is locked (it wants item 11000 or Lockpicking 250)") == 1, "and it says what the lock wants", table.concat(said, " | "))
expect(memory.stop == 12 and said_n("door stays shut: The Lyceum") == 1, "the stop behind it is left", tostring(memory.stop) .. " " .. table.concat(said, " | "))

-- 2. The Bar Door, without the Grim Guzzler Key: the same.
scene(170571, "Bar Door")
expect(#used == 0 and said_n("Bar Door is locked (it wants item 11602)") == 1, "the Bar Door, keyless: never used", #used .. " " .. table.concat(said, " | "))

-- 3. With the key in the bags it is used, as a player would.
scene(170558, "The Lyceum", 11000)
expect(#used >= 1 and said_n("is locked") == 0, "the Lyceum with the Shadowforge Key: used", #used .. " " .. table.concat(said, " | "))

-- 4. A door that wants nothing (Doodad_BlackRockDoors03, lock 85): used.
scene(170577, "Doodad_BlackRockDoors03")
expect(#used >= 1, "a door that wants nothing is used", #used)

-- 5. Where the build has wb.lock, its answer rules, for any object; a lock
-- with no key or Lockpicking way (85: a script's door) is not used.
with_lock = { [170558] = { id = 680, ways = { { item = 11000 }, { lock_type = 1, skill = 250 }, { lock_type = 10, skill = 0 } } },
              [170577] = { id = 85, ways = {} },
              [180000] = { id = 0, ways = {} } }
scene(170558, "The Lyceum")
expect(#used == 0 and said_n("it wants item 11000 or Lockpicking 250") == 1, "wb.lock: the Lyceum keyless, not used", #used .. " " .. table.concat(said, " | "))
scene(170558, "The Lyceum", 11000)
expect(#used >= 1, "wb.lock: with the key, used", #used)
scene(170577, "Doodad_BlackRockDoors03")
expect(#used == 0 and said_n("what a script does (lock 85)") == 1, "wb.lock: a lock with no way a player has, not used", #used .. " " .. table.concat(said, " | "))
scene(180000, "A plain door")
expect(#used >= 1, "wb.lock: no lock, used", #used)
-- 6. A "quick open" lock (type 10, Opening): The Final Chamber (142207, lock
-- 86, flags 32) is a player's click (dga Gnomeregan 08:21: left shut, and
-- Thermaplugg with it); one flagged locked (34) stays shut, and so does the
-- Lyceum (its lock has a type-10 way too) while flags are not seen.
with_lock[142207] = { id = 86, ways = { { lock_type = 10, skill = 0 } } }
with_lock[90858] = { id = 86, ways = { { lock_type = 10, skill = 0 } } }
scene(142207, "The Final Chamber")
expect(#used >= 1 and said_n("is locked") == 0, "a quick-open lock, The Final Chamber by name: used", #used .. " " .. table.concat(said, " | "))
DOOR_FLAGS = 32
scene(90858, "Workshop Door")
expect(#used >= 1, "a quick-open lock on an object not flagged locked (32): used", #used .. " " .. table.concat(said, " | "))
DOOR_FLAGS = 34
scene(90858, "Workshop Door")
expect(#used == 0 and said_n("what a script does (lock 86)") == 1, "a quick-open lock on an object flagged locked (34): not used", #used .. " " .. table.concat(said, " | "))
DOOR_FLAGS = nil
scene(170558, "The Lyceum")
expect(#used == 0, "the Lyceum's quick-open way, no flags seen: not used", #used)
-- 7. An "open" lock (type 13, the kneeling Open, or 5: a chest's lock):
-- Doan's Strongbox (103821, lock 43, one way of type 13) is a player's click (dga, the Library, 2026-12-25
-- 04:45:12: "it is locked, it wants what a script does (lock 43)", and the
-- Scarlet Key stayed in it). Flagged locked it is not; a door with such a
-- lock, its flags not seen, is not.
do
  with_lock[103821] = { id = 43, ways = { { lock_type = 13, skill = 0 } } }
  with_lock[170558] = { id = 680, ways = { { lock_type = 5, skill = 0 } } }
  local camp = include("camp")
  local o = { items = {}, units = {}, objects = {} }
  local ok, why = camp.may_use(o, { entry = 103821, type = 3 })
  expect(ok == true, "an open lock on a chest: a player's click", tostring(why))
  ok, why = camp.may_use(o, { entry = 103821, type = 3, flags = 2 })
  expect(ok == false and why == "what a script does (lock 43)", "the chest flagged locked: not used", tostring(why))
  ok, why = camp.may_use(o, { entry = 103821, type = 3, flags = 0 })
  expect(ok == true, "the chest with flags seen, not locked: used", tostring(why))
  with_lock[2843] = { id = 57, ways = { { lock_type = 5, skill = 0 } } }
  ok, why = camp.may_use(o, { entry = 2843, type = 3 })
  expect(ok == true, "a type 5 open lock on a chest: used too", tostring(why))
  -- Type 12, "Open Tinkering": the Cathedral's Torch (97701, lock 93), which opens the Secret Door before Fairbanks.
  with_lock[97701] = { id = 93, ways = { { lock_type = 12, skill = 0 } } }
  with_lock[90858] = { id = 93, ways = { { lock_type = 12, skill = 0 } } }
  ok, why = camp.may_use(o, { entry = 97701, type = 1, flags = 0 })
  expect(ok == true, "the Torch on the Cathedral's wall: a player's click", tostring(why))
  ok, why = camp.may_use(o, { entry = 97701, type = 1 })
  expect(ok == true, "and by name, its flags not seen", tostring(why))
  ok, why = camp.may_use(o, { entry = 90858, type = 1, flags = 2 })
  expect(ok == false, "such a lock on an object flagged locked: not used", tostring(why))
  ok, why = camp.may_use(o, { entry = 170558, type = 0 })
  expect(ok == false, "an open lock on a door, no flags seen: not used", tostring(why))
end
with_lock = nil

if bad > 0 then error("failed: " .. bad) end
