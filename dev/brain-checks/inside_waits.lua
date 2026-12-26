-- Where the only way out is the hearthstone, one inside waits for a leader who
-- stands at the door, and he does not wait outside for the pet of one inside
-- (dg5a, the Slave Pens, 2026-12-26 07:24:24 to 07:26:03).
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, used, moves
local left = function() return 0 end
local whole = false
local none = function() end
local NAMES = { "Ouldan", "Oulmir", "Oultok", "Oulsyn", "Oulbel" }
local function start(i)
  said, used, moves = {}, 0, {}
  for k in pairs(inc) do inc[k] = nil end
  wb = setmetatable({ name = NAMES[i], log = function(t) said[#said + 1] = t end, cooldown = function(id) return id == 8690 and left() or 0 end, use_item = function(g) if g == "stone" then used = used + 1 end return true end,
    move_to = function(x, y) moves[#moves + 1] = { x = x, y = y } return true end, approach = function() return true end, skills = function() return {} end,
    kept = function() return {} end, keep = function() return true end, home = function() return 530, -707, 2736, 95 end,
    path = function() return { partial = not whole, length = 20, points = {} } end,
    spellbook = function() return {} end, spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end },
    { __index = function() return none end })
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance slave")
end
local function has(text) for _, t in ipairs(said) do if string.find(t, text, 1, true) then return true end end return false end
local function body(i, tick, map, x, y, z, seen)
  local o = { tick = tick, time = tick / 4, guid = string.format("%016x", 0x8c0 + i), map = map, x = x, y = y, z = z, facing = 0, health = 900, max_health = 900, power = 900, max_power = 900,
    power_type = i == 1 and 1 or 0, base_mana = 900, level = 64, class = ({ 1, 5, 8, 3, 9 })[i], race = 1, money = 10000, free_slots = 20, units = {}, party = {}, errands = {}, presses = {}, auras = {}, objects = {}, quests = {},
    items = { { entry = 6948, guid = "stone", count = 1, name = "Hearthstone", bag = 0, slot = 1 } }, in_combat = false, moving = false, move_remaining = 0, dead = false, ghost = false }
  for k, n in ipairs(NAMES) do
    if k ~= i then o.party[#o.party + 1] = { name = n, guid = string.format("%016x", 0x8c0 + k), unit = seen and k or nil, in_view = seen or false, online = true, distance = 5, x = x, y = y, z = seen and z or nil,
      health = 900, max_health = 900, power = 900, max_power = 900, power_type = 0, level = 64, dead = false } end
  end
  return o
end
-- One of us inside, the leader outside at x y.
local function inside(word, x, y, hearth)
  start(2)
  memory.hearth = hearth
  memory.on_map, memory.arrived = 547, 0
  for t = 1, 400 do
    local o = body(2, 1000 + t, 547, 120.1, -132.0, -0.8, false)
    memory.now = o.time
    if t % 4 == 1 then on_message("Ouldan", string.format("st %s 530 %.1f %.1f -73.1 none 0 0 0 none 0 0 0", word, x, y)) end
    decide(o)
  end
end
inside("travel", 719.5, 6999.3)
expect(used == 0 and has("waiting for him in here"), "the leader at the door: waits inside, no stone", used .. " " .. table.concat(said, " | "))
inside("leave", 719.5, 6999.3)
expect(used > 0, "his word is to leave: out by the stone, as before", used .. " " .. table.concat(said, " | "))
inside("travel", -707, 2736)
expect(used > 0, "he is in the town: out by the stone, as before", used .. " " .. table.concat(said, " | "))
-- The stone's hour not over: walked meanwhile, no press wasted; ready, it is used (dg5h, 2026-12-26 07:34:37).
left = function() return 1200 end
inside("leave", 719.5, 6999.3)
expect(used == 0 and has("ready in 20 minutes") and has("to the door at 120"), "the stone not ready: no press, the walk", used .. " " .. table.concat(said, " | "))
left = function() return memory.now and memory.now < 300 and 1200 or 0 end
inside("leave", 719.5, 6999.3)
expect(used > 0, "ready on the way: used then", used .. " " .. table.concat(said, " | "))
-- Given up by the rule before this one, and kept through a reload: asked afresh.
left = function() return 1200 end
inside("leave", 719.5, 6999.3, { at = 1000, n = 3, said = true })
expect(used == 0 and has("ready in 20 minutes"), "given up before, its hour not over: said, the walk", used .. " " .. table.concat(said, " | "))
left = function() return 0 end
inside("leave", 719.5, 6999.3, { at = 1000, n = 3, said = true })
expect(used > 0, "given up before, ready now: used", used .. " " .. table.concat(said, " | "))
inside("leave", 719.5, 6999.3, { at = 1000, n = 3, said = true, ready = true })
expect(used == 0, "ready and refused three times: given up for this leaving, as before", used .. " " .. table.concat(said, " | "))
left = function() return 0 end
-- Near the exit, with a whole way to it: on foot, the stone ready or not (Oulsyn, 2026-12-26 08:10:00).
whole = true
inside("leave", 719.5, 6999.3)
expect(used == 0 and has("to the door at 120"), "a whole way to the exit: walked, no stone", used .. " " .. table.concat(said, " | "))
inside("leave", 719.5, 6999.3, { at = -1000, n = 0, later = true })
expect(used == 0, "the stone gets ready near the exit: walked all the same", used .. " " .. table.concat(said, " | "))
whole = false
-- The leader at the door, all others inside or all at the door; the hunter without a pet.
local function door(map)
  start(1)
  for t = 1, 200 do
    local o = body(1, 1000 + t, 530, 719.5, 6999.3, -73.1, map == 530)
    memory.now = o.time
    memory.heard = memory.heard or {}
    for k = 2, 5 do memory.heard[string.lower(NAMES[k])] = { time = o.time, map = map, x = 719.5, y = 6999.3, z = -73.1, role = k == 2 and "healer" or "damage", start = k == 4 and "h" or nil } end
    decide(o)
  end
end
door(547)
expect(not has("has no pet") and has("to the door at 744 7012"), "the hunter without a pet is inside: the leader goes in", table.concat(said, " | "))
door(530)
expect(has("oulsyn has no pet: waiting by the door"), "the hunter stands outside with him: waited for, as before", table.concat(said, " | "))
if bad > 0 then error("failed: " .. bad) end
