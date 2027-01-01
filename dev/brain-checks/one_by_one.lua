-- Those that come one by one for ever (Ragdan's five, Maraudon, 29 December 2026: a Spewed Larva
-- about every forty seconds, 05:33 to 08:20 and on; a fall back and a rest after each, and no yard
-- gained). The whole leader, through two fights and the pull after them; then the module and the press.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, kept, none = {}, {}, function() end
local ME = "0000000000000300"
local function fresh()
  said, kept = {}, {}
  for k in pairs(inc) do inc[k] = nil end
  wb = setmetatable({ name = "Joel", log = function(t) said[#said + 1] = t end,
    move_to = function() return true end, approach = function() return true end,
    combo_points = function() return 0 end, cooldown = function() return 0 end, mounted = function() return false end,
    uses = function() return {} end, count = function() return 0 end, spell = function() return nil end,
    keep = function(t) kept = t return true end, kept = function() return kept end,
    skills = function() return {} end, spellbook = function() return {} end, spell_count = function() return 0 end,
    services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end },
    { __index = function() return none end })
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  memory.woke, memory.inside, memory.phase = "used", true, "walk"
  memory.run = { n = 1, at = 0, last_fight = 0, pulls = 81, down = {}, fell = {} }
  memory.stop = 9
end
local function said_has(text) for _, t in ipairs(said) do if string.find(t, text, 1, true) then return t end end end
local X, Y, Z = 1340, -400, -92
local function unit(guid, entry, name, x, y, on_us)
  return { guid = guid, entry = entry, name = name, hostile = true, dead = false, is_player = false, x = x, y = y, z = Z,
           distance = math.sqrt((x - X) ^ 2 + (y - Y) ^ 2), health = 3000, max_health = 3000, level = 53, power_type = 1, max_power = 0,
           unit_flags = on_us and 0x80000 or 0, npc_flags = 0, target = on_us and ME or "0000000000000000", in_combat = on_us or false,
           moving = false, speed = 0, facing = 0 }
end
local tick = 1000
local function play(ticks, larva, others)
  for _ = 1, ticks do
    tick = tick + 1
    local o = { tick = tick, time = tick / 4, guid = ME, map = 230, x = X, y = Y, z = Z, facing = 0, health = 900, max_health = 900,
                power = 0, max_power = 100, power_type = 1, level = 56, class = 1, money = 10000, free_slots = 20, items = {}, units = {},
                party = {}, errands = {}, presses = {}, auras = {}, objects = {}, in_combat = larva and larva.in_combat or false,
                moving = false, move_remaining = 0, dead = false, ghost = false }
    for i, c in ipairs({ 5, 8, 4, 9 }) do
      o.party[i] = { name = ({ "Arlen", "Mira", "Rook", "Nixwick" })[i], guid = string.format("%016X", 0x300 + i), unit = i, in_view = true, online = true,
                     distance = 3, x = X + 2, y = Y, z = Z, health = 900, max_health = 900, power = 900, max_power = 900,
                     power_type = c == 4 and 3 or 0, level = 56, dead = false }
      o.units[i] = { guid = o.party[i].guid, name = o.party[i].name, class = c, is_player = true, hostile = false, dead = false,
                     x = X + 2, y = Y, z = Z, distance = 3, health = 900, max_health = 900 }
    end
    if larva then o.units[#o.units + 1] = larva end
    for _, u in ipairs(others) do o.units[#o.units + 1] = u end
    decide(o)
    if memory.plan and not memory.fighting then return end   -- the pull is chosen
  end
end
-- Three who stand 44 yards off on the other side, so that there is "more about".
local far = {}
for i = 1, 3 do far[i] = unit("F13000000000900" .. i, 9001, "Poison Sprite", X + 44, Y + i, false) end
local function fight(guid, entry, x)
  play(8, unit(guid, entry, "Larva", x or X - 4, Y, true), far)
  play(1, nil, far)
  for _ = 1, 40 do if not memory.fighting then break end play(1, nil, far) end
end
fresh()
fight("F1300034DD000501", 13533)
expect(not memory.fighting and memory.settle ~= nil, "after the first, alone: back and rest as ever", tostring(memory.fighting) .. " " .. table.concat(said, " | "))
memory.settle = nil
fight("F1300034DD000502", 13533)
expect(not memory.fighting and memory.settle == nil and said_has("come one by one"), "the second of its kind there, alone: no falling back", tostring(memory.settle) .. " " .. table.concat(said, " | "))
memory.spots, memory.late_spots = { [include("field").spot(230, { x = X - 28, y = Y })] = 3 }, { [include("field").spot(230, { x = X - 28, y = Y })] = true }
local third = unit("F1300034DD000503", 13533, "Larva", X - 28, Y, false)
play(60, third, {})
expect(memory.plan == "hold" and type(memory.anchor) == "table" and memory.anchor.x == X - 28 and not said_has("big pull"), "the third is met where it stands",
       tostring(memory.plan) .. " " .. tostring(memory.anchor and memory.anchor.x) .. " " .. table.concat(said, " | "))
fresh()
fight("F1300034DD000501", 13533)
memory.settle = nil
fight("F1300034DD000601", 13534)
expect(memory.settle ~= nil and not said_has("come one by one"), "another kind after it: as ever", table.concat(said, " | "))

local ok, O = pcall(include, "one_by_one")
if ok then
  local function two(a, b, most)
    memory = { run = {} }
    O.began(a, 1) O.over(1)
    O.began(b, 1) return O.over(most or 1)
  end
  local a = { entry = 5, name = "a", x = 100, y = 100 }
  expect(two(a, { entry = 5, x = 110, y = 90 }), "the same kind beside the first")
  expect(not two(a, { entry = 5, x = 160, y = 100 }), "the same kind sixty yards on: a hall with one here and one there")
  expect(not two(a, a, 2), "two at once: a pack")
  local spare = function() return 5 end
  two(a, a)
  expect(O.ground({}, { a }, {}, 0, spare) and not O.ground({}, { a }, {}, 1, spare) and not O.ground({}, { a, a }, {}, 0, spare) and
         not O.ground({}, { a }, {}, 0, function() return -3 end), "met there only alone, and outside everybody's notice")
  memory = { run = { one_by_one = "x" } }
  expect(pcall(O.began, a, 1) and pcall(O.over, 1), "a memory of another shape: no error")
  memory = {}
  expect(pcall(O.began, a, 1) and O.over(1) == false and O.is(a) == false, "no run: no error")
end

-- The press. One that is gone after it; one that stands as before, a few times and on.
local L = assert(loadfile(BRAINS .. "/dungeon/lever.lua"))()
local stop
for _, s in ipairs(include("instances").instances.mara.stops) do if s.stills then stop = s end end
expect(stop and stop.click == 178559, "Maraudon has the spewer", stop)
for _, gone in ipairs(stop and { true, false } or {}) do
  local pressed, done = 0, nil
  memory = {}
  wb = { stop = none, approach = none, use_object = function() pressed = pressed + 1 end }
  for t = 1, 1000 do
    local objects = (gone and pressed > 0) and {} or { { entry = 178559, guid = "s", ready = true, distance = 2, type = 10, flags = 0 } }
    if not L.pull({ tick = t, objects = objects, units = {}, in_combat = false, moving = false }, stop,
                  { say = none, unready = function() return false end, consume = function() return false end, may_use = function() return true end }) then done = t break end
  end
  expect(done and (gone and pressed == 1 or not gone and pressed == 5), gone and "gone after the press: on at once" or "still there: struck a few times, and on", tostring(done) .. " " .. pressed)
end
wb = setmetatable({ lock = function() return { id = 99, ways = { { lock_type = 14, skill = 0 } } } end }, { __index = function() return none end })
memory = {}
expect(include("camp").may_use({ items = {} }, { entry = 178559, type = 10, flags = 0 }), "a lock struck open is ours to strike")
if bad > 0 then error("failed: " .. bad) end
