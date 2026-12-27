-- Out of Moonglade by the ride: a druid whose way leads nowhere from there says a word to Silva
-- Fil'naveth (Alliance) or Bunthen Plainswind (Horde) and is flown home; the hearthstone only
-- when that fails. (31 of 33 druids' casts ended at the stone, 26 Dec.)
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local MOON, STONE = 18960, 8690
local DENDRITE = { map = 1, x = 8020, y = -2679, z = 493 }
local o, said, casts, used, cool, book, planning, hot, version
local function start()
  inc, memory = {}, { stats = { idle = 0, stuck = 0 } }
  said, casts, used, cool, planning, hot = {}, {}, {}, {}, false, false
  version = (version or 1) + 1
  book = { { id = MOON, name = "Teleport: Moonglade" }, { id = 5176, name = "Wrath" } }
  o = { guid = "0x0000000000000a01", tick = 1000, time = 250, map = 1, x = -4920, y = -1095, z = 0, race = 6, class = 11, level = 31, health = 100, max_health = 100,
        units = {}, objects = {}, party = {}, items = { { entry = 6948, guid = "0x1", count = 1 } }, errands = {}, presses = {}, auras = {}, quests = {}, free_slots = 5 }
  wb = setmetatable({ name = "Dunmir", log = function(t) said[#said + 1] = t end, kept = function() return {} end,
    spell_count = function() return version end, spellbook = function() return book end,
    spell = function(id) return { cast_time = id == MOON and 10 or 0, effects = {}, range = 0 } end,
    cooldown = function(id) return cool[id] or 0 end, home = function() return 1, -5438, -2445 end,
    stop = function() o.moving = false end,
    cast = function(id) assert(type(id) == "number" and not o.moving and not o.in_combat, "refused") casts[#casts + 1] = id o.casting_spell = id return true end,
    use_item = function(g) used[#used + 1] = g return true end,
    ground_levels = function() return {} end,
    path_from = function() if planning then return nil, "planning" end return { points = { { 8020, -2679, 493 } } } end,
  }, { __index = function() return function() end end })
  local travel = include("travel")
  travel.hottest = function() if hot then return 8000, -2679, 55 end end
  include("life")
  return travel.jumps()
end

local AWAY = { map = 1, x = 3000, y = -1000, z = 0 }
local E, target, hello, picked, dialog, form, aloft, opts
-- In Moonglade, just set down; its people, and a server that answers.
local function landed(o_)
  opts = o_ or {}
  local jump = start()
  local travel = include("travel")
  o.race = opts.race or 6 o.class = opts.class or 11
  target, hello, picked, dialog, form, aloft = nil, 0, nil, nil, opts.form, false
  E = o.race == 4 and { 11800, 7795.4, -2400.3, "I'd like to fly to Rut'theran Village.", 8640, 841 } or { 11798, 7785.5, -2403.5, "I'd like to fly to Thunder Bluff.", -1196, 26 }
  wb.path = function(x, y, z) if x == AWAY.x then return nil, "no path" end return { length = 400, points = { { x, y, z } } } end
  wb.move_to = function(x, y) if x == AWAY.x or opts.wall then return false, "no path" end target = { x, y } return true, 1 end
  wb.quest_hello = function(g) assert(not form, "asked in an animal's form") hello = hello + 1
    if not opts.dumb then dialog = { npc = g, options = { { index = 0, text = opts.other or "Do you know where I may find the Half Pendant?" }, { index = 1, text = opts.other or E[4] } } } end end
  wb.dialog = function() return dialog end
  wb.gossip_select = function(_, i) picked = i if not opts.grounded then aloft = true end end
  wb.cancel_aura = function() form = nil end
  wb.flying = function() return aloft end
  o.x, o.y, o.z = -4920, -1095, 0
  travel.to(o, DENDRITE) o.tick = 1040 travel.to(o, DENDRITE) o.casting_spell = nil
  o.tick, o.x, o.y, o.z = 1043, 7992, -2680, 512
  travel.to(o, DENDRITE)
  return travel, jump
end
-- One tick of the world, then ours: as a policy does it, homing first.
local function step(travel, goal)
  o.tick = o.tick + 1
  if aloft then
    if o.tick % 40 == 0 then o.x, o.y, aloft = E[5], E[6], false end
  elseif target then
    local d = math.sqrt((target[1] - o.x) ^ 2 + (target[2] - o.y) ^ 2)
    if d <= 2 then target, o.moving = nil, false else o.moving = true o.x, o.y = o.x + (target[1] - o.x) / d * math.min(d, 2), o.y + (target[2] - o.y) / d * math.min(d, 2) end
  end
  o.auras = form and { { spell = form } } or {}
  local d = math.sqrt((E[2] - o.x) ^ 2 + (E[3] - o.y) ^ 2)
  o.units = d < 80 and not opts.nobody and { { guid = "0xb", entry = E[1], x = E[2], y = E[3], z = 489.5, distance = d, health = 1, max_health = 1 } } or {}
  if travel.flying(o) then return "aloft" end
  if goal then return travel.to(o, goal) end
  return travel.homing(o)
end
local function go(travel, n, stop) for _ = 1, n do travel.to(o, AWAY) step(travel) if stop() then return true end end end
for _, race in ipairs({ 4, 6 }) do
  local travel, jump = landed({ race = race, form = 768 })
  local who = race == 4 and "a Night Elf" or "a Tauren"
  local came = go(travel, 1200, function() return not jump.busy() and picked and not aloft end)
  expect(came and picked == 1 and o.x == E[5] and #used == 0, who .. " with no way on: the ride home, the stone kept", tostring(picked) .. " at " .. o.x .. " " .. o.y .. " used " .. #used .. " | " .. table.concat(said, " | "))
  expect(hello == 1 and memory.jump.ride == nil and said[#said]:find("there, at", 1, true), who .. ": asked once, out of its form, and said", hello .. " " .. said[#said])
end
for _, case in ipairs({ { "nobody there", { nobody = true } }, { "no way to them", { wall = true } }, { "no answer", { dumb = true } }, { "another word only", { other = "Hello" } },
                        { "never off the ground", { grounded = true } } }) do
  local travel = landed(case[2])
  go(travel, 1200, function() return #used > 0 end)
  expect(#used == 1 and memory.jump.ride == nil, case[1] .. ": the hearthstone after all", #used .. " | " .. table.concat(said, " | "))
end
do
  local travel, jump = landed()
  travel.to(o, AWAY)
  for _ = 1, 20 do if jump.busy() then break end step(travel, AWAY) end
  expect(jump.busy() and travel.homing(o), "on the way to them the tick is held")
  o.in_combat = true
  expect(not travel.homing(o), "struck on the way: free to fight")
  o.in_combat = false o.party = { { guid = "0x9", name = "Dunzin" } } o.tick = o.tick + 1
  expect(not travel.homing(o) and not jump.busy(), "in a party: no ride")
end
do                                              -- memory of other shapes, as a reload may leave it
  local travel, jump = landed()
  for _, r in ipairs({ 5, "x", { spell = 1 }, { spell = 18960, said = "x", at = {}, n = {} } }) do
    memory.jump.ride = r o.tick = o.tick + 1
    local ok, err = pcall(travel.homing, o)
    expect(ok, "a ride of another shape: no error", err)
  end
  memory.jump.ride = nil memory.jump.landed = { map = 1, x = 7992, y = -2680, to = "8020 -2679" }
  expect(jump.back(o, AWAY) == true and #used == 1, "landed before this was loaded: the hearthstone as before", #used)
end
do                                              -- the ride fails and the stone still cools: home when it is ready
  local travel = landed({ nobody = true })
  cool[STONE] = 900
  go(travel, 1200, function() return memory.jump.no_ride end)
  expect(memory.jump.no_ride and #used == 0, "no ride, and the stone not ready", #used)
  for _ = 1, 40 do travel.to(o, AWAY) step(travel) end
  cool[STONE] = 0
  go(travel, 200, function() return #used > 0 end)
  expect(#used == 1, "ready again: home by it", #used .. " | " .. table.concat(said, " | "))
end
if bad > 0 then error(bad .. " wrong") end
