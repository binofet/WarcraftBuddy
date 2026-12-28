-- Gnomeregan's door lies under the hill, by the lift (dungeon/by_lift.lua): the
-- party rides it, each for himself, and after a wipe each ghost. Five clients,
-- each with its own copy of dungeon/party.lua and its own memory, in a world of
-- two floors that only the car joins; its times are the client's own
-- (TransportAnimation.dbc, 80023: 26.7 s a round).
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local NAMES = { "Degdan", "Degmir", "Degzan", "Degvar", "Degbel" }
local CLASS = { 1, 5, 8, 9, 4 }
local DOOR, YARD = { x = -5161.3, y = 939.6, z = 258.3 }, { x = -5382, y = 36, z = 395 }
local CAR = { x = -5164.2, y = 650.4 }
local tick, all, said, mail, car_runs
local function car()
  local t = (tick * 250) % 26667
  if not car_runs then return 349.5, true, 1, 60 end
  if t < 6667 then return 349.5, true, 1, (6667 - t) / 1000 elseif t < 11667 then return 349.5 - 100.1 * (t - 6667) / 5000, false
  elseif t < 21700 then return 249.4, true, 2, (21700 - t) / 1000 else return 249.4 + 100.1 * (t - 21700) / 4967, false end
end
local function low(z) return z < 300 end
local function gap(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 + ((a.z or 0) - (b.z or 0)) ^ 2) end
-- Above, the hill's ground (396) lies over the door too; the room of the lift is at 349.
local function height(x, y) return x == -5164 and y == 660 and 348.6 or 396 end
local function way(fx, fy, fz, x, y, z)
  if low(fz) == low(z) then return { points = { { fx, fy, fz }, { x, y, z } }, length = math.sqrt((fx - x) ^ 2 + (fy - y) ^ 2), partial = false } end
  return { points = { { fx, fy, fz }, { x, y, low(fz) and 257 or 396 } }, length = math.sqrt((fx - x) ^ 2 + (fy - y) ^ 2), partial = true }
