-- A `talk` stop (Shadowfang Keep's prisoner): the leader walks up, says hello,
-- chooses the plain option that names the door, waits while the door opens,
-- and goes on; with nobody there it says so and goes on without.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

local said, kept, hello, chosen, dialog = {}, nil, 0, {}, nil
local none = function() end
local ADAMANT = "F130000F09000001"
wb = setmetatable({
  name = "Ragdan",
  log = function(t) said[#said + 1] = t end,
  keep = function(t) kept = t return true end, kept = function() return kept end,
  spellbook = function() return {} end, spell_count = function() return 0 end,
  services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end,
  combo_points = function() return 0 end, cooldown = function() return 0 end,
  move_to = function() return true end, approach = function() return true end,
  path = function(x, y, z) return { length = 5, partial = false, points = {} } end,
  quest_hello = function(g)
    hello = hello + 1
    dialog = { npc = g, options = { { index = 0, text = "<Bribe the guard>", coded = true },
                                    { index = 1, text = "Tell me about the keep." },
                                    { index = 2, text = "Please unlock the courtyard door." } } }
    return true
  end,
  dialog = function() return dialog end,
  gossip_select = function(g, i) chosen[#chosen + 1] = i dialog = { npc = g, closed = true, options = {} } return true end,
}, { __index = function() return none end })

local function scene(with_npc, open_after, deaf, ticks)
  said, kept, hello, chosen, dialog = {}, nil, 0, {}, nil
  for k in pairs(inc) do inc[k] = nil end
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance sfk")
  memory.woke, memory.inside, memory.phase = "used", true, "ready"
  memory.run = { n = 1, at = 0, last_fight = 0, pulls = 5, down = {} }
  memory.stop, memory.since = 2, 1000
  local stop = include("instances").instances.sfk.stops[2]
  local start
  for tick = 1, ticks or 120 do
    local t = tick + 4000
    local o = { tick = t, time = t / 4, guid = "0000000000000342", map = 33, x = stop.x + 1, y = stop.y, z = stop.z, facing = 0,
                health = 900, max_health = 900, power = 0, max_power = 1000, power_type = 1, level = 26, class = 1,
                money = 10000, free_slots = 20, items = {}, units = {}, party = {}, errands = {}, presses = {}, auras = {}, objects = {},
                in_combat = false, moving = false, move_remaining = 0, dead = false, ghost = false }
    if with_npc then
      o.units[#o.units + 1] = { guid = ADAMANT, entry = 3849, name = "Deathstalker Adamant", hostile = false, dead = false, is_player = false,
                                health = 500, max_health = 500, x = stop.x, y = stop.y, z = stop.z, distance = 1, unit_flags = 0 }
    end
    start = start or (#chosen > (deaf or 0) and tick)
    o.objects[1] = { guid = "F110000000004F2F", entry = 18895, name = "Courtyard Door", type = 0, x = -242.6, y = 2159.1, z = 90.6, distance = 46,
                     ready = not (start and tick - start >= open_after) }
    local names, classes = { "Ragmir", "Ragtok", "Ragsyn", "Ragbol" }, { 5, 8, 3, 4 }
    for i, n in ipairs(names) do
      o.party[i] = { name = n, guid = string.format("%016X", 0x500 + i), unit = 100 + i, in_view = true, online = true, distance = 3,
                     x = o.x - 3, y = o.y, z = o.z, health = 800, max_health = 800, power = 800, max_power = 800,
                     power_type = classes[i] == 4 and 3 or 0, level = 26, dead = false }
      memory.now = o.time
      on_message(n, string.format("hi 33 %s 0 0 0 1 0 0 - 0", n == "Ragmir" and "healer" or "dps"))
    end
    decide(o)
    if memory.stop ~= 2 then return tick end
  end
end

local done = scene(true, 20)
expect(hello >= 1 and #chosen == 1 and chosen[1] == 2, "hello, then the plain option that names the door (2), once",
       hello .. " hello, chosen " .. table.concat(chosen, ","))
local line
for _, t in ipairs(said) do if string.find(t, "said to Deathstalker Adamant", 1, true) then line = t end end
expect(line ~= nil, "what was said is logged", table.concat(said, " | "))
local fin
for _, t in ipairs(said) do if string.find(t, "done: free Deathstalker Adamant", 1, true) then fin = t end end
expect(done and fin, "the door open, the stop is done and the run goes on", tostring(done) .. " | " .. table.concat(said, " | "))

done = scene(false, 20)
local why
for _, t in ipairs(said) do if string.find(t, "cannot do free Deathstalker Adamant: nobody there", 1, true) then why = t end end
expect(done and why and #chosen == 0, "nobody there: said, nothing chosen, and on without", tostring(done) .. " | " .. table.concat(said, " | "))

-- The word did not reach him and he sits where he sat: asked once more, not for ever.
-- (Degdan's five, 2026-12-27 12:55:00 to 12:56:31: Ashcrombe never left his cell.)
done = scene(true, 20, 1, 400)
expect(done and #chosen == 2 and table.concat(said, "|"):find("has not stirred: asked once more", 1, true) and table.concat(said, "|"):find("done: free", 1, true),
       "no answer in thirty seconds and he has not stirred: asked once more, and he opens", tostring(done) .. " chosen " .. #chosen)
done = scene(true, 20, 9, 700)
expect(done and #chosen == 2 and table.concat(said, "|"):find("giving up free", 1, true), "deaf for good: asked twice, then on without", tostring(done) .. " chosen " .. #chosen)

-- He sits in a cell: its own lever first, then the word. (Degdan's five, Shadowfang
-- Keep, 2026-12-27 09:19:29: another's cell taken for a door on the way, and
-- Ashcrombe passed over.)
local function celled(race, opt)
  said, kept, hello, chosen, dialog = {}, nil, 0, {}, nil
  for k in pairs(inc) do inc[k] = nil end
  memory = {}
  local used, gone = {}, {}
  wb.use_object = function(g) used[#used + 1] = g return true end
  wb.raw_move_to = function(x, y) gone[#gone + 1] = string.format("%.0f %.0f", x, y) return true end
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance sfk")
  memory.woke, memory.inside, memory.phase = "used", true, "ready"
  memory.run = { n = 1, at = 0, last_fight = 0, pulls = 5, down = {} }
  memory.stop, memory.since = 2, 1000
  local who = race == 1 and { 3850, 18936, 18901, -240.9, 2122.5 } or { 3849, 18934, 18900, -243.7, 2113.7 }
  local pulled
  for tick = 1, opt.ticks or 60 do
    local t = tick + 4000
    pulled = pulled or (#used > 0 and tick)
    local o = { tick = t, time = t / 4, guid = "0000000000000342", map = 33, x = -252, y = 2125, z = 81.2, facing = opt.facing or 0, race = race,
                health = 900, max_health = 900, power = 0, max_power = 1000, power_type = 1, level = 26, class = 1,
                money = 10000, free_slots = 20, items = {}, units = {}, party = {}, errands = {}, presses = {}, auras = {}, objects = {},
                in_combat = false, moving = opt.moving or false, move_remaining = 0, dead = false, ghost = false }
    o.units[1] = { guid = ADAMANT, entry = who[1], name = "the prisoner", hostile = false, dead = false, is_player = false,
                   health = 500, max_health = 500, x = who[4], y = who[5], z = 81.3, distance = 4, unit_flags = 0 }
    o.objects[1] = { guid = "D0", entry = 18895, name = "Courtyard Door", type = 0, x = -242.6, y = 2159.1, z = 90.6, distance = 46, ready = true }
    o.objects[2] = { guid = "D1", entry = who[2], name = "Cell Door", type = 0, x = -248, y = 2125, z = 81, distance = 4,
                     ready = not (pulled and not opt.stuck and tick > pulled + 2) }
    o.objects[3] = { guid = "L1", entry = who[3], name = "Lever", type = 1, x = -249, y = 2123, z = 82.8, distance = opt.far and #gone == 0 and 9 or 3, ready = true }
    o.objects[4] = { guid = "D2", entry = 18935, name = "Cell Door", type = 0, x = -248, y = 2126, z = 81, distance = 4, ready = true }
    o.objects[5] = { guid = "L2", entry = 101811, name = "Lever", type = 1, x = -246, y = 2132, z = 82.8, distance = 2, ready = true }
    for i, n in ipairs({ "Ragmir", "Ragtok", "Ragsyn", "Ragbol" }) do
      o.party[i] = { name = n, guid = string.format("%016X", 0x500 + i), unit = 100 + i, in_view = true, online = true, distance = 3,
                     x = o.x - 3, y = o.y, z = o.z, health = 800, max_health = 800, power = 800, max_power = 800, power_type = 0, level = 26, dead = false }
      memory.now = o.time
      on_message(n, string.format("hi 33 %s 0 0 0 1 0 0 - 0", n == "Ragmir" and "healer" or "dps"))
    end
    decide(o)
    if #chosen > 0 or memory.stop ~= 2 then break end
  end
  return used, gone, table.concat(used, ",") .. " | " .. table.concat(gone, ",") .. " | " .. table.concat(said, " | ")
end
for _, race in ipairs({ 1, 2 }) do
  local used, _, all = celled(race, {})
  expect(#used == 1 and used[1] == "L1" and #chosen == 1, "race " .. race .. ": the lever of his own cell, then the word", all)
end
local used, gone, all = celled(1, { far = true })
expect(gone[1] == "-249 2123" and used[1] == "L1" and #chosen == 1, "nine yards from it: to the lever first", all)
used, gone, all = celled(1, { moving = true, facing = 0, ticks = 6 })
expect(memory.stop == 2 and not all:find("shut door", 1, true), "another's cell door ahead is no door on our way", all)
used, gone, all = celled(1, { stuck = true, ticks = 90 })
expect(#used == 3 and all:find("does not open it", 1, true) and #chosen == 1, "a lever that opens nothing: three times, said, and the word all the same", all)
wb.raw_move_to = function() return true end

-- A `talk` stop with `follow` (the Disciple of Naralex's walk, Wailing
-- Caverns): after the word the leader goes with him wherever he walks, what
-- comes for him is the party's fight, and the stop is done when `till`
-- (Mutanus the Devourer) stands alive in view; out of sight a minute, it is
-- given up, said.
local DISCIPLE, approached, attacked = "F130000E5E000001", 0, 0
wb.raw_approach = function(g) if g == DISCIPLE then approached = approached + 1 end return true end
wb.attack = function() attacked = attacked + 1 return true end
local function walk(opt)
  said, kept, hello, chosen, dialog, approached, attacked = {}, nil, 0, {}, nil, 0, 0
  for k in pairs(inc) do inc[k] = nil end
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance wcd")
  memory.woke, memory.inside, memory.phase = "used", true, "ready"
  memory.run = { n = 1, at = 0, last_fight = 0, pulls = 5, down = {} }
  memory.stop, memory.since = 1, 1000
  local stop = include("instances").instances.wcd.stops[1]
  local start, fought
  for tick = 1, opt.ticks or 200 do
    local t = tick + 4000
    start = start or (#chosen > 0 and tick)
    local off = start and (tick - start) * 0.5 or 0   -- he walks half a yard a tick; we are carried along 12 yards behind
    local goal = include("instances").instances.wcd.stops[2]
    local there = opt.there and start and tick - start >= opt.there
    local o = { tick = t, time = t / 4, guid = "0000000000000342", map = 43, x = there and goal.x + 2 or stop.x + 1 + math.max(0, off - 12),
                y = there and goal.y or stop.y, z = there and goal.z or stop.z, facing = 0,
                health = 900, max_health = 900, power = 0, max_power = 1000, power_type = 1, level = 22, class = 1,
                money = 10000, free_slots = 20, items = {}, units = {}, party = {}, errands = {}, presses = {}, auras = {}, objects = {},
                in_combat = false, moving = false, move_remaining = 0, dead = false, ghost = false }
    if not (opt.gone and start and tick - start >= opt.gone) then
      o.units[#o.units + 1] = { guid = DISCIPLE, entry = 3678, name = "Disciple of Naralex", hostile = false, dead = false, is_player = false,
                                health = 500, max_health = 500, x = stop.x + off, y = stop.y, z = stop.z, distance = math.max(1, math.min(off, 12)),
                                unit_flags = 0 }
    end
    if opt.beast and start and tick - start >= opt.beast then
      o.units[#o.units + 1] = { guid = "F130000E6A000002", entry = 3636, name = "Deviate Ravager", hostile = true, dead = false, is_player = false,
                                health = 700, max_health = 700, level = 19, x = stop.x + off + 3, y = stop.y, z = stop.z, distance = 14, unit_flags = 0,
                                target = DISCIPLE, in_combat = true, attackable = true }
    end
    if opt.mutanus and start and tick - start >= opt.mutanus then
      o.units[#o.units + 1] = { guid = "F130000E46000003", entry = 3654, name = "Mutanus the Devourer", hostile = true, dead = false, is_player = false,
                                health = 5000, max_health = 5000, level = 22, x = stop.x + off + 30, y = stop.y, z = stop.z, distance = 40, unit_flags = 0 }
    end
    local names, classes = { "Ragmir", "Ragtok", "Ragsyn", "Ragbol" }, { 5, 8, 3, 4 }
    for i, n in ipairs(names) do
      o.party[i] = { name = n, guid = string.format("%016X", 0x500 + i), unit = 100 + i, in_view = true, online = true, distance = 3,
                     x = o.x - 3, y = o.y, z = o.z, health = 800, max_health = 800, power = 800, max_power = 800,
                     power_type = classes[i] == 4 and 3 or 0, level = 22, dead = false }
      memory.now = o.time
      on_message(n, string.format("hi 43 %s 0 0 0 1 0 0 - 0", n == "Ragmir" and "healer" or "dps"))
    end
    decide(o)
    if memory.fighting then fought = true end
    if memory.stop ~= 1 then return tick, fought end
  end
  return nil, fought
end
local function line_of(text) for _, t in ipairs(said) do if string.find(t, text, 1, true) then return t end end end
local at, fought = walk({ mutanus = 120 })
expect(#chosen == 1 and line_of("said to Disciple of Naralex") and approached >= 10, "the word, then with him as he walks", #chosen .. " chosen, approached " .. approached)
expect(at and line_of("done: the Disciple of Naralex's walk; Mutanus the Devourer is here"), "Mutanus in view: the walk is done, on to him",
       tostring(at) .. " | " .. table.concat(said, " | "))
expect(memory.stop == 2 and include("instances").instances.wcd.stops[2].boss == 3654, "the next stop is Mutanus", tostring(memory.stop))
at, fought = walk({ beast = 30, ticks = 80 })
expect(fought or attacked > 0, "a beast on him, none of us its target: our fight", tostring(fought) .. " " .. attacked .. " | " .. table.concat(said, " | "))
-- Out of sight: on to where he walks to (Mutanus's place), not given up on the way.
do
  local went = {}
  local old = wb.move_to
  wb.move_to = function(x, y, z) went[#went + 1] = { x = x, y = y } return true end
  at = walk({ gone = 20, ticks = 400 })
  local goal = include("instances").instances.wcd.stops[2]
  local to_goal = 0
  for _, m in ipairs(went) do if math.abs(m.x - goal.x) < 1 and math.abs(m.y - goal.y) < 1 then to_goal = to_goal + 1 end end
  expect(not at and type(memory.going) == "number" and math.abs(memory.going - goal.x) < 1 and line_of("out of sight; on to where they walk to") and not line_of("out of sight a minute"),
         "out of sight: on to where he walks to, not given up", tostring(at) .. " " .. tostring(memory.going) .. " | " .. table.concat(said, " | "))
  -- There a minute without him: given up, said.
  at = walk({ gone = 20, there = 60, ticks = 400 })
  expect(at and line_of("out of sight a minute"), "a minute at that place without him: given up, said", tostring(at) .. " | " .. table.concat(said, " | "))
  -- There, and Mutanus in view: the walk is done.
  at = walk({ gone = 20, there = 60, mutanus = 70, ticks = 200 })
  expect(at and line_of("done: the Disciple of Naralex's walk"), "at that place with Mutanus in view: done", tostring(at))
  wb.move_to = old
end
-- A rest set from a fight on the walk is dropped: no going back while we walk with him.
do
  at = walk({ ticks = 60 })
  memory.settle = { at = { x = 0, y = 0, z = 0 }, since = 4060 }
  local stop = include("instances").instances.wcd.stops[1]
  decide({ tick = 4061, time = 4061 / 4, guid = "0000000000000342", map = 43, x = stop.x, y = stop.y, z = stop.z, facing = 0, health = 900, max_health = 900, power = 0,
           max_power = 1000, power_type = 1, level = 22, class = 1, money = 1, free_slots = 20, items = {}, units = {}, party = {}, errands = {},
           presses = {}, auras = {}, objects = {}, in_combat = false, moving = false, move_remaining = 0, dead = false, ghost = false })
  expect(memory.settle == nil, "a rest set on the walk: dropped", tostring(memory.settle))
end
memory.chore = "x"
expect(pcall(decide, { tick = 9000, time = 2250, guid = "0000000000000342", map = 43, x = 0, y = 0, z = 0, facing = 0, health = 900, max_health = 900, power = 0,
                       max_power = 1000, power_type = 1, level = 22, class = 1, money = 1, free_slots = 20, items = {}, units = {}, party = {}, errands = {},
                       presses = {}, auras = {}, objects = {}, in_combat = false, moving = false, move_remaining = 0, dead = false, ghost = false }),
       "a chore of another shape in memory: no error")

-- The client still holds his words of a run before (the same guid in a fresh copy):
-- nothing is chosen before he has answered our own hello. (Degdan's five, 2026-12-27
-- 12:55:00 and 16:36:13: chosen from the menu of 10:16, and he never stirred.)
do
  local hello_was, select_was, ERR, tick_now, vain = wb.quest_hello, wb.gossip_select, nil, 0, 0
  local answered
  wb.quest_hello = function(g) hello = hello + 1 ERR = { id = 70 + hello, kind = "quest_hello", stage = "sent", guid = g, age = 0 } return true, ERR.id end
  wb.gossip_select = function(g, i) if not answered then vain = vain + 1 end chosen[#chosen + 1] = i return true end
  said, kept, hello, chosen = {}, nil, 0, {}
  dialog = { npc = ADAMANT, options = { { index = 0, text = "Please unlock the courtyard door." } } }
  for k in pairs(inc) do inc[k] = nil end
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance sfk")
  memory.woke, memory.inside, memory.phase = "used", true, "ready"
  memory.run = { n = 1, at = 0, last_fight = 0, pulls = 5, down = {} }
  memory.stop, memory.since = 2, 1000
  local stop, since = include("instances").instances.sfk.stops[2], nil
  for tick = 1, 60 do
    local t = tick + 4000
    if ERR and not since then since = tick end
    if since and tick - since >= 20 and not answered then
      answered, ERR.stage = true, "done"
      dialog = { npc = ADAMANT, options = { { index = 3, text = "Please unlock the courtyard door." } } }
    end
    memory.now = t / 4
    decide({ tick = t, time = t / 4, guid = "0000000000000342", map = 33, x = stop.x + 1, y = stop.y, z = stop.z, facing = 0, health = 900, max_health = 900,
             power = 0, max_power = 1000, power_type = 1, level = 26, class = 1, money = 10000, free_slots = 20, items = {}, party = {}, errands = { ERR }, presses = {}, auras = {},
             units = { { guid = ADAMANT, entry = 3849, name = "Deathstalker Adamant", hostile = false, dead = false, is_player = false, health = 500, max_health = 500,
                         x = stop.x, y = stop.y, z = stop.z, distance = 1, unit_flags = 0 } },
             objects = { { guid = "F110000000004F2F", entry = 18895, name = "Courtyard Door", type = 0, x = -242.6, y = 2159.1, z = 90.6, distance = 46, ready = true } },
             in_combat = false, moving = false, move_remaining = 0, dead = false, ghost = false })
  end
  expect(vain == 0 and hello == 1 and chosen[1] == 3, "the words of a run before are not chosen from: hello first, then what is answered", vain .. " in vain, hello " .. hello .. ", chosen " .. tostring(chosen[1]))
  wb.quest_hello, wb.gossip_select = hello_was, select_was
end
if bad > 0 then error("failed: " .. bad) end
