-- A locked door out in the open before a dungeon (dungeon/outer_door.lua): the
-- Scholomance's outer door wants the Skeleton Key and falls shut three seconds
-- after it is opened. Five of us, each with its own eyes and memory, a step of
-- seven yards a second, four looks a second.
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local KEY = 13704
local MEET, PORTAL = { x = 1275.1, y = -2552.0, z = 90.4 }, { x = 1282.1, y = -2548.7, z = 85.4 }
local GATE = { x = 1269.2, y = -2566.5, z = 94.1 }   -- the middle of the leaf
local holder = {}
local none = function() end
wb = setmetatable({}, { __index = function() return none end })
memory = {}
inc.camp = { may_use = function(obs) if holder[obs.name] then return true end return false, "item " .. KEY end }
local outer = include("outer_door")

local five, door, opened, clicks, tick, log
local function start(places, keys)
  five, holder, clicks, tick, log, opened = {}, keys, 0, 1000, {}, nil
  door = { guid = "F11002AA22000001", entry = 174626, name = "Scholomance Door", type = 0, ready = true, x = 1267.59, y = -2567.38, z = 94.1 }
  for i, name in ipairs({ "Hoxdan", "Hoxmir", "Hoxtok", "Hoxsyn", "Hoxbel" }) do
    local p = places[i] or places[1]
    five[i] = { name = name, x = p[1] + i * 0.3, y = p[2] - i * 0.2, z = 91, memory = {}, path = {} }
  end
end
-- The way: straight, or through the middle of the doorway where the leaf lies between.
local function before(p) return (1271.2 - 1267.1) * (p.y + 2567.6) - (-2565.5 + 2567.6) * (p.x - 1267.1) < 0 end
local SMITH = { x = 1145.3, y = -2508.4, z = 72.5 }   -- on the portal's side of the door's line, the way there through the door
local function way(from, to)
  if to.x == SMITH.x then
    if from.x >= 1210 and before(from) then return { { 1209, -2598, 82 }, { SMITH.x, SMITH.y, SMITH.z } } end   -- the road they went (03:40:33)
    if from.x < 1210 then return { { SMITH.x, SMITH.y, SMITH.z } } end
    return { { GATE.x, GATE.y, GATE.z }, { 1262, -2580, 92 }, { 1209, -2598, 82 }, { SMITH.x, SMITH.y, SMITH.z } }
  end
  if to.x == PORTAL.x and from.x < 1209 then return { { 1209, -2598, 82 }, { 1262, -2580, 92 }, { GATE.x, GATE.y, GATE.z }, { to.x, to.y, to.z } } end
  if to.x == PORTAL.x and from.x < 1250 and not before(from) then return { { 1262, -2580, 92 }, { GATE.x, GATE.y, GATE.z }, { to.x, to.y, to.z } } end
  if before(from) ~= before(to) then return { { GATE.x, GATE.y, GATE.z }, { to.x, to.y, to.z } } end
  return { { to.x, to.y, to.z } }
