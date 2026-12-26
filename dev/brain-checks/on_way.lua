-- One beside the way to what we set out to pull, no part of its pack, is
-- pulled first (dungeon/on_way.lua; dg4h, Blackfathom Deeps, 2026-12-26
-- 04:22:45: past two at the room's edge to one in its middle, thirteen came).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

local said, told, used, moves, kept, skill = {}, {}, {}, {}, nil, 0
local none = function() end
path_stub = nil   -- set by a scene: the way to a place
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
    path = function(x, y, z) if path_stub then return path_stub(x, y, z) end end,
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

local ALERT, LEPER, LEPER2 = "F130000000001EA9", "F130000000001EAA", "F130000000001EAB"
local function scene(units, ticks)
  fresh("Degdan") kept = {}
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance gnomer")
  memory.woke, memory.inside, memory.phase = "used", true, "walk"
  memory.run = { n = 1, at = 0, last_fight = 0, pulls = 10, down = { [7079] = true, [6235] = true, [6229] = true } }
  memory.stop, memory.on_map, memory.arrived = 4, 90, 0
  for tick = 1, ticks do
    local o = at_door(tick + 1000)
    o.map, o.x, o.y, o.z = 90, -600, 650, -325
    for i, m in ipairs(o.party) do m.x, m.y, m.z = -602, 650, -325 o.units[i].x, o.units[i].y, o.units[i].z = -602, 650, -325 end
    o.objects = {}
    for _, u in ipairs(units) do
      local c = {} for k, v in pairs(u) do c[k] = v end
      c.distance = math.sqrt((c.x - o.x) ^ 2 + (c.y - o.y) ^ 2)
      o.units[#o.units + 1] = c
    end
    decide(o)
  end
end
local function unit(guid, entry, name, x, y)
  return { guid = guid, entry = entry, name = name, hostile = true, dead = false, is_player = false, x = x, y = y, z = -325,
           health = 2000, max_health = 2000, level = 30, unit_flags = 0, npc_flags = 0, target = "0000000000000000", in_combat = false,
           moving = false, speed = 0, facing = 0, power = 0, max_power = 0, power_type = 1 }
end


local MID, EDGE = "f1300000000000a1", "f1300000000000a2"
local asked, tick0
-- The way to MID is whole and straight; EDGE beside it has "no way" until
-- the answer is asked anew (it was given from another place).
local function way(mid)
  asked = {}
  path_stub = function(x, y, z)
    local k = math.floor(x) .. ":" .. math.floor(y)
    asked[k] = (asked[k] or 0) + 1
    if mid.edge and k == mid.edge and asked[k] == 1 then return nil, "no path" end
    return { points = { { -600, 650, -325 }, { x, y, z } }, length = math.sqrt((x + 600) ^ 2 + (y - 650) ^ 2), partial = false }
  end
end
local function story() return tostring(memory.pulling) .. " | " .. table.concat(said, " | ") end
way({ edge = "-586:655" })
scene({ unit(MID, 6223, "One in the middle", -570, 650), unit(EDGE, 6223, "One at the edge", -586, 655) }, 40)
expect(memory.pulling == EDGE and said_has("One at the edge stands beside the way to it"), "one beside the way, thought out of reach: that one first", story())
way({ edge = "-586:670" })
scene({ unit(MID, 6223, "One in the middle", -570, 650), unit(EDGE, 6223, "One at the edge", -586, 670) }, 40)
expect(memory.pulling == MID and not said_has("beside the way"), "one twenty yards from the way: as before", story())
way({ edge = "-578:655" })
scene({ unit(MID, 6223, "One in the middle", -570, 650), unit(EDGE, 6223, "One at the edge", -578, 655) }, 40)
expect(memory.pulling == MID and not said_has("beside the way"), "one of its own pack: as before", story())
-- The module by itself.
local M = include("on_way")
path_stub = function(x, y, z) return { points = { { 0, 0, 0 }, { 20, 0, 0 }, { 20, 30, 0 } }, length = 50, partial = memory.cut } end
memory = {}
local T = { guid = "t", x = 20, y = 30, z = 0, hostile = true, health = 5, max_health = 5, unit_flags = 0 }
local function foe(g, x, y, z) return { guid = g, x = x, y = y, z = z or 0, hostile = true, health = 5, max_health = 5, unit_flags = 0 } end
local none_out = function() return false end
local function first(list, out) table.insert(list, 1, T) local u, at = M.first({ x = 0, y = 0, z = 0, units = list }, T, 15, out or none_out) return u and u.guid, at end
local g, at = first({ foe("far", 24, 12), foe("near", 8, 5) })
expect(g == "near" and at > 7 and at < 9, "two beside a way with a bend: the one we come to first", tostring(g) .. " " .. tostring(at))
expect(first({ foe("near", 8, 5) }, function() return true end) == nil, "one left alone already: not counted")
expect(first({ foe("up", 8, 5, 12) }) == nil, "one on the floor above: not counted")
memory.cut = true
expect(first({ foe("near", 8, 5) }) == nil, "no whole way: nothing said")
path_stub = function() return nil, "planning" end
expect(first({ foe("near", 8, 5) }) == nil, "the way still planned: nothing yet")
if bad > 0 then error("failed: " .. bad) end
