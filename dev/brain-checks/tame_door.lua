-- A hunter of ours with no pet tames one by the door; the leader waits for
-- it, five minutes at most a run, then goes in (Thrall, 2026-12-24 11:58:
-- Ragsyn, Tame Beast known, had no pet all day).
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said = {}
local none = function() end
local function has(t) for _, s in ipairs(said) do if string.find(s, t, 1, true) then return s end end end
local function scene(taming, ticks, old, petless)
  said = {}
  for k in pairs(inc) do inc[k] = nil end
  wb = setmetatable({ name = "Ragdan", log = function(s) said[#said + 1] = s end, move_to = function() return true end,
    spellbook = function() return {} end, spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end,
    spawns = function() return {} end }, { __index = function() return none end })
  memory = { shop = false }
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance bfd")
  memory.shop, memory.woke = false, "used"
  local meet = include("instances").instances.bfd.outside.meet
  local four = {}
  local names = { "Ragmir", "Ragtok", "Ragsyn", "Ragbol" }
  for i, n in ipairs(names) do
    four[i] = { name = n, guid = string.format("%016X", 0x157 + i), online = true, in_view = true, health = 900, max_health = 900, power = 100,
                max_power = 100, power_type = 1, dead = false, distance = 3, x = meet.x + 1, y = meet.y, z = meet.z, level = 27 }
  end
  local entered
  for tick = 1, ticks do
    memory.now = tick / 4
    for _, n in ipairs(names) do
      local t = (n == "Ragsyn" and taming(tick)) and "1" or "0"
      on_message(string.lower(n), old and "hi 1 dps 0 0 0 1 0 0 - 0 1000 -" or string.format("hi 1 dps 0 0 0 1 0 0 - 0 1000 - %s - 0.0 %s", t, (petless and n == "Ragsyn") and "h" or "-"))
    end
    decide({ tick = tick, time = tick / 4, guid = "0000000000000156", map = 1, x = meet.x, y = meet.y, z = meet.z, facing = 0, health = 900,
             max_health = 900, power = 100, max_power = 100, power_type = 1, level = 27, class = 1, money = 1000, free_slots = 20, items = {}, units = {},
             objects = {}, party = four, errands = {}, presses = {}, auras = {}, in_combat = false, moving = false, move_remaining = 0, dead = false,
             ghost = false })
    if memory.phase == "enter" and not entered then entered = tick end
  end
  return entered
end
-- 1. Nobody taming: in.
local e = scene(function() return false end, 200)
expect(e ~= nil and not has("taming"), "nobody taming: the leader goes in", tostring(e) .. " | " .. table.concat(said, " | "))
-- 2. Ragsyn taming for two minutes: waited for, then in.
e = scene(function(t) return t < 480 end, 800)
expect(e ~= nil and e >= 480 and has("ragsyn has no pet: waiting by the door"), "a hunter taming two minutes: waited for, then in",
       tostring(e) .. " | " .. table.concat(said, " | "))
-- 3. Ragsyn taming without end: five minutes, then in, said.
e = scene(function() return true end, 1500)
expect(e ~= nil and e >= 1200 and e < 1300 and has("still taming after five minutes: going in"), "taming without end: five minutes, then in",
       tostring(e) .. " | " .. table.concat(said, " | "))
-- 4. An old member's line without the word: no wait.
e = scene(function() return false end, 200, true)
expect(e ~= nil, "a line without the taming word: as before", tostring(e))
-- 5. Ragsyn says it has no pet and never begins: a minute, then in.
e = scene(function() return false end, 600, false, true)
expect(e ~= nil and e >= 240 and e < 300 and has("ragsyn has no pet: waiting by the door"), "no pet said, no taming begun: a minute by the door, then in",
       tostring(e) .. " | " .. table.concat(said, " | "))
-- 6. No pet said, taming begun after ten seconds, two minutes of it: waited for.
e = scene(function(t) return t >= 40 and t < 480 end, 800, false, true)
expect(e ~= nil and e >= 480 and e < 560, "no pet said, then taming two minutes: waited for, then in", tostring(e) .. " | " .. table.concat(said, " | "))
-- 7. The hunter itself, on its errand 250 yards from the meeting place (a
-- walk to where beasts stand): the errand goes on; begun out there, it does not.
local function hunter(out, begun)
  said = {}
  for k in pairs(inc) do inc[k] = nil end
  wb = setmetatable({ name = "Ragsyn", log = function(s) said[#said + 1] = s end, move_to = function() return true end,
    spellbook = function() return {} end, spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end,
    spawns = function() return {} end }, { __index = function() return none end })
  memory = { shop = false }
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance bfd")
  memory.shop, memory.woke = false, "used"
  local asked = 0
  include("combat").pet_errand = function() asked = asked + 1 return true end
  local meet = include("instances").instances.bfd.outside.meet
  for tick = 1, 40 do
    memory.now = tick / 4
    if begun then memory.taming_out = tick - 1 end
    on_message("ragdan", string.format("st ready 1 %.1f %.1f %.1f - %.1f %.1f %.1f - 0 0 0", meet.x, meet.y, meet.z, meet.x, meet.y, meet.z))
    decide({ tick = tick, time = tick / 4, guid = "000000000000015A", map = 1, x = meet.x + out, y = meet.y, z = meet.z, facing = 0, health = 900,
             max_health = 900, power = 100, max_power = 100, power_type = 0, level = 27, class = 3, money = 1000, free_slots = 20, items = {}, units = {},
             objects = {}, party = { { name = "Ragdan", guid = "0000000000000156", online = true, in_view = false, health = 900, max_health = 900, power = 100,
             max_power = 100, power_type = 1, dead = false, distance = out, level = 27 } }, errands = {}, presses = {}, auras = {}, in_combat = false,
             moving = false, move_remaining = 0, dead = false, ghost = false })
  end
  return asked
end
local n = hunter(100, false)
expect(n >= 20, "the hunter 100 yards from the meeting place: the errand asked", n)
n = hunter(250, true)
expect(n >= 20, "on the errand 250 yards out: on with it", n)
n = hunter(250, false)
expect(n == 0, "250 yards out, no errand begun: not asked", n)
n = hunter(450, true)
expect(n == 0, "450 yards out: not asked", n)
if bad > 0 then error("failed: " .. bad) end
