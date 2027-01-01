-- A door that a stop of the row opens with a thing we carry is not opened by
-- hand (Degdan's five, Uldaman, 2026-12-27 06:17:14: the Seal of Khaz'Mul by
-- hand, and Ironaya came out as nobody they could strike; all five dead).
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, clicked
local none = function() end
local function walk(key, entry, name)
  said, clicked = {}, {}
  wb = setmetatable({ name = "Degdan", log = function(s) said[#said + 1] = s end, use_object = function(g) clicked[#clicked + 1] = g return true end,
    spellbook = function() return {} end, spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end,
    spawns = function() return {} end, creature = function() return { type = 7, rank = 1 } end, combo_points = function() return 0 end,
    cooldown = function() return 0 end, mounted = function() return false end, move_to = function() return true end, approach = function() return true end },
    { __index = function() return none end })
  for k in pairs(inc) do inc[k] = nil end
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance " .. key)
  memory.woke, memory.inside = "used", true
  local row = include("instances").instances[key]
  local at
  for i, s in ipairs(row.stops) do if s.boss == 7228 then at = i end end
  local x, y, z = -240, 280, -49.4
  memory.run = { n = 1, at = 0, last_fight = 0, pulls = 20, kills = 40, down = {} }
  memory.stop, memory.phase, memory.on_map, memory.arrived = at, "walk", row.map, 0
  for tick = 1, 24 do
    local o = { tick = 20000 + tick, time = 5000 + tick / 4, guid = "000000000000015B", map = row.map, x = x, y = y, z = z, facing = 1.57,
                health = 900, max_health = 900, power = 300, max_power = 1000, power_type = 1, base_mana = 300, level = 40, class = 1, money = 10000,
                free_slots = 20, items = {}, units = {}, party = {}, errands = {}, presses = {}, auras = {}, in_combat = false,
                moving = tick ~= 6 and tick ~= 7 and tick ~= 8, move_remaining = 30, dead = false, ghost = false }
    for i, n in ipairs({ "Degmir", "Degzan", "Degvar", "Degbel" }) do
      o.party[i] = { name = n, guid = string.format("%016X", 0x400 + i), unit = 100 + i, in_view = true, online = true, distance = 3,
                     x = x - 2, y = y, z = z, health = 900, max_health = 900, power = 1500, max_power = 1500, power_type = 0, level = 40, dead = false }
    end
    o.objects = { { guid = "F11001E5D4000027", entry = entry, name = name, type = 0, ready = true, x = x, y = y + 3.5, z = z, distance = 3.5 } }
    decide(o)
  end
  return at
end
local at = walk("ulda", 124372, "Seal of Khaz'Mul")
expect(#clicked == 0, "the Seal of Khaz'Mul: not by hand", table.concat(said, " | "))
expect(memory.stop ~= at, "and on past Ironaya, said why", memory.stop)
walk("ulda", 999, "some door")
expect(#clicked > 0, "a door no stop opens: tried by hand, as before", table.concat(said, " | "))
-- The Giant Doors of Blackrock Depths and the two bodies by them: at the
-- Shadowforge Lock with the key, never by a press on the door (2026-12-23 09:42:40).
local function depths(entry, items, at_lock)
  said, clicked = {}, {}
  local went = {}
  wb = setmetatable({ name = "Maldan", log = function(s) said[#said + 1] = s end, use_object = function(g) clicked[#clicked + 1] = g return true end,
    spellbook = function() return {} end, spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end,
    spawns = function() return {} end, creature = function() return { type = 7, rank = 1 } end, combo_points = function() return 0 end,
    cooldown = function() return 0 end, mounted = function() return false end, move_to = function(x, y) went[#went + 1] = { x, y } return true end,
    lock = function(e) return e == 161460 and { id = 680, ways = { { item = 11000 }, { lock_type = 1, skill = 250 } } } or { id = 0 } end },
    { __index = function() return none end })
  for k in pairs(inc) do inc[k] = nil end
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance brd")
  memory.woke, memory.inside = "used", true
  local row, stop = include("instances").instances.brd
  for i, s in ipairs(row.stops) do if s.boss == 9017 then stop = i end end
  local x, y, z = 715, -95, -71
  memory.run = { n = 1, at = 0, last_fight = 0, pulls = 20, kills = 40, down = {} }
  memory.stop, memory.phase, memory.on_map, memory.arrived = stop, "walk", row.map, 0
  for tick = 1, 40 do
    if at_lock and tick == 12 then x, y, z = 615, -48, -60 end
    local o = { tick = 20000 + tick, time = 5000 + tick / 4, guid = "000000000000015B", map = row.map, x = x, y = y, z = z, facing = math.atan2(-173, 178),
                health = 900, max_health = 900, power = 300, max_power = 1000, power_type = 1, base_mana = 300, level = 60, class = 1, money = 10000,
                free_slots = 20, items = items, units = {}, party = {}, errands = {}, presses = {}, auras = {}, in_combat = false,
                moving = tick < 6, move_remaining = 30, dead = false, ghost = false, objects = {} }
    for i, n in ipairs({ "Malmir", "Maltok", "Malsyn", "Malbel" }) do
      o.party[i] = { name = n, guid = string.format("%016X", 0x400 + i), unit = 100 + i, in_view = true, online = true, distance = 3,
                     x = x - 2, y = y, z = z, health = 900, max_health = 900, power = 1500, max_power = 1500, power_type = 0, level = 60, dead = false }
    end
    if z < -65 then o.objects[1] = { guid = "DOOR", entry = entry, name = "the door", type = 0, ready = true, x = x + 3, y = y - 3, z = z, distance = 4 }
    else o.objects[1] = { guid = "LOCK", entry = 161460, name = "The Shadowforge Lock", type = 0, ready = true, x = 615.6, y = -49.8, z = -60.1, distance = 2 } end
    decide(o)
  end
  local at_door, at_the_lock = 0, 0
  for _, g in ipairs(clicked) do if g == "DOOR" then at_door = at_door + 1 elseif g == "LOCK" then at_the_lock = at_the_lock + 1 end end
  return at_door, at_the_lock, table.concat(said, " | ")
end
local KEY = { { entry = 11000, name = "Shadowforge Key", count = 1, bag = 255, slot = 70, guid = "KEY" } }
for _, entry in ipairs({ 157923, 161462, 161516 }) do
  local door, _, text = depths(entry, {}, false)
  expect(door == 0, entry .. " without the key: not pressed", text)
  local door2, lock2, text2 = depths(entry, KEY, true)
  expect(door2 == 0, entry .. " with the key: the door itself not pressed", text2)
  if entry == 157923 then expect(lock2 == 0, "the Giant Doors themselves are no wall: no walk to the lock for them", text2)
  else expect(lock2 > 0, entry .. " with the key: the Shadowforge Lock is used", text2) end
end
if bad > 0 then error("failed: " .. bad) end
