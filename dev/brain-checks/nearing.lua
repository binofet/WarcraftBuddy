-- A walk to a stop that gets no nearer is given up after thirty seconds,
-- whether the body stands or paces (dgh in Shadowfang Keep, 2026-12-23
-- 13:40 and 15:49: the body flipped between two floors, the route left
-- jumping from 36 to 55 yards every three seconds, ten minutes each time).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, kept, told, used, cast = {}, nil, {}, {}, {}
local none = function() end
local SPELLS = { [118] = "Polymorph", [12975] = "Last Stand", [2054] = "Heal" }
local function base(name, extra)
  said, kept, told, used, cast = {}, nil, {}, {}, {}
  local t = {
    name = name,
    log = function(s) said[#said + 1] = s end,
    keep = function(k) kept = k return true end, kept = function() return kept end,
    spellbook = function() return {} end, spell_count = function() return 0 end,
    services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end,
    creature = function() return { type = 7, rank = 1 } end,
    combo_points = function() return 0 end, cooldown = function() return 0 end, mounted = function() return false end,
    move_to = function() return true end, approach = function() return true end,
    tell = function(to, s) told[#told + 1] = to .. ": " .. s end,
    use_item = function(g) used[#used + 1] = g end,
    cast = function(id, g) cast[#cast + 1] = SPELLS[id] or id end,
    spell = function(id)
      return SPELLS[id] and { name = SPELLS[id], cost = 0, cost_percent = 0, power_type = 0, cooldown = 0, cast_time = 0, range = 30, range_min = 0,
                              range_friend = 0, effects = { 0, 0, 0 }, points = { 0, 0, 0 }, auras = { 0, 0, 0 }, targets = { 0, 0, 0 } } or nil
    end,
  }
  for k, v in pairs(extra or {}) do t[k] = v end
  wb = setmetatable(t, { __index = function() return none end })
  for k in pairs(inc) do inc[k] = nil end
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance stocks")
  memory.woke, memory.inside = "used", true
end
local function has(text) for _, s in ipairs(said) do if string.find(s, text, 1, true) then return s end end end
local function obs_of(tick, guid, class, extra)
  local o = { tick = tick, time = tick / 4, guid = guid, map = 34, x = 0, y = 0, z = 0, facing = 0,
              health = 900, max_health = 900, power = 300, max_power = 1000, power_type = class == 1 and 1 or 0, base_mana = 300,
              level = 25, class = class, money = 10000, free_slots = 20, items = {}, units = {}, party = {}, errands = {}, presses = {},
              auras = {}, objects = {}, in_combat = true, moving = false, move_remaining = 0, dead = false, ghost = false }
  for k, v in pairs(extra or {}) do o[k] = v end
  return o
end


local maxstop
local OLD
local function walk(ticks, at, skip)
  base("Ragdan")
  if OLD then memory.gave_up_at, memory.unstick = "x", 5 end
  on_input("instance sfk")
  memory.run = { n = 1, at = 0, last_fight = 0, pulls = 20, kills = 30, down = { [3914] = true } }
  memory.stop, memory.phase = 3, "walk"
  memory.on_map, memory.arrived = 33, 0
  local gave
  for tick = 1, ticks do
    if not (skip and skip(tick)) then
    local x, y, left, moving = at(tick)
    local o = obs_of(30000 + tick, "0000000000000156", 1, { map = 33, x = x, y = y, z = 77, in_combat = false, moving = moving,
                                                           move_remaining = left })
    for i, n in ipairs({ "Ragmir", "Ragtok", "Ragsyn", "Ragbol" }) do
      o.party[i] = { name = n, guid = string.format("%016X", 0x400 + i), unit = 100 + i, in_view = true, online = true, distance = 3,
                     x = x - 2, y = y, z = 77, health = 900, max_health = 900, power = 1500, max_power = 1500, power_type = 0,
                     level = 26, dead = false }
    end
    decide(o)
    maxstop = math.max(maxstop or 0, memory.stop)
    if not gave and has("no nearer to Razorclaw") then gave = tick end
    end
  end
  return gave
end

-- 1. Pacing between two floors: there and back every twelve ticks, the
-- route left 36 to 55 yards.
local gave = walk(400, function(tick)
  local leg = math.floor(tick / 12) % 2
  local f = (tick % 12) / 12
  local y = leg == 0 and 2233 - 14 * f or 2219 + 14 * f
  return -181, y, 55 - 19 * f, true
end)
expect(gave and gave < 200, "pacing, the route left no shorter: given up in about thirty seconds", tostring(gave) .. " " .. table.concat(said, " | "))
expect(has("walking, no nearer"), "and said as walking, not standing", has("no nearer") or "")

-- 2. A long way round: the straight gap grows (away from the stop) while
-- the route left shrinks: never given up.
gave = walk(300, function(tick)
  return -181 + 0.2 * tick, 2233 - 0.3 * tick, 140 - 0.4 * tick, true
end)
expect(not gave, "the long way round, the route shrinking: walked on", has("no nearer") or "")

-- 2a. A far stop planned a leg at a time (dg4h Wailing Caverns 22:58:35,
--     Lord Pythas): a short first leg, then a long one whose route left
--     starts above the first leg's best, the straight gap growing: walked on.
gave = walk(700, function(tick)
  local left = tick < 20 and 35 - 1.75 * tick or 1400 - 1.75 * (tick - 20)
  return -181 + 1.0 * tick, 2233 - 1.5 * tick, left, true
end)
expect(not gave, "a new leg, the route left long again, ground covered: walked on", has("no nearer") or "")

-- 2a2. Out and back beside itself (the way from Lord Cobrahn to Lord Pythas,
--      2026-12-26 07:05:59): 280 yards out, 280 back thirty yards aside, each
--      leg's route left the same: walked on.
gave = walk(330, function(tick)
  if tick <= 160 then return -181 + 1.75 * tick, 2233, 300, true end
  return 99 - 1.75 * (tick - 160), 2263, 300, true
end)
expect(not gave, "out and back beside itself: new ground, walked on", has("no nearer") or "")
-- ... and the same loop walked for ever is pacing too: given up.
gave = walk(1400, function(tick)
  local t = tick % 320
  if t <= 160 then return -181 + 1.75 * t, 2233, 300, true end
  return 99 - 1.75 * (t - 160), 2263, 300, true
end)
expect(gave and gave > 330 and gave < 520, "the same loop a second time: given up", gave)

-- 2b. A fight between (dga Gnomeregan 02:22:22, Thermaplugg given up one
--     second after a long rest): close in to 36 yards of route, then 300
--     ticks of something else, then on from 90 yards of route the fight left
--     us at, shrinking a yard every ten ticks: walked on.
gave = walk(560, function(tick)
  if tick <= 60 then return -181, 2233, 60 - 0.4 * tick, true end
  return -181 + 0.05 * (tick - 360), 2300, 90 - 0.1 * (tick - 360), true
end, function(tick) return tick > 60 and tick <= 360 end)
expect(not gave, "a fight between: the count and the best start afresh after it", has("no nearer") or "")

-- 3. Stuck pacing in one place for minutes (dgh, SFK 18:33-18:41: seven
-- bosses given up one a minute from the same spot): the second give-up
-- from there is ours, not the stop's: said, a step back, the first stop
-- taken back; not every stop of the run given up.
maxstop = 0
gave = walk(700, function(tick)
  local leg = math.floor(tick / 12) % 2
  local f = (tick % 12) / 12
  local y = leg == 0 and 2233 - 14 * f or 2219 + 14 * f
  return -181, y, 55 - 19 * f, true
end)
local n = 0 for _, s in ipairs(said) do if string.find(s, "stuck at ", 1, true) then n = n + 1 end end
expect(n >= 2 and has("back to stop 3") and maxstop <= 4 and memory.run.stuck == n,
       "stuck in one place: said, the first stop taken back, the run not given away", n .. " stuck, stop " .. maxstop .. " | " .. table.concat(said, " | "))
expect(has("at -181 22"), "the give-up line says where we stood", has("no nearer") or "")
-- 3b. Pacing there for good: after the fourth time the stops are given up
--     one by one and the run goes on past them, not round again.
OLD = nil
maxstop = 0
walk(4000, function(tick)
  local leg = math.floor(tick / 12) % 2
  local f = (tick % 12) / 12
  local y = leg == 0 and 2233 - 14 * f or 2219 + 14 * f
  return -181, y, 55 - 19 * f, true
end)
local m = 0 for _, s in ipairs(said) do if string.find(s, "stuck at ", 1, true) then m = m + 1 end end
expect(m == 3 and maxstop >= 8, "pacing for good: stuck said three times, then every stop given up once", m .. " stuck, stop " .. maxstop)
-- 3c. Two orders taking turns (dgh SFK 21:24: turned back every 8-10 s):
--     the stop walked to switched between Razorclaw and Silverlaine, 85
--     yards apart, each few seconds: said once, both callers named.
OLD = nil
base("Ragdan")
on_input("instance sfk")
memory.run = { n = 1, at = 0, last_fight = 0, pulls = 20, kills = 30, down = { [3914] = true } }
memory.phase, memory.on_map, memory.arrived = "walk", 33, 0
for tick = 1, 200 do
  memory.stop = (math.floor(tick / 16) % 2 == 0) and 3 or 4
  memory.nearing = nil
  local o = obs_of(30000 + tick, "0000000000000156", 1, { map = 33, x = -181, y = 2225, z = 77, in_combat = false, moving = false })
  for i, n in ipairs({ "Ragmir", "Ragtok", "Ragsyn", "Ragbol" }) do
    o.party[i] = { name = n, guid = string.format("%016X", 0x400 + i), unit = 100 + i, in_view = true, online = true, distance = 3,
                   x = -183, y = 2225, z = 77, health = 900, max_health = 900, power = 1500, max_power = 1500, power_type = 0, level = 26, dead = false }
  end
  decide(o)
end
local flips = 0 for _, l in ipairs(said) do if string.find(l, "orders taking turns: walk to stop", 1, true) then flips = flips + 1 end end
expect(flips >= 1 and flips <= 2 and has("then walk to stop"), "two orders taking turns: said at most once in thirty seconds, the callers named", flips .. " | " .. table.concat(said, " | "))

-- 3c2. The same, each switch a moment after a fight ends (the road to the
--      smith, 21:51: said at every fight's end): not said.
--     the stop walked to switched between Razorclaw and Silverlaine, 85
--     yards apart, each few seconds: said once, both callers named.
OLD = nil
base("Ragdan")
on_input("instance sfk")
memory.run = { n = 1, at = 0, last_fight = 0, pulls = 20, kills = 30, down = { [3914] = true } }
memory.phase, memory.on_map, memory.arrived = "walk", 33, 0
for tick = 1, 200 do
  memory.stop = (math.floor(tick / 16) % 2 == 0) and 3 or 4
  memory.nearing = nil
  local o = obs_of(30000 + tick, "0000000000000156", 1, { map = 33, x = -181, y = 2225, z = 77, in_combat = tick % 16 == 15, moving = false })
  for i, n in ipairs({ "Ragmir", "Ragtok", "Ragsyn", "Ragbol" }) do
    o.party[i] = { name = n, guid = string.format("%016X", 0x400 + i), unit = 100 + i, in_view = true, online = true, distance = 3,
                   x = -183, y = 2225, z = 77, health = 900, max_health = 900, power = 1500, max_power = 1500, power_type = 0, level = 26, dead = false }
  end
  decide(o)
end
local flips2 = 0 for _, l in ipairs(said) do if string.find(l, "orders taking turns: walk to stop", 1, true) then flips2 = flips2 + 1 end end
expect(flips2 == 0, "just after a fight: not said", flips2)

-- 3c3. One change of order and no going back (dga Gnomeregan 2026-12-24
--      17:41-17:50: a walk that became a withdrawal before a pull, said
--      five times in nine minutes): not said.
OLD = nil
base("Ragdan")
on_input("instance sfk")
memory.run = { n = 1, at = 0, last_fight = 0, pulls = 20, kills = 30, down = { [3914] = true } }
memory.phase, memory.on_map, memory.arrived = "walk", 33, 0
for tick = 1, 200 do
  memory.stop = tick < 40 and 3 or 4
  memory.nearing = nil
  local o = obs_of(30000 + tick, "0000000000000156", 1, { map = 33, x = -181, y = 2225, z = 77, in_combat = false, moving = false })
  for i, n in ipairs({ "Ragmir", "Ragtok", "Ragsyn", "Ragbol" }) do
    o.party[i] = { name = n, guid = string.format("%016X", 0x400 + i), unit = 100 + i, in_view = true, online = true, distance = 3,
                   x = -183, y = 2225, z = 77, health = 900, max_health = 900, power = 1500, max_power = 1500, power_type = 0, level = 26, dead = false }
  end
  decide(o)
end
local flips3 = 0 for _, l in ipairs(said) do if string.find(l, "orders taking turns", 1, true) then flips3 = flips3 + 1 end end
expect(flips3 == 0, "one change of order, no going back: not said", flips3 .. " | " .. table.concat(said, " | "))
memory.go_prev = "x"
expect(pcall(decide, obs_of(30300, "0000000000000156", 1, { map = 33, x = -181, y = 2225, z = 77, in_combat = false, moving = false })),
       "go_prev of another shape: no error")

-- 3d. Seeking a boss with a known place by the exit (dgh SFK 21:48:24: the
--     leader seeking Rethilgore walked to -235 2093, past the exit at -231
--     2105, and was out): that place is not sought.
OLD = nil
base("Ragdan", { spawns = function(entry) return entry == 3914 and { { x = -235.0, y = 2093.0, z = 77 }, { x = -252.1, y = 2123.1, z = 81.2 } } or {} end })
on_input("instance sfk")
memory.run = { n = 1, at = 0, last_fight = 0, pulls = 0, kills = 0, down = {} }
memory.stop, memory.phase, memory.await = 1, "walk", 80
memory.on_map, memory.arrived = 33, 0
for tick = 1, 8 do
  local o = obs_of(40000 + tick, "0000000000000156", 1, { map = 33, x = -252, y = 2123, z = 81, in_combat = false })
  for i, n in ipairs({ "Ragmir", "Ragtok", "Ragsyn", "Ragbol" }) do
    o.party[i] = { name = n, guid = string.format("%016X", 0x400 + i), unit = 100 + i, in_view = true, online = true, distance = 3,
                   x = -254, y = 2123, z = 81, health = 900, max_health = 900, power = 1500, max_power = 1500, power_type = 0, level = 26, dead = false }
  end
  decide(o)
end
local exitp, places = false, memory.seek and #memory.seek.points or 0
local sfk = include("instances").instances.sfk
for _, p in ipairs(memory.seek and memory.seek.points or {}) do
  if (p.x - sfk.exit.x) ^ 2 + (p.y - sfk.exit.y) ^ 2 < 225 then exitp = true end
end
expect(memory.seek and places > 0 and not exitp, "seeking: no place within 15 yards of the exit", places .. " places, by the exit: " .. tostring(exitp) .. " | " .. table.concat(said, " | "))

-- 3d2. Four known places all in one spot (dga Gnomeregan 14:56: "seeking
--      Viscous Fallout: 4 places", all within nine yards of the leader,
--      given up in seven seconds): rings at 35 and 70 yards are sought too.
OLD = nil
base("Ragdan", { spawns = function(entry) return entry == 3914 and { { x = -252, y = 2123, z = 81 }, { x = -253, y = 2124, z = 81 },
                                                                      { x = -251, y = 2122, z = 81 }, { x = -252, y = 2125, z = 81 } } or {} end })
on_input("instance sfk")
memory.run = { n = 1, at = 0, last_fight = 0, pulls = 0, kills = 0, down = {} }
memory.stop, memory.phase, memory.await = 1, "walk", 80
memory.on_map, memory.arrived = 33, 0
for tick = 1, 40 do
  local o = obs_of(41000 + tick, "0000000000000156", 1, { map = 33, x = -252, y = 2123, z = 81, in_combat = false })
  for i, n in ipairs({ "Ragmir", "Ragtok", "Ragsyn", "Ragbol" }) do
    o.party[i] = { name = n, guid = string.format("%016X", 0x400 + i), unit = 100 + i, in_view = true, online = true, distance = 3,
                   x = -254, y = 2123, z = 81, health = 900, max_health = 900, power = 1500, max_power = 1500, power_type = 0, level = 26, dead = false }
  end
  decide(o)
end
local gave = false
for _, l in ipairs(said) do if string.find(l, "at any of its places, going on", 1, true) then gave = true end end
expect(memory.seek and #memory.seek.points >= 10 and not gave and memory.stop == 1, "four places in one spot: rings sought, not given up in ten seconds",
       tostring(memory.seek and #memory.seek.points) .. " | " .. table.concat(said, " | "))
-- 3d2b. A boss of an earlier stop, not found at its places, seen alive as
--      we pass (Kresh swims: dg4a 2026-12-25 05:24 "no Kresh at any of its
--      places, going on", and no way back to him from the run's end): back
--      for it now, sought where it was seen, once a boss a run; then on from
--      the stop we were at. Seen only by the long look (wb.foes, 150 yards)
--      counts too; one already down, or a stop still ahead, does not.
local function passing(opt)
  base("Ragdan", { friendly = function() return false end,
                   foes = function() return opt.far and { { guid = "f130000f4a000001", entry = 3914, dead = false, health = 1400, max_health = 1400,
                                                          distance = 120, x = -132, y = 2123, z = 81, hostile = false } } or {} end })
  on_input("instance sfk")
  memory.run = { n = 1, at = 0, last_fight = 0, pulls = 5, kills = 8, down = opt.down and { [3914] = true } or {} }
  memory.stop, memory.phase = opt.stop or 3, "walk"
  memory.on_map, memory.arrived = 33, 0
  for tick = 1, opt.ticks or 24 do
    local o = obs_of(45000 + tick, "0000000000000156", 1, { map = 33, x = -252, y = 2123, z = 81, in_combat = false })
    for i, n in ipairs({ "Ragmir", "Ragtok", "Ragsyn", "Ragbol" }) do
      o.party[i] = { name = n, guid = string.format("%016X", 0x400 + i), unit = 100 + i, in_view = true, online = true, distance = 3,
                     x = -254, y = 2123, z = 81, health = 900, max_health = 900, power = 1500, max_power = 1500, power_type = 0, level = 26, dead = false }
    end
    if opt.near then
      o.units[#o.units + 1] = { guid = "f130000f4a000001", entry = 3914, name = "Rethilgore", hostile = false, faction = 7, unit_flags = 0, dead = false,
                                is_player = false, health = 1400, max_health = 1400, level = 20, distance = 45, x = -207, y = 2123, z = 81 }
    end
    decide(o)
  end
  local n = 0
  for _, l in ipairs(said) do if string.find(l, "seen in passing", 1, true) then n = n + 1 end end
  return n
end
local seen_n = passing({ near = true })
expect(seen_n == 1 and memory.stop == 1 and memory.run.resume == 3 and memory.run.backing == 1,
       "an earlier stop's boss in view as we pass: back for it, the stop we were at kept", seen_n .. " stop " .. tostring(memory.stop) .. " | " .. table.concat(said, " | "))
seen_n = passing({ far = true })
expect(seen_n == 1 and memory.stop == 1 and type(memory.seek) == "table" and memory.seek.points[1] and memory.seek.points[1].x == -132,
       "seen only by the long look, 120 yards: back for it, sought where it was seen", seen_n .. " | " .. table.concat(said, " | "))
seen_n = passing({ near = true, down = true })
expect(seen_n == 0 and memory.stop == 3, "its boss already down: nothing", seen_n)
seen_n = passing({ near = true, stop = 1 })
expect(seen_n == 0, "the stop we are walking to: not this rule's", seen_n)
do
  passing({ near = true })
  memory.run.resume, memory.run.passed = "x", "y"
  memory.stop = 2
  local ok, err = true, nil
  for tick = 1, 12 do
    if ok then ok, err = pcall(decide, obs_of(46000 + tick, "0000000000000156", 1, { map = 33, x = -252, y = 2123, z = 81, in_combat = false })) end
  end
  expect(ok and memory.run.resume == nil and type(memory.run.back) == "table", "values of another shape for the way back: no error, the run's end as before", tostring(err) .. " " .. tostring(memory.stop))
end
-- 3d2c. Seen, and gone on along its round by the time we are there: waited
--      for where we saw it, four minutes, then on (Kresh, 2026-12-25 12:19).
do
  local function gone_on(seen, ticks, back_at, round)
    base("Ragdan", { friendly = function() return false end })
    on_input("instance sfk")
    memory.run = { n = 1, at = 0, last_fight = 0, pulls = 5, kills = 8, down = {}, passed = { true, true } }
    memory.stop, memory.phase = 1, "walk"
    memory.on_map, memory.arrived = 33, 0
    include("instances").instances.sfk.stops[1].round = round
    memory.seek = { stop = 1, since = 47000, found = seen, points = { { x = -252, y = 2123, z = 81 } } }
    for tick = 1, ticks do
      local o = obs_of(47000 + tick, "0000000000000156", 1, { map = 33, x = -252, y = 2123, z = 81, in_combat = false })
      for i, n in ipairs({ "Ragmir", "Ragtok", "Ragsyn", "Ragbol" }) do
        o.party[i] = { name = n, guid = string.format("%016X", 0x400 + i), unit = 100 + i, in_view = true, online = true, distance = 3,
                       x = -254, y = 2123, z = 81, health = 900, max_health = 900, power = 1500, max_power = 1500, power_type = 0, level = 26, dead = false }
      end
      if back_at and tick >= back_at then
        o.units[#o.units + 1] = { guid = "f130000f4a000001", entry = 3914, name = "Rethilgore", hostile = false, faction = 7, unit_flags = 0, dead = false,
                                  is_player = false, health = 1400, max_health = 1400, level = 20, distance = 45, x = -207, y = 2123, z = 81 }
      end
      decide(o)
    end
    local waits, left, still = 0, 0, 0
    for _, l in ipairs(said) do
      if string.find(l, "has gone on: waiting for it", 1, true) then waits = waits + 1 end
      if string.find(l, "no Rethilgore", 1, true) and string.find(l, "going on", 1, true) then left = left + 1 end
      if string.find(l, "standing still", 1, true) then still = still + 1 end
    end
    include("instances").instances.sfk.stops[1].round = nil
    return waits, left, still
  end
  local waits, left, still = gone_on(true, 900)
  expect(waits == 1 and left == 0 and still == 0 and memory.stop == 1, "seen and gone on: waited for, said once", waits .. " " .. left .. " stop " .. tostring(memory.stop))
  waits, left = gone_on(true, 1000)
  expect(waits == 1 and left == 1 and memory.stop > 1, "four minutes and not back: on", waits .. " " .. left .. " stop " .. tostring(memory.stop))
  waits, left = gone_on(nil, 20)
  expect(waits == 0 and left == 1 and memory.stop > 1, "never seen: on at once, as before", waits .. " " .. left)
  -- Never seen, but its row says it walks a round (Kresh, 526 yards in three
  -- and a half minutes; dg3h 13:48:12 went on after one): waited for as well.
  local function unseen()
    local n = 0
    for _, l in ipairs(said) do if string.find(l, "walks a round and is not here now", 1, true) then n = n + 1 end end
    return n
  end
  waits, left, still = gone_on(nil, 900, nil, true)
  expect(unseen() == 1 and left == 0 and still == 0 and memory.stop == 1, "never seen, a round in its row: waited for, said once", unseen() .. " " .. left .. " " .. still)
  waits, left = gone_on(nil, 1000, nil, true)
  expect(unseen() == 1 and left == 1 and memory.stop > 1, "four minutes and it never came: on", unseen() .. " " .. left)
  waits, left = gone_on(nil, 900, 850, true)
  expect(unseen() == 1 and left == 0 and memory.seek and memory.seek.found, "it comes by after three and a half minutes: found", unseen() .. " " .. left)
  waits, left = gone_on(true, 200, 150)
  expect(waits == 1 and left == 0 and memory.stop == 1 and memory.seek, "it comes by again: gone to, not given up", waits .. " " .. left)
end
-- 3d3. The stop's boss in sight but no enemy (Kresh, faction 7, 2026-12-25:
--      "no Kresh at any of its places" four runs, the turtle forty yards
--      off): found, and struck by the leader at four yards. One of a
--      friendly faction, or one nothing can hit, is neither.
local function neutral_boss(friendly, flags, distance)
  local struck = {}
  base("Ragdan", { spawns = function(entry) return entry == 3914 and { { x = -252, y = 2123, z = 81 } } or {} end,
                   friendly = function() return friendly end, attack = function(g) struck[#struck + 1] = g end })
  on_input("instance sfk")
  memory.run = { n = 1, at = 0, last_fight = 0, pulls = 0, kills = 0, down = {} }
  memory.stop, memory.phase, memory.await = 1, "walk", 80
  memory.on_map, memory.arrived = 33, 0
  for tick = 1, 40 do
    local o = obs_of(43000 + tick, "0000000000000156", 1, { map = 33, x = -252, y = 2123, z = 81, in_combat = false })
    for i, n in ipairs({ "Ragmir", "Ragtok", "Ragsyn", "Ragbol" }) do
      o.party[i] = { name = n, guid = string.format("%016X", 0x400 + i), unit = 100 + i, in_view = true, online = true, distance = 3,
                     x = -254, y = 2123, z = 81, health = 900, max_health = 900, power = 1500, max_power = 1500, power_type = 0, level = 26, dead = false }
    end
    o.units[#o.units + 1] = { guid = "f130000f4a000001", entry = 3914, name = "Rethilgore", hostile = false, faction = 7, unit_flags = flags, dead = false,
                              is_player = false, health = 1400, max_health = 1400, level = 20, distance = distance, x = -252 + distance, y = 2123, z = 81 }
    decide(o)
  end
  local found = false
  for _, l in ipairs(said) do if string.find(l, "found Rethilgore", 1, true) then found = true end end
  return found, #struck
end
local found, hits = neutral_boss(false, 0, 4)
expect(found and hits >= 1 and hits <= 6, "a boss that is no enemy, four yards off: found and struck, a press every two seconds", tostring(found) .. " " .. hits)
found, hits = neutral_boss(false, 0, 30)
expect(found and hits == 0, "thirty yards off: found, walked to, not struck yet", tostring(found) .. " " .. hits)
-- Dead, it is counted like any boss: "boss down", and the stop is done.
do
  base("Ragdan", { spawns = function(entry) return entry == 3914 and { { x = -252, y = 2123, z = 81 } } or {} end, friendly = function() return false end })
  on_input("instance sfk")
  memory.run = { n = 1, at = 0, last_fight = 0, pulls = 0, kills = 0, down = {} }
  memory.stop, memory.phase, memory.await = 1, "walk", 80
  memory.on_map, memory.arrived = 33, 0
  for tick = 1, 20 do
    local o = obs_of(44000 + tick, "0000000000000156", 1, { map = 33, x = -252, y = 2123, z = 81, in_combat = false })
    o.units[#o.units + 1] = { guid = "f130000f4a000001", entry = 3914, name = "Rethilgore", hostile = false, faction = 7, unit_flags = 0, dead = true,
                              is_player = false, health = 0, max_health = 1400, level = 20, distance = 4, x = -248, y = 2123, z = 81 }
    decide(o)
  end
  local down = false
  for _, l in ipairs(said) do if string.find(l, "boss down Rethilgore", 1, true) then down = true end end
  expect(down and memory.run.down[3914] == true, "a boss that was no enemy, dead: counted, boss down", table.concat(said, " | "))
end
found, hits = neutral_boss(true, 0, 4)
expect(not found and hits == 0, "one of a friendly faction: not found, not struck", tostring(found) .. " " .. hits)
found, hits = neutral_boss(false, 0x2, 4)
expect(not found and hits == 0, "one that cannot be attacked: not found, not struck", tostring(found) .. " " .. hits)

-- 3e. Input "trace": each order said with its caller, for a minute only.
OLD = nil
base("Ragdan")
on_input("instance sfk")
memory.run = { n = 1, at = 0, last_fight = 0, pulls = 20, kills = 30, down = { [3914] = true } }
memory.phase, memory.on_map, memory.arrived, memory.stop = "walk", 33, 0, 3
local function tick_at(t)
  local o = obs_of(50000 + t, "0000000000000156", 1, { map = 33, x = -181, y = 2225, z = 77, in_combat = false, moving = false })
  for i, n in ipairs({ "Ragmir", "Ragtok", "Ragsyn", "Ragbol" }) do
    o.party[i] = { name = n, guid = string.format("%016X", 0x400 + i), unit = 100 + i, in_view = true, online = true, distance = 3,
                   x = -183, y = 2225, z = 77, health = 900, max_health = 900, power = 1500, max_power = 1500, power_type = 0, level = 26, dead = false }
  end
  decide(o)
end
tick_at(1)
on_input("trace")
for t = 2, 40 do tick_at(t) end
local traced = has("trace: walk to stop 3 to -203 2258")
local before = #said
for t = 300, 340 do tick_at(t) end
local later = 0 for i = before + 1, #said do if string.find(said[i], "trace:", 1, true) then later = later + 1 end end
expect(traced and later == 0, "trace: the orders said with their caller, and not after a minute", tostring(traced) .. " | later " .. later)

-- 3f. A stop across water the way on foot does not reach (Lady Sarevess,
--     dgh BFD 08:09): standing at the edge 30 s, across the water to the deep
--     water nearest the stop on the line to it, then on foot; given up only
--     after two such tries.
do
  local swam
  local water = function(x, y, z) if y > 2238 and y < 2252 then return 6, z + 3, z - 3 end end   -- a lake 6-20 yards before the stop
  local real_base = base
  base = function(name, extra)
    extra = extra or {}
    extra.water = water
    extra.swim_to = function(x, y, z) swam = { x = x, y = y, z = z } return true end
    real_base(name, extra)
  end
  local function at() return -202.6, 2233, 25, false end   -- 25 yards short, standing
  gave = walk(200, at)
  expect(not gave and swam and swam.y > 2238 and swam.y < 2252 and (2258 - swam.y) <= 9 and has("no way on foot to Razorclaw the Butcher: across the water"),
         "a stop across water: swum to the deep water nearest it, not given up", tostring(swam and swam.y) .. " | " .. table.concat(said, " | "))
  gave = walk(900, at)
  expect((gave ~= nil or has("giving up Razorclaw")) and select(2, table.concat(said, "|"):gsub("no way on foot to Razorclaw", "")) == 2, "two swims and still no nearer: given up", table.concat(said, " | "))
  base = real_base
end
-- 3g. Water by the stop, and we 300 yards from it: farther than one swim
--     goes (the client: "not swimming: over 200 yd"). Not swum to; round by the
--     water about us (Guxdan's five, Blackfathom, 2026-12-26 17:21:59: 606
--     yards "across the water" to Old Serra'kis, refused, and he was given up).
do
  local far, nearest = 0, nil
  local function wet(x, y) return (y > 2238 and y < 2252) or (x > -220 and x < -185 and y > 1945 and y < 1990) end
  local water = function(x, y, z) if wet(x, y) and z < 67 then return 6, 66, 60 end end
  local real_base = base
  base = function(name, extra)
    extra = extra or {}
    extra.water = water
    extra.swim_to = function(x, y, z)
      if y > 2200 then far = far + 1 return false, "not swimming: over 200 yd" end
      nearest = y
      return true
    end
    real_base(name, extra)
  end
  gave = walk(260, function() return -202.6, 1958, 300, false end)
  expect(far == 0 and not has("across the water to") and has("round by the water") and nearest and nearest < 1990,
         "water by the stop 290 yards off: not one swim, round by the water about us", far .. " | " .. tostring(nearest) .. " | " .. table.concat(said, " | "))
  base = real_base
end
-- 3h. The lake 12 yards under the line's height (dgh BFD 10:09; Thrall at
--     -421 261: dry 2 yards over the surface): found asking downward, swum to
--     at its surface.
do
  local swam
  local water = function(x, y, z) if y > 2238 and y < 2252 and z < 67 then return 6, 66, 60 end end   -- dry from a yard over the surface
  local real_base = base
  base = function(name, extra)
    extra = extra or {}
    extra.water = water
    extra.swim_to = function(x, y, z) swam = { x = x, y = y, z = z } return true end
    real_base(name, extra)
  end
  gave = walk(200, function() return -202.6, 2233, 25, false end)
  expect(not gave and swam and swam.z == 66 and has("across the water"), "a lake 12 yards under the line: found asking downward, swum at its surface",
         tostring(swam and swam.z) .. " | " .. table.concat(said, " | "))
  base = real_base
end
-- 3i. A lake shaped as a U, the straight line to the stop all dry (dgh BFD
--     11:31, Lady Sarevess; Thrall's grid at 11:40): the water about us
--     flooded out, and swum round by it, cell after cell, to the cell
--     nearest the stop.
do
  local swims = {}
  local function wet(x, y)
    return (y > 2213 and y < 2228 and x > -235 and x < -185)        -- south arm, under us
        or (x > -235 and x < -215 and y > 2213 and y < 2278)        -- west arm
        or (y > 2260 and y < 2278 and x > -235 and x < -195)        -- north arm, by the stop
  end
  local water = function(x, y, z) if wet(x, y) and z < 67 then return 6, 66, 60 end end
  local real_base = base
  base = function(name, extra)
    extra = extra or {}
    extra.water = water
    extra.swim_to = function(x, y, z) swims[#swims + 1] = { x = x, y = y, z = z } return true end
    real_base(name, extra)
  end
  gave = walk(260, function() return -202.6, 2233, 25, false end)
  local ld = memory.landing
  local route = type(ld) == "table" and ld.route
  local last = route and route[#route]
  local first = swims[1]
  expect(not gave and route and #route >= 4 and last and math.abs(last.x + 202.6) < 1 and math.abs(last.y - 2263) < 1
         and first and wet(first.x, first.y) and first.y < 2230 and has("round by the water"),
         "a lake shaped as a U, the line dry: flooded, and swum round by it to the cell by the stop",
         (route and #route or "-") .. " cells; first " .. (first and string.format("%.0f %.0f", first.x, first.y) or "-") .. " | " .. table.concat(said, " | "))
  -- In deep water ourselves: the way by water is looked for before the water
  -- rule takes us back to the ground (dg4h, 2026-12-25 17:06:32-17:10).
  do
    local wet_base = base
    base = function(name, extra)
      extra = extra or {}
      extra.swimming = function() return true end
      wet_base(name, extra)
    end
    walk(100, function(t)
      if t == 1 then memory.ground = { x = -202.6, y = 2253, z = 77, map = 33 } end
      return -202.6, 2233, 0, false
    end)
    expect(has("no way on foot to Razorclaw"), "standing in the water: the way by water is looked for within fifteen seconds", table.concat(said, " | "))
    base = wet_base
  end
  -- Both crossings spent: not a third at once, but two more when we are sent
  -- back to it later (dg4h, Lady Sarevess, 2026-12-25 16:55).
  local function spent(ago)
    walk(260, function(t)
      if t == 1 then memory.landing = { x = 0, y = 0, z = 0, stop = 3, run = 1, tries = 2, tick = 30001 - ago } end
      return -202.6, 2233, 25, false
    end)
    local n = 0
    for _, t in ipairs(said) do if string.find(t, "no way on foot to Razorclaw", 1, true) then n = n + 1 end end
    return n
  end
  local soon, later = spent(300), spent(3000)
  expect(soon == 0 and later > 0, "two crossings tried: none more at once, again after ten minutes", soon .. " " .. later)
  base = real_base
end
-- 3j. The same lake with wb.path_from, "planning" once for each question:
--     the shore nearest the stop has only a partial way to it, the next a
--     whole one: that one is swum to.
do
  local swims, asked, pending = {}, 0, {}
  local function wet(x, y)
    return (y > 2213 and y < 2228 and x > -235 and x < -185)
        or (x > -235 and x < -215 and y > 2213 and y < 2278)
        or (y > 2260 and y < 2278 and x > -235 and x < -195)
  end
  local water = function(x, y, z) if wet(x, y) and z < 67 then return 6, 66, 60 end end
  -- One slot, as the client's: "planning" for two ticks, and a question
  -- for another pair forgets the one before (Thrall, 11:50).
  local slot, since, now
  local path_from = function(fx, fy)
    local key = string.format("%.0f:%.0f", fx, fy)
    if slot ~= key then slot, since = key, now return nil, "planning" end
    if now - since < 2 then return nil, "planning" end
    slot = nil
    asked = asked + 1
    -- A wall between the stop and all but the north arm's west end.
    if fy < 2260 or math.abs(fx + 202.6) < 1 then return { points = {}, length = 30, partial = true } end
    return { points = {}, length = 15, partial = false }
  end
  local real_base = base
  base = function(name, extra)
    extra = extra or {}
    extra.water = water
    extra.path_from = path_from
    extra.swim_to = function(x, y, z) swims[#swims + 1] = { x = x, y = y, z = z } return true end
    real_base(name, extra)
  end
  gave = walk(300, function(tick) now = tick return -202.6, 2233, 25, false end)
  local ld = memory.landing
  local route = type(ld) == "table" and ld.route
  local last = route and route[#route]
  expect(not gave and route and last and math.abs(last.x + 202.6) > 5 and last.y > 2260 and asked >= 2 and has("a whole way from its shore"),
         "the same lake with wb.path_from: the shore with a whole way swum to, not the nearest",
         asked .. " asked; last " .. (last and string.format("%.0f %.0f", last.x, last.y) or "-") .. " | " .. table.concat(said, " | "))
  base = real_base
end
-- 3k. wb.path_from never answering: after some ten seconds, the nearest
--     cell in a straight line, as without it.
do
  local swims = {}
  local function wet(x, y)
    return (y > 2213 and y < 2228 and x > -235 and x < -185)
        or (x > -235 and x < -215 and y > 2213 and y < 2278)
        or (y > 2260 and y < 2278 and x > -235 and x < -195)
  end
  local real_base = base
  base = function(name, extra)
    extra = extra or {}
    extra.water = function(x, y, z) if wet(x, y) and z < 67 then return 6, 66, 60 end end
    extra.path_from = function() return nil, "planning" end
    extra.swim_to = function(x, y, z) swims[#swims + 1] = { x = x, y = y, z = z } return true end
    real_base(name, extra)
  end
  gave = walk(300, function() return -202.6, 2233, 25, false end)
  local ld = memory.landing
  local last = type(ld) == "table" and ld.route and ld.route[#ld.route]
  expect(not gave and last and math.abs(last.x + 202.6) < 1 and math.abs(last.y - 2263) < 1 and has("no whole way known after ten seconds"),
         "wb.path_from never answering: the nearest after ten seconds", table.concat(said, " | "))
  base = real_base
end
-- 3l. Landed, and on the walk from there: not called back to the landing
--     three yards on (dg4h, Blackfathom, 2026-12-25 19:40:39).
do
  local back
  local real_base = base
  base = function(name, extra)
    extra = extra or {}
    extra.water = function(x, y, z) if z < 80 then return 6, 77, 60 end end
    extra.swim_to = function(x, y) if math.abs(x + 202.6) < 1 and math.abs(y - 2233) < 1 then back = (back or 0) + 1 end return true end
    real_base(name, extra)
  end
  local function crossing(reached)
    back = nil
    walk(20, function(t)
      if t == 1 then memory.landing = { x = -202.6, y = 2233, z = 77, stop = 3, run = 1, tries = 1, tick = 30000 } end
      return -202.6, (reached and t <= 4) and 2233 or 2241, 25, false
    end)
    return back or 0
  end
  local n = crossing(false)
  expect(n > 0, "not there yet: to the landing", n)
  n = crossing(true)
  expect(n == 0, "landed and eight yards on: not back to it", n)
  base = real_base
end
-- 3g. No water on the way: given up after thirty seconds, as before.

gave = walk(200, function() return -202.6, 2233, 25, false end)
expect(gave and not has("across the water"), "no water on the way: given up as before", table.concat(said, " | "))

-- 4. Values of another shape in the new keys: no error.
OLD = true
local ok, err = pcall(walk, 200, function(tick) return -181, 2233, 55, true end)
expect(ok, "values of another shape: no error", tostring(err))
-- B. The stops done and one boss not down: gone back for once, then out.
OLD = nil
base("Ragdan")
on_input("instance sfk")
do
  local data = include("instances")
  local stops = data.instances.sfk.stops
  local down, miss = {}, nil
  for i, st in ipairs(stops) do if st.boss then if i == 3 then miss = st else down[st.boss] = true end end end
  memory.run = { n = 1, at = 0, last_fight = 0, pulls = 20, kills = 30, down = down }
  memory.stop, memory.phase, memory.on_map, memory.arrived = #stops + 1, "walk", 33, 0
  local function tick_at(t, x)
    local o = obs_of(40000 + t, "0000000000000156", 1, { map = 33, x = x, y = 2225, z = 77, in_combat = false, moving = true, move_remaining = 50 })
    for i, n in ipairs({ "Ragmir", "Ragtok", "Ragsyn", "Ragbol" }) do
      o.party[i] = { name = n, guid = string.format("%016X", 0x400 + i), unit = 100 + i, in_view = true, online = true, distance = 3,
                     x = x - 2, y = 2225, z = 77, health = 900, max_health = 900, power = 1500, max_power = 1500, power_type = 0, level = 26, dead = false }
    end
    decide(o)
  end
  tick_at(1, -181) tick_at(2, -181)
  expect(miss and has("back for " .. miss.name) and memory.stop == 3, "the stops done, one boss not down: back for it", tostring(memory.stop) .. " | " .. table.concat(said, " | "))
  -- Given up there again (standing, no nearer): out, and not asked a second time.
  for t = 3, 400 do tick_at(t, -181) end
  local n = 0 for _, l in ipairs(said) do if string.find(l, "back for ", 1, true) then n = n + 1 end end
  expect(n == 1 and memory.phase == "leave", "given up again: out, gone back for once only", n .. " " .. tostring(memory.phase) .. " | " .. table.concat(said, " | "))
  -- A kept value of another shape: no error.
  memory.run.back, memory.run.backing = "x", "y"
  memory.stop = #stops + 1
  expect(pcall(tick_at, 401, -181), "run.back of another shape: no error", "")
end
-- 3m. A nook with a pool of its own, the lake that leads to the stop fifty
--     yards back on our trail (dg4h, Blackfathom, 2026-12-25 20:41:59): back
--     to it, and round by it. No such water behind us: given up as before.
local function nook(lake, shape)
  local function wet(x, y)
    if x > -218 and x < -208 and y > 2225 and y < 2240 then return true end      -- the pool
    return lake and ((y > 2140 and y < 2172 and x > -265 and x < -185) or (x > -265 and x < -242 and y > 2140 and y < 2280)
                     or (y > 2262 and y < 2280 and x > -265 and x < -195))
  end
  local swims, real_base = {}, base
  base = function(name, extra)
    extra = extra or {}
    extra.water = function(x, y, z) if wet(x, y) and z < 67.5 then return 6, 66, 60 end end
    extra.swim_to = function(x, y, z) swims[#swims + 1] = { x = x, y = y } return true end
    real_base(name, extra)
  end
  local x, y, started = -202.6, 2233, nil
  gave = walk(700, function(t)
    if t == 20 then
      memory.trail = { map = 33 }
      for k = 0, 14 do memory.trail[k + 1] = { x = -202.6, y = 2175 + 4 * k, z = 68 } end
      if shape then memory.other_shore, memory.unstick = { 1 }, { to = 3, shore = true } end
    end
    local u = memory.unstick
    local moving = false
    if type(u) == "table" and type(u.to) == "table" and u.shore and math.abs(u.to.y - y) > 1 then
      y, moving = y + (u.to.y > y and 1 or -1), true
    end
    return x, y, 25, moving
  end)
  base = real_base
  return swims[1], wet
end
local first = nook(true)
expect(has("back 5") and has("to the other water"), "a pool that leads nowhere: back to the other water, said", table.concat(said, " | "))
expect(first and first.y < 2175 and has("round by the water"), "and round by it", (first and first.x .. " " .. first.y or "-") .. " " .. table.concat(said, " | "))
nook(false)
expect(not has("to the other water") and gave, "no other water behind us: given up as before", table.concat(said, " | "))
expect(pcall(nook, true, true), "memory of another shape: no error", "")
if bad > 0 then error("failed: " .. bad) end
