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
  combo_points = function() return 0 end,
  auras = function(guid) return sheep[guid] and { { spell = 118 } } or {} end,
  spell = function(id) return id == 118 and { name = "Polymorph" } or nil end,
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

if bad > 0 then error("failed: " .. bad) end
