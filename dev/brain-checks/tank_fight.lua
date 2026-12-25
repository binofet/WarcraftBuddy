-- The tank's threat is the class file's: tank_fight no longer presses Sunder
-- or Heroic Strike itself at 25 rage, which took the ticks of warrior.lua's
-- Taunt and shouts (Varian, dga run 11, 2026-12-23).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, kept, told, used, cast = {}, nil, {}, {}, {}
local none = function() end
local SPELLS = { [118] = "Polymorph", [12975] = "Last Stand", [2054] = "Heal", [355] = "Taunt", [7386] = "Sunder Armor" }
local function base(name, extra)
  said, kept, told, used, cast = {}, nil, {}, {}, {}
  local t = {
    name = name,
    log = function(s) said[#said + 1] = s end,
    keep = function(k) kept = k return true end, kept = function() return kept end,
    spellbook = function() return {} end, spell_count = function() return 0 end,
    services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end,
    creature = function() return { type = 7, rank = 1 } end,
    combo_points = function() return 0 end, cooldown = function() return 0 end, mounted = function() return false end,
    move_to = function() return true end, approach = function() return true end,
    tell = function(to, s) told[#told + 1] = to .. ": " .. s end,
    use_item = function(g) used[#used + 1] = g end,
    cast = function(id, g) cast[#cast + 1] = SPELLS[id] or id end,
    spell = function(id)
      return SPELLS[id] and { name = SPELLS[id], cost = 0, cost_percent = 0, power_type = 0, cooldown = 0, cast_time = 0, range = 30, range_min = 0,
                              range_friend = 0, effects = { 0, 0, 0 }, points = { 0, 0, 0 }, auras = { 0, 0, 0 }, targets = { 0, 0, 0 } } or nil
    end,
  }
  for k, v in pairs(extra or {}) do t[k] = v end
  wb = setmetatable(t, { __index = function() return none end })
  for k in pairs(inc) do inc[k] = nil end
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance stocks")
  memory.woke, memory.inside = "used", true
end
local function has(text) for _, s in ipairs(said) do if string.find(s, text, 1, true) then return s end end end
local function obs_of(tick, guid, class, extra)
  local o = { tick = tick, time = tick / 4, guid = guid, map = 34, x = 0, y = 0, z = 0, facing = 0,
              health = 900, max_health = 900, power = 300, max_power = 1000, power_type = class == 1 and 1 or 0, base_mana = 300,
              level = 25, class = class, money = 10000, free_slots = 20, items = {}, units = {}, party = {}, errands = {}, presses = {},
              auras = {}, objects = {}, in_combat = true, moving = false, move_remaining = 0, dead = false, ghost = false }
  for k, v in pairs(extra or {}) do o[k] = v end
  return o
end



local BOOK = { { id = 7386, name = "Sunder Armor", level = 10, passive = false }, { id = 71, name = "Defensive Stance", level = 10, passive = false } }
local fought, sundered
local function melee(rage)
  base("Degdan", { spellbook = function() return BOOK end, spell_count = function() return 2 end,
                   auras = function(g) return g == "0000000000000300" and { { spell = 71 } } or {} end })
  SPELLS[71] = "Defensive Stance"
  include("combat").fight = function() fought = true end
  fought, sundered = false, false
  memory.phase, memory.run = "fight", { n = 9, at = 0, last_fight = 0, pulls = 48, down = {} }
  memory.stop, memory.since = 5, -100000
  memory.on_map, memory.arrived = 34, 0
  memory.anchor, memory.plan = { x = 0, y = 0, z = 0 }, "hold"
  for tick = 1, 8 do
    local o = obs_of(50000 + tick, "0000000000000300", 1, { power = rage, max_power = 1000 })
    o.units[1] = { guid = "F130000600000081", entry = 1707, name = "Defias Captive", hostile = true, dead = false, is_player = false, health = 1500,
                   max_health = 1500, x = 2, y = 0, z = 0, distance = 2, moving = false, power_type = 1, max_power = 0, power = 0,
                   unit_flags = 0, target = o.guid }
    for i, n in ipairs({ "Degmir", "Degzan", "Degvar", "Degbel" }) do
      o.party[i] = { name = n, guid = string.format("%016X", 0x400 + i), unit = 100 + i, in_view = true, online = true, distance = 4,
                     x = -4, y = 0, z = 0, health = 900, max_health = 900, power = 1500, max_power = 1500, power_type = 0, level = 25, dead = false }
    end
    decide(o)
  end
  for _, c in ipairs(cast) do if c == "Sunder Armor" then sundered = true end end
end
-- 1. 30 rage, the foe in melee on us: the class file fights; party.lua presses no Sunder of its own.
melee(300)
expect(fought and not sundered, "30 rage in melee: the class file has the tick", tostring(fought) .. " sunder=" .. tostring(sundered))
-- 2. A foe on the healer in melee: the warrior's Taunt is the class file's, not pressed here.
local function on_healer()
  base("Degdan", { spellbook = function() return { { id = 355, name = "Taunt", level = 10, passive = false }, BOOK[2] } end,
                   spell_count = function() return 2 end,
                   auras = function(g) return g == "0000000000000300" and { { spell = 71 } } or {} end })
  SPELLS[71], SPELLS[355] = "Defensive Stance", "Taunt"
  include("combat").fight = function() fought = true end
  fought = false
  memory.phase, memory.run = "fight", { n = 9, at = 0, last_fight = 0, pulls = 48, down = {} }
  memory.stop, memory.since = 5, -100000
  memory.on_map, memory.arrived = 34, 0
  memory.anchor, memory.plan = { x = 0, y = 0, z = 0 }, "hold"
  for tick = 1, 8 do
    local o = obs_of(50000 + tick, "0000000000000300", 1, { power = 300, max_power = 1000 })
    o.units[1] = { guid = "F130000600000081", entry = 1707, name = "Defias Captive", hostile = true, dead = false, is_player = false, health = 1500,
                   max_health = 1500, x = 2, y = 0, z = 0, distance = 2, moving = false, power_type = 1, max_power = 0, power = 0,
                   unit_flags = 0, target = string.format("%016X", 0x401) }
    for i, n in ipairs({ "Degmir", "Degzan", "Degvar", "Degbel" }) do
      o.party[i] = { name = n, guid = string.format("%016X", 0x400 + i), unit = 100 + i, in_view = true, online = true, distance = 4,
                     x = -4, y = 0, z = 0, health = 900, max_health = 900, power = 1500, max_power = 1500, power_type = 0, level = 25, dead = false }
    end
    decide(o)
  end
end
on_healer()
local taunted = false
for _, c in ipairs(cast) do if c == "Taunt" then taunted = true end end
expect(fought and not taunted, "a foe on the healer: the warrior's Taunt left to the class file", tostring(fought) .. " taunt=" .. tostring(taunted))
-- A foe's long cast that will burst about it (Arcanist Doan's Detonation,
-- five seconds, 638 to 862 within 30 yards: the Horde five at 30 wiped on
-- it, 2026-12-25 05:51:54): out of its reach until it is over, from the
-- spell's own facts. A small burst, a short cast, or one whose reach we are
-- already out of, is fought through as before.
local function blast(opt)
  local moved = {}
  base("Degdan", { spellbook = function() return BOOK end, spell_count = function() return 2 end,
                   auras = function(g) return g == "0000000000000300" and { { spell = 71 } } or {} end,
                   move_to = function(x, y, z) moved[#moved + 1] = { x = x, y = y } return true end,
                   path = function() return { length = 10, partial = false, points = {} } end })
  local real = wb.spell
  wb.spell = function(id)
    if id == 9435 then
      return { name = "Detonation", cast_time = opt.cast or 5, radius = opt.radius or 30, range = 30, range_min = 0, cost = 0, cost_percent = 0, power_type = 0,
               cooldown = 0, range_friend = 0, effects = { 0, 2, 3 }, points = { 0, opt.hit or 862, 1 }, auras = { 0, 0, 0 }, targets = { 0, 0, 0 } }
    end
    return real(id)
  end
  include("combat").fight = function() fought = true end
  fought = false
  memory.phase, memory.run = "fight", { n = 9, at = 0, last_fight = 0, pulls = 48, down = {} }
  memory.stop, memory.since = 5, -100000
  memory.on_map, memory.arrived = 34, 0
  memory.anchor, memory.plan = { x = 0, y = 0, z = 0 }, "hold"
  if opt.shape then memory.blast_said, memory.blast_at = {}, "x" end
  for tick = 1, 8 do
    local o = obs_of(51000 + tick, "0000000000000300", 1, { power = 300, max_power = 1000, health = 1400, max_health = 1484 })
    local d = opt.distance or 4
    o.units[1] = { guid = "F130000600000082", entry = 6487, name = "Arcanist Doan", hostile = true, dead = false, is_player = false, health = 3000,
                   max_health = 6000, x = d, y = 0, z = 0, distance = d, moving = false, power_type = 0, max_power = 5000, power = 4000,
                   unit_flags = 0, target = o.guid, casting_spell = opt.idle and 0 or 9435, cast_remaining = opt.idle and 0 or 4.5 - tick / 4 }
    for i, n in ipairs({ "Degmir", "Degzan", "Degvar", "Degbel" }) do
      o.party[i] = { name = n, guid = string.format("%016X", 0x400 + i), unit = 100 + i, in_view = true, online = true, distance = 4,
                     x = -4, y = 0, z = 0, health = 900, max_health = 900, power = 1500, max_power = 1500, power_type = 0, level = 25, dead = false }
    end
    decide(o)
  end
  local out = moved[#moved]
  local n = 0
  for _, t in ipairs(said) do if string.find(t, "out of Arcanist Doan's Detonation", 1, true) then n = n + 1 end end
  return out, n
end
local out, told_n = blast({})
expect(out and math.abs(out.x - (4 - 35)) < 1 and told_n == 1 and not fought, "a blast of 862 within 30 yards, 4 yards off: out past its reach, said once, no press",
       tostring(out and out.x) .. " said " .. told_n .. " fought " .. tostring(fought) .. " | " .. table.concat(said, " | "))
out, told_n = blast({ hit = 200 })
expect(told_n == 0 and fought, "a blast of 200 against 1484 health: fought through", told_n)
out, told_n = blast({ cast = 1.5 })
expect(told_n == 0 and fought, "a cast of a second and a half: fought through", told_n)
out, told_n = blast({ radius = 8 })
expect(told_n == 0 and fought, "a burst of eight yards: not this rule's", told_n)
out, told_n = blast({ distance = 36 })
expect(told_n == 0, "36 yards off already: nothing", told_n)
out, told_n = blast({ idle = true })
expect(told_n == 0 and fought, "no cast: fought as ever", told_n)
do
  local ok, err = pcall(blast, { shape = true })
  expect(ok, "what was said, of another shape in memory: no error", tostring(err))
end
if bad > 0 then error("failed: " .. bad) end
