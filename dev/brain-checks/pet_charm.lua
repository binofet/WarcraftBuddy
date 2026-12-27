-- A warlock's Succubus is told once not to cast Seduction by itself: she
-- casts it only at whom we are all striking (26 Dec 2026).
local inc = {} function include(n) if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua"))() end return inc[n] end
local bad, told, pet, spells = 0, {}, "succubus1", nil
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local function bar() return { { id = 7814, name = "Lash of Pain", autocast = true }, { id = 6358, name = "Seduction", autocast = true }, { id = 7870, name = "Lesser Invisibility" } } end
wb = setmetatable({ spell_count = function() return 1 end, spellbook = function() return { { id = 1, name = "Shadow Bolt", level = 1 } } end,
  spell = function(i) return { name = i == 1 and "Shadow Bolt" or "?", cost = 0, cost_percent = 0, power_type = 0, cast_time = 0, cooldown = 0, range_min = 0, range = 30, range_friend = 30, radius = 0, points = { 0, 0, 0 }, auras = { 0, 0, 0 }, effects = { 0, 0, 0 }, targets = { 0, 0, 0 } } end,
  cooldown = function() return 0 end, mounted = function() return false end, channeling = function() return nil end, combo_points = function() return 0 end, auras = function() return {} end,
  map_kind = function() return "world" end, creature = function() return { type = 7, rank = 0 } end,
  pet = function() return pet end, pet_mode = function() end, pet_spells = function() return spells end,
  pet_autocast = function(id, on) told[#told + 1] = id .. " " .. tostring(on) for _, s in ipairs(spells) do if s.id == id then s.autocast = on end end end },
  { __index = function() return function() end end })
local tick, PARTY = 100, {}
local function fight(class, n)
  for _ = 1, n do
    tick = tick + 1
    local foe = { guid = "foe", entry = 5, name = "foe", hostile = true, is_player = false, dead = false, health = 900, max_health = 900, distance = 12, x = 12, y = 0, z = 0, bearing = 0, level = 30, target = "me", targeting_me = true }
    include("class").fight({ guid = "me", class = class, tick = tick, time = tick / 4, level = 30, map = 1, health = 900, max_health = 900, power = 900, max_power = 900, power_type = 0, base_mana = 500,
      x = 0, y = 0, z = 0, facing = 0, moving = false, in_combat = true, move_remaining = 0, units = { foe }, auras = {}, items = {}, party = PARTY, presses = {}, free_slots = 5 }, foe)
  end
  local s = table.concat(told, ", ") told = {} return s
end
memory, spells = {}, {}
local got = fight(9, 3)
expect(got == "", "the demon's bar not listed yet: nothing", got)
spells = bar()
got = fight(9, 60)
expect(got == "6358 false", "then Seduction off, once, and nothing else", got)
pet, spells = "succubus2", bar()
got = fight(9, 60)
expect(got == "6358 false", "another demon: told again", got)
pet, spells = "imp", { { id = 3110, name = "Firebolt", autocast = true } }
got = fight(9, 10)
expect(got == "", "an imp: left as it is", got)
pet, spells = "none", bar() wb.pet = function() return nil end
got = fight(9, 10)
expect(got == "", "no demon: nothing", got)
-- In company: neither the kiss nor unseen. Alone again: what we took is given back.
wb.pet = function() return pet end
local function full() return { { id = 6358, name = "Seduction", autocast = true }, { id = 11785, name = "Soothing Kiss", autocast = true }, { id = 7870, name = "Lesser Invisibility", autocast = true }, { id = 11780, name = "Lash of Pain", autocast = true } } end
pet, spells, PARTY = "succubus3", full(), { { name = "Mate", guid = "mate", health = 900, max_health = 900, power = 0, max_power = 0, power_type = 1, distance = 5, in_view = false, online = true, dead = false } }
got = fight(9, 60)
expect(got == "6358 false, 11785 false, 7870 false", "in company: three off, once each, her Lash left on", got)
PARTY = {}
got = fight(9, 60)
expect(got == "11785 true, 7870 true", "alone again: two on, Seduction never", got)
pet, spells = "succubus4", full()
spells[3].autocast = false
got = fight(9, 60)
expect(got == "6358 false", "alone: one that was off is not switched on", got)
memory.uncharmed, memory.charm_told, pet, spells = "succubus5", "succubus5", "succubus5", full()
got = fight(9, 60)
expect(got == "6358 false", "remembered in the older shape: no error, told", got)
if bad > 0 then error("failed: " .. bad .. " wrong") end
