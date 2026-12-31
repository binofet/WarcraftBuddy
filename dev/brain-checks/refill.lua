-- A place that fills again, against a stand-in for the harness.
-- Blackrock Depths, 22:50-22:55: Anvilrage Reservists stood again and again
-- where the last ones fell, three lots fifteen yards apart; fight 82 grew to
-- 12 and wiped the party. Before it, one stood where we had killed in fights
-- 76 and 77: the leader now pulls nothing there and leaves the stop it was
-- on (here stop 11; Magmus, stop 12, has a scripted encounter, which the rule
-- yields to: see lyceum.lua).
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
memory.woke, memory.inside, memory.phase = "used", true, "walk"
memory.run = { n = 1, at = 0, last_fight = 0, pulls = 81, down = {},
               fell = { [string.format("%d:%d", math.floor(1326 / 5), math.floor(-394 / 5))] = { [76] = true, [77] = true } },
               emptied = { [string.format("%d:%d", math.floor(1326 / 5), math.floor(-394 / 5))] = 2 } }
memory.stop = 11
for tick = 1, 30 do
  local o = at_door(tick + 1000)
  o.x, o.y, o.z = 1340, -400, -92
  for i, m in ipairs(o.party) do m.x, m.y, m.z = 1342, -400, -92 o.units[i].x, o.units[i].y, o.units[i].z = 1342, -400, -92 end
  o.objects = {}
  o.units[5] = { guid = "F130000000002ECD", entry = 8901, name = "Anvilrage Reservist", hostile = true, dead = false, is_player = false,
                 x = 1326, y = -394, z = -92, distance = 15, health = 3000, max_health = 3000, level = 53,
                 unit_flags = 0, npc_flags = 0, target = "0000000000000000", in_combat = false, moving = false, speed = 0, facing = 0 }
  decide(o)
end
expect(memory.stop == 12 and said_has("refilling: Anvilrage Reservist") ~= nil, "a place that fills again is not pulled; its stop is left",
       tostring(memory.stop) .. " " .. table.concat(said, " | "))

-- A pack pulled one at a time (dga, Deadmines 01:09: Defias Miners, 2 of 11,
-- 1 of 2, 1 of 3 at one spot): kills in two fights there, but its others still
-- stood there when each ended. Not a place that fills again; the stop stays.
fresh("Joel") kept = {}
memory = {}
assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
memory.woke, memory.inside, memory.phase = "used", true, "walk"
memory.run = { n = 1, at = 0, last_fight = 0, pulls = 81, down = {},
               fell = { [string.format("%d:%d", math.floor(1326 / 5), math.floor(-394 / 5))] = { [76] = true, [77] = true } },
               refill = { { x = 1500, y = -900 } } }   -- an old-rule mark: ignored
memory.stop = 11
for tick = 1, 30 do
  local o = at_door(tick + 1000)
  o.x, o.y, o.z = 1340, -400, -92
  for i, m in ipairs(o.party) do m.x, m.y, m.z = 1342, -400, -92 o.units[i].x, o.units[i].y, o.units[i].z = 1342, -400, -92 end
  o.objects = {}
  o.units[5] = { guid = "F130000000002ECD", entry = 8901, name = "Anvilrage Reservist", hostile = true, dead = false, is_player = false,
                 x = 1326, y = -394, z = -92, distance = 15, health = 3000, max_health = 3000, level = 53,
                 unit_flags = 0, npc_flags = 0, target = "0000000000000000", in_combat = false, moving = false, speed = 0, facing = 0 }
  decide(o)
end
expect(memory.stop == 11 and said_has("refilling") == nil, "a pack pulled one at a time is not a place that fills again",
       tostring(memory.stop) .. " " .. table.concat(said, " | "))

-- The same place, but what stands there hatched (Paxdan's five, Upper Spire, 28 December 2026, 20:25:16).
fresh("Tank") kept = {}
memory = {}
assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
memory.woke, memory.inside, memory.phase = "used", true, "walk"
memory.run = { n = 1, at = 0, last_fight = 0, pulls = 81, down = {},
               fell = { [string.format("%d:%d", math.floor(1326 / 5), math.floor(-394 / 5))] = { [76] = true, [77] = true } },
               emptied = { [string.format("%d:%d", math.floor(1326 / 5), math.floor(-394 / 5))] = 2 } }
include("instances").instances.brd.hatched = { [8901] = true }
memory.stop = 11
for tick = 1, 30 do
  local o = at_door(tick + 1000)
  o.x, o.y, o.z = 1340, -400, -92
  for i, m in ipairs(o.party) do m.x, m.y, m.z = 1342, -400, -92 o.units[i].x, o.units[i].y, o.units[i].z = 1342, -400, -92 end
  o.objects = {}
  o.units[5] = { guid = "F130000000002ECD", entry = 8901, name = "Anvilrage Reservist", hostile = true, dead = false, is_player = false,
                 x = 1326, y = -394, z = -92, distance = 15, health = 3000, max_health = 3000, level = 53,
                 unit_flags = 0, npc_flags = 0, target = "0000000000000000", in_combat = false, moving = false, speed = 0, facing = 0 }
  decide(o)
end
expect(memory.stop == 11 and said_has("refilling") == nil, "one out of an egg is no place that fills again",
       tostring(memory.stop) .. " " .. table.concat(said, " | "))
for _, key in ipairs({ "lbrs", "ubrs" }) do
  local row = include("instances").instances[key]
  expect(row.hatched and row.hatched[10161] and not row.hatched[8901], key .. ": the Rookery Whelp comes out of an egg")
end

if bad > 0 then error("failed: " .. bad) end
