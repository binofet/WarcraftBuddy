-- No sheep on one that a harm over time still strikes: it wakes at the next blow. The leader names another, or
-- none, and the mage fights instead. (Ouldan's five at Nexus-Prince Shaffar, 27 Dec 2026, 09:07:57 to 09:08:11:
-- four Polymorphs on one Ethereal Apprentice under our warlock's Corruption, awake after 1.6, 0.6, 2.1 and 0.1 s.)
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

local said, kept = {}, nil
casts = {}
DOTS = {}
local sheep = {}   -- guid -> true while polymorphed
local none = function() end
local told = {}
wb = setmetatable({
  tell = function(to, text) told[#told + 1] = to .. " " .. text end,
  cast = function(id, guid) casts[#casts + 1] = { id = id, guid = guid } end,
  name = "Degdan",
  log = function(t) said[#said + 1] = t end,
  keep = function(t) kept = t return true end, kept = function() return kept end,
  spellbook = function() return {} end, spell_count = function() return 0 end,
  services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end,
  creature = function() return { type = 7, rank = 1 } end,   -- elite humanoids
  combo_points = function() return 0 end, cooldown = function() return 0 end, mounted = function() return false end,
  auras = function(guid) local l = {} if sheep[guid] then l[1] = { spell = 118 } end
    if DOTS[guid] then l[#l + 1] = { spell = 172, remaining = DOTS[guid] } end return l end,
  spell = function(id)
    local names = { [118] = "Polymorph", [122] = "Frost Nova", [1449] = "Arcane Explosion", [837] = "Frostbolt", [172] = "Corruption" }
    return names[id] and { name = names[id], cost = 25, cost_percent = 0, power_type = 0, cooldown = 0, cast_time = 1.5, range = 30, range_min = 0,
                           range_friend = 0, effects = { 0, 0, 0 }, points = { 0, 0, 0 }, auras = { id == 172 and 3 or 0, 0, 0 }, targets = { 0, 0, 0 } } or nil
  end,
  move_to = function() return true end, approach = function() return true end,
}, { __index = function() return none end })
memory = {}
assert(loadfile(BRAINS .. "/dungeon/party.lua"))()

local ME = "0000000000000300"
local FOES = {
  { guid = "F130000600000001", name = "Defias Convict" },
  { guid = "F130000600000002", name = "Defias Insurgent", caster = true },
  { guid = "F130000600000003", name = "Defias Inmate" },
  { guid = "F130000600000004", name = "Defias Inmate", caster = true },
}
memory.woke, memory.inside, memory.phase = "used", true, "fight"
memory.run = { n = 1, at = 0, last_fight = 0, pulls = 5, down = {} }
memory.stop, memory.since = 2, 1000

local function lead(on)
  if not on then memory.sleeper, memory.target, memory.slept_at, memory.sleepless = nil, nil, nil, nil end
  local got = {}
  for tick = 1, 40 do
    local t = tick + 1000
    local o = { tick = t, time = t / 4, guid = ME, map = 36, x = 0, y = 0, z = 0, facing = 0, health = 900, max_health = 900, power = 300, max_power = 1000,
                power_type = 1, level = 25, class = 1, money = 10000, free_slots = 20, items = {}, units = {}, party = {}, errands = {}, presses = {}, auras = {},
                objects = {}, in_combat = true, moving = false, move_remaining = 0, dead = false, ghost = false }
    memory.fighting = memory.fighting or o.time - 5
    memory.anchor = memory.anchor or { x = 0, y = 0, z = 0 }
    for i, f in ipairs(FOES) do
      o.units[#o.units + 1] = { guid = f.guid, entry = 1700 + i, name = f.name, hostile = true, dead = false, is_player = false, health = 1500, max_health = 1500,
                                x = 2 + i, y = 0, z = 0, distance = 2 + i, moving = false, power_type = f.caster and 0 or 1, max_power = f.caster and 500 or 0,
                                power = 0, unit_flags = 0, target = ME }
    end
    for i, n in ipairs({ "Degmir", "Degzan", "Degvar", "Degbel" }) do
      o.party[i] = { name = n, guid = string.format("%016X", 0x400 + i), unit = 100 + i, in_view = true, online = true, distance = 5, x = -5, y = 0, z = 0,
                     health = 900, max_health = 900, power = 900, max_power = 900, power_type = 0, level = 25, dead = false }
      memory.now = o.time
      on_message(n, string.format("hi 36 %s 0 0 %d 1 0 0 - 0", n == "Degmir" and "healer" or "dps", n == "Degzan" and 1 or 0))
    end
    decide(o)
    if memory.sleeper then got[memory.sleeper] = true end
  end
  return got
end
local A, B, C, D = FOES[1].guid, FOES[2].guid, FOES[3].guid, FOES[4].guid
DOTS = { [B] = 12, [D] = 12 }
local got = lead()
expect(next(got) ~= nil and not got[B] and not got[D], "both casters burn: another is named", tostring(next(got)))
DOTS = { [A] = 12, [B] = 12, [C] = 12, [D] = 12 }
said = {}
expect(next(lead()) == nil, "all four burn: none is named", "")
local n = 0
for _, t in ipairs(said) do if string.find(t, "nobody to sleep: a harm still strikes on", 1, true) then n = n + 1 end end
expect(n == 1, "and that is said, once in the fight", n)
DOTS = {}
got = lead()
expect(next(got) ~= nil, "none burns: one is named", "")
local first = memory.sleeper
DOTS = { [first] = 12 }
sheep[first] = true
got = lead(true)
expect(got[first] and memory.sleeper == first, "asleep already, whatever is on it: kept", tostring(memory.sleeper))
sheep = {}
DOTS = {}

-- The mage: how often it presses, by what the server answers.
local function mage(miss)
  said, kept, sheep, casts, told = {}, nil, {}, {}, {}
  for k in pairs(inc) do inc[k] = nil end
  wb.name = "Degzan"
  wb.spellbook = function() return { { id = 118, name = "Polymorph", level = 8 }, { id = 837, name = "Frostbolt", level = 14 } } end
  wb.spell_count = function() return 2 end
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  memory.woke, memory.inside = "used", true
  local SHEEP, FOE, LEAD = "F130000600000011", "F130000600000012", "0000000000000401"
  for tick = 1, 160 do
    local t = tick + 2000
    local o = { tick = t, time = t / 4, guid = "0000000000000402", map = 36, x = 0, y = 0, z = 0, facing = 0, health = 700, max_health = 700, power = 600,
                max_power = 800, power_type = 0, base_mana = 400, level = 25, class = 8, money = 10000, free_slots = 20, items = {}, units = {}, party = {},
                errands = {}, presses = {}, auras = {}, objects = {}, in_combat = true, moving = false, move_remaining = 0, dead = false, ghost = false }
    for i, c in ipairs(casts) do o.presses[i] = { id = i, spell = c.id, stage = "launched", miss = c.id == 118 and miss or nil, age = 1 } end
    o.units[1] = { guid = SHEEP, entry = 17816, name = "Bogstrok", hostile = true, dead = false, is_player = false, health = 1400, max_health = 1400,
                   x = 12, y = 0, z = 0, distance = 12, moving = false, power_type = 1, max_power = 0, power = 0, unit_flags = 0, target = LEAD }
    o.units[2] = { guid = FOE, entry = 1707, name = "Defias Prisoner", hostile = true, dead = false, is_player = false, health = 1400, max_health = 1400,
                   x = 20, y = 0, z = 0, distance = 20, moving = false, power_type = 1, max_power = 0, power = 0, unit_flags = 0, target = LEAD }
    o.units[3] = { guid = LEAD, name = "Degdan", class = 1, is_player = true, hostile = false, dead = false, x = 20, y = 1, z = 0, distance = 20,
                   health = 900, max_health = 900 }
    o.party[1] = { name = "Degdan", guid = LEAD, unit = 3, in_view = true, online = true, distance = 20, x = 20, y = 1, z = 0,
                   health = 900, max_health = 900, power = 300, max_power = 1000, power_type = 1, level = 25, dead = false }
    memory.now = o.time
    on_message("Degdan", string.format("st fight 36 20.0 1.0 0.0 %s 20.0 0.0 0.0 %s 0 0", FOE, SHEEP))
    decide(o)
  end
  local n = 0
  for _, c in ipairs(casts) do if c.id == 118 then n = n + 1 end end
  return n, table.concat(told, " | ")
end
local FOE = "F130000600000011"
local n = mage()
expect(n > 0, "nothing on it: the sheep is cast", n)
DOTS = { [FOE] = 12 }
n = mage()
local bolts = #casts - n
expect(n == 0 and bolts > 0, "Corruption on it for twelve seconds more: none, and the mage fights", n .. "/" .. bolts)
DOTS = { [FOE] = 1.2 }
expect(mage() > 0, "over before the sheep would land: cast", "")
DOTS = { [FOE] = -1 }
expect(mage() == 0, "one without an end: none", "")
if bad > 0 then error("failed: " .. bad) end
