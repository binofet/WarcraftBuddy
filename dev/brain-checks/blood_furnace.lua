-- The Blood Furnace: its row; a stop that is a lever (pressed once, rested,
-- and held at until the door behind it is open); and a boss that says he will
-- burst (all of us step out of it, the tank too).
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local row = assert(loadfile(BRAINS .. "/dungeon/instances.lua"))().instances.bf
expect(row and row.map == 542 and row.outside.map == 530 and #row.stops == 4 and row.stops[2].click == 181982 and row.stops[2].opens == 181819 and row.stops[4].boss == 17377,
       "the row: map 542, the Maker, the lever, Broggok, Keli'dan", row and #row.stops)

local said, went, used, auras = {}, {}, {}, {}
local function start(name)
  said, went, used, auras = {}, {}, {}, {}
  for k in pairs(inc) do inc[k] = nil end
  wb = setmetatable({ name = name, log = function(t) said[#said + 1] = t end, kept = function() return nil end, spellbook = function() return {} end,
    spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end,
    creature = function() return { type = 7, rank = 1 } end, combo_points = function() return 0 end, cooldown = function() return 0 end,
    mounted = function() return false end, sight = function() return true end,
    spell = function(id) if id == 33132 then return { name = "Fire Nova", radius = 15, effects = { 2, 0, 0 }, points = { 2687, 0, 0 } } end end,
    auras = function(g) return auras[g] or {} end, use_object = function(g) used[#used + 1] = g return true end,
    move_to = function(x, y) went[#went + 1] = { x = x, y = y } return true end, approach = function(g) went[#went + 1] = { x = 0, y = 0, at = g } return true end },
    { __index = function() return none end })
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance bf")
  memory.woke, memory.inside, memory.on_map, memory.arrived = "used", true, 542, 0
end
local function has(t) for _, s in ipairs(said) do if string.find(s, t, 1, true) then return true end end return false end
local NAMES = { "Ouldan", "Oulmir", "Oultok", "Oulsyn", "Oulbel" }
local CLASS = { 1, 5, 8, 3, 9 }
local BOSS = "f130004000000001"
local function guid(i) return string.format("%016x", 0x300 + i) end
-- One tick as member `me`, everybody at x y (the four beside us), `foe_on` the boss's target.
local function tick(t, me, x, y, z, more)
  local o = { tick = t, time = t / 4, guid = guid(me), map = 542, x = x, y = y, z = z, facing = 0, health = 4500, max_health = 4500, power = 4000, max_power = 4000,
              power_type = CLASS[me] == 1 and 1 or 0, base_mana = 1500, level = 62, class = CLASS[me], money = 10000, free_slots = 20, items = {}, units = {}, party = {},
              errands = {}, presses = {}, auras = {}, objects = {}, in_combat = false, moving = false, move_remaining = 0, dead = false, ghost = false }
  for i, n in ipairs(NAMES) do
    if i ~= me then
      o.units[#o.units + 1] = { guid = guid(i), name = n, class = CLASS[i], is_player = true, hostile = false, dead = false, x = x + 1, y = y, z = z, distance = 1,
                                health = 4500, max_health = 4500, unit_flags = 0 }
      o.party[#o.party + 1] = { name = n, guid = guid(i), unit = #o.units, in_view = true, online = true, distance = 1, x = x + 1, y = y, z = z, health = 4500,
                                max_health = 4500, power = 4000, max_power = 4000, power_type = CLASS[i] == 1 and 1 or 0, level = 62, dead = false }
    end
  end
  if more then more(o) end
  memory.now = o.time
  decide(o)
  return o
end

-- The lever: `ready` it can be pressed, `open` the door.
local function leader_at_lever()
  start("Ouldan")
  memory.run = { n = 1, at = 1, last_fight = 0, pulls = 5, kills = 5, down = { [17381] = true } }
  memory.stop, memory.since, memory.phase = 2, 1000, "walk"
end
local t = 1000
local function lever(n, ready, open, combat)
  for _ = 1, n do
    t = t + 1
    tick(t, 1, 456, 57, 9.6, function(o)
      o.in_combat = combat or false
      o.objects[1] = { guid = "f1100000000000aa", entry = 181982, type = 10, name = "Cell Door Lever", ready = ready, distance = 3, x = 456.5, y = 54.3, z = 9.6 }
      o.objects[2] = { guid = "f1100000000000bb", entry = 181819, type = 0, name = "door", ready = not open, distance = 23, x = 456.3, y = 34.1, z = 23 }
    end)
  end
end
leader_at_lever()
lever(60, true, false)
expect(#used >= 1 and used[1] == "f1100000000000aa" and memory.stop == 2, "at the lever, rested: pressed, still at the stop", #used .. " stop " .. tostring(memory.stop))
local n = #used
lever(400, false, false)
expect(#used == n and memory.stop == 2, "pressed, the door shut, a hundred seconds: waits, no second press", #used .. " stop " .. tostring(memory.stop))
lever(3, false, true)
expect(memory.stop == 3 and has("done: the lever of Broggok's cells"), "the door open: on to Broggok", tostring(memory.stop) .. " " .. table.concat(said, " | "))
leader_at_lever()
lever(60, true, false)
lever(2500, false, false)
expect(memory.stop ~= 2 and has("ten minutes since"), "ten minutes and it is not open: said, and on", tostring(memory.stop))
leader_at_lever()
memory.chore = { name = "the lever of Broggok's cells", begun = "x", tries = {}, walk = 0 }
local ok, err = pcall(lever, 40, true, false)
expect(ok and #used >= 1, "memory of another shape: no error, pressed", err)

-- The lever given up on the way (Ourdan's five, 2026-12-27 13:21:29): at Broggok's
-- shut door it is gone back to, once, and the door is never opened by hand.
local function at_door(n, open)
  for _ = 1, n do
    t = t + 1
    tick(t, 1, 456, 40, 9.6, function(o)
      o.moving, o.facing = memory.door == nil, -math.pi / 2
      o.objects[2] = { guid = "f1100000000000aa", entry = 181982, type = 10, name = "Cell Door Lever", ready = true, flags = 0, distance = 14, x = 456.5, y = 54.3, z = 9.6 }
      o.objects[1] = { guid = "f1100000000000bb", entry = 181819, type = 0, name = "door", ready = not open, flags = 0, distance = 6, x = 456.3, y = 34.2, z = 9.8 }
    end)
  end
end
leader_at_lever()
wb.path = function(x, y, z) return { length = 45, partial = false, points = { { 456, 40, 9.6 }, { x, y, z or 9.6 } } } end
for _ = 1, 160 do t = t + 1 tick(t, 1, 455, 178, 9.6, function(o) o.moving = true end) end
expect(memory.stop == 3 and has("no nearer to the lever"), "no nearer to the lever in thirty seconds: on without it", tostring(memory.stop) .. " " .. table.concat(said, " | "))
at_door(2)
expect(memory.stop == 2 and has("door is shut, and the lever of Broggok's cells opens it: back to that (stop 2)"), "his door shut before us: back to the lever", tostring(memory.stop) .. " " .. table.concat(said, " | "))
memory.stop = 3
at_door(40)
local camp, sd = include("camp"), include("shut_doors")
local may = camp.may_use
camp.may_use = function() return true end   -- as live: its lock lets any hand
expect(sd.by_hand({ guid = "f1100000000000bb", entry = 181819, name = "door", type = 0, ready = true, flags = 0 }) == false, "his door is not opened by hand, whatever its lock says")
expect(sd.by_hand({ guid = "f1100000000000cc", entry = 999, name = "another", type = 0, ready = true, flags = 0 }) == true, "another door with such a lock is")
camp.may_use = may
local _, times = table.concat(said, "\n"):gsub("back to that", "")
expect(times == 1, "back once, not for ever", times)

-- A lever that brings a boss (`brings`: the gong of Razorfen Downs, three
-- rings): not clicked while its flag says no, rung again when it may be.
do
  local L = assert(loadfile(BRAINS .. "/dungeon/lever.lua"))()
  local stop = { name = "the gong", click = 148917, brings = 7355, x = 0, y = 0, z = 0 }
  local rest, words, now
  local function gong(n, o)
    local r
    for _ = 1, n do
      now = now + 1
      local obs = { tick = now, x = 0, y = 0, z = 0, in_combat = o.combat or false, moving = false, units = o.units or {},
                    objects = { { guid = "g", entry = 148917, type = 10, ready = true, flags = o.busy and 16 or 0, distance = 3, x = 1, y = 1, z = 0 } } }
      r = L.pull(obs, stop, { say = function(_, t) words[#words + 1] = t end, unready = function() if rest > 0 then rest = rest - 1 return true end return false end,
                              consume = function() return false end, may_use = function() return true end })
      if not r then return r end
    end
    return r
  end
  local function fresh() used, words, now, rest, memory = {}, {}, 100, 0, { run = { down = {} } } end
  fresh()
  expect(gong(5, {}) == true and #used == 1, "the gong: rung once, and held at", #used)
  gong(300, { busy = true })
  expect(#used == 1, "its wave alive, it cannot be clicked: not rung again", #used)
  rest = 20
  gong(15, {})
  expect(#used == 1, "the wave dead, one of us not rested: not yet", #used)
  gong(40, {})
  expect(#used == 2, "rested: the second ring", #used)
  gong(300, { busy = true }) gong(5, {})
  expect(#used == 3, "and the third", #used)
  expect(gong(1, { units = { { entry = 7355, dead = false } } }) == false and words[#words] == "done: the gong", "he stands there: on to him", words[#words])
  fresh() memory.run.down[7355] = true
  expect(gong(1, {}) == false and #used == 0, "he is down already: not rung", #used)
  fresh() gong(5, {})
  expect(gong(2500, { busy = true }) == false and string.find(words[#words], "he has not come", 1, true), "ten minutes and nobody comes: said, and on", words[#words])
  fresh()
  expect(gong(100, { busy = true }) == true and #used == 0, "a wave of before is about: waits, not rung", #used)
  expect(gong(2500, { busy = true }) == false, "and ten minutes at most", "")
end

-- A fire that stays lit (`lit`; Aku'mai's four): lit once, held at through
-- its wave, done when that is dead; the last waits for the door too.
do
  local L = assert(loadfile(BRAINS .. "/dungeon/lever.lua"))()
  local fire, last = { name = "a fire", click = 21119, lit = true }, { name = "the last", click = 21118, lit = true, opens = 21117 }
  local rest, words, now, burning
  local function at(stop, n, o)
    local r
    for _ = 1, n do
      now = now + 1
      local obs = { tick = now, x = 0, y = 0, z = 0, in_combat = o.combat or false, moving = false, units = {},
                    objects = { { guid = "f", entry = stop.click, type = 1, ready = not burning, flags = 0, distance = 3, x = 1, y = 1, z = 0 },
                                { guid = "d", entry = 21117, type = 0, ready = not o.open, flags = 0, distance = 40, x = 0, y = 40, z = 0 } } }
      r = L.pull(obs, stop, { say = function(_, t) words[#words + 1] = t end, unready = function() if rest > 0 then rest = rest - 1 return true end return false end,
                              consume = function() return false end, may_use = function() return true end })
      if not r then return r end
    end
    return r
  end
  local function fresh(lit) used, words, now, rest, burning, memory = {}, {}, 100, 0, lit or false, { run = { down = {} } } end
  fresh() rest = 20
  expect(at(fire, 15, {}) == true and #used == 0, "a fire, one of us not rested: not lit yet", #used)
  expect(at(fire, 10, {}) == true and #used == 1, "rested: lit", #used)
  burning = true
  expect(at(fire, 30, {}) == true and at(fire, 400, { combat = true }) == true and at(fire, 30, {}) == true and #used == 1, "its wave comes and is fought: held at, not touched again", #used)
  expect(at(fire, 60, {}) == false and words[#words] == "done: a fire", "fifteen quiet seconds: on to the next", words[#words])
  fresh(true)
  expect(at(fire, 100, {}) == false and #used == 0 and words[#words] == "done: a fire", "lit already (come back after a wipe): on, not touched", #used)
  fresh() at(last, 5, {}) burning = true
  expect(#used == 1 and at(last, 400, { combat = true }) == true and at(last, 200, {}) == true, "the last: held at while the door is shut", #used)
  expect(at(last, 5, { open = true }) == false and words[#words] == "done: the last", "the door open: on to him", words[#words])
  fresh(true)
  expect(at(last, 200, {}) == true and #used == 0 and at(last, 2400, {}) == false and string.find(words[#words], "the way is not open", 1, true), "the last lit already and the door shut: ten minutes, said, and on", words[#words])
end

-- Three guards who walk by the lever every 62 seconds, fourteen yards off
-- (2026-12-25 17:45:40: pressed between two of their rounds, all five dead).
local function walked_by(from, way, shape)
  memory.rounds = {}
  for i = 1, 3 do
    local g = "f1300044da00008" .. i
    memory.rounds[g] = { x = 480, y = 91, tick = from, name = "Laughing Skull Legionnaire", way = { { x = 480, y = 91, tick = from }, { x = way, y = 69, tick = from - 40 } } }
  end
  if shape then memory.rounds = shape end
end
leader_at_lever()
walked_by(t, 453)
lever(200, true, false)
expect(#used == 0 and memory.stop == 2 and has("walks past the lever of Broggok's cells"), "a patrol passes the lever: not pressed, said", #used .. " " .. table.concat(said, " | "))
memory.rounds = {}   -- they came and fell
lever(60, true, false)
expect(#used >= 1, "the patrol down: pressed", #used)
leader_at_lever()
walked_by(t, 453)
for _ = 1, 5 do lever(120, true, false) for _, r in pairs(memory.rounds) do r.tick = t r.way[2].tick = t end end
expect(#used >= 1, "two minutes and they do not come: pressed all the same", #used)
leader_at_lever()
walked_by(t, 420)
lever(60, true, false)
expect(#used >= 1, "a patrol that keeps farther off: pressed", #used)
leader_at_lever()
walked_by(t, 453, { a = 5, b = { x = 1 }, c = { x = 456, y = 56, tick = t, way = { 7, { x = "n" } } } })
ok, err = pcall(lever, 60, true, false)
expect(ok and #used >= 1, "rounds of another shape: no error, pressed", err)

-- Keli'dan at 0 0, we `gap` yards off, the aura on him or not.
local function burst(me, gap, on, stunned)
  start(NAMES[me])
  if me == 1 then
    memory.run = { n = 1, at = 1, last_fight = 0, pulls = 5, kills = 5, down = {} }
    memory.stop, memory.since, memory.phase, memory.plan, memory.anchor, memory.fighting = 4, 1990, "fight", "hold", { x = gap, y = 0, z = -24 }, 490
  end
  if on then auras[BOSS] = { { spell = 172, harmful = true }, { spell = 30940 } } end
  for k = 1, 16 do
    if me ~= 1 then
      if k == 1 then on_message("Ouldan", "in bf") end
      on_message("Ouldan", string.format("st fight 542 %.1f 0.0 -24.0 %s %.1f 0.0 -24.0 none 0 0 0", gap + 1, BOSS, gap + 1))
    end
    tick(2000 + k, me, gap, 0, -24, function(o)
      o.in_combat = true
      o.units[#o.units + 1] = { guid = BOSS, entry = 17377, name = "Keli'dan the Breaker", hostile = true, dead = false, health = 30000, max_health = 40000, x = 0, y = 0, z = -24,
        distance = gap, target = not stunned and guid(1) or nil, targeting_me = me == 1 and not stunned, in_combat = true, level = 63, unit_flags = 0x80000, npc_flags = 0, dynamic_flags = 0, faction = 16,
        power = 0, max_power = 0, moving = false }
    end)
  end
  local far = 0
  for _, w in ipairs(went) do if not w.at and w.y == 0 then far = math.max(far, w.x) end end
  return far, has("is about to burst")
end
local far, told = burst(1, 3, true)
expect(told and math.abs(far - 24) < 0.5, "the tank at three yards, Burning Nova on him: twenty-four yards out", far)
far, told = burst(2, 10, true)
expect(told and math.abs(far - 24) < 0.5, "the priest at ten: out too", far)
-- As it was in the game: the aura stuns him, he has no target (19:05:50, all five struck).
far, told = burst(1, 3, true, true)
expect(told and math.abs(far - 24) < 0.5, "he has no target meanwhile: the tank out all the same", far)
far, told = burst(3, 10, true, true)
expect(told and math.abs(far - 24) < 0.5, "and the mage", far)
far = burst(3, 25, true)
expect(far < 15, "the mage at 25: stays", far)
far, told = burst(1, 3, false)
expect(not told, "no such aura: fights on", far)
-- All fell to what the lever let loose, and are back half an hour later: the
-- cells are shut, the lever can be pressed: a new try, not "ten minutes since".
local L = "the lever of Broggok's cells"
leader_at_lever()
memory.chore = { name = L, begun = 0, tries = 1, walk = 0, first = 10, at = 10 }
t = t + 7200
lever(60, true, false)
expect(#used >= 1 and not has("ten minutes since"), "back after a wipe: pressed again", #used .. " " .. table.concat(said, " | "))
leader_at_lever()
memory.chore = { name = L, begun = t - 2500, tries = 1, walk = 0, first = t - 2401, at = t - 2401, last = t }
lever(8, true, false)
expect(#used == 0 and has("ten minutes since"), "ten minutes at it without a break: on, as before", #used .. " " .. table.concat(said, " | "))
-- The doors shut till Keli'dan is dead: no way planned through them (2026-12-25 19:04:30, into him from behind).
do
  local rings
  local function doors(n, down, objects, map)
    for _ = 1, n do
      t = t + 1
      tick(t, 1, 0, 15, -44, function(o) o.objects = objects or {} o.map = map or 542 memory.run.down = down or {} end)
    end
  end
  local function begin() leader_at_lever() rings = {} wb.avoid = function(l) rings[#rings + 1] = l end end
  begin() doors(8)
  expect(#rings == 1 and #rings[1] == 2 and math.abs(rings[1][2][1] - 260.4) < 1 and rings[1][1][3] == 12, "both doors made dear, once", #rings)
  doors(4, { [17377] = true })
  expect(#rings == 2 and #rings[2] == 0, "Keli'dan down: free", #rings)
  begin() doors(4) doors(4, nil, { { guid = "f1100000000000cc", entry = 181823, type = 0, name = "door", ready = false, distance = 60, x = 260, y = -126, z = -10 } }) doors(4)
  expect(#rings == 2 and #rings[2] == 0, "one of them seen open: both free, and it stays so", #rings)
  begin() doors(4) doors(4, nil, nil, 530)
  expect(#rings == 2 and #rings[2] == 0, "outside: free", #rings)
  begin() memory.shut_open, memory.shut_key = "x", 7
  local fine, why = pcall(doors, 4)
  expect(fine and #rings == 1, "memory of another shape: no error", why)
end
if bad > 0 then error("failed: " .. bad) end
