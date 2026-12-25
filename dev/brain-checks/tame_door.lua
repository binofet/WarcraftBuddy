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
-- 7b. On the shop round's stop at the beasts (the Alliance 61s' hunter,
-- 2026-12-25 09:12:39: the beasts were the crowd that called it back to the
-- leader, and the upkeep took the tick after): a petless hunter, a tameable
-- beast 20 yards off, the leader 30 off: the errand is asked, taming is
-- said, and it is not called to the leader. With a pet: as before.
local function at_beasts(petless, lead_gap)
  lead_gap = lead_gap or 30
  said = {}
  for k in pairs(inc) do inc[k] = nil end
  local approached = 0
  wb = setmetatable({ name = "Ragsyn", log = function(s) said[#said + 1] = s end, move_to = function() return true end,
    spellbook = function() return {} end, spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end,
    spawns = function() return {} end, approach = function(g) if g == "0000000000000156" then approached = approached + 1 end end },
    { __index = function() return none end })
  memory = { shop = false }
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance bfd")
  memory.shop, memory.woke = false, "used"
  local asked, kept = 0, 0
  include("combat").pet_errand = function() asked = asked + 1 return true end
  include("combat").upkeep = function() kept = kept + 1 return true end
  include("class").beasts_near = function() return { x = 100, y = 100, z = 0 } end
  include("camp").start_lacks = function() return petless and "h" or "-" end
  local beast = { guid = "F13000424C01B0BB", entry = 16972, name = "Bonestripper Buzzard", level = 26, health = 900, max_health = 900, hostile = true,
                  dead = false, unit_flags = 0, x = 120, y = 100, z = 0, distance = 20, in_combat = false, attackable = true }
  for tick = 1, 40 do
    memory.now = tick / 4
    on_message("ragdan", "st shop 1 70.0 100.0 0.0 - 70.0 100.0 0.0 - 0 0 0")
    decide({ tick = tick, time = tick / 4, guid = "000000000000015A", map = 1, x = 100, y = 100, z = 0, facing = 0, health = 900,
             max_health = 900, power = 100, max_power = 100, power_type = 0, level = 27, class = 3, money = 1000, free_slots = 20, items = {}, units = { beast },
             objects = {}, party = { { name = "Ragdan", guid = "0000000000000156", online = true, in_view = true, health = 900, max_health = 900, power = 100,
             max_power = 100, power_type = 1, dead = false, distance = lead_gap, level = 27, x = 100 - lead_gap, y = 100, z = 0 } }, errands = {}, presses = {}, auras = {},
             in_combat = false, moving = false, move_remaining = 0, dead = false, ghost = false })
  end
  return asked, approached, kept
end
do
  local asked, approached, kept = at_beasts(true)
  expect(asked >= 20 and approached == 0 and kept == 0 and type(memory.taming_out) == "number",
         "petless at the beasts on a shop round, the leader 30 yards off: the tame, not back to the leader, not the upkeep",
         string.format("asked %d approached %d upkeep %d branch %s", asked, approached, kept, tostring(memory.branch)))
  -- Not alone: the leader 215 yards off (the Horde 61s' hunter walked that
  -- far to the beasts by itself, 2026-12-25 09:38:56, and died there): to
  -- the leader first, no errand and no upkeep's walk.
  asked, approached, kept = at_beasts(true, 215)
  expect(asked == 0 and approached > 0 and kept == 0, "petless at the beasts, the leader 215 yards off: to the leader, no errand alone",
         string.format("asked %d approached %d upkeep %d branch %s", asked, approached, kept, tostring(memory.branch)))
  asked, approached = at_beasts(false)
  expect(asked == 0 and approached > 0, "with a pet there: back to the leader as before", string.format("asked %d approached %d branch %s", asked, approached, tostring(memory.branch)))
end
-- 8, 9. The tame itself (dgh, Tirisfal, 2026-12-25 04:23: Ragsyn pressed
-- Tame Beast, the bat struck him, and the fight's own shots ended the tame).
-- The tamer presses nothing while the channel lasts; the leader leaves a
-- tameable beast on a member that says "taming" alone.
local function tame_fight(who, channel, word)
  said = {}
  for k in pairs(inc) do inc[k] = nil end
  local called = {}
  wb = setmetatable({ name = who, log = function(s) said[#said + 1] = s end, move_to = function() return true end,
    spellbook = function() return {} end, spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end,
    spawns = function() return {} end, channeling = function() return channel and 1515 or nil end,
    spell = function(id) return id == 1515 and { name = "Tame Beast", id = 1515 } or nil end,
    creature = function() return { tameable = true, type = 1, rank = 0 } end, combo_points = function() return 0 end },
    { __index = function(_, k) return function() called[k] = (called[k] or 0) + 1 end end })
  memory = { shop = false }
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance bfd")
  memory.shop, memory.woke = false, "used"
  local meet = include("instances").instances.bfd.outside.meet
  local me = who == "Ragsyn" and "000000000000015A" or "0000000000000156"
  local bat = { guid = "F130000611003FA1", entry = 1553, name = "Greater Duskbat", level = 7, health = 150, max_health = 150, hostile = true, dead = false,
                unit_flags = 0, target = "000000000000015A", x = meet.x + 6, y = meet.y, z = meet.z, distance = 6, in_combat = true, attackable = true }
  local party
  if who == "Ragsyn" then
    party = { { name = "Ragdan", guid = "0000000000000156", online = true, in_view = true, health = 900, max_health = 900, power = 100, max_power = 100,
                power_type = 1, dead = false, distance = 5, level = 27, x = meet.x - 5, y = meet.y, z = meet.z } }
  else
    party = { { name = "Ragsyn", guid = "000000000000015A", online = true, in_view = true, health = 880, max_health = 900, power = 100, max_power = 100,
                power_type = 0, dead = false, distance = 5, level = 27, x = meet.x + 5, y = meet.y, z = meet.z } }
  end
  for tick = 1, 24 do
    memory.now = tick / 4
    if who == "Ragsyn" then
      on_message("ragdan", string.format("st ready 1 %.1f %.1f %.1f - %.1f %.1f %.1f - 0 0 0", meet.x, meet.y, meet.z, meet.x, meet.y, meet.z))
    else
      on_message("ragsyn", string.format("hi 1 dps 0 0 0 1 0 0 - 0 1000 - %s - 0.0 h", word))
    end
    decide({ tick = tick, time = tick / 4, guid = me, map = 1, x = meet.x, y = meet.y, z = meet.z, facing = 0, health = 880, max_health = 900,
             power = 100, max_power = 100, power_type = who == "Ragsyn" and 0 or 1, level = 27, class = who == "Ragsyn" and 3 or 1, money = 1000,
             free_slots = 20, items = {}, units = { bat }, objects = {}, party = party, errands = {}, presses = {}, auras = {}, in_combat = true,
             moving = false, move_remaining = 0, dead = false, ghost = false })
  end
  local n = 0
  for k, v in pairs(called) do if string.find(k, "^cast") or string.find(k, "^attack") or string.find(k, "^target") then n = n + v end end
  return n
end
n = tame_fight("Ragsyn", false)
expect(n > 0, "a bat on the hunter, no channel: fought", n)
n = tame_fight("Ragsyn", true)
expect(n == 0, "the hunter channelling Tame Beast with the bat on it: nothing pressed", n)
n = tame_fight("Ragdan", false, "0")
expect(n > 0, "a bat on a member that is not taming: the leader fights it", n)
n = tame_fight("Ragdan", false, "1")
expect(n == 0, "a tameable bat on the member that says taming: left alone", n)
-- 10. A member takes the leader's instance (dgh 2026-12-25 04:40: ordered
-- to the Library by a word to the leader alone, the four stood at the
-- Graveyard's door with the leader inside the Library); the leader says it.
do
  said = {}
  for k in pairs(inc) do inc[k] = nil end
  local told = {}
  wb = setmetatable({ name = "Ragsyn", log = function(s) said[#said + 1] = s end, move_to = function() return true end,
    spellbook = function() return {} end, spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end,
    spawns = function() return {} end, tell = function(_, text) told[#told + 1] = tostring(text) end }, { __index = function() return none end })
  memory = { shop = false }
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance smgy")
  on_message("ragmir", "in smlib")
  expect(memory.instance == "smgy", "another member's word: not taken", tostring(memory.instance))
  on_message("ragdan", "in nosuch")
  expect(memory.instance == "smgy", "an instance we do not know: not taken", tostring(memory.instance))
  on_message("ragdan", "in")
  expect(memory.instance == "smgy", "the word alone: not taken, no error", tostring(memory.instance))
  on_message("ragdan", "in smgy")
  expect(not has("the leader's"), "the leader on ours: nothing said")
  on_message("ragdan", "in smlib")
  expect(memory.instance == "smlib" and has("instance smlib: the leader's, ours was smgy"), "the leader on another: taken, said",
         tostring(memory.instance) .. " | " .. table.concat(said, " | "))
end
if bad > 0 then error("failed: " .. bad) end