end
local through_shut = 0
local lag   -- ticks between two words of one of us; nil: a word every look
local function turn(goal, inside, act, away)
  tick = tick + 1
  if opened and tick - opened >= 12 then door.ready, opened = true, nil end
  local answers = {}
  for i, me in ipairs(five) do
    if not me.gone and not me.dead and not (me.drinks and me.drinks > tick) then   -- one that drinks does nothing else
      local units, party = {}, {}
      for j, m in ipairs(five) do
        if j ~= i then
          if not m.gone and not m.away then units[#units + 1] = { name = m.name, x = m.x, y = m.y, z = m.z, guid = "p" .. j } end
          party[#party + 1] = { name = m.name, x = m.gone and 190 or m.x, y = m.gone and 126 or m.y,   -- the frame: never a height or a map
                                 unit = not m.gone and not m.away and #units or nil, online = not m.off, dead = m.dead }
        end
      end
      memory = me.memory
      memory.now, memory.heard = tick / 4, {}
      for j, m in ipairs(five) do if j ~= i then 
        -- What "hi" gives: the map and the height, no place.
        if not lag or not m.word or (tick + j) % lag == 0 then m.word = { z = m.z, map = m.gone and 289 or 0, time = tick / 4 } end
        m.word.busy = m.drinks and m.drinks > tick or false
        memory.heard[string.lower(m.name)] = m.word
      end end
      wb.stop = function() me.path = {} return true end
      wb.use_object = function() clicks = clicks + 1 if door.ready then door.ready, opened = false, tick end end
      wb.raw_approach = function() local k = (me.x < 1250 or before(me)) and 2.8 or -2.8 me.path = { { door.x + 0.456 * k, door.y - 0.89 * k, 94 } }
        if me.x < 1250 and not before(me) then table.insert(me.path, 1, { 1262, -2580, 92 }) if me.x < 1209 then table.insert(me.path, 1, { 1209, -2598, 82 }) end end   -- by the road
        return true end   -- three yards from the door's own place
      wb.path = function(x, y, z) return { length = 20, partial = false, points = way(me, { x = x, y = y, z = z }) } end
      local obs = { name = me.name, tick = tick, time = tick / 4, map = 0, x = me.x, y = me.y, z = me.z, moving = #me.path > 0, run_speed = 7,
                    units = units, party = party, objects = { door } }
      door.distance = math.sqrt((door.x - me.x) ^ 2 + (door.y - me.y) ^ 2)
      local o = { say = function(_, t) log[#log + 1] = me.name .. ": " .. t end, go = function(_, p) me.path = way(me, p) end, halt = function() me.path = {} end, portal = PORTAL, meet = MEET }
      local at = outer.step(obs, me.goal or goal, inside, o, me.goal == nil and away or me.goes_out)
      answers[me.name] = at or "on"
      if not at and act then act(me) end
    end
  end
  for _, me in ipairs(five) do
    local left = 7 / 4
    while left > 0 and me.path[1] do
      local p = me.path[1]
      local d = math.sqrt((p[1] - me.x) ^ 2 + (p[2] - me.y) ^ 2)
      local s = d <= left and 1 or left / d
      local nx, ny = me.x + (p[1] - me.x) * s, me.y + (p[2] - me.y) * s
      if before(me) ~= before({ x = nx, y = ny }) and door.ready and math.abs(me.x - GATE.x) < 5 then through_shut = through_shut + 1 end
      me.x, me.y, left = nx, ny, left - d
      if s == 1 then table.remove(me.path, 1) end
    end
  end
  return answers
end
local function count(f) local n = 0 for _, m in ipairs(five) do if f(m) then n = n + 1 end end return n end
local function behind() return count(function(m) return not before(m) end) end
local function has(t) for _, s in ipairs(log) do if string.find(s, t, 1, true) then return true end end return false end
local function run(n, goal, inside, act, till, away)
  for i = 1, n do turn(goal, inside, act, away) if till and till() then return i end end
end
local function enter(me)   -- through the portal once we stand in it
  if (me.x - PORTAL.x) ^ 2 + (me.y - PORTAL.y) ^ 2 < 4 then me.gone = true else me.path = way(me, PORTAL) end
end
local FRONT = { 1263, -2581 }

-- 1. All five before it, one thirty yards behind the others.
start({ FRONT, { 1262, -2580 }, { 1264, -2582 }, { 1261, -2579 }, { 1250, -2608 } }, { Hoxdan = true })
run(8, PORTAL, 289, enter)
expect(clicks == 0 and behind() == 0, "one is still on the way: nobody opens", clicks)
local n = run(200, PORTAL, 289, enter, function() return behind() == 5 end)
expect(n and clicks == 1 and through_shut == 0, "all at it: opened once, and all five through before it falls shut", tostring(n) .. " " .. clicks .. " " .. through_shut)
expect(has("waiting for Hoxbel"), "whom it waits for is said", table.concat(log, "; "))
expect(run(200, PORTAL, 289, enter, function() return count(function(m) return m.gone end) == 5 end), "and in by the portal")

-- 1b. Out again, to a smith beyond the door's line (Sevdan's five, 03:35:00): the leader
-- knows the smith, the four only the way they came in by, and that they go out.
local function shop_round()
  start({ { 1275, -2552 } }, { Hoxdan = true })
  through_shut = 0
  for k, m in ipairs(five) do m.goal, m.goes_out = k == 1 and SMITH or PORTAL, k > 1 or nil end
end
local function to_smith(me) if #me.path == 0 then me.path = way(me, SMITH) end end
shop_round()
local out = run(400, nil, nil, to_smith, function() return count(function(m) return m.x < 1150 end) == 5 end)
expect(out and clicks == 1 and through_shut == 0, "to a smith beyond the door's line: opened once, all through, and nobody waits or turns on the road", tostring(out) .. " " .. clicks .. " " .. through_shut .. " " .. table.concat(log, "; "))
-- And back by the same road.
for _, m in ipairs(five) do m.goal, m.goes_out, m.path = nil, nil, {} end
clicks = 0
out = run(600, PORTAL, 289, enter, function() return count(function(m) return m.gone end) == 5 end)
expect(out and clicks == 1 and through_shut == 0, "and back: up to it, opened once, all in", tostring(out) .. " " .. clicks .. " " .. through_shut .. " " .. table.concat(log, "; "))
through_shut = 0

-- 2. One was left before it: nobody goes in, the key opens again from behind.
start({ { 1272, -2559 }, { 1273, -2558 }, { 1272, -2557 }, { 1274, -2558 }, { 1255, -2595 } }, { Hoxdan = true })
for _, m in ipairs(five) do m.memory.outer_door = { guid = door.guid, there = not before({ x = 1272, y = -2559 }) and true or false, since = tick, last = tick, n = 1, met = true } end
run(4, PORTAL, 289, enter)
expect(count(function(m) return m.gone end) == 0, "one left before it: the four behind it wait")
n = run(200, PORTAL, 289, enter, function() return behind() == 5 end)
expect(n and clicks == 1 and through_shut == 0, "opened from behind for the one left", tostring(n) .. " " .. clicks .. " " .. through_shut)

-- 3. The key is not the leader's but another's.
start({ FRONT }, { Hoxsyn = true })
n = run(200, PORTAL, 289, enter, function() return behind() == 5 end)
expect(n and clicks == 1 and through_shut == 0, "the rogue has the key: the rogue opens", tostring(n) .. " " .. clicks)

-- 4. Nobody has it: nobody through, and it is said and answered.
start({ FRONT }, {})
local last
for _ = 1, 120 do last = turn(PORTAL, 289, enter) end
expect(clicks == 0 and behind() == 0 and last.Hoxdan == "locked" and has("it wants item 13704"), "nobody has the key: it stays shut, nobody goes through", tostring(last.Hoxdan) .. " " .. behind())

-- 5. The way out, to the shops: the same, to the other side.
start({ { 1275, -2552 } }, { Hoxdan = true })
n = run(200, PORTAL, nil, nil, function() return behind() == 0 end, true)
expect(n and clicks == 1 and through_shut == 0, "out the same way: together, opened once", tostring(n) .. " " .. clicks .. " " .. through_shut)

-- 5b. The same door far below us, on a bridge over it: nobody's way leads through it. Two are
-- already across its line, three not yet, and nobody has its key.
start({ { 1275, -2552 } }, {})
for _, m2 in ipairs(five) do m2.z = 120 end
local held = 0
for t = 1, 40 do
  local a = turn(PORTAL, nil, function(me) if t < 3 or me.name == "Hoxdan" or me.name == "Hoxmir" then me.path = { { 1263, -2581, 120 } } end end, true)
  for _, v in pairs(a) do if v ~= "on" then held = held + 1 end end
end
expect(held == 0 and clicks == 0, "over the door on a bridge: not held, not waited for", held .. " " .. clicks)
through_shut = 0   -- its line was crossed above it, not the door

-- 6. The dead and those who are offline are not waited for here.
start({ FRONT, FRONT, FRONT, { 1200, -2700 }, { 1200, -2700 } }, { Hoxdan = true })
five[4].dead, five[5].off, five[5].dead = true, true, true
n = run(200, PORTAL, 289, enter, function() return behind() == 3 end)
expect(n and clicks == 1, "a dead one and one offline: not waited for at the door", tostring(n) .. " " .. clicks)

-- 7. One who never comes: fifteen minutes, then without them.
start({ FRONT, FRONT, FRONT, FRONT, { 1250, -2650 } }, { Hoxdan = true })
five[5].stuck = true
local function stay() five[5].x, five[5].y, five[5].path = 1250, -2650, {} return behind() == 4 end
n = run(3000, PORTAL, 289, enter, stay)
expect(n == nil and clicks == 0, "one never comes: waited for", n)
n = run(1000, PORTAL, 289, enter, stay)
expect(n and clicks >= 1 and has("on without them"), "fifteen minutes, then on without them", tostring(n) .. " " .. clicks)

-- 8. Not our door: on the side we go to already, or a way that does not cross it.
start({ { 1275, -2552 } }, { Hoxdan = true })
expect(turn(PORTAL, 289).Hoxdan == "on", "all behind it: on to the portal")
start({ FRONT }, { Hoxdan = true })
expect(turn({ x = 1250, y = -2600, z = 91 }, nil).Hoxdan == "on" and clicks == 0, "going elsewhere: the door is nothing to us")

-- A door in view that our way never led through: nobody waits for one who is on its other side.
start({ { 1275, -2552 }, { 1276, -2553 }, { 1274, -2551 }, { 1275, -2551 }, { 1255, -2595 } }, { Hoxdan = true })
expect(turn(PORTAL, 289).Hoxdan == "on" and clicks == 0, "a door beside our way: on, whoever stands beyond it")

-- 9. Memory of another shape.
for _, shape in ipairs({ 3, "x", { guid = 1 }, { guid = "F11002AA22000001", there = true } }) do
  start({ FRONT }, { Hoxdan = true })
  for _, m in ipairs(five) do m.memory.outer_door = shape end
  local ok, e = pcall(turn, PORTAL, 289)
  expect(ok, "memory of another shape: no error", e)
end
-- 9b. A word is some seconds old, and whoever is inside comes out again when the leader
-- stays outside. (Guxdan's five, 2026-12-27 17:04:02 on: in and out, every ten seconds.)
for _, every in ipairs({ 1, 12 }) do
  start({ FRONT, { 1262, -2580 }, { 1264, -2582 }, { 1261, -2579 }, { 1262, -2582 } }, { Hoxdan = true })
  lag, five[1].x, five[1].y = every, 1261, -2585
  local back = 0
  n = run(200, PORTAL, 289, enter, function()
    for _, m in ipairs(five) do
      if m.gone then
        m.inside = (m.inside or 0) + 1
        if m.inside > 12 and not five[1].gone then back = back + 1 m.gone, m.inside, m.x, m.y, m.path = nil, nil, FRONT[1], FRONT[2], {} end
      end
    end
    return count(function(m) return m.gone end) == 5
  end)
  expect(n and clicks == 1 and back == 0, "a word every " .. every .. " ticks: in they all go, and nobody comes back out", tostring(n) .. " ticks, clicks " .. clicks .. ", back " .. back)
end
lag = nil
-- 9c. One drinks at the door: not opened before that one is done. (Ragdan's five, 2026-12-27 20:20:29.)
start({ FRONT }, { Hoxdan = true })
run(200, PORTAL, 289, nil, function() five[4].drinks = tick + 40 return clicks > 0 or behind() == 0 and five[4].x > 1264 and tick > 1030 end)
expect(clicks == 0, "one at the door drinks: it stays shut", clicks)
n = run(200, PORTAL, 289, enter, function() return behind() == 5 end)
expect(n and clicks == 1 and through_shut == 0, "the drink is over: opened once, all five through", tostring(n) .. " " .. clicks .. " " .. through_shut)
-- One that drinks again and again: fifteen minutes, then without that one.
start({ FRONT }, { Hoxdan = true })
local began = tick
n = run(3000, PORTAL, 289, enter, function() five[4].drinks = tick + 2 return clicks > 0 end)
expect(n == nil and clicks == 0, "one drinks without end: waited for", n)
n = run(1000, PORTAL, 289, enter, function() five[4].drinks = tick + 2 return behind() == 4 end)
expect(n and tick - began >= 3600 and tick - began < 3700 and has("on without them"), "fifteen minutes, then on without that one", tostring(n) .. " " .. tick - began)
do   -- 9d. Stood 3.8 yards from the door's own place, 4.04 from its leaf: at the door. (Ragtok, 20:20:47.)
  local leaf
  for _, l in ipairs(include("door_leaves")[0]) do if l[1] == 101850 then leaf = l end end
  local d = { guid = "F110018DDA001F19", entry = 101850, name = "Cathedral Door", type = 0, ready = true, x = leaf[2], y = leaf[3], z = leaf[8] }
  local function there(busy, flags)
    holder, memory = { Ragdan = true }, { now = 100, heard = { ragtok = { map = 0, z = 160.3, time = 100, busy = busy } } }
    local used = 0
    wb.use_object = function() used = used + 1 end
    wb.path = function(x, y, z) return { length = 9, partial = false, points = { { (leaf[4] + leaf[6]) / 2, (leaf[5] + leaf[7]) / 2, z }, { x, y, z } } } end
    for t = 1, 6 do
      d.distance = math.sqrt((d.x - 2908.96) ^ 2 + (d.y + 820.2) ^ 2)
      outer.step({ name = "Ragdan", tick = 5000 + t, time = 100, map = 0, x = 2908.96, y = -820.2, z = 160.3, moving = false, run_speed = 7, objects = { d },
                   units = { { name = "Ragtok", guid = "p", x = 2909.99, y = -821.53, z = 160.3, unit_flags = flags or 8 } }, party = { { name = "Ragtok", unit = 1, online = true } } },
                 { x = 2906.1, y = -813.8, z = 160.3 }, nil, { say = none, go = none, halt = none })
    end
    return used
  end
  expect(there(false) == 1, "where a member stops before the door, there it is at it", there(false))
  expect(there(true) == 0, "but not while it drinks", there(true))
  expect(there(false, 8 + 0x80000) == 0, "nor while it fights", there(false, 8 + 0x80000))
end
-- 10. The whole policy at the Scarlet Armory's outer door: the leader sent in, and
-- a member told so.
local DOOR = { guid = "F110018DDB000001", entry = 101851, name = "Armory Door", type = 0, ready = true, x = 2886.3, y = -827.3, z = 160.3 }
local used, asked, said
local MATES = { "Degmir", "Degzan", "Degvar", "Degbel" }
local function policy(name, held, late, ticks, word)
  used, asked, said = 0, {}, {}
  for k in pairs(inc) do inc[k] = nil end
  decide, on_input, on_message = nil, nil, nil
  local store = {}
  local items = { { entry = 6948, name = "Hearthstone", count = 1, guid = "i1" }, held and { entry = 7146, name = "The Scarlet Key", count = 1, guid = "i2" } or nil }
  wb = setmetatable({ name = name, log = function(t) said[#said + 1] = t end, tell = none, kept = function() return store end, keep = function(k) store = k end,
    spellbook = function() return {} end, spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end,
    spawns = function() return {} end, skills = function() return {} end, creature = function() return { type = 7, rank = 1 } end, combo_points = function() return 0 end,
    cooldown = function() return 0 end, mounted = function() return false end, sight = function() return true end, home = function() return 0, 2900, -800 end,
    lock = function(e) if e == 101851 then return { id = 299, ways = { { item = 7146 }, { lock_type = 1, skill = 175 } } } end end,
    path = function(x, y, z) return { length = 20, partial = false, points = { { 2886.2, -827.1, 160.3 }, { x, y, z } } } end,
    use_object = function(g) if g == DOOR.guid then used = used + 1 end return true end,
    move_to = function(x, y) asked[#asked + 1] = { x, y } return true end, approach = function(g) asked[#asked + 1] = { g } return true end,
    stop = function() return true end }, { __index = function() return none end })
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  for t = 1, ticks do
    local o = { tick = 4000 + t, time = 1000 + t / 4, guid = "0000000000000300", map = 0, x = 2885.6, y = -824.5, z = 160.3, facing = 0, health = 900, max_health = 900,
      power = 0, max_power = 1000, power_type = 1, base_mana = 300, level = 36, class = 1, race = 1, money = 10000, free_slots = 20, items = items, units = {}, party = {},
      quests = {}, errands = {}, presses = {}, auras = {}, objects = { DOOR }, in_combat = false, moving = false, move_remaining = 0, dead = false, ghost = false, run_speed = 7 }
    DOOR.distance = math.sqrt((DOOR.x - o.x) ^ 2 + (DOOR.y - o.y) ^ 2)
    memory.heard = memory.heard or {}
    local who = name == "Degdan" and MATES or { "Degdan", "Degmir", "Degzan", "Degvar" }
    for i, n in ipairs(who) do
      local x, y = 2885.6 + i * 0.2, -824.4
      if i == 4 and late then x, y = 2900, -800 end
      o.units[i] = { guid = "000000000000040" .. i, name = n, x = x, y = y, z = 160.3, distance = 2, is_player = true, in_party = true, hostile = false, dead = false,
        health = 900, max_health = 900, power = 900, max_power = 1000, power_type = 0, level = 36, class = 5, unit_flags = 8, auras = {}, moving = false }
      o.party[i] = { name = n, guid = o.units[i].guid, unit = i, in_view = true, online = true, distance = 2, health = 900, max_health = 900, power = 900, max_power = 1000,
        power_type = 0, level = 36, dead = false }
      memory.heard[string.lower(n)] = { map = 0, role = ({ "healer", "mage", "warlock", "rogue" })[i], x = x, y = y, z = 160.3, time = o.time, close = true, needs = "", sap = false }
    end
    if t == 1 then memory.instance = "smarm" on_input("instance smarm") end
    if name == "Degdan" then
      memory.phase = "enter" memory.shop = false memory.reset, memory.reset_run = nil, { key = "smarm", at = 3900 }
    else
      on_message("degdan", "st " .. word .. " 0 2885.8 -824.4 160.3 0 0 0 0 0 0 0 0")
    end
    decide(o)
  end
end
local function went_in() for _, a in ipairs(asked) do if type(a[1]) == "number" and math.abs(a[1] - 2878.0) < 1 then return true end end return false end
local function heard(t) for _, s2 in ipairs(said) do if string.find(s2, t, 1, true) then return s2 end end end
policy("Degdan", true, false, 30)
expect(used == 1 or used == 2 or used == 3, "the leader with the key, all at it: opened", used .. " " .. table.concat(said, "; "):sub(1, 600))
policy("Degdan", true, true, 30)
expect(used == 0 and not went_in() and heard("waiting for Degbel"), "one not at it yet: not opened, and not through it", used)
policy("Degbel", false, false, 30, "enter")
expect(used == 0 and not went_in(), "a member without the key, told to enter: stands at it, not through it", used)
DOOR.ready = false
policy("Degbel", false, false, 30, "enter")
expect(went_in(), "and in as soon as it stands open", #asked)
DOOR.ready = true
policy("Degdan", false, false, 80)
expect(used == 0 and not went_in() and heard("where it lies") and memory.instance == "smlib", "nobody has the key: to the Library, where it lies", tostring(memory.instance))
if bad > 0 then error("failed: " .. bad) end
