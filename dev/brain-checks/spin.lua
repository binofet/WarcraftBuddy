-- A foe spinning (an aura that sets off a strike on all within a few yards
-- every second or two): everyone but the tank steps out past its reach,
-- the melee wait there, and the fight is not counted over while the
-- spinner, in combat still, looks at nobody. (Herod's Whirlwind, the
-- Armory, 2026-12-25 07:31:32 to 07:32:13: "fight over" twice with him
-- alive, and five dead in eight seconds.)
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, kept, toward, moved, fought = {}, nil, {}, {}, false
local none = function() end
local LEAD, FOE = "000000000000015B", "F130000F870000F6"
local function facts(id)
  if id == 2601 then return { name = "Fire Shield III", cast_time = 1, radius = 0, duration = 30, effects = { 6, 0, 0 }, auras = { 23, 0, 0 }, triggers = { 3054, 0, 0 }, points = { 0, 0, 0 } } end
  if id == 3054 then return { name = "Fire Shield Effect III", cast_time = 0, radius = 5, effects = { 2, 0, 0 }, auras = { 0, 0, 0 }, triggers = { 0, 0, 0 }, points = { 30, 0, 0 } } end
  if id == 9769 then return { name = "Radiation", cast_time = 0, radius = 0, duration = 0, effects = { 6, 0, 0 }, auras = { 23, 0, 0 }, triggers = { 9770, 0, 0 }, points = { 0, 0, 0 } } end
  if id == 9770 then return { name = "Radiation", cast_time = 0, radius = 5, effects = { 2, 0, 0 }, auras = { 0, 0, 0 }, triggers = { 0, 0, 0 }, points = { 7.5, 0, 0 } } end
  if id == 38732 then return { name = "Fire Shield", cast_time = 0, radius = 0, duration = 600, effects = { 6, 0, 0 }, auras = { 23, 0, 0 }, triggers = { 38733, 0, 0 }, points = { 0, 0, 0 }, periods = { 3, 0, 0 } } end
  if id == 38733 then return { name = "Fire Shield", cast_time = 0, radius = 5, effects = { 2, 0, 0 }, auras = { 0, 0, 0 }, triggers = { 0, 0, 0 }, points = { 550, 0, 0 } } end
  if id == 8989 then return { name = "Whirlwind", cast_time = 0, radius = 0, duration = 10, effects = { 6, 6, 0 }, auras = { 23, 39, 0 }, triggers = { 15578, 0, 0 }, points = { 0, 1, 0 } } end
  if id == 15578 then return { name = "Whirlwind", cast_time = 0, radius = 8, effects = { 58, 0, 0 }, auras = { 0, 0, 0 }, triggers = { 0, 0, 0 }, points = { 100, 0, 0 } } end
  if id == 30695 then return { name = "Treacherous Aura", cast_time = 2, radius = 0, duration = 15, effects = { 6, 0, 0 }, auras = { 23, 0, 0 }, triggers = { 30697, 0, 0 }, points = { 0, 0, 0 } } end
  if id == 30697 then return { name = "Treacherous Aura", cast_time = 0, radius = 15, effects = { 2, 0, 0 }, auras = { 0, 0, 0 }, triggers = { 0, 0, 0 }, points = { 400, 0, 0 } } end
  if id == 774 then return { name = "Rejuvenation", cast_time = 0, radius = 0, effects = { 6, 0, 0 }, auras = { 8, 0, 0 }, triggers = { 0, 0, 0 }, points = { 20, 0, 0 } } end
  if id == 5728 then return { name = "Stoneskin", cast_time = 0, radius = 30, effects = { 6, 0, 0 }, auras = { 23, 0, 0 }, triggers = { 5729, 0, 0 }, points = { 0, 0, 0 } } end
  if id == 5729 then return { name = "Stoneskin", cast_time = 0, radius = 30, effects = { 6, 0, 0 }, auras = { 14, 0, 0 }, triggers = { 0, 0, 0 }, points = { 4, 0, 0 } } end
  return nil
