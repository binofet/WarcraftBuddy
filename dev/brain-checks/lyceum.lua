-- The Lyceum gauntlet (instances.lua brd.encounters.lyceum), against a
-- stand-in for the harness: the leader drinks before the hall, goes for the
-- Shadowforge Flame Keepers, then to each Shadowforge Brazier until lit, and
-- goes on when the Golem Room doors open; nothing in the hall is pulled and
-- the refill rule yields. Whoever holds a Shadowforge Torch uses it on a
-- brazier near. A brazier that will not light gives up Magmus and the Emperor.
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
local objects, units = {}, {}
local function lead(tick, x, y)
  local o = at_door(tick)
  o.x, o.y, o.z = x, y, -92
  for i, m in ipairs(o.party) do m.x, m.y, m.z, m.distance = x + 2, y, -92, 2 o.units[i].x, o.units[i].y, o.units[i].z, o.units[i].distance = x + 2, y, -92, 2 end
  o.objects = {}
  for _, b in ipairs(objects) do
    local c = {} for k, v in pairs(b) do c[k] = v end
    c.distance = math.sqrt((c.x - x) ^ 2 + (c.y - y) ^ 2)
    o.objects[#o.objects + 1] = c
  end
  for _, u in ipairs(units) do
    local c = {} for k, v in pairs(u) do c[k] = v end
    c.distance = math.sqrt((c.x - x) ^ 2 + (c.y - y) ^ 2)
    o.units[#o.units + 1] = c
  end
  return o
end
local function mob(entry, name, x, y, dead)
  return { guid = string.format("F13000%010X", entry * 100 + math.floor(x)), entry = entry, name = name, hostile = not dead, dead = dead or false,
           is_player = false, x = x, y = y, z = -92, health = dead and 0 or 3000, max_health = 3000, level = 54, lootable = false,
           unit_flags = 0, npc_flags = 0, target = "0000000000000000", in_combat = false, moving = false, speed = 0, facing = 0 }
end
local function obj(entry, name, x, y, ready, kind)
  return { guid = string.format("F11000%010X", entry), entry = entry, name = name, type = kind or 1, ready = ready, x = x, y = y, z = -89 }
end
local BR1, BR2 = obj(174744, "Shadowforge Brazier", 1330.1, -508.9, true), obj(174745, "Shadowforge Brazier", 1431.1, -508.9, true)
local DOOR_N = obj(170573, "Golem Room North", 1390, -556, true, 0)

local function start()
  fresh("Joel") kept = {}
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  memory.woke, memory.inside, memory.phase = "used", true, "walk"
  memory.run = { n = 1, at = 0, last_fight = 0, pulls = 90, down = {},
                 fell = { [string.format("%d:%d", math.floor(1326 / 5), math.floor(-394 / 5))] = { [76] = true, [77] = true } } }
  memory.stop = 10
end

-- 1. Away from the hall: to the place before it.
start()
objects, units = {}, {}
for tick = 1, 20 do decide(lead(tick, 1262, -294)) end
local last = moves[#moves]
expect(last and math.abs(last.x - 1305) < 1 and math.abs(last.y + 322) < 1, "first to the place before the Lyceum", last and (last.x .. " " .. last.y) or "no move")

-- 2. There, everyone full: in, for the Flame Keepers; a Reservist where we
-- killed twice is not a reason to leave (the refill rule yields here).
units = { mob(8901, "Anvilrage Reservist", 1326, -394), mob(9956, "Shadowforge Flame Keeper", 1382.6, -397.7) }
moves = {}
for tick = 21, 60 do decide(lead(tick, 1305, -322)) end
expect(said_n("the Lyceum: in, for 2 Shadowforge Torch") == 1, "at the door, full: in, for two torches", table.concat(said, " | "))
expect(said_n("refilling") == 0 and memory.stop == 10, "the refill rule yields to the encounter", tostring(memory.stop))
last = moves[#moves]
expect(last and math.abs(last.x - 1382.6) < 1, "toward the Flame Keeper, past the Reservist", last and (last.x .. " " .. last.y) or "no move")

-- 3. Both Flame Keepers dead: ten seconds to loot, then the first brazier.
units = { mob(9956, "Shadowforge Flame Keeper", 1382.6, -397.7, true), mob(9956, "Shadowforge Flame Keeper", 1385.2, -439.4, true) }
objects = { BR1, BR2, DOOR_N }
moves = {}
for tick = 61, 120 do decide(lead(tick, 1384, -420)) end
last = moves[#moves]
expect(last and math.abs(last.x - 1330.1) < 1, "two Flame Keepers down: to the first brazier", last and (last.x .. " " .. last.y) or "no move")

-- 4. The first lit, the second lit, the doors open: on to Magmus.
BR1.ready = false
for tick = 121, 130 do decide(lead(tick, 1331, -507)) end
BR2.ready = false
for tick = 131, 140 do decide(lead(tick, 1430, -507)) end
DOOR_N.ready = false
for tick = 141, 150 do decide(lead(tick, 1400, -520)) end
expect(said_n("Shadowforge Brazier lit") == 2 and said_n("the way on is open") == 1, "both braziers lit, the doors open", table.concat(said, " | "))
expect(memory.stop == 10 and memory.run.enc.lyceum.phase == "done", "and Magmus is still the stop", tostring(memory.stop))

-- 5. A brazier that will not light: Magmus and the Emperor are left.
start()
BR1.ready, BR2.ready, DOOR_N.ready = true, true, true
memory.run.enc = { lyceum = { phase = "uses", i = 1, killed = {}, at = 1 } }
units = {}
for tick = 2, 200 do decide(lead(tick, 1331, -507)) end
expect(memory.stop == 12 and said_n("stays unlit") == 1, "a brazier that stays unlit: Magmus and the Emperor left", tostring(memory.stop) .. " " .. table.concat(said, " | "))

-- 6. Whoever holds the torch uses it on a brazier near (camp.carry).
fresh("Rook") skill = 0
memory = {}
local camp = include("camp")
wb.items = function() return { { entry = 11885, count = 1, guid = "4000000000000ABC" } } end
local o = body(1, 1328, -506, 230)
local b = {} for k, v in pairs(BR1) do b[k] = v end
b.ready, b.distance = true, 3
o.objects = { b }
camp.carry(o)
expect(#used == 1 and used[1] == BR1.guid, "a torch held by the brazier: used on it", #used)

if bad > 0 then error("failed: " .. bad) end
