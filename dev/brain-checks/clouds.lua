-- A poison cloud on the ground is stepped off and not walked back into, though
-- the client calls it hostile to nobody (Broggok, the Blood Furnace,
-- 2026-12-26 01:35:11: the tank stood in his to the end).
local bad, inc, said = 0, {}, ""
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local none = function() end
local SPELLS = {
  [30914] = { name = "Poison", cast_time = 0, radius = 0, duration = 60, effects = { 6, 0, 0 }, auras = { 23, 0, 0 }, triggers = { 30915, 0, 0 }, points = { 0, 0, 0 } },
  [30915] = { name = "Poison", cast_time = 0, radius = 12, effects = { 2, 0, 0 }, auras = { 0, 0, 0 }, triggers = { 0, 0, 0 }, points = { 650, 0, 0 } },
  [5728] = { name = "Stoneskin", cast_time = 0, radius = 30, effects = { 6, 0, 0 }, auras = { 23, 0, 0 }, triggers = { 5729, 0, 0 }, points = { 0, 0, 0 } },
  [5729] = { name = "Stoneskin", cast_time = 0, radius = 30, effects = { 6, 0, 0 }, auras = { 14, 0, 0 }, triggers = { 0, 0, 0 }, points = { 4, 0, 0 } },
}
-- The Stone Keeper's Sand Storm, as the client has it.
SPELLS[10092] = { name = "Sand Storm", cast_time = 0, radius = 0, duration = 0, effects = { 6, 6, 0 }, auras = { 23, 42, 0 }, triggers = { 10093, 10134, 0 }, points = { 1, 1, 0 } }
SPELLS[10093] = { name = "Harsh Winds", cast_time = 0, radius = 5, duration = 1, effects = { 6, 6, 2 }, auras = { 33, 27, 0 }, triggers = { 0, 0, 0 }, points = { -85, 1, 20 } }
local LYING = { targets = {}, effects = {}, auras = {}, triggers = {}, duration = 60 }   -- as the client has it
SPELLS[30916] = LYING

