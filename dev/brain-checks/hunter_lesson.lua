-- A hunter of a dungeon party with no way to a pet goes and does the level
-- 10 quests (tame_lesson.lua, the caster lead's) while the leader waits on
-- its word "q": an hour and a half at most (the Horde 17s' hunter, level 19
-- with no Tame Beast, 2026-12-25).
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said = {}
local none = function() end
local function has(t) for _, s in ipairs(said) do if string.find(s, t, 1, true) then return s end end end
local function fresh(name)
  said = {}
  for k in pairs(inc) do inc[k] = nil end
  wb = setmetatable({ name = name, log = function(s) said[#said + 1] = s end, move_to = function() return true end,
    spellbook = function() return {} end, spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end,
    spawns = function() return {} end }, { __index = function() return none end })
  memory = { shop = false }
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance wc")
  memory.shop, memory.woke = false, "used"
  return include("instances").instances.wc.outside.meet
end
-- The hunter. `answer(tick)` is what the lesson says; `st` the leader's order.
local function hunter(answer, from, to, phase, mem, dead)
  local phase_at = type(phase) == "function" and phase or function() return phase end
  local meet = fresh("Bertok")
  local steps = 0
  -- Home: by default where the hunter stands (the party in its town).
  local away = type(mem) == "table" and mem.home_away
  if away then mem.home_away = nil end
  wb.home = function() return 1, meet.x + 20 + (away or 0), meet.y, meet.z end
  inc["tame_lesson"] = { needs = function() return true end, step = function(o) steps = steps + 1 return answer(o.tick) end }
  for k, v in pairs(mem or {}) do memory[k] = v end
  local ok, err = true, nil
  for tick = from, to do
    memory.now = tick / 4
    local ph = phase_at(tick)
    if ph then on_message("husdan", string.format("st %s 1 %.1f %.1f %.1f - %.1f %.1f %.1f - 0 0 0", ph, meet.x, meet.y, meet.z, meet.x, meet.y, meet.z)) end
    local k, e = pcall(decide, { tick = tick, time = tick / 4, guid = "000000000000015A", map = 1, x = meet.x + 20, y = meet.y, z = meet.z, facing = 0,
             health = 900, max_health = 900, power = 100, max_power = 100, power_type = 0, level = 19, class = 3, race = 8, money = 1000, free_slots = 20,
             items = {}, units = {}, objects = {}, quests = {},
             party = { { name = "Husdan", guid = "0000000000000156", online = true, in_view = true, health = 900, max_health = 900, power = 100,
                         max_power = 100, power_type = 1, dead = false, distance = 20, level = 19, x = meet.x, y = meet.y, z = meet.z } },
             errands = {}, presses = {}, auras = {}, in_combat = false, moving = false, move_remaining = 0, dead = dead or false, ghost = false })
    if not k then ok, err = false, e end
  end
  return steps, ok, err
end
local n, ok, err = hunter(function() return "going" end, 2, 41, "travel")
expect(ok and n == 40 and memory.lesson_out == 41 and type(memory.lesson) == "table" and has("off to the hunter's lesson"),
       "the leader outside on the way: the lesson has every tick, said once", tostring(n) .. " " .. tostring(err) .. " | " .. table.concat(said, " | "))
n, ok, err = hunter(function() return "going" end, 2, 41, "shop", { lesson = "x", lesson_out = "x" })
expect(ok and n == 40, "marks of another shape: no error, the lesson goes on", tostring(n) .. " " .. tostring(err))
n = hunter(function() return "going" end, 2, 41, "enter")
expect(n == 0, "the leader going in: no lesson", n)
n = hunter(function() return "going" end, 2, 41, "travel", nil, true)
expect(n == 0, "dead: not asked (the recovery is the party's)", n)
n = hunter(function() return "no", "no way to the giver" end, 2, 41, "travel", { lesson = { since = 1 } })
expect(has("the hunter's lesson: no, no way to the giver: back to the party"), "the lesson says no: said once, back to the party", table.concat(said, " | "))
n = hunter(function() return "going" end, 21700, 21740, "travel", { lesson = { since = 1 } })
expect(n == 0 and has("an hour and a half spent"), "an hour and a half of it: no more, said", tostring(n) .. " | " .. table.concat(said, " | "))
n = hunter(function() return "going" end, 36100, 36140, "travel", { lesson = { since = 1 } })
expect(n == 41, "an hour after that: tried again", n)
-- Under way, it goes on through a fight at the leader's spot and an order
-- gone stale; not once the leader goes in; and it does not begin on "fight".
n = hunter(function() return "going" end, 2, 61, function(t) return t <= 21 and "travel" or "fight" end)
expect(n == 60, "begun on the way, then the leader fights: the lesson has all sixty ticks", n)
n = hunter(function() return "going" end, 2, 161, function(t) return t <= 21 and "travel" or nil end)
expect(n == 160, "begun, then no order heard for half a minute: on with it", n)
n = hunter(function() return "going" end, 2, 61, function(t) return t <= 21 and "travel" or "enter" end)
expect(n == 20, "begun, then the leader goes in: no more of it", n)
n = hunter(function() return "going" end, 2, 41, "fight")
expect(n == 0, "the leader in a fight and no lesson begun: not begun", n)
-- Begun only from home (the Horde 17s' hunter set out from the Wailing
-- Caverns' door and died alone in the cave, 2026-12-25 09:59:16).
n = hunter(function() return "going" end, 2, 41, "travel", { home_away = 800 })
expect(n == 0 and not has("off to the hunter's lesson"), "800 yards from home: the lesson is not begun", n)
n = hunter(function() return "going" end, 2, 41, "travel", { home_away = 800, lesson = { since = 1 }, lesson_out = 1 })
expect(n == 40, "begun at home and now far from it: on with it", n)
-- The leader. `word(tick)` is the hunter's last "hi" word.
local function leader(word, from, to, mem)
  local meet = fresh("Husdan")
  for k, v in pairs(mem or {}) do memory[k] = v end
  local moved, ok, err = 0, true, nil
  wb.move_to = function() moved = moved + 1 return true end
  local four = {}
  local names = { "Berbel", "Berzin", "Desfay", "Bertok" }
  for i, nm in ipairs(names) do
    four[i] = { name = nm, guid = string.format("%016X", 0x157 + i), online = true, in_view = nm ~= "Bertok", health = 900, max_health = 900, power = 100,
                max_power = 100, power_type = 1, dead = false, distance = nm == "Bertok" and 2000 or 3, x = meet.x + 301, y = meet.y, z = meet.z, level = 19 }
  end
  for tick = from, to do
    memory.now = tick / 4
    for _, nm in ipairs(names) do
      on_message(string.lower(nm), string.format("hi 1 dps 0 0 0 %s 0 0 - 0 1000 - 0 - 0.0 %s", nm == "Bertok" and "0" or "1", nm == "Bertok" and word(tick) or "-"))
    end
    local k, e = pcall(decide, { tick = tick, time = tick / 4, guid = "0000000000000156", map = 1, x = meet.x + 300, y = meet.y, z = meet.z, facing = 0,
             health = 900, max_health = 900, power = 100, max_power = 100, power_type = 1, level = 19, class = 1, money = 1000, free_slots = 20, items = {},
             units = {}, objects = {}, party = four, errands = {}, presses = {}, auras = {}, in_combat = false, moving = false, move_remaining = 0,
             dead = false, ghost = false })
    if not k then ok, err = false, e end
  end
  return moved, ok, err
end
local m
m, ok, err = leader(function() return "q" end, 2, 1300)
expect(ok and m == 0 and has("bertok is at the hunter's lesson") and has("at the hunter's lesson, 5 minutes so far") and memory.phase == "travel" and
       not has("standing still"),
       "one of ours at the lesson: the leader stands and waits, said", tostring(m) .. " " .. tostring(err) .. " " .. tostring(memory.phase) .. " | " .. table.concat(said, " | "))
-- Eleven minutes of it: no ask to be placed (the Horde 17s, 2026-12-25 10:29:42).
m, ok, err = leader(function() return "q" end, 2, 2700)
expect(ok and m == 0 and has("waiting 4 minutes") and not has("PLACE US"), "eleven minutes of the wait: no ask to be placed", tostring(err) .. " | " .. table.concat(said, " | "))
m, ok, err = leader(function() return "q" end, 2, 40, { lesson_wait = "x" })
expect(ok and m == 0, "a wait of another shape: no error", tostring(err))
m = leader(function(t) return t < 400 and "q" or "-" end, 2, 600)
expect(has("the hunter's lesson is over after 1 minutes: on"), "the word gone: said, on", table.concat(said, " | "))
m = leader(function() return "q" end, 21700, 21900, { lesson_wait = { since = 1 } })
expect(m > 0 and has("still at the hunter's lesson after an hour and a half: on without waiting"), "an hour and a half: on without waiting",
       tostring(m) .. " | " .. table.concat(said, " | "))
m = leader(function() return "-" end, 2, 200)
expect(m > 0 and not has("hunter's lesson"), "nobody at a lesson: as before", tostring(m) .. " | " .. table.concat(said, " | "))
if bad > 0 then error("failed: " .. bad) end
