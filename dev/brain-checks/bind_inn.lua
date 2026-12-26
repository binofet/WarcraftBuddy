-- Before a run in an instance left by the hearthstone, the five bind at the
-- inn its row names (Thrall, 2026-12-25: a five hearthed out of the Wailing
-- Caverns to the Sepulcher, Ratchet and Tarren Mill).
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, moves, bound, home = {}, {}, {}, nil
local none = function() end
local function has(t) for _, s in ipairs(said) do if string.find(s, t, 1, true) then return s end end end
local INN = { x = -407.1, y = -2645.2, z = 96.3 }
local function scene(opt)
  opt = opt or {}
  said, moves, bound = {}, {}, {}
  home = opt.home
  for k in pairs(inc) do inc[k] = nil end
  local t = { name = "Baxhil", log = function(s) said[#said + 1] = s end,
    move_to = function(x, y, z) moves[#moves + 1] = { x = x, y = y } return true end, approach = function() return true end,
    spellbook = function() return {} end, spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end,
    spawns = function() return {} end }
  if not opt.no_api then
    t.home = function() if home then return home.map, home.x, home.y, 0, 0 end end
    t.bind = function(g) bound[#bound + 1] = g if opt.takes then home = { map = 1, x = INN.x, y = INN.y } end return true end
  end
  wb = setmetatable(t, { __index = function() return none end })
  memory = { shop = false }
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance wc")
  memory.shop, memory.woke = false, "used"
  if opt.memory then for k, v in pairs(opt.memory) do memory[k] = v end end
  local at = opt.at or include("instances").instances.wc.outside.meet
  local four = {}
  for i, n in ipairs({ "Baxbel", "Bonzin", "Dorfay", "Durtok" }) do
    four[i] = { name = n, guid = string.format("%016X", 0x157 + i), online = true, in_view = true, health = 900, max_health = 900, power = 100,
                max_power = 100, power_type = 1, dead = false, distance = 3, x = at.x + 1, y = at.y, z = at.z, level = 21 }
  end
  local entered
  for tick = 1, opt.ticks or 60 do
    memory.now = tick / 4
    for _, n in ipairs({ "baxbel", "bonzin", "dorfay", "durtok" }) do
      on_message(n, string.format("hi 1 dps 0 0 0 1 0 0 - 0 1000 - 0 - 0.0 %s", (opt.peer == n and tick < (opt.peer_until or 1e9)) and "i" or "-"))
    end
    decide({ tick = tick, time = tick / 4, guid = "0000000000000156", map = 1, x = at.x, y = at.y, z = at.z, facing = 0, health = 900,
             max_health = 900, power = 100, max_power = 100, power_type = 1, level = 21, class = 1, race = 6, money = 1000, free_slots = 20, items = {},
             units = opt.keeper and { { guid = "f130000f5e000001", name = "Innkeeper Boorand Plainswind", npc_flags = 65536, distance = opt.keeper, dead = false, health = 100, max_health = 100, hostile = false, unit_flags = 0, x = INN.x, y = INN.y, z = INN.z, level = 30 } } or {},
             objects = {}, party = four, errands = {}, presses = {}, auras = {}, in_combat = false, moving = false, move_remaining = 0, dead = false,
             ghost = false })
    if memory.phase == "enter" and not entered then entered = tick end
  end
  return entered
end
local SEP = { map = 0, x = 509, y = 1634 }
-- 1. Home across the sea, at the door: to the inn first, not in.
local e = scene({ home = SEP })
local to = moves[#moves]
expect(e == nil and to and math.abs(to.x - INN.x) < 2 and has("to the inn first") and has("baxhil to bind"), "home elsewhere: the leader walks to the inn before the run, said",
       tostring(e) .. " | " .. table.concat(said, " | "))
-- 2. At the inn, the innkeeper three yards off: bound, home read again, said; then on.
e = scene({ home = SEP, at = INN, keeper = 3, takes = true, ticks = 200 })
expect(#bound == 1 and has("home is now the inn") and has("all bound at the inn: on to the door"), "at the inn: bound once, home there, then on to the door",
       #bound .. " | " .. table.concat(said, " | "))
-- 3. A binding that does not take: said, not asked again, on after it.
e = scene({ home = SEP, at = INN, keeper = 3, ticks = 300 })
expect(#bound == 1 and has("could not make the inn home"), "a binding that does not take: once, said, no second try", #bound .. " | " .. table.concat(said, " | "))
-- 4. Home already at the inn, nobody says "i": straight in.
e = scene({ home = { map = 1, x = INN.x + 5, y = INN.y } })
expect(e ~= nil and not has("to the inn"), "home at the inn already: no trip", tostring(e) .. " | " .. table.concat(said, " | "))
-- 5. A member says "i": the trip is made for them; two minutes at the inn at most.
e = scene({ home = { map = 1, x = INN.x, y = INN.y }, peer = "durtok" })
expect(e == nil and has("durtok to bind"), "a member not bound there: the trip for them", tostring(e) .. " | " .. table.concat(said, " | "))
e = scene({ home = { map = 1, x = INN.x, y = INN.y }, peer = "durtok", at = INN, ticks = 700 })
expect(has("two minutes at the inn, still unbound: durtok"), "a member who never binds: two minutes, said, on", table.concat(said, " | "))
-- 5b. At the inn with no innkeeper in view (the Alliance five at Ratchet,
-- 2026-12-25 04:52: two minutes there, no bind begun, nothing said of why):
-- said once, with what is in view.
e = scene({ home = SEP, at = INN, ticks = 700 })
do
  local n = 0
  for _, t in ipairs(said) do if string.find(t, "no innkeeper in view to bind at", 1, true) then n = n + 1 end end
  expect(n == 1 and #bound == 0 and has("two minutes at the inn, still unbound"), "at the inn, no innkeeper in view: said once, then on", n .. " | " .. table.concat(said, " | "))
end
-- 6. A client with no home or bind call: as before, straight in.
e = scene({ no_api = true })
expect(e ~= nil and not has("inn"), "no home or bind call: as before", tostring(e) .. " | " .. table.concat(said, " | "))
-- 7. Memory of another shape: no error.
e = scene({ home = SEP, memory = { inn_go = "x", binding = 7, bind_wait = "y", inn_trip = {} } })
expect(has("to the inn first"), "memory of another shape: as fresh", table.concat(said, " | "))
-- 8. On the way, the road bends 1,700 yards from the inn: the trip goes on.
do
  local door = include("instances").instances.wc.outside.meet
  e = scene({ home = SEP, memory = { inn_go = { run = 0, since = 1 } }, at = { x = INN.x + 1700, y = INN.y, z = door.z } })
  expect(not has("no trip") and moves[#moves] and math.abs(moves[#moves].x - INN.x) < 2, "under way and 1,700 yards off: the trip goes on", table.concat(said, " | "))
end
-- 9. Bound at Ratchet's inn (an Alliance five) and standing there, the door
-- 1,480 yards off: walked, not asked for; 1,800 yards off is asked for.
do
  local RAT = { x = -1050.0, y = -3664.8, z = 24.0 }
  local door = include("instances").instances.wc.outside.meet
  local gap = math.sqrt((RAT.x - door.x) ^ 2 + (RAT.y - door.y) ^ 2)
  local by = { x = RAT.x - 20, y = RAT.y - 90, z = RAT.z }
  gap = math.sqrt((by.x - door.x) ^ 2 + (by.y - door.y) ^ 2)
  e = scene({ home = { map = 1, x = INN.x, y = INN.y }, at = by })
  expect(gap > 1520 and not has("a placement, not a walk") and moves[#moves] ~= nil, string.format("by Ratchet's inn, %.0f yards from the door: walked", gap),
         table.concat(said, " | "))
  e = scene({ home = { map = 1, x = INN.x, y = INN.y }, at = { x = RAT.x - 150, y = RAT.y - 300, z = RAT.z } })
  expect(has("we try the walk") and not has("PLACE US"), "300 yards beyond it, no whole way known: the walk is tried first", table.concat(said, " | "))
end
if bad > 0 then error("failed: " .. bad) end
