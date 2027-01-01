-- The Temple of Atal'Hakkar: the flooded stairs before its portal (dungeon/gaps.lua with world/travel.lua), a statue that
-- stays pressed (dungeon/lever.lua), and the forcefield that six deaths open (dungeon/party.lua).
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua") or loadfile(BRAINS .. "/world/" .. n .. ".lua"), n)() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local row = include("instances").instances.st
expect(row ~= nil, "the temple has a row", "none")
if not row then error("failed: no row") end

-- ---- The stairs. The hall lies east of x -10390, the stairs west of it; the map leads through neither's wall.
local me, goal, said, legs, t, shut
local function hall(x) return x > -10390 end
local function start(x, y, z, closed)
  inc, memory, said, legs, goal, t, shut = {}, {}, {}, 0, nil, 1000, closed
  me = { x = x, y = y, z = z }
  local function plan(fx, x2, y2, z2) return { points = { { x2, y2, z2 } }, length = 10, partial = hall(fx) ~= hall(x2) } end
  wb = setmetatable({ name = "Ragdan", log = function(l) said[#said + 1] = l end,
    path = function(a, b, c) return plan(me.x, a, b, c) end, path_from = function(a, _, _, d, e, f) return plan(a, d, e, f) end,
    swim_to = function(x2, y2, z2)
      if shut or z2 > -45 and me.z > -45 then return nil, "not swimming: a wall is in the way" end      -- only under water
      legs, goal = legs + 1, { x = x2, y = y2, z = math.min(z2, -42.6) }
      return true, legs end }, { __index = function() return none end })
  return include("gaps")
end
local function walk(G, place, ticks, ghost)
  for i = 1, ticks do
    local o = { map = 0, x = me.x, y = me.y, z = me.z, tick = t, level = 50, race = 2, guid = "1", units = {}, objects = {}, items = {}, errands = {}, moving = goal ~= nil, ghost = ghost or false, dead = ghost or false }
    local by, hold = G.by(o, place, function(_, l) said[#said + 1] = l end)
    if not hold and not by then return i end
    if by then goal = { x = by.x, y = by.y, z = by.z } end
    if goal then
      local d = math.sqrt((goal.x - me.x) ^ 2 + (goal.y - me.y) ^ 2 + (goal.z - me.z) ^ 2)
      if d <= 1.2 then me, goal = { x = goal.x, y = goal.y, z = goal.z }, nil
      else for _, k in ipairs({ "x", "y", "z" }) do me[k] = me[k] + (goal[k] - me[k]) / d * 1.2 end end
    end
    t = t + 1
  end
end
local MEET, TOWN = row.outside.meet, { x = -10487.4, y = -3257.1, z = 21 }
local G = start(-10430, -3830, -24)
local n = walk(G, MEET, 400)
expect(n and hall(me.x) and legs == 3, "in: down the stairs, three legs under water, and up in the hall", string.format("%s, %.0f %.0f, %d legs", tostring(n), me.x, me.y, legs))
n = walk(G, TOWN, 400)
expect(n and not hall(me.x) and legs == 6, "and out again the other way", string.format("%s, %.0f %.0f, %d legs", tostring(n), me.x, me.y, legs))
G = start(-10430, -3830, -24)
n = walk(G, MEET, 400, true)
expect(n and hall(me.x), "a ghost too: its only way back to the door", string.format("%s, %.0f", tostring(n), me.x))
-- Behind the leader: asked on the stairs, then carried through in his wake within the minute that an answer is believed.
G = start(-10408, -3834, -41)
walk(G, MEET, 1)
me, goal, memory.gap_walk, t = { x = -10366, y = -3842, z = -42.6 }, nil, nil, t + 30
n = walk(G, MEET, 60)
expect(n == 1 and hall(me.x), "through behind another: we know that we are in the hall", string.format("%s, %.0f", tostring(n), me.x))
G = start(-10430, -3830, -24, true)
n = walk(G, MEET, 400)
local why = false
for _, s in ipairs(said) do if string.find(s, "a wall is in the way", 1, true) then why = true end end
expect(n and not hall(me.x) and why, "the water refuses us: said with the reason, and let be", table.concat(said, " | "))
-- The ride from Grom'gol (2 yards a tick, 4,541 yards): longer than the clock, and always nearer. Then held on the spot.
G = start(-10430, -3830, -24)
local function ride(x, step, ticks)
  local let
  for _ = 1, ticks do
    me.x = x
    local by, hold = G.by({ map = 0, x = x, y = -3835, z = -24, tick = t, level = 50, race = 2, guid = "1", units = {}, objects = {}, items = {}, errands = {}, moving = true }, MEET, function(_, l) said[#said + 1] = l end)
    if not by and not hold then let = t break end
    x, t = x - step, t + 1
  end
  return let
end
expect(ride(-10410 - 260, -0.1, 2500) == nil, "a long way, always nearer: not given up", said[#said])
G = start(-10430, -3830, -24)
local from = t
local let = ride(-10500, 0, 3000)
expect(let and let - from > 1900, "no nearer for eight minutes: given up as before", tostring(let and let - from))
G = start(-10430, -3830, -24)
memory.gap_walk = { name = "the flooded stairs of the Temple of Atal'Hakkar", to = { x = 1, y = 1, z = 1 }, at = 1, leg = "two", stood = {} }
expect(pcall(walk, G, MEET, 20), "what is remembered of another shape: no error")

-- ---- Nobody is called there until it has been tried.
inc = {}
expect(include("elsewhere").open({ race = 2 }, row) == false and include("elsewhere").open({ race = 2 }, include("instances").instances.zf) == true, "untried: no party comes by choice; another place, yes")

local door = row.outside.door
local far = math.sqrt((door.x + 10162.7) ^ 2 + (door.y + 3998.65) ^ 2 + (door.z + 107.98) ^ 2)
expect(far < 11, "the door lies within the portal's trigger (446, AreaTrigger.dbc)", far)

local one = { st = row }
memory = {}
expect(include("next").pick({ race = 2, level = 50 }, one, {}) == nil and include("next").other({ race = 2, level = 50 }, { st = row, zf = { outside = { map = 0 } } }, "zf") == nil, "nor is it picked as the next one", "picked")

-- ---- A statue: pressed once; done when the server marks it, by either flag; not done when it only swings back.
local function statue(answer, ticks)
  inc, memory = {}, {}
  local pressed, flags, ready, open_till, done = 0, answer.before or 0, true, 0, nil
  wb = setmetatable({ name = "Ragdan", use_object = function() pressed = pressed + 1 open_till = t + 32 if answer.flag then flags = answer.flag end return true end }, { __index = function() return none end })
  local L = include("lever")
  for i = 1, ticks do
    ready = t >= open_till
    local o = { tick = t, time = t / 4, map = 109, x = 0, y = 0, z = 0, units = {}, in_combat = false, moving = false, objects = { { guid = "s", entry = 148830, type = 10, ready = ready, flags = flags, distance = 2, x = 1, y = 0, z = 0 } } }
    if not L.pull(o, row.stops[1], { say = function(_, l) said[#said + 1] = l end, unready = none, consume = none, may_use = function() return true end }) then done = said[#said] break end
    t = t + 1
  end
  return pressed, done
end
local p, d = statue({ flag = 4 }, 400)
expect(p == 1 and d and string.find(d, "^done"), "a statue taken: pressed once, and on", p .. " " .. tostring(d))
p, d = statue({ before = 16 }, 400)
expect(p == 0 and d and string.find(d, "^done"), "one pressed before we came: not again", p .. " " .. tostring(d))
p, d = statue({}, 4000)
expect(p == 5 and d and string.find(d, "no effect", 1, true), "one that swings back: tried, and said to be without effect", p .. " " .. tostring(d))
local order = {}
for i = 1, 6 do order[i] = row.stops[i].click end
expect(table.concat(order, " ") == "148830 148831 148832 148833 148834 148835", "the order of the guides: south, north, south-west, south-east, north-west, north-east", table.concat(order, " "))

-- ---- The forcefield: nobody's to open while one of the six lives.
local function field(down)
  inc, memory, said = {}, {}, {}
  wb = setmetatable({ name = "Ragdan", log = function(l) said[#said + 1] = l end, keep = function() return true end, spellbook = function() return {} end, spell_count = function() return 0 end,
    services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end, creature = function() return { type = 7, rank = 1 } end, foes = function() return {} end,
    combo_points = function() return 0 end, cooldown = function() return 0 end, mounted = function() return false end, sight = function() return true end, uses = function() return {} end, auras = function() return {} end,
    path = function(x, y, z) return { length = 90, partial = false, points = { { x, y, z } } } end, move_to = function() return true end, approach = function() return true end,
    lock = function() return { id = 0, ways = {} } end, use_object = function() return true end }, { __index = function() return none end })
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance st")
  memory.woke, memory.inside, memory.on_map, memory.arrived, memory.shop = "used", true, 109, 0, false
  for i, s in ipairs(row.stops) do if s.boss == 5710 then memory.stop = i end end
  local at = memory.stop
  memory.phase, memory.run = "walk", { n = 1, at = 1, last_fight = 0, pulls = 4, down = { [5711] = true }, passed = {} }
  for _, e in ipairs(down) do memory.run.down[e] = true end
  for k = 50001, 50060 do
    local o = { tick = k, time = k / 4, guid = "0000000000000300", map = 109, x = -522, y = -85.5, z = -91, facing = 0, health = 3000, max_health = 3000, power = 0, max_power = 1000, power_type = 1, base_mana = 300,
      level = 50, class = 1, race = 2, money = 10000, free_slots = 20, items = {}, units = {}, party = {}, errands = {}, presses = {}, auras = {}, in_combat = false, moving = true, move_remaining = 20, dead = false, ghost = false,
      objects = { { guid = "f", entry = 149431, name = "forcefield", type = 0, ready = true, flags = 0, distance = 4, x = -518.1, y = -85.5, z = -91.2 } } }
    o.units[1] = { guid = "0000000000000401", name = "Ragmir", class = 5, is_player = true, hostile = false, dead = false, x = -524, y = -85.5, z = -91, distance = 2, health = 2000, max_health = 2000, unit_flags = 0 }
    o.party[1] = { name = "Ragmir", guid = "0000000000000401", unit = 1, in_view = true, online = true, distance = 2, x = -524, y = -85.5, z = -91, health = 2000, max_health = 2000, power = 3000, max_power = 3000, power_type = 0, level = 50, dead = false }
    memory.now = o.time
    on_message("Ragmir", "hi 109 healer 0 0 0 1 0 0 - 0")
    decide(o)
  end
  local looked = false
  for _, l in ipairs(said) do if string.find(l, "shut door: forcefield", 1, true) then looked = true end end
  return looked, memory.stop == at
end
local looked, kept = field({ 5712, 5713, 5714, 5715, 5716 })
expect(not looked and kept, "five of the six dead: the field is let be, and the prophet not given up for it", tostring(looked) .. " " .. tostring(kept) .. " " .. table.concat(said, " | "))
looked = field({ 5712, 5713, 5714, 5715, 5716, 5717 })
expect(looked, "all six dead and it still stands there: looked at like any door", table.concat(said, " | "))
if bad > 0 then error("failed: " .. bad) end
