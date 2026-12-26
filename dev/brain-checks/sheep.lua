-- The mage's sheep stays a sheep: the leader keeps the one it chose while it
-- stands alive, though a sheep has no target and drops out of the fight's list,
-- and never makes it the kill target. (dga in the Stockade, 2026-12-23 09:27:
-- Degzan turned two Defias back and forth eight times, each Polymorph waking
-- the other, and the party died.)
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

local said, kept = {}, nil
local sheep = {}   -- guid -> true while polymorphed
local none = function() end
wb = setmetatable({
  name = "Degdan",
  log = function(t) said[#said + 1] = t end,
  keep = function(t) kept = t return true end, kept = function() return kept end,
  spellbook = function() return {} end, spell_count = function() return 0 end,
  services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end,
  creature = function() return { type = 7, rank = 1 } end,   -- elite humanoids
  combo_points = function() return 0 end, cooldown = function() return 0 end, mounted = function() return false end,
  auras = function(guid) return sheep[guid] and { { spell = 118 } } or {} end,
  spell = function(id)
    local names = { [118] = "Polymorph", [122] = "Frost Nova", [1449] = "Arcane Explosion", [837] = "Frostbolt" }
    return names[id] and { name = names[id], cost = 25, cost_percent = 0, power_type = 0, cooldown = 0, cast_time = 1500, range = 30, range_min = 0,
                           range_friend = 0, effects = { 0, 0, 0 }, points = { 0, 0, 0 }, auras = { 0, 0, 0 }, targets = { 0, 0, 0 } } or nil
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
local chosen, on_sheep, kept_ticks = {}, 0, 0
for tick = 1, 120 do
  local t = tick + 1000
  local o = { tick = t, time = t / 4, guid = ME, map = 36, x = 0, y = 0, z = 0, facing = 0,
              health = 900, max_health = 900, power = 300, max_power = 1000, power_type = 1, level = 25, class = 1,
              money = 10000, free_slots = 20, items = {}, units = {}, party = {}, errands = {}, presses = {}, auras = {}, objects = {},
              in_combat = true, moving = false, move_remaining = 0, dead = false, ghost = false }
  memory.fighting = memory.fighting or o.time - 5
  memory.anchor = memory.anchor or { x = 0, y = 0, z = 0 }
  for i, f in ipairs(FOES) do
    o.units[#o.units + 1] = { guid = f.guid, entry = 1700 + i, name = f.name, hostile = true, dead = false, is_player = false,
                              health = 1500, max_health = 1500, x = 2 + i, y = 0, z = 0, distance = 2 + i, moving = false,
                              power_type = f.caster and 0 or 1, max_power = f.caster and 500 or 0, power = 0, unit_flags = 0,
                              target = not sheep[f.guid] and ME or nil }   -- a sheep has no target
  end
  local names = { "Degmir", "Degzan", "Degvar", "Degbel" }
  for i, n in ipairs(names) do
    o.party[i] = { name = n, guid = string.format("%016X", 0x400 + i), unit = 100 + i, in_view = true, online = true, distance = 5,
                   x = -5, y = 0, z = 0, health = 900, max_health = 900, power = 900, max_power = 900, power_type = 0, level = 25, dead = false }
    memory.now = o.time
    on_message(n, string.format("hi 36 %s 0 0 %d 1 0 0 - 0", n == "Degmir" and "healer" or "dps", n == "Degzan" and 1 or 0))
  end
  decide(o)
  local s = memory.sleeper
  if s and chosen[#chosen] ~= s then chosen[#chosen + 1] = s end
  if s and memory.target == s then on_sheep = on_sheep + 1 end
  -- The mage's Polymorph lands a second after the call, and only one sheep a mage.
  if s and not sheep[s] and tick % 4 == 0 then sheep = { [s] = true } end
  if s and sheep[s] then kept_ticks = kept_ticks + 1 end
end
expect(#chosen == 1, "one sleeper for the whole fight, kept while it is a sheep", #chosen .. " chosen: " .. table.concat(chosen, " "))
expect(on_sheep == 0, "the kill target is never the sleeper", on_sheep .. " ticks on it")
expect(kept_ticks > 100, "the sheep stays a sheep", kept_ticks)
local line
for _, t in ipairs(said) do if string.find(t, "to sleep: ", 1, true) then line = t end end
expect(line ~= nil and string.find(line, "Defias", 1, true) ~= nil, "the choice is said: to sleep: <name>", line or table.concat(said, " | "))

-- The mage beside the sheep: no Frost Nova, nor any other blow at all around,
-- within fifteen yards of it; farther off, nothing held back. (dga, the
-- Stockade, 10:03: a Frost Nova a second after the Polymorph woke the sheep.)
local function mage_beside(sheep_yards, awake, caster)
  said, kept, sheep = {}, nil, {}
  for k in pairs(inc) do inc[k] = nil end
  wb.name = "Degzan"
  wb.spellbook = function() return { { id = 122, name = "Frost Nova", level = 10 }, { id = 1449, name = "Arcane Explosion", level = 14 },
                                     { id = 118, name = "Polymorph", level = 8 }, { id = 837, name = "Frostbolt", level = 14 } } end
  wb.spell_count = function() return 4 end
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  memory.woke, memory.inside = "used", true
  local SHEEP, FOE, LEAD = "F130000600000011", "F130000600000012", "0000000000000401"
  sheep[SHEEP] = not awake or nil
  for tick = 1, 12 do
    local t = tick + 2000
    local o = { tick = t, time = t / 4, guid = "0000000000000402", map = 36, x = 0, y = 0, z = 0, facing = 0,
                health = 700, max_health = 700, power = 600, max_power = 800, power_type = 0, base_mana = 400, level = 25, class = 8,
                money = 10000, free_slots = 20, items = {}, units = {}, party = {}, errands = {}, presses = {}, auras = {}, objects = {},
                in_combat = true, moving = false, move_remaining = 0, dead = false, ghost = false }
    o.units[1] = { guid = SHEEP, entry = 1708, name = "Defias Captive", hostile = true, dead = false, is_player = false, health = 1400, max_health = 1400,
                   x = sheep_yards, y = 0, z = 0, distance = sheep_yards, moving = false, power_type = 1, max_power = 0, power = 0, unit_flags = 0 }
    o.units[2] = { guid = FOE, entry = 1707, name = "Defias Prisoner", hostile = true, dead = false, is_player = false, health = 1400, max_health = 1400,
                   x = 20, y = 0, z = 0, distance = 20, moving = false, power_type = 1, max_power = 0, power = 0, unit_flags = 0, target = LEAD }
    o.units[3] = { guid = LEAD, name = "Degdan", class = 1, is_player = true, hostile = false, dead = false, x = 20, y = 1, z = 0, distance = 20,
                   health = 900, max_health = 900 }
    if caster == "self" then o.casting_spell, o.cast_remaining = 118, 1 end
    if caster == "other" then
      o.units[4] = { guid = "0000000000000403", name = "Degvar", class = 8, is_player = true, hostile = false, dead = false, x = 5, y = 1, z = 0,
                     distance = 5, health = 900, max_health = 900, target = SHEEP, casting_spell = 118, cast_remaining = 1 }
    end
    o.party[1] = { name = "Degdan", guid = LEAD, unit = 3, in_view = true, online = true, distance = 20, x = 20, y = 1, z = 0,
                   health = 900, max_health = 900, power = 300, max_power = 1000, power_type = 1, level = 25, dead = false }
    memory.now = o.time
    on_message("Degdan", string.format("st fight 36 20.0 1.0 0.0 %s 20.0 0.0 0.0 %s 0 0", FOE, SHEEP))
    decide(o)
  end
  local shy = memory.shy or {}
  return shy[122] ~= nil, shy[1449] ~= nil
end
local nova, blast = mage_beside(6)
expect(nova and blast, "the sheep 6 yards off: Frost Nova and Arcane Explosion held back", tostring(nova) .. " " .. tostring(blast))
nova, blast = mage_beside(25)
expect(not nova and not blast, "the sheep 25 yards off: nothing held back", tostring(nova) .. " " .. tostring(blast))

-- Named for sleep and awake (immune, or not yet cast at): nothing is held back
-- for it. (dg5h, the Slave Pens, 2026-12-26 05:52:46: no Thunder Clap and no
-- Cleave for a Greater Bogstrok twice immune, up to ten on the tank.)
nova, blast = mage_beside(6, true)
expect(not nova and not blast, "named for sleep but awake: nothing held back", tostring(nova) .. " " .. tostring(blast))
nova, blast = mage_beside(6, true, "other")
expect(nova and blast, "one of ours casting Polymorph on it: held back", tostring(nova) .. " " .. tostring(blast))
nova, blast = mage_beside(6, true, "self")
expect(nova and blast, "our own Polymorph on its way: held back", tostring(nova) .. " " .. tostring(blast))

if bad > 0 then error("failed: " .. bad) end
