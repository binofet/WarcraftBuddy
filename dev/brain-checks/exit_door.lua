-- The way out of a cleared dungeon (dg4a, the Stockade, 2026-12-25 13:34:56 to
-- 13:38: five bosses down, nobody lost, and the run did not end). The leader by
-- the exit does not wait for one who is through it already; and one outside,
-- its meeting place four yards from the door, does not step back for good.
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, moves, goal
local none = function() end
local function base(name)
  said, moves, goal = {}, {}, nil
  for k in pairs(inc) do inc[k] = nil end
  wb = setmetatable({ name = name, log = function(s) said[#said + 1] = s end,
    move_to = function(x, y, z) goal = { x = x, y = y, z = z } moves[#moves + 1] = goal return true end, stop = function() goal = nil end,
    approach = function() return true end, sight = function() return true end, path = function() return { length = 10, points = 2 } end,
    spellbook = function() return {} end, spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end,
    combo_points = function() return 0 end, cooldown = function() return 0 end, mounted = function() return false end,
    creature = function() return { type = 7, rank = 1 } end, spawns = function() return {} end, kept = function() return nil end, keep = function() return true end,
  }, { __index = function() return none end })
  memory = { shop = false }
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance stocks")
  memory.woke, memory.arrived = "used", 0
end
local ROW = nil
local function obs_of(tick, map, pos, moving, class, others)
  local o = { tick = tick, time = tick / 4, guid = "0000000000000401", map = map, x = pos.x, y = pos.y, z = pos.z, facing = 0, health = 900, max_health = 900, power = 900,
              max_power = 1000, power_type = class == 1 and 1 or 0, base_mana = 300, level = 24, class = class, money = 10000, free_slots = 20, items = {}, units = {}, party = {},
              errands = {}, presses = {}, auras = {}, objects = {}, in_combat = false, moving = moving, move_remaining = 0, dead = false, ghost = false }
  for i, n in ipairs(others) do
    o.party[i] = { name = n, guid = string.format("%016X", 0x500 + i), unit = i, in_view = i == 1, online = true, distance = 3, x = pos.x, y = pos.y, z = pos.z,
                   health = 900, max_health = 900, power = 900, max_power = 900, power_type = 0, level = 24, dead = false }
  end
  return o
end

-- 1. The leader inside, the route done, three outside.
local function leader(stop)
  base("Guxdan")
  ROW = include("instances").instances.stocks
  memory.inside, memory.phase, memory.since, memory.on_map = true, "ready", 0, 34
  memory.run = { n = 1, at = 1, last_fight = 0, pulls = 10, kills = 12, down = {}, back = {}, passed = {} }
  for i, s in ipairs(ROW.stops) do if s.boss then memory.run.down[s.boss] = true end memory.run.back[i] = true end
  memory.stop = stop or #ROW.stops + 1
  for t = 1001, 1040 do
    memory.heard = { nusbel = { time = t / 4, map = 34, role = "healer", close = true } }
    for _, n in ipairs({ "delzin", "joxfay", "bexhil" }) do memory.heard[n] = { time = t / 4, map = 0, role = "dps", close = true } end
    decide(obs_of(t, 34, { x = 50.8, y = 0.5, z = -16.8 }, false, 1, { "Nusbel", "Delzin", "Joxfay", "Bexhil" }))
  end
  local out = false
  for _, m in ipairs(moves) do if math.abs(m.x - ROW.exit.x) < 3 and math.abs(m.y - ROW.exit.y) < 3 then out = true end end
  return out, table.concat(said, " | ")
end
local out, text = leader()
expect(out and memory.phase == "leave", "the route done, three outside already: on to the exit", tostring(memory.phase) .. " | " .. text)
out, text = leader(1)
expect(not out, "stops left: those outside are waited for as before", text)

-- 2. One outside at the meeting place, four yards from the door, the leader
--    inside: at the door again and again, not back for good.
base("Delzin")
ROW = include("instances").instances.stocks
local door, meet = ROW.outside.door, ROW.outside.meet
local pos = { x = meet.x, y = meet.y, z = meet.z }
memory.phase, memory.on_map = "ready", 0
local at_door, last = 0, nil
for t = 2001, 2400 do
  local moving = false
  if goal then
    local dx, dy = goal.x - pos.x, goal.y - pos.y
    local d = math.sqrt(dx * dx + dy * dy)
    if d <= 1.8 then pos.x, pos.y, goal = goal.x, goal.y, nil else pos.x, pos.y, moving = pos.x + dx / d * 1.8, pos.y + dy / d * 1.8, true end
  end
  memory.orders = { time = t / 4, tick = t, map = 34, phase = "ready", x = 50.8, y = 0.5, z = -16.8 }
  memory.heard = { guxdan = { time = t / 4, map = 34, role = "tank" } }
  decide(obs_of(t, 0, pos, moving, 8, { "Guxdan", "Nusbel", "Joxfay", "Bexhil" }))
  if (pos.x - door.x) ^ 2 + (pos.y - door.y) ^ 2 < 1 then if last ~= "door" then at_door = at_door + 1 end last = "door"
  elseif (pos.x - meet.x) ^ 2 + (pos.y - meet.y) ^ 2 < 1 then last = "meet" end
end
expect(at_door >= 3, "a door that does not take us, the way back four yards long: tried again and again", at_door .. " | " .. table.concat(said, " | "))
if bad > 0 then error("failed: " .. bad) end