local moves = {}
local BOSS = "f1300043e400000e"
-- One of ours beside Broggok, `t` changes the cloud; where it was sent.
local function fight(name, class, t, ticks, me)
  said, moves = "", {}
  for k in pairs(inc) do inc[k] = nil end
  local cloud = { guid = "f1300044fe0000d3", entry = 17662, name = "Broggok Poison Cloud", hostile = false, is_player = false, in_party = false, dead = false, health = 60,
                  max_health = 60, level = 60, x = 0, y = 1, z = 0, distance = 1, unit_flags = 0x2060100, moving = false, facing = 0, aura = 30914 }
  for k, v in pairs(t or {}) do cloud[k] = v end
  wb = setmetatable({ name = name, log = function(s) said = said .. s .. "\n" end, kept = function() return nil end, keep = function() return true end,
    spellbook = function() return {} end, spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end,
    spawns = function() return {} end, combo_points = function() return 0 end, cooldown = function() return 0 end, mounted = function() return false end,
    spell = function(id) return SPELLS[id] end, auras = function(g) return g == cloud.guid and { { spell = cloud.aura, harmful = false, mine = cloud.own or false } } or {} end,
    casts = function(g) return CASTS and g == BOSS and CASTS() or {} end,
    move_to = function(x, y) moves[#moves + 1] = { x = x, y = y } return true end, approach = function() return true end,
    path = function(x, y) return { length = math.sqrt(x * x + y * y), partial = false, points = {} } end }, { __index = function() return none end })
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance bf")
  memory.woke, memory.inside, memory.shop = "used", true, false
  memory.run = { n = 1, at = 0, last_fight = 0, pulls = 9, down = {} }
  memory.on_map, memory.arrived, memory.stop, memory.anchor = 542, 0, 3, { x = 2, y = 0, z = 0 }
  local names = { "Ourdan", "Ourmir", "Ourtok", "Oursyn", "Ourbel" }
  for tick = 1, ticks or 12 do
    local n = 8000 + tick
    local o = { tick = n, time = n / 4, guid = "00000000000008b0", map = 542, x = 0, y = 0, z = 0, facing = 0, health = 5000, max_health = 5800, power = 500, max_power = 1000,
                power_type = 1, level = 63, class = class, money = 100000, free_slots = 20, items = {}, party = {}, errands = {}, presses = {}, auras = {}, objects = {},
                in_combat = true, moving = false, move_remaining = 0, dead = false, ghost = false }
    o.units = { { guid = BOSS, entry = 17380, name = "Broggok", hostile = true, dead = false, health = 40000, max_health = 60000, level = 63, x = 2, y = 0, z = 0, distance = 2,
                  target = name == "Ourdan" and o.guid or "0000000000000401", targeting_me = name == "Ourdan", unit_flags = 0x80000, moving = false, facing = 0, reach = 2 }, cloud }
    for k, v in pairs(me or {}) do o[k] = v end
    memory.now = o.time
    for i, m in ipairs(names) do
      if m ~= name then
        o.party[#o.party + 1] = { name = m, guid = string.format("%016x", 0x400 + i), unit = nil, in_view = true, online = true, distance = 15, x = 15, y = 0, z = 0, health = 4000,
                                  max_health = 4000, power = 3000, max_power = 3000, power_type = 0, level = 63, dead = false }
        on_message(m, string.format("hi 542 %s 0 0 0 1 0 0 - 0", m == "Ourmir" and "healer" or m == "Ourdan" and "tank" or "dps"))
      end
    end
    decide(o)
  end
  local far = 0
  for _, m in ipairs(moves) do far = math.max(far, math.sqrt((m.x - cloud.x) ^ 2 + (m.y - cloud.y) ^ 2)) end
  return far
end
local d = fight("Ourdan", 1)
expect(d >= 10 and string.find(said, "off Broggok Poison Cloud", 1, true), "the tank steps off it", d .. " " .. said)
d = fight("Ourtok", 4)
expect(d >= 10 and string.find(said, "off Broggok Poison Cloud", 1, true), "so does one of the others", d .. " " .. said)
fight("Ourdan", 1, { x = 14, distance = 14 })
expect(not string.find(said, "off Broggok Poison Cloud", 1, true), "fourteen yards off: left alone", said)
fight("Ourdan", 1, { aura = 5728 })
expect(not string.find(said, "off Broggok", 1, true), "a totem that only helps: left alone", said)
fight("Ourdan", 1, { own = true })
expect(not string.find(said, "off Broggok", 1, true), "our own: left alone", said)
fight("Ourdan", 1, { unit_flags = 0 })
expect(not string.find(said, "off Broggok", 1, true), "one that can be selected: no cloud", said)
fight("Ourtok", 4, { aura = 10092, name = "Sand Storm" })
expect(not string.find(said, "off Sand Storm", 1, true), "one that takes 20 a second: a rogue in health fights on", said)
expect(next(memory.mines or {}) == nil, "nor does it hold a walk", "held")
fight("Ourtok", 4, { aura = 10092, name = "Sand Storm" }, nil, { health = 1000 })
expect(string.find(said, "off Sand Storm", 1, true), "with too little left to live through it: off", said)
fight("Ourmir", 5, { aura = 10092, name = "Sand Storm" }, nil, { power_type = 0, power = 3000, max_power = 3000, base_mana = 2000 })
expect(string.find(said, "off Sand Storm", 1, true), "it silences: a priest steps off", said)

-- In no list, the dead of the fight being before it: known from his cast.
-- (dg5h, 2026-12-26 03:48:47: the tank stood in two to his death.)
CASTS = function() return memory.now < 2001.5 and { { spell = 30916, name = "Poison Cloud", went = true, cast_time = 0, ago = memory.now - 2000.25 } } or {} end
fight("Ourdan", 1, { unit_flags = 0 })
expect(string.find(said, "off Broggok Poison Cloud", 1, true), "the cloud in no list: stepped off, from his cast", said)
expect(type(memory.laid) == "table" and #memory.laid == 1, "one cast, one cloud", type(memory.laid) == "table" and #memory.laid)
fight("Ourdan", 1)
local _, n = string.gsub(said, "off Broggok Poison Cloud and", "")
expect(string.find(said, "off Broggok Poison Cloud", 1, true) and n == 0, "in the list as well: one, not two", said)
SPELLS[30916] = { targets = {}, effects = {}, auras = {}, triggers = {}, duration = 0 }
memory.laid = nil
fight("Ourdan", 1, { unit_flags = 0 })
expect(memory.laid == nil, "a spell whose data name no time: nothing kept, no time guessed", "kept")
SPELLS[30916] = LYING
CASTS = function() return { { spell = 30913, name = "Slime Spray", went = true, cast_time = 0, ago = 0.2 } } end
fight("Ourdan", 1, { unit_flags = 0 })
expect(not string.find(said, "off Broggok", 1, true), "another spell of his lays nothing", said)
CASTS = nil
do
  local W, here = include("mines"), { map = 542, clouds = { [30916] = { name = "Broggok Poison Cloud" } } }
  memory = { laid = { { guid = "a", x = 0, y = 0, at = 100, till = 160 }, 7, { x = 1 } } }
  local o = { map = 542, time = 159, x = 3, y = 4, z = 0, units = {}, objects = {} }
  W.note(o, here)
  expect(memory.laid and #memory.laid == 1 and #W.laid(o) == 1 and W.laid(o)[1].distance == 5, "kept its minute; other shapes dropped")
  o.time = 160
  W.note(o, here)
  expect(memory.laid == nil and #W.laid(o) == 0, "gone after it")
  memory.laid = "x"
  expect(pcall(W.note, o, here), "memory of another shape: no error")
end

-- Not back into it.
local M = include("mines")
local walks = 0
wb.raw_move_to = function(_, y) if math.abs(y) > 5 then return false end walks = walks + 1 return true end
memory.mines, memory.fighting = nil, nil
M.note({ time = 100, tick = 400, map = 542, x = 0, y = 0, z = 0, moving = false, objects = {}, units = { { guid = "f1300044fe0000d3", entry = 17662, name = "Broggok Poison Cloud",
  hostile = false, dead = false, x = 20, y = 0, z = 0, unit_flags = 0x2060100, distance = 20 } } }, { not_foes = {} })
wb.auras = function() return { { spell = 30914 } } end
memory.mines = nil
local function look(t) M.note({ time = t, tick = t * 4, map = 542, x = 0, y = 0, z = 0, moving = false, objects = {}, units = { { guid = "f1300044fe0000d3", entry = 17662,
  name = "Broggok Poison Cloud", hostile = false, dead = false, x = 20, y = 0, z = 0, unit_flags = 0x2060100, distance = 20 } } }, { not_foes = {} }) end
look(101) walks = 0 wb.move_to(40, 0, 0)
expect(walks == 0, "just laid on our way: not walked into", walks)
look(180) walks = 0 wb.move_to(40, 0, 0)
expect(walks == 1, "after seventy-five seconds: a part of the place", walks)
if bad > 0 then error("failed: " .. bad) end