end
local function scene(opt)
  said, kept, toward, moved = {}, nil, {}, {}
  for k in pairs(inc) do inc[k] = nil end
  wb = setmetatable({
    name = opt.who or "Degbel",
    log = function(t) said[#said + 1] = t end,
    keep = function(t) kept = t return true end, kept = function() return kept end,
    spellbook = function() return {} end, spell_count = function() return 0 end,
    services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end,
    combo_points = function() return 0 end, cooldown = function() return 0 end, spell = facts,
    -- The frame shows a unit's first four auras only; all of them come from here.
    auras = function(g)
      if opt.bane_on == g then return { { spell = 1459, harmful = false }, { spell = 30695, harmful = opt.helpful ~= true } } end
      return g == FOE and opt.aura and { { spell = 6217 }, { spell = 992 }, { spell = 32388 }, { spell = 60465 }, { spell = 58567 }, { spell = opt.aura } } or {}
    end,
    approach = function(g) toward[#toward + 1] = g return true end,
    move_to = function(x, y) moved[#moved + 1] = { x = x, y = y } return true end,
  }, { __index = function() return none end })
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  memory.woke, memory.inside = "used", true
  include("combat").fight = function() fought = true end
  fought = false
  if opt.shape then memory.spin_said, memory.spin_at, memory.was_on, memory.bane_at = {}, "x", "y", "z" end
  local cls = opt.class or 4
  for tick = 1, 12 do
    local t = tick + 6000
    local me_x = opt.me_x or 2
    local o = { tick = t, time = t / 4, guid = "0000000000000162", map = 189, x = me_x, y = 0, z = 0, facing = 0,
                health = opt.health or 900, max_health = 900, power = cls == 5 and 95 or 60, max_power = 100, power_type = cls == 5 and 0 or 3, level = 32, class = cls,
                money = 10000, free_slots = 20, items = {}, units = {}, party = {}, errands = {}, presses = {}, auras = {}, objects = {},
                in_combat = true, moving = false, move_remaining = 0, dead = false, ghost = false }
    o.units[1] = { guid = FOE, entry = 3975, name = "Herod", hostile = true, dead = false, is_player = false, health = 4000, max_health = 9000,
                   x = 0, y = 0, z = 0, distance = math.abs(me_x), unit_flags = 0x80000, target = opt.target or LEAD, targeting_me = false, moving = false,
                   auras = opt.aura and { { spell = 6217 }, { spell = 992 }, { spell = 32388 }, { spell = 60465 } } or {} }   -- ours fill the four
    o.units[2] = { guid = LEAD, name = "Degdan", class = 1, is_player = true, hostile = false, dead = false, x = -2, y = 0, z = 0, distance = math.abs(me_x + 2),
                   health = 900, max_health = 900, unit_flags = 0 }
    o.party[1] = { name = "Degdan", guid = LEAD, unit = 2, in_view = true, online = true, distance = math.abs(me_x + 2), x = -2, y = 0, z = 0,
                   health = 900, max_health = 900, power = 300, max_power = 1000, power_type = 1, level = 32, dead = false }
    memory.now = o.time
    if opt.was then memory.was_on = { [FOE] = opt.was == "now" and o.time or o.time - 60 } end
    on_message("Degdan", string.format("st fight 189 -2.0 0.0 0.0 %s -2.0 0.0 0.0 none 0 0", FOE))
    decide(o)
  end
  local n = 0
  for _, t in ipairs(said) do if string.find(t, "out of Herod's Whirlwind", 1, true) then n = n + 1 end end
  return moved[#moved], n
end
-- 1. The rogue two yards from him as he spins: out to fourteen yards, said once, not at him.
local out, n = scene({ aura = 8989 })
expect(out and math.abs(out.x - 14) < 1 and n == 1 and not fought, "the rogue beside a spinning Herod: out past its reach, said once, no fighting",
       tostring(out and out.x) .. " said " .. n .. " fought " .. tostring(fought) .. " | " .. table.concat(said, " | "))
-- 2. Out already, fourteen yards off: the rogue waits, does not go back in.
out, n = scene({ aura = 8989, me_x = 14 })
expect(n == 0 and not fought and #moved == 0, "the rogue out of it: waits there, not back in", n .. " fought " .. tostring(fought) .. " moved " .. #moved)
-- 3. No spin: the rogue fights him as ever.
out, n = scene({})
expect(n == 0 and fought, "no spin: at him as ever", n .. " fought " .. tostring(fought))
-- 4. An aura that is no strike (a heal over time, or a periodic trigger that harms nobody): as ever.
out, n = scene({ aura = 774 })
expect(n == 0 and fought, "a heal over time on him: as ever", n .. " fought " .. tostring(fought))
out, n = scene({ aura = 5728 })
expect(n == 0 and fought, "a periodic trigger that strikes nobody: as ever", n .. " fought " .. tostring(fought))
-- 5. The priest five yards from him: out too.
out, n = scene({ aura = 8989, class = 5, who = "Degmir", me_x = 5 })
expect(out and math.abs(out.x - 14) < 1 and n == 1, "the priest five yards from a spinning Herod: out past its reach", tostring(out and out.x) .. " said " .. n)
-- 5b. The mage fourteen yards off: fights on from there.
out, n = scene({ aura = 8989, class = 8, who = "Degzan", me_x = 14 })
expect(n == 0 and fought, "the mage out of its reach: fights on from there", n .. " fought " .. tostring(fought))
-- 5c. One of ours cursed to strike its own side (Omor's Treacherous Aura, 15 yards). The scene's foe stands at 0,
--     the tank at -2, we at me_x. Cursed ourselves, four yards from the tank: away from him, out past the reach, said once.
local function apart() local c = 0 for _, t in ipairs(said) do if string.find(t, "Treacherous Aura on", 1, true) then c = c + 1 end end return c end
out = scene({ bane_on = "0000000000000162", class = 8, who = "Degzan", me_x = 2 })
expect(out and out.x > 2 + 10 and apart() == 1 and not fought, "cursed ourselves beside the tank: away from him past the reach, said once, no fighting",
       tostring(out and out.x) .. " said " .. apart() .. " | " .. table.concat(said, " | "))
-- The tank cursed, we beside him: we leave him.
out = scene({ bane_on = LEAD, class = 8, who = "Degzan", me_x = 2 })
expect(out and out.x > 2 + 10 and apart() == 1, "the tank cursed: the others leave him", tostring(out and out.x) .. " said " .. apart())
-- Twenty-two yards from the cursed one: fights on from there.
out = scene({ bane_on = LEAD, class = 8, who = "Degzan", me_x = 20 })
expect(apart() == 0 and fought, "out of the cursed one's reach: fights on", apart() .. " fought " .. tostring(fought))
-- The same aura not marked harmful (a channel of our own of that shape): nobody moves.
out = scene({ bane_on = LEAD, helpful = true, class = 8, who = "Degzan", me_x = 2 })
expect(apart() == 0 and fought, "an aura of that shape not marked harmful: as ever", apart() .. " fought " .. tostring(fought))
-- 5d. One that takes little: nobody steps out for it (the Cathedral, 2026-12-26 15:17), unless it takes all we have left.
local function out_of() for _, t in ipairs(said) do if string.find(t, "out of Herod's", 1, true) then return true end end return false end
for _, id in ipairs({ 2601, 9769 }) do
  scene({ aura = id, class = 5, who = "Degmir", me_x = 5 })
  expect(not out_of(), id .. ": little in all, the healer stays at its work", table.concat(said, " | "))
end
scene({ aura = 2601, class = 5, who = "Degmir", me_x = 5, health = 200 })
expect(out_of(), "the same with 200 health left: out of it", table.concat(said, " | "))
scene({ aura = 38732, class = 5, who = "Degmir", me_x = 5 })
expect(out_of(), "one of 550 a strike: out of it", table.concat(said, " | "))
-- 6. Memory of another shape: no error.
do
  local ok, err = pcall(scene, { aura = 8989, shape = true })
  expect(ok, "what was said and who was on us, of another shape in memory: no error", tostring(err))
  ok, err = pcall(scene, { bane_on = LEAD, class = 8, who = "Degzan", me_x = 2, shape = true })
  expect(ok, "the cursed scene with marks of another shape: no error", tostring(err))
end
-- 6b. One who woke another a moment ago looks at nobody for two seconds, neither
--     spinning nor casting: we go on striking him. Not one a minute gone from us.
scene({ target = "0000000000000000", was = "now", me_x = 2 })
expect(fought, "looking at nobody after a waking: we go on striking him", table.concat(said, " | "))
scene({ target = "0000000000000000", was = "long ago", me_x = 2 })
expect(not fought, "a minute gone from us and looking at nobody: let be", table.concat(said, " | "))
-- 7. field.engaged: looking at nobody while in combat, having been on us a moment ago, he fights us yet; never on us, or out of combat, he does not.
do
  for k in pairs(inc) do inc[k] = nil end
  local field = include("field")
  memory = {}
  local ours = { ["0000000000000162"] = true, [LEAD] = true }
  wb.spell = facts
  wb.auras = function() return nil end   -- none to be had: the frame's own are read
  local function unit(target, flags, aura, casting)
    return { guid = FOE, name = "Herod", hostile = true, dead = false, is_player = false, health = 4000, max_health = 9000, unit_flags = flags, target = target,
             casting_spell = casting or 0, auras = aura == false and {} or { { spell = aura or 8989 } } }
  end
  local function seen(tick, target, flags, aura, casting) return #field.engaged({ tick = tick, time = tick / 4, units = { unit(target, flags, aura, casting) } }, ours) end
  expect(seen(1, nil, 0x80000) == 0, "looking at nobody, never on us: not fighting us", "")
  expect(seen(2, LEAD, 0x80000) == 1, "on the tank: fighting us", "")
  expect(seen(20, nil, 0x80000) == 1 and seen(21, "0000000000000000", 0x80000) == 1, "spinning, looking at nobody, in combat: fighting us yet", "")
  expect(seen(22, nil, 0x80000, false) == 0, "looking at nobody, in combat, neither spinning nor casting: not counted", "")
  local function yet(tick, target, flags) return #field.engaged({ tick = tick, time = tick / 4, units = { unit(target, flags, false) } }, ours, true) end
  expect(yet(22, "0000000000000000", 0x80000) == 1, "the same, asked for by a dungeon party: fighting us yet", "")
  for _, bit in ipairs({ 0x40000, 0x400000, 0x800000 }) do
    expect(yet(22, nil, 0x80000 + bit) == 0, string.format("asked for, but stunned, confused or fleeing (0x%x): let be", bit), "")
  end
  memory.target = FOE
  expect(yet(22, nil, 0x80000 + 0x40000) == 1, "stunned, and the one we are on: stays ours", "")
  expect(yet(22, nil, 0x80000 + 0x800000) == 0 and yet(22, nil, 0x80000 + 0x400000) == 0, "fleeing or confused, the one we are on: let be", "")
  memory.target = "another"
  expect(yet(22, nil, 0x80000 + 0x40000) == 0, "stunned, and we are on another: let be", "")
  memory.target = nil
  expect(yet(22, nil, 0) == 0, "asked for, out of combat: over", "")
  expect(seen(23, nil, 0x80000, false, 9435) == 1, "looking at nobody, casting: fighting us yet", "")
  expect(seen(40, nil, 0) == 0, "out of combat and looking at nobody: over", "")
  expect(seen(2 + 61, nil, 0x80000) == 0, "sixteen seconds on, never on us again: over", "")
  expect(seen(70, "00000000000009AB", 0x80000) == 0, "on somebody who is not ours: not fighting us", "")
  memory.was_on = "x"
  local ok, err = pcall(seen, 80, LEAD, 0x80000)
  expect(ok and type(memory.was_on) == "table", "who was on us, of another shape: made anew, no error", tostring(err))
end
if bad > 0 then error("failed: " .. bad) end
