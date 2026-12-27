-- Who came with a boss unpulled in the fight we lost is killed first on the next
-- try (Pandemonius, the Mana-Tombs, 2026-12-26: three wipes of one five, the same
-- Sorcerer and Scavenger each time).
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
    combo_points = function() return 0 end, cooldown = function() return 0 end,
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


local BOSS, SORC, SCAV, NEAR = "F1300047A500004F", "F130004789000009", "F130004785000008", "F130004787000001"
local function unit(guid, entry, name, x, y)
  return { guid = guid, entry = entry, name = name, hostile = true, dead = false, is_player = false, x = x, y = y, z = -1,
           health = 2000, max_health = 2000, level = 30, unit_flags = 0, npc_flags = 0, target = "0000000000000000", in_combat = false,
           moving = false, speed = 0, facing = 0, power = 0, max_power = 0, power_type = 1 }
end


local AT = { x = -67, y = -90 }
local where, fighting, corpse, down, waytest
-- One look of the leader's; `list`: who is in view.
local tick = 1000
local function look(list, o2)
  tick = tick + 1
  local o = at_door(tick)
  o.map, o.x, o.y, o.z = 557, AT.x, AT.y, -1
  for i, m in ipairs(o.party) do m.x, m.y, m.z = AT.x + 2, AT.y, -1 o.units[i].x, o.units[i].y, o.units[i].z = AT.x + 2, AT.y, -1 m.dead = o2 and o2.dead or false end
  o.objects = {}
  for k, v in pairs(o2 or {}) do o[k] = v end
  for _, u in ipairs(list) do
    local c = {} for k, v in pairs(u) do c[k] = v end
    c.distance = math.sqrt((c.x - o.x) ^ 2 + (c.y - o.y) ^ 2)
    o.units[#o.units + 1] = c
  end
  decide(o)
  return o
end
local function begin()
  fresh("Degdan") kept = {}
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance tombs")
  memory.woke, memory.inside, memory.phase = "used", true, "walk"
  memory.run = { n = 1, at = 0, last_fight = 0, pulls = 7, down = {} }
  memory.stop, memory.on_map, memory.arrived = 1, 557, 0
end
local boss = unit(BOSS, 18341, "Pandemonius", -68, -119)
local sorc = unit(SORC, 18313, "Ethereal Sorcerer", -90, -105)
local scav = unit(SCAV, 18309, "Ethereal Scavenger", -109, -95)
local near = unit(NEAR, 18311, "Ethereal Crypt Raider", -70, -125)
local function on_us(u, x, y) local c = {} for k, v in pairs(u) do c[k] = v end c.unit_flags, c.x, c.y, c.target, c.in_combat = 0x80000, x, y, "0000000000000300", true return c end
local function all_said() return table.concat(said, " | ") end

-- The module: a fight lost, and what is owed from it.
begin()
local came = include("came_with")
local say = function(_, t) said[#said + 1] = t end
local stops = include("instances").instances.tombs.stops
local function lost(pulled)
  memory.pulling = pulled or BOSS
  came.seen({ units = { boss, sorc, scav, near } })
  came.fight({}, { on_us(boss, -66, -95) }, stops, say)
  came.fight({}, { on_us(boss, -66, -95), on_us(sorc, -70, -95), on_us(scav, -72, -95), on_us(near, -66, -96), on_us(unit("F130000000000009", 1, "called up", 0, 0), -66, -90) }, stops, say)
  came.wiped({}, say)
end
lost()
expect(said_has("came with Pandemonius unpulled: Ethereal Scavenger at -109 -95, Ethereal Sorcerer at -90 -105: those first, next time"), "told: who came and from where; not his own guard, nor one called up", all_said())
expect(came.holds(boss) and not came.holds(sorc), "he is not pulled yet, they may be")
path_stub = function() return { length = 40, partial = false } end
expect((came.next({ x = -67, y = -60, z = -1 }, 18341, say) or {}).name == "Ethereal Sorcerer", "to the nearest of them first")
came.seen({ units = { { guid = SORC, hostile = true, dead = true, health = 0 } } })
expect((came.next({ x = -67, y = -60, z = -1 }, 18341, say) or {}).name == "Ethereal Scavenger", "that one dead: to the other")
expect(came.next({ x = -67, y = -60, z = -1 }, 18343, say) == nil, "for another boss: nothing owed")
path_stub = function() return nil, "planning" end
expect(came.next({ x = -67, y = -60, z = -1 }, 18341, say) == "wait", "the way still planned: a wait")
expect(came.next({ x = -108, y = -95, z = -1 }, 18341, say) == nil and not came.holds(boss) and said_has("not to be had at its place"), "at its place and nobody there: without it, and he is free", all_said())
begin() came = include("came_with") say = function(_, t) said[#said + 1] = t end
lost() path_stub = function() return { length = 40, partial = true } end
expect(came.next({ x = -67, y = -60, z = -1 }, 18341, say) == nil and not came.holds(boss) and said_has("no way to its place"), "no whole way to them: the same", all_said())
begin() came = include("came_with") say = function(_, t) said[#said + 1] = t end
lost() lost(SORC)
expect(not came.holds(boss) and said_has("one pull, whatever we do"), "he comes when we pull one of them: one pull, and not held for it again", all_said())
begin() came = include("came_with") say = function(_, t) said[#said + 1] = t end
came.seen({ units = { boss, sorc } })
came.fight({}, { on_us(boss, -66, -95), on_us(sorc, -70, -95) }, stops, say)
came.seen({ units = {} }) came.wiped({}, say)
expect(not came.holds(boss), "a fight we came out of leaves nothing owed")
memory.run.came = 5
expect(pcall(came.seen, { units = { boss } }) and not came.holds(boss), "another shape of it in the memory does no harm")
memory.run = nil
expect(pcall(came.seen, { units = { boss } }) and pcall(came.fight, {}, { boss }, stops, say) and pcall(came.wiped, {}, say) and not came.holds(boss), "and no run, none either")

-- The party's leader through it.
path_stub = function(x, y) return { length = 40, partial = false, points = { { x, y, -1 } } } end
local function owe() memory.run.came = { idle = {}, owed = { [BOSS] = { name = "Pandemonius", entry = 18341, with = { [SORC] = { x = -90, y = -105, z = -1, name = "Ethereal Sorcerer" } } } } } end
begin()
for _ = 1, 40 do look({ boss, sorc }) end
expect(memory.pulling == BOSS or memory.pulling == SORC, "nothing owed: he or the other is pulled as before", tostring(memory.pulling))
begin() owe() AT = { x = -67, y = -97 }
for _ = 1, 40 do look({ boss, sorc }) end
expect(memory.pulling == SORC, "he 22 yards off and one owed 24 yards off: that one is pulled", tostring(memory.pulling) .. " " .. all_said())
begin() owe() AT = { x = -67, y = -60 }
for _ = 1, 40 do look({ boss }) end
local m = moves[#moves] or {}
expect(memory.pulling == nil and m.x == -90 and m.y == -105, "none near enough: the walk goes to that one's place, not to him", tostring(m.x) .. " " .. tostring(m.y) .. " " .. all_said())
-- And it is the leader's own fight and wipe that write it down.
begin() AT = { x = -67, y = -80 }
for _ = 1, 3 do look({ boss, sorc, scav }) end
memory.pulling = BOSS
for _ = 1, 3 do look({ on_us(boss, -66, -84), on_us(sorc, -69, -82) }, { in_combat = true }) end
for _ = 1, 3 do look({ on_us(boss, -66, -84), on_us(sorc, -69, -82) }, { dead = true, health = 0 }) end
expect(said_has("wipe: all five down") and said_has("came with Pandemonius unpulled: Ethereal Sorcerer at -90 -105: those first"), "a wipe with him: written down by the leader", all_said())
if bad > 0 then error("failed: " .. bad) end
