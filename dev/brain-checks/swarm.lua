-- Many weak ones at once: the mage among them with Arcane Explosion, none put
-- to sleep (dungeon/swarm.lua; Herod's trainees, 2026-12-25 18:36:09).
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local LEAD, HEAL = "0000000000000300", "0000000000000401"
local said, went, healed

local function load_as(name)
  said, went, healed = {}, {}, 0
  for k in pairs(inc) do inc[k] = nil end
  wb = setmetatable({ name = name, log = function(t) said[#said + 1] = t end, kept = function() return nil end, spellbook = function() return {} end,
    spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end,
    creature = function() return { type = 7, rank = 1 } end, combo_points = function() return 0 end, cooldown = function() return 0 end,
    mounted = function() return false end, sight = function() return true end,
    move_to = function(x, y) went[#went + 1] = string.format("%.0f %.0f", x, y) return true end,
    approach = function(g) went[#went + 1] = "to " .. g return true end }, { __index = function() return none end })
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance stocks")
  memory.woke, memory.inside, memory.on_map, memory.arrived = "used", true, 34, 0
  include("combat").support = function() healed = healed + 1 return true end
end
local function base(t, guid, class, x)
  return { tick = t, time = t / 4, guid = guid, map = 34, x = x, y = 0, z = 0, facing = 0, health = 600, max_health = 600, power = 900, max_power = 1000,
           power_type = class == 1 and 1 or 0, base_mana = 300, level = 24, class = class, money = 10000, free_slots = 20, items = {}, units = {}, party = {},
           errands = {}, presses = {}, auras = {}, objects = {}, in_combat = true, moving = false, move_remaining = 0, dead = false, ghost = false }
end
local function add(o, name, guid, class, x, hp)
  local d = math.abs(x - o.x)
  o.units[#o.units + 1] = { guid = guid, name = name, class = class, is_player = true, hostile = false, dead = false, x = x, y = 0, z = 0, distance = d,
                            health = hp, max_health = 600, unit_flags = 0x80000 }
  o.party[#o.party + 1] = { name = name, guid = guid, unit = #o.units, in_view = true, online = true, distance = d, x = x, y = 0, z = 0, health = hp,
                            max_health = 600, power = 900, max_power = 1000, power_type = 0, level = 24, dead = false }
end
local function foe(o, i, x, on)
  o.units[#o.units + 1] = { guid = "f1300006ac00000" .. i, entry = 1707, name = "Defias Captive", hostile = true, dead = false, health = 900, max_health = 900,
    x = x, y = 0, z = 0, distance = math.abs(x - o.x), target = on, targeting_me = on == o.guid, in_combat = true, level = 23, unit_flags = 0x80000,
    npc_flags = 0, dynamic_flags = 0, faction = 16, power = 0, max_power = 0, moving = false }
end



local MAGE, AE, POLY = "0000000000000402", 8437, 118
local cast
local function mage(n, hp, at, opt)
  opt = opt or {}
  load_as("Degzan")
  cast = {}
  wb.spellbook = function() return { { id = AE, name = "Arcane Explosion", level = 22 }, { id = POLY, name = "Polymorph", level = 8 } } end
  wb.spell_count = function() return 2 end
  wb.spell = function(id) return { id = id, name = id == AE and "Arcane Explosion" or "Polymorph", cost = 100, cost_percent = 0, power_type = 0, cast_time = 0, effects = {}, points = {}, auras = {} } end
  wb.auras = function() return {} end
  wb.cast = function(id) cast[id] = (cast[id] or 0) + 1 return true end
  if opt.shape then memory.swarm = opt.shape end
  for t = 6001, 6024 do
    local o = base(t, MAGE, 8, 0)
    if opt.mana then o.power = opt.mana end
    add(o, "Degdan", LEAD, 1, 30, 500)
    add(o, "Degmir", HEAL, 5, -14, 400)
    for i = 1, n do
      foe(o, i, at + (i % 3), i <= 4 and HEAL or LEAD)
      local u = o.units[#o.units]
      u.guid, u.health, u.max_health = string.format("f1300019af%06x", i), hp, hp
    end
    memory.now = o.time
    on_message("Degmir", "hi 34 healer 0 0 0 1 0 0 - 0")
    on_message("Degdan", string.format("st fight 34 30.0 0.0 0.0 f1300019af000001 30.0 0.0 0.0 %s 0 0 0", opt.sleeper or "none"))
    decide(o)
  end
  return cast[AE] or 0, table.concat(went, ", "), cast[POLY] or 0
end
local n, way = mage(9, 111, 1)
expect(n >= 2, "nine weak ones about her: blast after blast", n .. " " .. way)
n, way = mage(9, 111, -15)
expect(n == 0 and string.find(way, "-14", 1, true), "about the healer, fourteen yards off: to the healer", n .. " " .. way)
n = mage(9, 900, 1)
expect(not memory.swarm, "nine of 900 health: as before", tostring(memory.swarm))
n = mage(4, 111, 1)
expect(not memory.swarm, "four weak ones: as before", tostring(memory.swarm))
n = mage(9, 111, 1, { mana = 40 })
expect(n == 0 and not memory.swarm, "no mana for it: as before", n)
-- Middling ones in a knot (the Blood Furnace's imps, 2026-12-25 19:40:29).
n, way = mage(6, 850, 1)
expect(n >= 2, "six of 850 health about her: blast after blast", n .. " " .. way)
n, way = mage(6, 850, -15)
expect(n == 0 and string.find(way, "-14", 1, true), "six of 850 about the healer: there", n .. " " .. way)
n = mage(4, 850, 1)
expect(not memory.swarm, "four of 850: as before", tostring(memory.swarm))
n = mage(6, 850, 60)
expect(not memory.swarm, "six of 850 about none of ours: as before", tostring(memory.swarm))
local ok, err = pcall(mage, 9, 111, 1, { shape = {} })
expect(ok, "memory of another shape: no error", err)

-- The leader puts none of them to sleep.
local function sleeper(hp)
  load_as("Degdan")
  memory.phase, memory.stop, memory.fighting, memory.anchor = "fight", 1, 1500, { x = 0, y = 0, z = 0 }
  memory.run = { n = 1, at = 1, last_fight = 0, pulls = 3, down = {} }
  for t = 6001, 6012 do
    local o = base(t, LEAD, 1, 0)
    add(o, "Degzan", MAGE, 8, -5, 500)
    add(o, "Degmir", HEAL, 5, -8, 500)
    for i = 1, 8 do foe(o, i, 3 + i / 4, LEAD) local u = o.units[#o.units] u.health, u.max_health = hp, hp end
    memory.now = o.time
    on_message("Degzan", "hi 34 dps 0 0 1 1 0 0 - 0")
    decide(o)
  end
  return memory.sleeper
end
local s = sleeper(900)
expect(s ~= nil, "eight strong ones: one is to sleep, as before", tostring(s))
s = sleeper(111)
expect(s == nil, "eight weak ones: none", tostring(s))
if bad > 0 then error("failed: " .. bad) end