end
local function client(i, at, ghost)
  local c = { name = NAMES[i], guid = string.format("%016X", 0x400 + i), x = at.x + i * 2, y = at.y, z = at.z, ghost = ghost, inc = {}, rides = 0, in_door = false }
  local env = setmetatable({}, { __index = _G })
  env._G = env
  local function load(path) local f = loadfile(path) if f then setfenv(f, env) end return f end
  env.include = function(n)
    if c.inc[n] == nil then
      local f = load(BRAINS .. "/dungeon/" .. n .. ".lua") or load(BRAINS .. "/" .. n .. ".lua")
      if not f then error("no such file " .. n, 0) end
      c.inc[n] = f()
    end
    return c.inc[n]
  end
  env.wb = setmetatable({ name = c.name, log = function(s) said[#said + 1] = c.name .. ": " .. s end,
    keep = function() return true end, kept = function() return nil end, spellbook = function() return {} end, spell_count = function() return 0 end,
    services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end, items = function() return {} end,
    creature = function() return { type = 7, rank = 1 } end, combo_points = function() return 0 end, cooldown = function() return 0 end,
    mounted = function() return false end, quest = function() return { level = 26, players = 0 } end,
    tell = function(to, text) mail[#mail + 1] = { to = to, from = c.name, text = text } return true end,
    path = function(x, y, z) return way(c.x, c.y, c.z, x, y, z) end, path_from = way,
    move_to = function(x, y, z) if c.on then return false, "aboard" end c.goal = { x = x, y = y, z = z } return true end,
    approach = function(g) for _, m in ipairs(all) do if m.guid == g then c.goal = { x = m.x, y = m.y, z = m.z } end end return true end,
    stop = function() c.goal = nil end,
    riding = function() return c.on and "CAR" or nil end,
    transports = function()
      local z, waits, at_end, left = car()
      if gap(c, { x = CAR.x, y = CAR.y, z = z }) > 120 then return {} end
      return { { guid = "CAR", entry = 80023, map = 0, x = CAR.x, y = CAR.y, z = z, waiting = waits, lift = true, stops = {
        { map = 0, z = 349.5, arrives_in = at_end == 1 and 26 or 9, leaves_in = at_end == 1 and left or 16 },
        { map = 0, z = 249.4, arrives_in = at_end == 2 and 26 or 9, leaves_in = at_end == 2 and left or 16 } } } }
    end,
    board = function()
      local z, waits = car()
      if not waits then return false, "the lift is moving" end
      if math.abs(c.z - z) > 4 or math.sqrt((c.x - CAR.x) ^ 2 + (c.y - CAR.y) ^ 2) > 20 then return false, "another level" end
      c.on, c.goal, c.rides = true, nil, c.rides + 1
      return true
    end,
    alight = function(x, y, z)
      local now, waits = car()
      if not waits then return false, "under way" end
      if not x then x, y, z = CAR.x, CAR.y + 9.6, now - 1 end
      c.on, c.x, c.y, c.z = nil, x, y, z
      return true
    end }, { __index = function() return none end })
  env.memory = { shop = false }
  assert(load(BRAINS .. "/dungeon/party.lua"))()
  env.on_input("instance gnomer")
  env.memory.woke, env.memory.shop, env.memory.no_shop = "used", false, true
  if ghost then env.memory.died = { tick = 1, map = 90 } end
  c.env = env
  return c
end
local function turn()
  tick = tick + 1
  local post = mail
  mail = {}
  for _, l in ipairs(post) do for _, c in ipairs(all) do if string.lower(c.name) == string.lower(l.to) then c.env.on_message(l.from, l.text) end end end
  for _, c in ipairs(all) do
    if c.on then c.x, c.y, c.z = CAR.x, CAR.y, (car()) end
    if c.goal and not c.on then
      local dx, dy = c.goal.x - c.x, c.goal.y - c.y
      local d = math.sqrt(dx * dx + dy * dy)
      if d <= 1.75 then
        c.x, c.y, c.goal = c.goal.x, c.goal.y, nil
        c.z = low(c.z) and (c.x == -5164 and 248 or 257.2) or height(c.x, c.y)
      else c.x, c.y = c.x + dx / d * 1.75, c.y + dy / d * 1.75 if not low(c.z) then c.z = 396 end end
    end
    if low(c.z) and math.sqrt((c.x - DOOR.x) ^ 2 + (c.y - DOOR.y) ^ 2) < 14 then c.in_door = true end
  end
  for i, c in ipairs(all) do
    if not c.gone then
      local units, party = {}, {}
      for j, m in ipairs(all) do
        if j ~= i then
          local seen = gap(c, m) < 100
          if seen then units[#units + 1] = { name = m.name, guid = m.guid, x = m.x, y = m.y, z = m.z, distance = gap(c, m), is_player = true, unit_flags = 8, health = 900, max_health = 900, level = 28, auras = {} } end
          party[#party + 1] = { name = m.name, guid = m.guid, unit = seen and #units or nil, in_view = seen, online = true, x = m.x, y = m.y, z = seen and m.z or nil,
                                distance = seen and gap(c, m) or math.sqrt((c.x - m.x) ^ 2 + (c.y - m.y) ^ 2), health = m.ghost and 1 or 900, max_health = 900,
                                power = 900, max_power = 900, power_type = 0, level = 28, dead = false }
        end
      end
      c.env.memory.now = tick / 4
      c.env.decide({ tick = tick, time = tick / 4, name = c.name, guid = c.guid, map = 0, x = c.x, y = c.y, z = c.z, facing = 0, health = c.ghost and 1 or 900, max_health = 900,
        power = 900, max_power = 900, power_type = CLASS[i] == 1 and 1 or 0, base_mana = 300, level = 28, class = CLASS[i], race = 1, money = 50000, free_slots = 20,
        items = {}, units = units, objects = {}, party = party, errands = {}, presses = {}, auras = {}, quests = {}, in_combat = false, moving = c.goal ~= nil,
        move_remaining = 0, dead = c.ghost or false, ghost = c.ghost or false,
        corpse = c.ghost and { x = DOOR.x, y = DOOR.y, z = 396, distance = gap(c, { x = DOOR.x, y = DOOR.y, z = 396 }), same_map = true, wait = 0 } or nil })
    end
  end
end
local function has(t) for _, l in ipairs(said) do if l:find(t, 1, true) then return l end end end
local function start(at, ghost, still)
  tick, all, said, mail, car_runs = 40000, {}, {}, {}, not still
  for i = 1, 5 do all[i] = client(i, at, ghost) end
end
local function down() local n = 0 for _, c in ipairs(all) do if c.in_door then n = n + 1 end end return n end
local function run(ticks) for i = 1, ticks do turn() if down() == 5 then return i end end end
local function where() local t = {} for _, c in ipairs(all) do t[#t + 1] = string.format("%s %.0f %.0f %.0f rides %d", c.name, c.x, c.y, c.z, c.rides) end
  for i = math.max(1, #said - 5), #said do t[#t + 1] = said[i] end return table.concat(t, " | ") end
local function once() for _, c in ipairs(all) do if c.rides ~= 1 then return false end end return true end

-- 1. From the hill by Kharanos' road, 700 yards from the lift: down, all five, to the door, one ride each.
start({ x = -5270, y = 20, z = 396 })
local t = run(4 * 900)
expect(t and not has("gnomer: "), "five on the hill: down by the lift and all at the door, nobody asks to be placed", where())
expect(once(), "one ride each, none up again for another", where())
-- 2. After a wipe: five ghosts from the graveyard.
start(YARD, true)
t = run(4 * 900)
expect(t and not has("gnomer: ") and not has("no nearer"), "five ghosts from the graveyard: down by the lift to the door", where())
-- 3. A ghost again, minutes after it rode as one living: the first ride's end is not taken for the second's.
start({ x = -5270, y = 300, z = 396 })
t = run(4 * 600)
for i, c in ipairs(all) do c.x, c.y, c.z, c.ghost, c.goal, c.in_door, c.rides = YARD.x + i * 2, YARD.y, YARD.z, true, nil, false, 0 c.env.memory.died = { tick = tick, map = 90 } end
t = t and run(4 * 600)
expect(t and not has("rested ten minutes"), "wiped right after: the ghosts ride at once, the lift is not laid aside", where())
-- 4. No car comes: not stood there for good without a word.
start({ x = -5270, y = 500, z = 396 }, nil, true)
car = function() return 249.4, false end
run(4 * 900)
expect(has("none boarded at Gnomeregan") and down() == 0, "no car: said, and given up", where())
-- 5. Which side we are on, from far off: Southshore lies lower than the deep room and is above it all the same;
-- a goal far away on low ground is not under the hill; two in the deep room have no lift between them.
local env = all[1].env
local over = env.include("by_lift").between
local SHORE, DEEP = { map = 0, x = -857, y = -570, z = 11 }, { map = 0, x = -5163, y = 928, z = 257 }
expect(over(SHORE, DEEP) and over(SHORE, DEEP).z < 300, "from Southshore the lift is on the way to the door", over(SHORE, DEEP))
expect(over(DEEP, SHORE) == nil, "to a place far off: as ever", over(DEEP, SHORE))
expect(over(DEEP, { map = 0, x = -5164, y = 660, z = 248 }) == nil, "both below: none between")
local yard = over(DEEP, { map = 0, x = -5270, y = 300, z = 396 })
expect(yard and yard.z > 300, "from below to the hill: up", yard)
if bad > 0 then error("failed: " .. bad) end
