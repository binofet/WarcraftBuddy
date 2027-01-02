-- The dungeon party's leader, outside, on the way to the meeting place at the
-- door with a goal set: it walks. (bb19264: a goal once made clear() return at
-- once every tick, and the party stood still for 25 minutes.) Then: standing
-- still for a minute with nothing to wait for is said and acted on.
-- dungeon/party.lua against a stand-in for the harness.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

local moves, said = {}, {}
local none = function() end
wb = setmetatable({
  name = "Ragdan",
  move_to = function(x, y, z) moves[#moves + 1] = { x = x, y = y, z = z } return true end,
  log = function(text) said[#said + 1] = text end,
  spellbook = function() return {} end, spell_count = function() return 0 end,
  services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end,
}, { __index = function() return none end })
memory = { shop = false }
assert(loadfile(BRAINS .. "/dungeon/party.lua"))()

-- 100 yards short of the Wailing Caverns meeting place, alone, nothing about.
local function at(tick, x, y)
  return { tick = tick, time = tick / 4, guid = "0000000000000156", map = 1, x = x, y = y, z = 16.1, facing = 0,
           health = 900, max_health = 900, power = 0, max_power = 100, power_type = 1, level = 20, class = 1,
           money = 10000, free_slots = 20, items = {}, units = {}, party = {}, errands = {}, presses = {}, auras = {},
           in_combat = false, moving = false, move_remaining = 0, dead = false, ghost = false }
end
for tick = 1, 40 do decide(at(tick, -740.1, -2314.2)) end
local last = moves[#moves]
expect(last ~= nil and math.abs(last.x + 740.1) < 6 and math.abs(last.y + 2214.2) < 6,
       "the leader with a goal walks to it", last and string.format("%.0f %.0f", last.x, last.y) or "no move")

-- It does not get there (the stand-in never moves it): after a minute it says
-- it has stalled and sets off again.
local function stalls() local n = 0 for _, t in ipairs(said) do if string.find(t, "stalled:") then n = n + 1 end end return n end
for tick = 41, 300 do decide(at(tick, -740.1, -2314.2)) end
expect(stalls() == 1, "standing a minute on the way is said once", stalls())
local before = #moves
for tick = 301, 340 do decide(at(tick, -740.1, -2314.2)) end
expect(#moves > before, "and it sets off again", #moves - before)

-- At the door, waiting for one who is not in the party yet: a named reason,
-- not a stall.
said, moves = {}, {}
memory = { shop = false }
for k in pairs(inc) do inc[k] = nil end
assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
for tick = 1, 400 do
  memory.heard.ragmir = { time = tick / 4, map = 1, role = "healer", close = true }
  decide(at(tick, -740.1, -2214.2))
end
local waiting = false
for _, t in ipairs(said) do if string.find(t, "at the door, waiting: ragmir") then waiting = true end end
expect(waiting, "it waits at the door for ragmir", table.concat(said, " | "))
expect(stalls() == 0, "waiting at the door for a member is not a stall", stalls())

-- At the door with three, the fourth already inside: not waited for out
-- here, we go in to them (dgh Gnomeregan 2026-12-24 17:40-17:44: "at the
-- door, waiting: ragsyn elsewhere" three minutes, Ragsyn alone inside).
do
  local function door_scene(inside_map)
    said, moves = {}, {}
    memory = { shop = false }
    for k in pairs(inc) do inc[k] = nil end
    assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
    local names = { "Ragmir", "Ragtok", "Ragbol", "Ragsyn" }
    for tick = 1, 400 do
      local o = at(tick, -740.1, -2214.2)
      for i, n in ipairs(names) do
        local out = n ~= "Ragsyn"
        o.party[i] = { name = n, guid = string.format("%016X", 0x200 + i), unit = i, in_view = out, online = true, distance = out and 3 or 0,
                       x = o.x - 2, y = o.y, z = o.z, health = 900, max_health = 900, power = 900, max_power = 900, power_type = 0, level = 20, dead = false }
        memory.heard[string.lower(n)] = { time = tick / 4, map = out and 1 or inside_map, role = n == "Ragmir" and "healer" or "dps", close = out }
      end
      decide(o)
    end
    local t = table.concat(said, " | ")
    return string.find(t, "waiting: ragsyn elsewhere", 1, true) ~= nil, string.find(t, "in: entering", 1, true) ~= nil, t
  end
  local resets = 0
  wb.reset_instances = function() resets = resets + 1 end
  local waits, enters, t = door_scene(43)
  expect(not waits and enters, "the fourth already inside: not waited for, we go in", t)
  expect(resets == 0, "one of ours inside: no reset sent", resets)
  -- All at the door outside: the leader resets the instances once, then in
  -- (dg4h 2026-12-25: a filmed run through a cave cleared the run before).
  local function fresh(setup, inside_until)
    resets = 0
    said, moves = {}, {}
    memory = { shop = false }
    for k in pairs(inc) do inc[k] = nil end
    assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
    if setup then setup() end
    for tick = 1, 200 do
      local o = at(tick, -740.1, -2214.2)
      for i, n in ipairs({ "Ragmir", "Ragtok", "Ragbol", "Ragsyn" }) do
        o.party[i] = { name = n, guid = string.format("%016X", 0x200 + i), unit = i, in_view = true, online = true, distance = 3,
                       x = o.x - 2, y = o.y, z = o.z, health = 900, max_health = 900, power = 900, max_power = 900, power_type = 0, level = 20, dead = false }
        memory.heard[string.lower(n)] = { time = tick / 4, map = (n == "Ragsyn" and tick < (inside_until or 0)) and 43 or 1, role = n == "Ragmir" and "healer" or "dps", close = true }
      end
      decide(o)
    end
    local t = table.concat(said, " | ")
    return string.find(t, "in: entering", 1, true) ~= nil, t
  end
  local went, t2 = fresh()
  expect(resets == 1 and went and string.find(t2, "the instance reset before the run", 1, true), "all at the door: reset once, said, then in", resets .. " | " .. tostring(t2))
  -- One of ours heard inside a moment ago, on the way out: waited for, then
  -- the reset (dga 2026-12-25 16:43:20: gone in without it, the run void).
  went, t2 = fresh(nil, 50)
  local function reset_first(t)
    local r, e = string.find(t, "the instance reset before the run", 1, true), string.find(t, "in: entering", 1, true)
    return r ~= nil and e ~= nil and r < e
  end
  expect(resets == 1 and reset_first(t2), "one just coming out: the reset waits for them, then in", resets .. " | " .. tostring(t2))
  went, t2 = fresh(function() memory.reset_wait = "x" end, 50)
  expect(resets == 1 and reset_first(t2), "a wait of another shape in memory: no error", resets .. " | " .. tostring(t2))
  went, t2 = fresh(function() memory.reset_run = "x" end)
  expect(resets == 1 and went, "a reset mark of another shape in memory: reset once, no error", resets .. " | " .. tostring(t2))
  went, t2 = fresh(function() memory.run = { n = 2, at = 1, last_fight = 0, down = {} } end)
  expect(resets == 0, "on the way back into a run under way: no reset", resets .. " | " .. tostring(t2))
  went, t2 = fresh(function() on_input("instance wcd") end)
  expect(resets == 0, "a row that keeps its copy (the Disciple's walk): no reset", resets .. " | " .. tostring(t2))
  -- Out to mend with bosses down, and a restart in town: the run is only in
  -- the kept file then, and its copy is not reset (Jaldan's five, 23:07:54).
  do
    local keep_was, kept_was, store = wb.keep, wb.kept, nil
    wb.keep, wb.kept = function(t) store = t return true end, function() return store end
    local function trip(t)
      local d = { instance = "wc", map = 43, stop = 3, n = 1, down = { 3671 }, out = true }
      for k, v in pairs(t or {}) do d[k] = v end
      store = { dungeon = d, own_bars = 7 }
      return fresh()
    end
    went, t2 = trip()
    expect(resets == 0 and went and store.dungeon, "a run kept as out on a trip, after a restart: no reset, then in", resets .. " | " .. tostring(t2))
    went, t2 = trip({ instance = "sfk" })
    expect(resets == 1 and store.dungeon == nil and store.own_bars == 7, "one kept for another dungeon: reset, and the kept run dropped with it", resets .. " | " .. tostring(t2))
    went, t2 = trip({ stop = 1 })
    -- At the first stop too: 23 fights in 19 minutes lay before it when the
    -- Deadmines were reset (Suxdan's five, 2026-12-26 05:12:25 and 05:49:25).
    expect(resets == 0 and went and store.dungeon, "kept at its first stop: no reset either", resets .. " | " .. tostring(t2))
    wb.keep, wb.kept = keep_was, kept_was
  end
  -- A run begun without that reset does not count (dg3h, 2026-12-25 12:05:
  -- "run 1" in the copy where Lady Anacondra had died an hour before): said
  -- at its start, kept over a restart; after the reset, nothing of it.
  local function inside_now(ticks, from)
    for tick = from, from + ticks do
      local o = at(tick, -120, 135)
      o.map = 43
      for i, n in ipairs({ "Ragmir", "Ragtok", "Ragbol", "Ragsyn" }) do
        o.party[i] = { name = n, guid = string.format("%016X", 0x200 + i), unit = i, in_view = true, online = true, distance = 3,
                       x = o.x - 2, y = o.y, z = o.z, health = 900, max_health = 900, power = 900, max_power = 900, power_type = 0, level = 20, dead = false }
        memory.heard[string.lower(n)] = { time = tick / 4, map = 43, role = n == "Ragmir" and "healer" or "dps", close = true }
      end
      decide(o)
    end
    return table.concat(said, " | ")
  end
  local function woke(kept_table, key)
    local store = kept_table
    wb.keep, wb.kept = function(t) store = t end, function() return store end
    said, moves = {}, {}
    memory = { shop = false }
    for k in pairs(inc) do inc[k] = nil end
    assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
    if key then on_input("instance " .. key) end
    return inside_now(45, 1), function() return store end
  end
  local keep_was, kept_was = wb.keep, wb.kept
  local NOT = "does not count"
  fresh()
  local t3 = inside_now(45, 201)
  expect(string.find(t3, "run 1 start wc", 1, true) and not string.find(t3, NOT, 1, true) and not memory.run.used, "reset at the door, then in: the run counts", t3)
  local t4, store = woke({})
  expect(string.find(t4, "run 1 start wc", 1, true) and string.find(t4, NOT, 1, true) and memory.run.used == true, "awake inside with nothing kept: the run does not count, said", t4)
  local d = store().dungeon
  expect(type(d) == "table" and d.used == true, "and that is kept for a restart", tostring(d and d.used))
  woke({ dungeon = { instance = "wc", map = 43, stop = 3, n = 1, down = { 3671 }, used = true } })
  expect(memory.run.resumed and memory.run.used == true, "taken up after a restart: still not counting", tostring(memory.run.used))
  woke({ dungeon = { instance = "wc", map = 43, stop = 3, n = 1, down = { 3671 } } })
  expect(memory.run.resumed and memory.run.used == nil, "a run that counted, taken up: counts yet", tostring(memory.run.used))
  local t6 = woke({ dungeon = { instance = "wc", map = 43, stop = 1, n = 4, down = {}, out = true } })
  expect(memory.run.resumed and memory.run.n == 4 and memory.stop == 1 and not string.find(t6, NOT, 1, true), "at the first stop: taken up, and counts yet", t6)
  -- In a copy not reset: a boss we fought and that lies dead fell in this run; a body we find did not.
  for _, fought in ipairs({ true, false }) do
    woke({})
    local g = "f130000e57000012"   -- 3671, Lady Anacondra
    memory.fought = fought and { [g] = true } or {}
    local o = at(60, -120, 135)
    o.map = 43
    o.units = { { guid = g, entry = 3671, name = "Lady Anacondra", hostile = true, dead = true, health = 0, max_health = 900, x = -118, y = 135, z = o.z, distance = 2, level = 20,
                  unit_flags = 0, npc_flags = 0, dynamic_flags = 0, faction = 16, power = 0, max_power = 0, power_type = 0, moving = false } }
    decide(o)
    local mine = type(memory.run.slain) == "table" and memory.run.slain[3671] == true
    expect(memory.run.down[3671] and mine == fought, fought and "fought and dead: it fell in this run" or "a body that lay there: down, but not by us", tostring(memory.run.down[3671]) .. " " .. tostring(mine))
  end
  woke({ dungeon = { instance = "wc", map = 43, stop = 3, n = 1, down = { 3671 }, slain = { 3671 }, used = true } })
  expect(memory.run.used == true and type(memory.run.slain) == "table" and memory.run.slain[3671] == true, "taken up after a restart: who fell to us is remembered", tostring(memory.run.slain))
  local t5 = woke({}, "wcd")
  expect(not string.find(t5, NOT, 1, true), "a row that keeps its copy: nothing said", t5)
  wb.keep, wb.kept = keep_was, kept_was
  wb.reset_instances = nil
end

-- Outside, a creature far above us is kept away from (the Horde Outland
-- five and the Fel Reaver, 2026-12-25 07:08:55: five dead in thirty
-- seconds). Eight levels over the leader, within 100 yards, nothing
-- fighting us: 60 yards straight away from it, said once. One four levels
-- over, or 150 yards off, changes nothing.
do
  local function giant(level, distance, mem, on_us, each, ticks, stuck)
    said, moves = {}, {}
    memory = { shop = false }
    for k in pairs(inc) do inc[k] = nil end
    assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
    if mem then memory.keep_off, memory.flee = mem, mem end
    if stuck then memory.keep_stuck = stuck end
    for tick = 1, ticks or 24 do
      local o = at(tick, -740.1 + 300, -2214.2)
      for i, n in ipairs({ "Ragmir", "Ragtok", "Ragbol", "Ragsyn" }) do
        o.party[i] = { name = n, guid = string.format("%016X", 0x200 + i), unit = i, in_view = true, online = true, distance = 3,
                       x = o.x - 2, y = o.y, z = o.z, health = 900, max_health = 900, power = 900, max_power = 900, power_type = 0, level = 20, dead = false }
        memory.heard[string.lower(n)] = { time = tick / 4, map = 1, role = n == "Ragmir" and "healer" or "dps", close = true }
      end
      -- It stands between us and the door (west of us).
      o.units[1] = { guid = "F130004A1B000001", entry = 18733, name = "Fel Reaver", hostile = true, dead = false, is_player = false, health = 90000, max_health = 90000,
                     level = level, distance = distance, x = o.x - distance, y = o.y, z = o.z, unit_flags = 0, target = on_us and o.guid or nil }
      if on_us then o.in_combat = true end
      if each then each(o) end
      decide(o)
    end
    local n = 0
    for _, l in ipairs(said) do if string.find(l, "far above our 20: away from it", 1, true) then n = n + 1 end end
    return n, moves[#moves]
  end
  local n, last = giant(29, 50)
  expect(n == 1 and last and last.x > -440.1 + 40, "one nine levels over us, 50 yards off: away from it, said once", n .. " " .. tostring(last and last.x))
  n, last = giant(24, 50)
  expect(n == 0 and last and last.x < -440.1, "one four levels over us: the walk as ever", n .. " " .. tostring(last and last.x))
  n, last = giant(29, 150)
  expect(n == 0 and last and last.x < -440.1, "150 yards off: the walk as ever", n .. " " .. tostring(last and last.x))
  local ok, n2 = pcall(giant, 29, 50, "x")
  expect(ok and n2 == 1, "a mark of another shape in memory: no error", tostring(n2))
  -- Two of them, one west at 50 yards and one north at 50: away from both
  -- (south-east), said once, not from each in turn.
  do
    local ok = pcall(giant, 29, 50, nil, false, function(o)
      o.units[2] = { guid = "F130004A1B000002", entry = 18734, name = "Another", hostile = true, dead = false, is_player = false, health = 90000, max_health = 90000,
                     level = 29, distance = 50, x = o.x, y = o.y + 50, z = o.z, unit_flags = 0 }
    end)
    local c = 0
    for _, l in ipairs(said) do if string.find(l, "far above our 20", 1, true) then c = c + 1 end end
    local m = moves[#moves]
    expect(ok and c == 1 and m and m.x > -440.1 + 30 and m.y < -2214.2 - 30, "two of them, west and north: away from both, said once",
           tostring(ok) .. " " .. c .. " " .. tostring(m and m.x) .. " " .. tostring(m and m.y))
  end
  -- No way farther from it (the Horde 61s' leader on a hilltop by Honor
  -- Hold, 2026-12-25 09:40 to 09:44: kept off a guard post's creatures on
  -- one spot for four minutes, the hunter dead 220 yards away): half a
  -- minute on one spot and the keeping off is over for five minutes, said
  -- once; our own walk goes on (west, to the door).
  do
    local n, last = giant(29, 50, nil, false, nil, 200)
    local c = 0
    for _, l in ipairs(said) do if string.find(l, "no way farther from it in half a minute", 1, true) then c = c + 1 end end
    expect(n == 1 and c == 1 and last and last.x < -440.1, "kept off on one spot half a minute: over for five minutes, said once, the walk goes on",
           n .. " " .. c .. " " .. tostring(last and last.x) .. " | " .. table.concat(said, " | "))
    local ok, n3 = pcall(giant, 29, 50, nil, false, nil, 24, "x")
    expect(ok and n3 == 1, "a stuck mark of another shape: no error, kept off as before", tostring(n3))
  end
  -- A tame stop within 250 yards of one far above us is taken off the list
  -- and remembered (the Horde 61s by Honor Hold, 2026-12-25 09:36 to 09:54).
  do
    local function with_stop(gap, bad)
      return pcall(giant, 29, 50, nil, false, function(o)
        if o.tick == 1 then
          memory.shop = { x = o.x - 50 - gap, y = o.y, z = o.z, tame = "ragsyn", map = o.map }
          if bad then memory.tame_bad = bad end
        end
      end)
    end
    local ok = with_stop(100)
    local line
    for _, l in ipairs(said) do if string.find(l, "no stop there for ragsyn to tame", 1, true) then line = l end end
    expect(ok and line and memory.shop == false and type(memory.tame_bad) == "table" and #memory.tame_bad == 1,
           "a tame stop 100 yards from one far above us: taken off the list, remembered, said", tostring(ok) .. " | " .. table.concat(said, " | "))
    ok = with_stop(100, "x")
    expect(ok and type(memory.tame_bad) == "table", "a list of bad places of another shape: no error", tostring(ok))
    ok = with_stop(400)
    expect(ok and type(memory.shop) == "table" and memory.shop.tame == "ragsyn", "a tame stop 400 yards from it: kept", tostring(ok) .. " " .. tostring(memory.shop))
    -- A tame stop just left, by one far above us: its place is remembered as bad.
    local function left(last)
      return pcall(giant, 29, 50, nil, false, function(o) if o.tick == 1 then memory.tame_bad = nil memory.tame_last = last(o) end end)
    end
    ok = left(function(o) return { x = o.x - 150, y = o.y, map = o.map, tick = 1 } end)
    line = nil
    for _, l in ipairs(said) do if string.find(l, "no stop there again", 1, true) then line = l end end
    expect(ok and line and type(memory.tame_bad) == "table" and #memory.tame_bad == 1 and memory.tame_last == nil,
           "a tame stop just left, 100 yards from one far above us: remembered as bad, said", tostring(ok) .. " | " .. table.concat(said, " | "))
    ok = left(function() return "x" end)
    expect(ok and memory.tame_bad == nil, "a left-stop mark of another shape: no error, nothing remembered", tostring(ok))
  end
  -- A smith it stands by is set aside (dga walked 1,110 yards to the
  -- Bulwark's, 2026-12-25 07:57:29); one 400 yards from it is kept.
  local function smith_by(gap, shape)
    local ok = pcall(giant, 29, 50, nil, false, function(o)
      if memory.shop == false then
        memory.shop = shape or { x = o.x - 50 - gap, y = o.y, z = o.z, smith = { x = o.x - 50 - gap, y = o.y, map = 1, entry = 1 } }
      end
    end)
    local c = 0
    for _, l in ipairs(said) do if string.find(l, "no smith for us, set aside", 1, true) then c = c + 1 end end
    return ok, c
  end
  local oks, c = smith_by(30)
  expect(oks and c == 1 and type(memory.shop_bad) == "table" and #memory.shop_bad == 1, "the smith 30 yards from it: set aside, said once", tostring(oks) .. " " .. c)
  oks, c = smith_by(400)
  expect(oks and c == 0, "a smith 400 yards from it: kept", tostring(oks) .. " " .. c)
  oks, c = smith_by(30, { smith = "x" })
  expect(oks and c == 0, "a shop mark of another shape: no error", tostring(oks) .. " " .. c)
  -- One far above us that fights us all the same (dga and High Executor
  -- Derrington, 2026-12-25 08:01:55 to 08:03:51: two minutes, the priest
  -- dry and dead): away from it, said once, nobody stands to it. One four
  -- levels over that fights us is fought.
  local function fled() local c = 0 for _, l in ipairs(said) do if string.find(l, "fights us, far above our 20", 1, true) then c = c + 1 end end return c end
  n, last = giant(49, 8, nil, true)
  expect(fled() == 1 and last and last.x > -440.1 + 40, "one 29 levels over us fights us: away from it, said once", fled() .. " " .. tostring(last and last.x))
  pcall(giant, 24, 8, nil, true)   -- the fight itself is other checks' matter; this scene has no kit for it
  expect(fled() == 0, "one four levels over us fights us: no flight", fled())
  local ok2 = pcall(giant, 49, 8, "x", true)
  expect(ok2 and fled() == 1, "a flight mark of another shape: no error", tostring(ok2) .. " " .. fled())
end

-- A member, Ragmir, in a group: led by Joel's character it stays; led by
-- Ragtok (one of ours, left over from a restart) it leaves for Ragdan's.
local function grouped(head)
  local left = 0
  said, moves = {}, {}
  memory = { shop = false }
  for k in pairs(inc) do inc[k] = nil end
  wb.name = "Ragmir"
  wb.leave_party = function() left = left + 1 end
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  for tick = 1, 80 do
    local o = at(tick, -740.1, -2214.2)
    o.guid, o.class = "0000000000000157", 5
    o.party = { { name = head, guid = "0000000000000999", is_leader = true, in_view = true, distance = 5,
                  x = -742, y = -2214, z = 16.1, health = 900, max_health = 900, dead = false } }
    decide(o)
  end
  return left
end
expect(grouped("Moistmuffin") == 0, "a group led by Joel's character is not left", grouped("Moistmuffin"))
expect(grouped("Ragtok") > 0, "a group led by another of ours is left", grouped("Ragtok"))

-- The leader hears from a member that a boss died out of its sight (Greenskin,
-- Deadmines run 4): counted once, and the stop is done.
said = {}
memory = { shop = false }
for k in pairs(inc) do inc[k] = nil end
wb.name = "Ragdan"
assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
decide(at(1, -740.1, -2214.2))
memory.run = memory.run or {}
on_message("Ragbol", "down 3674")
on_message("Ragsyn", "down 3674")
local heard = 0
for _, t in ipairs(said) do if string.find(t, "boss down Skum (seen by ragbol)", 1, true) then heard = heard + 1 end end
expect(heard == 1 and memory.run.bosses == 1 and memory.run.down[3674], "a boss down seen by a member counts once", table.concat(said, " | "))

-- And a member who sees that boss dead tells the leader, once.
local told = {}
memory = { shop = false }
for k in pairs(inc) do inc[k] = nil end
wb.name = "Ragbol"
wb.tell = function(to, text) if string.find(text, "^down") then told[#told + 1] = to .. " " .. text end end
assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
for tick = 1, 40 do
  local o = at(tick, -740.1, -2214.2)
  o.units = { { guid = "00000000000a0001", entry = 3674, name = "Skum", dead = true, hostile = true, x = -730, y = -2214, z = 16.1, distance = 10 } }
  decide(o)
end
expect(#told == 1 and told[1] == "ragdan down 3674", "a member who sees a boss dead tells the leader once", table.concat(told, " | "))

-- Joel's warrior leading his four on dungeon/escort.lua in Blackrock Depths:
-- they say nothing over the bus, so their party frames decide. A pack 25
-- yards off is pulled only with the healer's mana up and nobody dead.
local function joel(power, dead, ticks, boss)
  said, moves = {}, {}
  memory = { shop = false }
  for k in pairs(inc) do inc[k] = nil end
  wb.name = "Joel"
  wb.approach = function() return true end
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  local phases = {}
  for tick = 1, ticks or 60 do
    local o = at(tick, 592, 25)
    o.map, o.z, o.level, o.health, o.max_health, o.objects = 230, -72, 56, 5000, 5000, {}
    o.units = { { guid = "0000000000000a10", name = "Arlen", class = 5, is_player = true, in_party = true, hostile = false,
                  x = 588, y = 25, z = -72, distance = 4, health = 3000, max_health = 3000, unit_flags = 0, auras = {} },
                { guid = "f130000000000c01", entry = 8891, hostile = true, x = 617, y = 25, z = -72, distance = 25,
                  health = 4000, max_health = 4000, level = 52, unit_flags = 0, auras = {} } }
    if boss then   -- Houndmaster Grebmar, sixty yards on: a boss near, so rest to the full first
      o.units[3] = { guid = "f130000000000c02", entry = 9319, hostile = true, x = 652, y = 25, z = -72, distance = 60,
                     health = 9000, max_health = 9000, level = 52, unit_flags = 0, auras = {} }
    end
    o.party = { { name = "Arlen", guid = "0000000000000a10", online = true, in_view = true, distance = 4, x = 588, y = 25, z = -72,
                  health = dead and 0 or 3000, max_health = 3000, power = power, max_power = 4000, power_type = 0, dead = dead, unit = 1 } }
    decide(o)
    phases[memory.phase or "none"] = true
  end
  return phases
end
expect(not joel(1200).pull, "the healer at 30% mana: no pull", "pulled")
expect(joel(4000).pull, "the healer full: the pack is pulled", "no pull")
expect(not joel(4000, true).pull, "the healer dead: no pull", "pulled")

-- Before a boss the healer's mana is waited for to 90%; one who has not
-- drunk for a minute has no water (Arlen in Blackrock Depths, 21 waits on
-- bare regeneration), and 80% is enough. Drinking, 90% stands.
expect(not joel(3400, false, 200, true).pull, "a boss near, the healer at 85%: no pull at first", "pulled")
expect(joel(3400, false, 320, true).pull, "a minute without drinking: 80% will do", "no pull")
expect(not joel(3000, false, 320, true).pull, "but not under 80%", "pulled")
wb.auras = function(g) return g == "0000000000000a10" and { { spell = 430 } } or {} end
wb.spell = function(i) return i == 430 and { name = "Drink", auras = { 0, 0, 0 } } or nil end
expect(not joel(3400, false, 320, true).pull, "drinking: 90% stands", "pulled")
wb.auras, wb.spell = nil, nil

-- Wailing Caverns, Ragmir (the healer) with no water at all and no mage along:
-- after a minute the leader heads out to buy; with a mage along, it stays.
local function dry_inside(mage)
  said, moves = {}, {}
  memory = { shop = false }
  for k in pairs(inc) do inc[k] = nil end
  wb.name = "Ragdan"
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  memory.run = { n = 3, at = 1 }
  memory.inside = true
  for tick = 1, 300 do
    local o = at(tick, -100, 250)
    o.map, o.z, o.objects = 43, -80, {}
    o.party = { { name = "Ragmir", guid = "0000000000000157", in_view = true, online = true, distance = 4, x = -102, y = 250, z = -80,
                  health = 900, max_health = 900, power = 300, max_power = 1000, power_type = 0, dead = false } }
    memory.heard.ragmir = { time = tick / 4, map = 43, role = "healer", close = true, dry = true }
    if mage then memory.heard.ragtok = { time = tick / 4, map = 43, role = "damage", close = true, control = true } end
    decide(o)
  end
  local out = false
  for _, t in ipairs(said) do if string.find(t, "out to buy water: ragmir dry", 1, true) then out = true end end
  local exit = false
  for _, m in ipairs(moves) do if math.abs(m.x + 172.2) < 1 and math.abs(m.y - 139) < 1 then exit = true end end
  return out and exit, memory.run.dry_ticks or 0, memory.run.dry_by
end
local keep0, kept0, store0 = wb.keep, wb.kept, nil
wb.keep, wb.kept = function(t) store0 = t return true end, function() return store0 end
local went, dry, whose = dry_inside(false)
-- The file is written seconds after we ask: marked at the start of the walk
-- out, not first when we stand outside (the Deadmines, 2026-12-26 05:10:41).
expect(type(store0) == "table" and type(store0.dungeon) == "table" and store0.dungeon.out == true, "the trip decided, still inside: the kept run is marked as out",
       store0 and store0.dungeon and tostring(store0.dungeon.out))
wb.keep, wb.kept = keep0, kept0
expect(went, "a dry healer and no mage: out through the door to buy", table.concat(said, " | "))
expect(dry > 200, "the time with a caster dry is counted", dry)
expect(type(whose) == "table" and whose.ragmir == dry and next(whose, next(whose)) == nil, "and whose it was", type(whose) == "table" and whose.ragmir)
expect(not dry_inside(true), "with a mage along: no trip out", table.concat(said, " | "))

-- At the door with Ragmir dry: back to the shops once, then in, said.
said, moves = {}, {}
memory = { shop = false }
for k in pairs(inc) do inc[k] = nil end
assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
for tick = 1, 40 do
  memory.heard.ragmir = { time = tick / 4, map = 1, role = "healer", close = true, dry = true }
  local o = at(tick, -740.1, -2214.2)
  o.party = { { name = "Ragmir", guid = "0000000000000157", in_view = true, online = true, distance = 3, x = -741, y = -2214, z = 16.1,
                health = 900, max_health = 900, power = 1000, max_power = 1000, power_type = 0, dead = false } }
  decide(o)
end
local back, anyway = false, false
for _, t in ipairs(said) do
  if string.find(t, "not going in dry: ragmir", 1, true) then back = true end
  if string.find(t, "going in with ragmir dry", 1, true) then anyway = true end
end
expect(back and anyway, "at the door with a dry caster: shops once, then in, said", table.concat(said, " | "))

-- A run's worth of drink scales with the dungeon: Blackrock Depths, 11 stops, 130.
local camp = include("camp")
camp.run_drinks = 130
expect(#camp.short({ power_type = 0, money = 100000, level = 56, items = {} }) == 1, "130 a run: one with none is short", "not short")

-- Sent on by hand: "instance lbrs" makes Lower Blackrock Spire the next run,
-- and so it stays across a reload.
-- A shop picked for the old place is dropped with it (dga, the Stockade,
-- 2026-12-23: it walked back to Westfall for a drink seller).
memory.shop = { x = -10650, y = 1100, z = 30, after = { x = -10600, y = 1050, z = 30 } }
on_input("instance lbrs")
expect(memory.shop == nil, "instance: a shop picked for the old place is dropped", memory.shop)
-- A round under way (a list that knows its map and its stops' distance when
-- made) is kept: the trainers left are still visited.
memory.shop = { x = -10650, y = 1100, z = 30, map = 0, made_gap = 40, after = { x = -10600, y = 1050, z = 30 } }
on_input("instance stocks")
expect(type(memory.shop) == "table" and memory.shop.after ~= nil, "instance, a round under way: the list is kept", tostring(memory.shop))
memory.shop = false
on_input("instance lbrs")
expect(memory.shop == nil, "instance after noshop: the shopping is asked again", tostring(memory.shop))
memory.shop = { x = -10650, y = 1100, z = 30, after = { x = -10600, y = 1050, z = 30 } }
on_input("instance lbrs")
for k in pairs(inc) do inc[k] = nil end
assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
said, moves = {}, {}
-- On the Spire's own map (0): on another one its door is asked for, not walked to.
for tick = 1, 40 do local o = at(tick, -7600, -1239.1) o.map = 0 decide(o) end
local to = moves[#moves]
expect(to ~= nil and math.abs(to.x + 7524.7) < 6, "after instance lbrs and a reload, the leader heads for the Spire's door", to and string.format("%.0f %.0f", to.x, to.y) or "no move")
local ok = pcall(on_input, "instance nowhere")
expect(not ok and memory.instance == "lbrs", "an unknown instance is refused and changes nothing", memory.instance)

-- Every instance's door and meeting place lie on its outside map within 40
-- yards of each other, and every stop names a boss or a chore.
local data = include("instances")
for key, inst in pairs(data.instances) do
  local o = inst.outside
  local gap = math.sqrt((o.door.x - o.meet.x) ^ 2 + (o.door.y - o.meet.y) ^ 2)
  expect(gap < 40, key .. ": door and meeting place close together", gap)
  for i, stop in ipairs(inst.stops) do
    expect((stop.boss or stop.rouse or stop.visit or stop.take or stop.use or stop.chest or stop.talk or stop.ale and stop.opens or stop.challenge and stop.opens or stop.click and (stop.opens or stop.brings or stop.lit or stop.wakes or stop.stills or stop.stays) or type(stop.jump) == "table" and stop.jump.x and stop.jump.z) and stop.x and stop.name, key .. " stop " .. i .. " complete", stop.name)
  end
end


-- Between runs, outside, a priest in the frames (the others rage, energy or
-- mana-less here) and nothing heard from anyone:
-- the trip to the smith goes on to the innkeeper 448 yards from it (Sentinel
-- Hill, 21:00 and 21:03: the leader heard no one short and went to the smith alone).
said, moves = {}, {}
memory = {}
for k in pairs(inc) do inc[k] = nil end
wb.name = "Ragdan"
wb.services = function() return { { entry = 1669, x = -720, y = -2214, z = 16.1, distance = 20 } } end
wb.sellers = function(e) if e == 1205 then return { { entry = 8931, x = -720 + 448, y = -2214, z = 16.1 } } end return {} end
assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
for tick = 1, 30 do
  local o = at(tick, -740.1, -2214.2)
  o.party = {}
  for i, n in ipairs({ "Ragmir", "Ragtok", "Ragsyn", "Ragbol" }) do
    local caster = n == "Ragmir"
    o.party[i] = { name = n, guid = string.format("%016X", 0x157 + i), in_view = true, online = true, distance = 4, x = -742, y = -2214, z = 16.1,
                   health = 900, max_health = 900, power = caster and 900 or 100, max_power = caster and 900 or 100,
                   power_type = caster and 0 or 1, dead = false }
  end
  decide(o)
end
local trip = nil
for _, t in ipairs(said) do if string.find(t, "off to the smith") then trip = t end end
expect(memory.shop and memory.shop.after and math.abs(memory.shop.after.x - (-720 + 448)) < 1,
       "a caster in the frames, nothing heard: the trip takes in the innkeeper", trip or table.concat(said, " | "))
-- The smith done, the leader stands by it and the next stop, a trainer, is
-- 462 yards on: still this town's list (dgh, Orgrimmar, 2026-12-25 02:50:18:
-- measured against the 20 yards to the smith when it was made, the rest was
-- dropped as "made elsewhere" and two trainers were never visited).
do
  said, moves = {}, {}
  memory = {}
  for k in pairs(inc) do inc[k] = nil end
  wb.name = "Ragdan"
  wb.services = function(kind)
    if kind == 4096 then return { { entry = 1669, x = -720, y = -2214, z = 16.1, distance = 20 } } end
    if kind == 32 then return { { entry = 3354, x = -720 + 462, y = -2214, z = 16.1, distance = 482 } } end
    return {}
  end
  wb.sellers = function() return {} end
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  local function five(o, x)
    o.party = {}
    for i, n in ipairs({ "Ragmir", "Ragtok", "Ragsyn", "Ragbol" }) do
      o.party[i] = { name = n, guid = string.format("%016X", 0x157 + i), in_view = true, online = true, distance = 4, x = x - 2, y = -2214, z = 16.1,
                     health = 900, max_health = 900, power = 100, max_power = 100, power_type = 1, dead = false }
    end
    memory.heard = memory.heard or {}
    memory.heard.ragmir = { time = o.time, needs = true, short = "b", map = o.map }
    return o
  end
  for tick = 1, 30 do decide(five(at(tick, -740.1, -2214.2), -740)) end
  local first = memory.shop
  local far = type(first) == "table" and first.after
  expect(type(far) == "table" and math.abs(far.x - (-720 + 462)) < 1, "a smith 20 yards off, a trainer 462 beyond it: both on the list",
         table.concat(said, " | "))
  if type(far) == "table" then
    memory.shop = far
    said = {}
    for tick = 31, 60 do decide(five(at(tick, -720, -2214), -720)) end
    local dropped
    for _, t in ipairs(said) do if string.find(t, "made elsewhere dropped", 1, true) then dropped = t end end
    expect(not dropped and type(memory.shop) == "table" and math.abs(memory.shop.x - (-720 + 462)) < 1,
           "the near stop done, the next 462 yards on: the list is kept", dropped or table.concat(said, " | "))
  end
end
-- A round begun within the door's walk does not end beyond it (dg3h
-- 2026-12-25 04:20:33: from the Crossroads its round went to Razor Hill's
-- trainers and ended 1,994 yards from the Caverns' door, asking to be
-- placed): a trainer 1,900 yards from the door is left for a town, said.
do
  said, moves = {}, {}
  memory = {}
  for k in pairs(inc) do inc[k] = nil end
  wb.name = "Ragdan"
  wb.services = function(kind)
    if kind == 4096 then return { { entry = 1669, x = -720, y = -2214, z = 16.1, distance = 20 } } end
    if kind == 32 then return { { entry = 3354, x = -740 + 1900, y = -2214, z = 16.1, distance = 1900 } } end
    return {}
  end
  wb.sellers = function() return {} end
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance wc")
  for tick = 1, 30 do
    local o = at(tick, -740.1, -2214.2)
    o.party = {}
    for i, n in ipairs({ "Ragmir", "Ragtok", "Ragsyn", "Ragbol" }) do
      o.party[i] = { name = n, guid = string.format("%016X", 0x157 + i), in_view = true, online = true, distance = 4, x = -742, y = -2214, z = 16.1,
                     health = 900, max_health = 900, power = 100, max_power = 100, power_type = 1, dead = false }
    end
    memory.heard = memory.heard or {}
    memory.heard.ragmir = { time = o.time, needs = true, short = "b", map = o.map }
    decide(o)
  end
  local left
  for _, t in ipairs(said) do if string.find(t, "yards from the door, over", 1, true) then left = t end end
  expect(left and type(memory.shop) == "table" and memory.shop.after == nil, "a trainer 1,900 yards from the door: left for a town, said",
         table.concat(said, " | "))
end
-- One in the smith's own town is no farther a walk (dg4a, Kharanos, 2026-12-26 02:22:51).
do
  said, moves = {}, {}
  memory = {}
  for k in pairs(inc) do inc[k] = nil end
  wb.name = "Ragdan"
  wb.services = function(kind)
    if kind == 4096 then return { { entry = 1669, x = -740 + 1470, y = -2214, z = 16.1, distance = 20 } } end
    if kind == 32 then return { { entry = 3354, x = -740 + 1700, y = -2214, z = 16.1, distance = 120 } } end
    return {}
  end
  wb.sellers = function() return {} end
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance wc")
  for tick = 1, 30 do
    local o = at(tick, -740 + 1440, -2214.2)
    o.party = {}
    for i, n in ipairs({ "Ragmir", "Ragtok", "Ragsyn", "Ragbol" }) do
      o.party[i] = { name = n, guid = string.format("%016X", 0x157 + i), in_view = true, online = true, distance = 4, x = -742 + 1440, y = -2214, z = 16.1,
                     health = 900, max_health = 900, power = 100, max_power = 100, power_type = 1, dead = false }
    end
    memory.heard = memory.heard or {}
    memory.heard.ragmir = { time = o.time, needs = true, short = "b", map = o.map }
    decide(o)
  end
  local stop = memory.shop
  expect(type(stop) == "table" and type(stop.after) == "table" and stop.after.x == -740 + 1700,
         "smith 1,470 yards from the door, the trainer 230 yards on from the smith: on the list", table.concat(said, " | "))
end
-- A hunter of ours says it has no pet ("h"): the round's last stop is where
-- beasts it may tame stand (Thrall, 2026-12-25 03:23), from the caster
-- lead's class.beasts_near; there the leader waits a minute for the tame to
-- begin, and on while the hunter says it is at it. No such call: no stop.
local function tame_round(lookup, taming_until)
  said, moves = {}, {}
  memory = {}
  for k in pairs(inc) do inc[k] = nil end
  wb.name = "Ragdan"
  wb.services = function(kind) if kind == 4096 then return { { entry = 1669, x = -720, y = -2214, z = 16.1, distance = 20 } } end return {} end
  wb.sellers = function() return {} end
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  include("class").beasts_near = lookup
  local function five(o, x, tick)
    o.party = {}
    for i, n in ipairs({ "Ragmir", "Ragtok", "Ragsyn", "Ragbol" }) do
      o.party[i] = { name = n, guid = string.format("%016X", 0x157 + i), in_view = true, online = true, distance = 4, x = x - 2, y = -2214, z = 16.1,
                     health = 900, max_health = 900, power = 100, max_power = 100, power_type = 1, dead = false, level = 20 }
    end
    memory.trained_at = o.level
    memory.heard = memory.heard or {}
    memory.heard.ragmir = { time = o.time, needs = true, short = "b", map = o.map }
    memory.heard.ragsyn = { time = o.time, map = o.map, start = "h", taming = tick < (taming_until or 0) }
    return o
  end
  for tick = 1, 30 do decide(five(at(tick, -740.1, -2214.2), -740, tick)) end
  local last = memory.shop
  while type(last) == "table" and type(last.after) == "table" do last = last.after end
  local stop = type(last) == "table" and last.tame and last
  local left
  if stop then
    memory.shop = stop
    for tick = 31, 31 + 1400 do
      decide(five(at(tick, stop.x, stop.y), stop.x, tick))
      if not left and (type(memory.shop) ~= "table" or not memory.shop.tame) then left = tick - 31 end
    end
  end
  include("class").beasts_near = nil
  return stop, left
end
local BEASTS = function(o, yards, level) return { x = -720 + 300, y = -2214, z = 16.1, level = level - 3, distance = 320 } end
local ts, left = tame_round(BEASTS, 0)
expect(ts and ts.tame == "ragsyn" and math.abs(ts.x - (-720 + 300)) < 1 and left and left >= 240 and left < 300,
       "a petless hunter: the round's last stop is at the beasts; a minute there with no tame begun, then on", tostring(ts and ts.tame) .. " " .. tostring(left) .. " | " .. table.concat(said, " | "))
ts, left = tame_round(BEASTS, 31 + 600)
expect(ts and left and left >= 600 and left < 700, "the hunter at it for two and a half minutes: waited for", tostring(left))
ts, left = tame_round(BEASTS, 1e9)
expect(ts and left and left >= 1200 and left < 1260, "at it without end: five minutes, then on", tostring(left))
-- The lookup's list of places, best first: the first with a whole way.
wb.path = function(x) if x > 0 then return { partial = true } end return { length = 300 } end
ts = tame_round(function(o, yards, level) return { { x = 500, y = -2214, z = 16.1, level = level - 1, distance = 1240 },
                                                   { x = -720 + 350, y = -2214, z = 16.1, level = level - 4, distance = 370 } } end, 0)
expect(ts and math.abs(ts.x - (-720 + 350)) < 1, "a list of places, no whole way to the first: the second is the stop", tostring(ts and ts.x) .. " | " .. table.concat(said, " | "))
ts = tame_round(function() return { { x = 500, y = -2214, z = 16.1, level = 18, distance = 1240 } } end, 0)
expect(not ts, "no whole way to any place: no stop", table.concat(said, " | "))
-- The planner says "planning" for the first ticks (it answers one question
-- at a time): waited for, then the stop (dgh, the Undercity, 2026-12-25
-- 04:06:24: three places with ways, all taken as "no whole way").
do
  local asks = 0
  wb.path = function() asks = asks + 1 if asks <= 6 then return nil, "planning" end return { length = 300 } end
  ts = tame_round(BEASTS, 0)
  expect(ts and math.abs(ts.x - (-720 + 300)) < 1 and asks >= 7, "the planner still planning: asked again, then the stop", tostring(ts and ts.x) .. " asks " .. asks .. " | " .. table.concat(said, " | "))
end
wb.path = nil
ts = tame_round(function() return {} end, 0)
expect(not ts, "an empty list: no stop, no error", table.concat(said, " | "))
ts = tame_round(function() return nil end, 0)
expect(not ts, "no beasts in reach: no stop", table.concat(said, " | "))
ts = tame_round(nil, 0)
expect(not ts, "a class file without the lookup: no stop, no error", table.concat(said, " | "))
do
  local old = tame_round
  ts = old(BEASTS, 0)
  memory.shop = { x = -720, y = -2214, z = 16.1, map = 1 }
  memory.tame_plan = "x"
  expect(pcall(decide, at(5000, -740.1, -2214.2)) and memory.tame_plan == nil, "a plan of another shape in memory: dropped, no error")
end
ts = tame_round(function() error("x") end, 0)
expect(not ts, "a lookup that fails: no stop, no error", table.concat(said, " | "))
wb.services = function() return {} end
wb.sellers = function() return {} end

-- A trip is made for gear worn or broken, no water or no arrows, not for
-- potions and training alone unless a smith is in reach of a town (Thrall,
-- 2026-12-24 11:50: dgh set off at 11:45 for Ragmir's "pt" on a 1445-yard
-- walk, everyone stocked). Ragmir heard each tick with `short`; the smith
-- `far` yards from the leader.
local function trip_for(short, far)
  said, moves = {}, {}
  memory = {}
  for k in pairs(inc) do inc[k] = nil end
  wb.name = "Ragdan"
  wb.services = function() return { { entry = 1669, x = -740.1 + far, y = -2214, z = 16.1, distance = far } } end
  wb.sellers = function() return {} end
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  for tick = 1, TRIP_TICKS or 30 do
    local o = at(tick, -740.1, -2214.2)
    o.party = {}
    for i, n in ipairs({ "Ragmir", "Ragtok", "Ragsyn", "Ragbol" }) do
      o.party[i] = { name = n, guid = string.format("%016X", 0x157 + i), in_view = true, online = true, distance = 4, x = -742, y = -2214, z = 16.1,
                     health = 900, max_health = 900, power = 100, max_power = 100, power_type = 1, dead = false }
    end
    memory.trained_at = o.level
    memory.heard = memory.heard or {}
    memory.heard.ragmir = { time = o.time, needs = true, short = short, map = o.map, dry = DRY }
    if SET_DOWN then memory.set_down = SET_DOWN end
    if HEALER_AT then memory.heard.ragmir.role, o.party[1].distance = "healer", HEALER_AT end
    decide(o)
  end
  local trip
  for _, t in ipairs(said) do if string.find(t, "off to the smith") then trip = t end end
  wb.services = function() return {} end
  return trip
end
local t = trip_for("pt", 1445)
expect(t == nil, "potions and training alone, the smith 1445 yards off: no trip", t)
t = trip_for("pt", 200)
expect(t ~= nil, "potions and training, a smith 200 yards off (a town): the trip", table.concat(said, " | "))
-- Over 600 yards the round is walked where the planner gives a whole way
-- (Thrall, 2026-12-25 06:30, in place of his cap of 01:02: the Alliance
-- five stood 29 minutes at the Monastery's door, a smith 1,095 yards off).
-- No whole way: home by the hearthstone, all five ("hs" said to the party);
-- no stone: a town asked for, once, standing.
local function asked() for _, l in ipairs(said) do if string.find(l, "PLACE US ragdan a town to shop", 1, true) then return l end end end
local function asks() local n = 0 for _, l in ipairs(said) do if string.find(l, "PLACE US ragdan a town to shop", 1, true) then n = n + 1 end end return n end
t = trip_for("b", 1445)
expect(t == nil and asked() and string.find(asked(), "no whole way to the nearest smith, 1445 yards off and no hearthstone", 1, true) and
       string.find(asked(), "ragmir:b", 1, true) and string.find(asked(), "in one minute", 1, true) and asks() == 1 and #moves == 0,
       "gear worn, the smith 1445 yards off, no way and no stone: a town asked for once, standing", table.concat(said, " | ") .. " moves " .. #moves)
wb.path = function() return { length = 1500, partial = false, points = {} } end
t = trip_for("b", 1445)
expect(t ~= nil and asks() == 0, "a whole way to the smith 1445 yards off: the trip, nothing asked", table.concat(said, " | "))
-- What stands on the way: ground far above us is not walked over, and the
-- level seen is in the "walked" line.
do
  local old_path, old_levels = wb.path, wb.ground_levels
  wb.path = function(x, y, z) return { length = 1500, partial = false, points = { { x + 700, y, z }, { x + 300, y, z }, { x, y, z } } } end
  local high = 51
  wb.ground_levels = function(map, x, y, side) return 10, high end
  t = trip_for("b", 1445)
  local line
  for _, l in ipairs(said) do if string.find(l, "over ground of level 51, far above our", 1, true) then line = l end end
  expect(t == nil and line, "a whole way of 1445 yards over ground of level 51: not walked, said with the level", table.concat(said, " | "))
  high = 22
  t = trip_for("b", 1445)
  line = nil
  for _, l in ipairs(said) do if string.find(l, "a whole way leads there, over ground up to level 22: walked", 1, true) then line = l end end
  expect(t ~= nil and line, "the same way over ground of level 22: walked, the level in the line", table.concat(said, " | "))
  wb.ground_levels = function() error("no such map") end
  t = trip_for("b", 1445)
  expect(t ~= nil, "the level call failing: walked as before, no error", table.concat(said, " | "))
  wb.path, wb.ground_levels = old_path, old_levels
end
t = trip_for("b", 2019)
local too_far
for _, l in ipairs(said) do if string.find(l, "too far to walk for a shop round", 1, true) then too_far = true end end
expect(t == nil and too_far, "a whole way to a smith 2019 yards off: not walked (the Alliance 33s into the Plaguelands, 2026-12-25 10:34)", table.concat(said, " | "))
do
  local n = 0
  wb.path = function() n = n + 1 return nil, "planning" end
  t = trip_for("b", 1445)
  expect(t == nil and asks() == 0 and n >= 15 and #moves == 0, "the planner still planning: waited for, nothing asked yet", n .. " | " .. table.concat(said, " | "))
end
wb.path = function() return { length = 300, partial = true, points = {} } end
do
  local pressed, hs = 0, 0
  local old_at, old_tell, old_use = at, wb.tell, wb.use_item
  at = function(tick, x, y) local o = old_at(tick, x, y) o.items = { { entry = 6948, guid = "4000000000000001", count = 1 } } return o end
  wb.use_item = function(g) if g == "4000000000000001" then pressed = pressed + 1 end end
  wb.tell = function(to, text) if text == "hs" then hs = hs + 1 end end
  wb.cooldown = function() return 0 end
  t = trip_for("b", 1445)
  expect(t == nil and asks() == 0 and pressed == 1 and hs >= 4, "half a way and a hearthstone: home by the stone, the party told, nothing asked",
         "pressed " .. pressed .. " hs " .. hs .. " | " .. table.concat(said, " | "))
  -- The healer 500 yards off (whole.lua; the Horde 62s by the Blood Furnace,
  -- 2026-12-25 23:15:48: the tank walked to the smith by himself, and died).
  local function apart_for(yards, stone_cd, ticks)
    pressed, hs = 0, 0
    HEALER_AT, TRIP_TICKS = yards, ticks
    wb.cooldown = function(id) return id == 8690 and stone_cd or 0 end
    local r = trip_for("b", 400)
    HEALER_AT, TRIP_TICKS = nil, nil
    return r
  end
  local function line(text) for _, l in ipairs(said) do if string.find(l, text, 1, true) then return true end end return false end
  t = apart_for(500, 0)
  expect(t == nil and pressed == 1 and hs >= 4 and line("ragmir is 500 yards off: home by the hearthstone"), "the healer 500 yards off: home by the stone, not walked",
         "pressed " .. pressed .. " | " .. table.concat(said, " | "))
  -- Set down a moment before the healer is (dg4a, 2026-12-26 00:10:10): no
  -- stone and no word to the party for twenty seconds, then as ever.
  SET_DOWN = 0
  t = apart_for(500, 0, 60)
  expect(t == nil and pressed == 0 and hs == 0 and #moves == 0, "just set down, the healer 500 yards off: nobody is sent home", "pressed " .. pressed .. " hs " .. hs)
  t = apart_for(500, 0, 120)
  expect(pressed == 1 and hs >= 1, "still 500 yards off after twenty seconds: home by the stone", "pressed " .. pressed .. " hs " .. hs)
  SET_DOWN = nil
  t = apart_for(500, 1200)
  expect(t == nil and pressed == 0 and #moves == 0 and asks() == 0 and line("no walk to the shops yet: ragmir is 500 yards off"),
         "no stone to use: the healer waited for, said, nothing asked", "moves " .. #moves .. " | " .. table.concat(said, " | "))
  t = apart_for(500, 1200, 2500)
  expect(t ~= nil and line("ten minutes and ragmir is still 500 yards off"), "ten minutes at most, then the walk", table.concat(said, " | "))
  t = apart_for(4, 1200)
  expect(t ~= nil and not line("no walk to the shops yet"), "the healer with us: walked as before", table.concat(said, " | "))
  wb.cooldown = function(id) return id == 8690 and 1200 or 0 end
  pressed = 0
  t = trip_for("b", 1445)
  expect(t == nil and asks() == 1 and pressed == 0, "its hour not over: not pressed, a town asked for", "pressed " .. pressed .. " | " .. table.concat(said, " | "))
  -- A member that hears the leader's "hs" uses its own stone; from another, or of another shape in memory, nothing.
  wb.cooldown = function() return 0 end
  local function member_hears(from, mem, gap, rose, asking)
    said, moves = {}, {}
    memory = {}
    if rose ~= nil then memory.rose_alone = rose end
    if gap and not asking then memory.sum_stray = { since = 0, over = true } end   -- a summons asked for and none to come
    if gap and mem then memory.home_by = mem end
    for k in pairs(inc) do inc[k] = nil end
    wb.name = "Ragmir"
    assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
    pressed = 0
    if JUST_SET then memory.set_down = 0 end
    if LEAP == "shape" then memory.lead_gap = { tick = 1, gap = "x", leapt = {} } end
    local far = gap
    for tick = 1, type(LEAP) == "number" and LEAP or 12 do
      if type(LEAP) == "number" then gap = tick < 6 and 30 or far end
      local o = old_at(tick, -740.1, -2214.2)
      o.items = { { entry = 6948, guid = "4000000000000001", count = 1 } }
      o.party = { { name = "Ragdan", guid = "0000000000000156", in_view = (gap or 4) < 100, online = true, distance = gap or 4, x = -742, y = -2214, z = 16.1,
                    health = 900, max_health = 900, power = 100, max_power = 100, power_type = 1, dead = false } }
      if LEADER_IN then
        memory.heard = memory.heard or {}
        memory.heard.ragdan = { time = o.time, map = LEADER_IN, role = "tank" }
      end
      if tick == 4 and not gap then if mem then memory.home_by = mem else on_message(string.lower(from), "hs") end end
      decide(o)
    end
    wb.name = "Ragdan"
    return pressed
  end
  local okm, n = pcall(member_hears, "Ragdan")
  expect(okm and n == 1, "a member hears the leader's hs: its own stone, once", tostring(n))
  JUST_SET = true
  okm, n = pcall(member_hears, "Ragdan")
  expect(okm and n == 0, "a member just set down hears it: no stone", tostring(n))
  JUST_SET = nil
  okm, n = pcall(member_hears, "Ragtok")
  expect(okm and n == 0, "hs from one who does not lead: nothing", tostring(n))
  okm, n = pcall(member_hears, nil, { since = "x", n = {} })
  expect(okm and n == 0 and memory.home_by == nil, "a stone call of another shape in memory: dropped, no error", tostring(n))
  -- Risen alone with the sickness, the leader 900 yards off: home by the
  -- stone, once (the Horde 61s' hunter, 2026-12-25 10:02:18 to 10:03:37).
  do
    local old_auras, old_home = wb.auras, wb.home
    local sick = true
    local old_spell = wb.spell
    wb.spell = function(id) if id == 15007 then return { name = "Resurrection Sickness", cast_time = 0 } end return old_spell(id) end
    wb.auras = function() return sick and { { name = "Resurrection Sickness", spell = 15007 } } or {} end
    wb.home = function() return 0, 5000, 5000, 0 end
    okm, n = pcall(member_hears, nil, nil, 900)
    local line
    for _, l in ipairs(said) do if string.find(l, "risen alone with the sickness", 1, true) then line = l end end
    expect(okm and n == 1 and line, "risen alone with the sickness, the leader 900 yards off: its own stone, once, said", tostring(n) .. " | " .. table.concat(said, " | "))
    -- The leader through the dungeon's door, we beside it: the frames measure
    -- from one map to the other. Not far, no stone, no summons asked for (the
    -- Horde 61s' healer, 2026-12-25 13:17:01).
    -- Before its word of the new map is here: 30 yards, then 3,162 (dg5a, 2026-12-25 19:00:01).
    LEAP = 40
    okm, n = pcall(member_hears, nil, nil, 3162)
    expect(okm and n == 0 and not string.find(table.concat(said, " | "), "risen alone", 1, true), "the leader's yards leap from 30 to 3,162: not yet", tostring(n) .. " | " .. table.concat(said, " | "))
    LEAP = 90
    okm, n = pcall(member_hears, nil, nil, 3162)
    expect(okm and n >= 1 and string.find(table.concat(said, " | "), "risen alone", 1, true), "so for fifteen seconds: home by the stone", tostring(n) .. " | " .. table.concat(said, " | "))
    LEAP = "shape"
    okm, n = pcall(member_hears, nil, nil, 900)
    expect(okm and n == 1, "the yards kept in another shape: no error", tostring(n))
    LEAP = nil
    LEADER_IN = 43
    okm, n = pcall(member_hears, nil, nil, 1745)
    expect(okm and n == 0 and not string.find(table.concat(said, " | "), "risen alone", 1, true), "the leader inside, we by the door: no stone", tostring(n) .. " | " .. table.concat(said, " | "))
    okm, n = pcall(member_hears, nil, nil, 1745, nil, true)
    expect(okm and not string.find(table.concat(said, " | "), "asking the party for a summons", 1, true), "nor a summons asked for", table.concat(said, " | "))
    LEADER_IN = nil
    okm, n = pcall(member_hears, nil, nil, 900, nil, true)
    local asked
    for _, l in ipairs(said) do if string.find(l, "asking the party for a summons", 1, true) then asked = (asked or 0) + 1 end end
    expect(okm and n == 0 and asked == 1 and #moves == 0, "first a summons is asked for, standing, no stone meanwhile", tostring(n) .. " " .. tostring(asked) .. " moves " .. #moves)
    okm, n = pcall(member_hears, nil, nil, 30)
    expect(okm and n == 0, "the sickness and the leader 30 yards off: no stone", tostring(n))
    okm, n = pcall(member_hears, nil, nil, 900, "x")
    expect(okm and n == 1, "a risen-alone mark of another shape: no error", tostring(n))
    -- The leader 150 yards off and out of view (behind a rise): not far, no
    -- stone (the Horde 61s' hunter, 12:12:08, "the leader 69 yards off").
    okm, n = pcall(member_hears, nil, nil, 150)
    expect(okm and n == 0, "the sickness and the leader 150 yards off, out of view: no stone", tostring(n))
    wb.home = function() return 1, -700, -2200, 16 end
    okm, n = pcall(member_hears, nil, nil, 900)
    expect(okm and n == 0, "the sickness at home: no stone", tostring(n))
    local stays
    for _, l in ipairs(said) do if string.find(l, "staying in the town until it is off us", 1, true) then stays = (stays or 0) + 1 end end
    expect(okm and stays == 1 and #moves == 0, "the sickness at home, ours far off: stays in the town, said once, no step", tostring(stays) .. " moves " .. #moves)
    -- A stone refused earlier (kept as failed) and a stone already tried this half hour: the stay holds all the same.
    okm, n = pcall(member_hears, nil, { since = 1, map = 1, x = 0, y = 0, n = 1, failed = true }, 900, 1)
    stays = nil
    for _, l in ipairs(said) do if string.find(l, "staying in the town until it is off us", 1, true) then stays = (stays or 0) + 1 end end
    expect(okm and n == 0 and stays == 1 and #moves == 0, "at home, a stone refused before: stays in the town all the same", tostring(n) .. " " .. tostring(stays) .. " moves " .. #moves)
    -- Placed elsewhere with the stone under way: its cast is cancelled (the
    -- Alliance 33s' priest, placed at the Monastery 10:44:19 and home by
    -- the stone at 10:44:28, 2026-12-25).
    do
      local cancelled, old_cancel = 0, rawget(wb, "cancel")
      wb.cancel = function(id) if id == 8690 then cancelled = cancelled + 1 end end
      wb.home = function() return 0, 5000, 5000, 0 end
      sick = false
      said, moves = {}, {}
      memory = { home_by = { since = 1, map = 1, x = 900, y = -1500, n = 1, at = 1 } }
      for k in pairs(inc) do inc[k] = nil end
      wb.name = "Ragmir"
      assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
      local o = old_at(2, -740.1, -2214.2)
      o.casting_spell = 8690
      o.party = { { name = "Ragdan", guid = "0000000000000156", in_view = true, online = true, distance = 4, x = -742, y = -2214, z = 16.1,
                    health = 900, max_health = 900, power = 100, max_power = 100, power_type = 1, dead = false } }
      local okp, errp = pcall(decide, o)
      wb.name = "Ragdan"
      local off
      for _, l in ipairs(said) do if string.find(l, "placed elsewhere with the hearthstone under way", 1, true) then off = true end end
      expect(okp and cancelled == 1 and off and memory.home_by == nil, "placed elsewhere with the stone under way: the cast cancelled, said",
             tostring(errp) .. " cancelled " .. cancelled .. " | " .. table.concat(said, " | "))
      -- Through a dungeon's own door on foot is no placement: the stone goes on from there (Delzin, 2026-12-26 17:35:32).
      do
        local bfd = assert(loadfile(BRAINS .. "/dungeon/instances.lua"))().instances.bfd
        said, cancelled = {}, 0
        memory = { home_by = { since = 1, map = bfd.outside.map, x = bfd.outside.door.x, y = bfd.outside.door.y, n = 1, at = 1 } }
        for k in pairs(inc) do inc[k] = nil end
        wb.name = "Ragmir"
        assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
        local d = old_at(8, bfd.exit.x, bfd.exit.y)
        d.map, d.casting_spell = bfd.map, 8690
        local okd, errd = pcall(decide, d)
        wb.name = "Ragdan"
        expect(okd and cancelled == 0 and type(memory.home_by) == "table" and memory.home_by.map == bfd.map,
               "through a dungeon's door with the stone under way: not called off, and on from there", tostring(errd) .. " " .. table.concat(said, " | "))
      end
      -- The refused stone a client kept from before, where the warlock's file
      -- wants a tick (Degvar, 2026-12-26 00:23:56): moved, and none left there.
      memory = { stone = { since = 1, map = 1, x = 900, y = -1500, n = 1, failed = true } }
      okp, errp = pcall(decide, old_at(2, -740.1, -2214.2))
      expect(okp and memory.stone == nil and type(memory.home_by) == "table" and memory.home_by.failed, "a refused hearthstone kept under the old name: moved off the Healthstone's", tostring(errp))
      wb.cancel = old_cancel
      wb.home = function() return 1, -700, -2200, 16 end
      sick = true
    end
    okm, n = pcall(function()
      said, moves = {}, {}
      memory = { sick_home = "x" }
      for k in pairs(inc) do inc[k] = nil end
      wb.name = "Ragmir"
      assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
      local o = old_at(1, -740.1, -2214.2)
      o.party = { { name = "Ragdan", guid = "0000000000000156", in_view = false, online = true, distance = 900, x = -742, y = -2214, z = 16.1,
                    health = 900, max_health = 900, power = 100, max_power = 100, power_type = 1, dead = false } }
      decide(o)
      wb.name = "Ragdan"
    end)
    expect(okm, "a stay mark of another shape: no error", tostring(n))
    wb.home = function() return 0, 5000, 5000, 0 end
    sick = false
    okm, n = pcall(member_hears, nil, nil, 900)
    expect(okm and n == 0, "no sickness, the leader 900 yards off: no stone", tostring(n))
    wb.auras, wb.home, wb.spell = old_auras, old_home, old_spell
  end
  at, wb.tell, wb.use_item = old_at, old_tell, old_use
  wb.cooldown = nil
end
wb.path = nil
DRY = true
t = trip_for("d", 1445)
expect(t == nil and asked() and asks() == 1, "no water, the smith 1445 yards off: the same", table.concat(said, " | "))
DRY = nil
-- Short of a run's water and nobody dry (Paxdan's five, 2026-12-27 06:54:42): on, nobody asked.
t = trip_for("dt", 1445)
do
  local on_as = false
  for _, l in ipairs(said) do on_as = on_as or string.find(l, "but nobody is dry: on as we are", 1, true) ~= nil end
  expect(t == nil and asks() == 0 and on_as and memory.shop == false, "short of water and nobody dry: on as we are, nobody asked", table.concat(said, " | "))
end
t = trip_for("b", 550)
expect(t ~= nil and not asked(), "gear worn, the smith 550 yards off: the trip", table.concat(said, " | "))
-- What a run may not begin without, said in "hi" as `start`: ammunition
-- under two stacks, a piece under a fifth, under four free slots make a
-- round though nobody said a need; training makes one only in a town.
local function start_for(letters, far, mem)
  said, moves = {}, {}
  memory = mem or {}
  for k in pairs(inc) do inc[k] = nil end
  wb.name = "Ragdan"
  wb.services = function() return { { entry = 1669, x = -740.1 + far, y = -2214, z = 16.1, distance = far } } end
  wb.sellers = function() return {} end
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  for tick = 1, 30 do
    local o = at(tick, -740.1, -2214.2)
    o.party = {}
    for i, n in ipairs({ "Ragmir", "Ragtok", "Ragsyn", "Ragbol" }) do
      o.party[i] = { name = n, guid = string.format("%016X", 0x157 + i), in_view = true, online = true, distance = 4, x = -742, y = -2214, z = 16.1,
                     health = 900, max_health = 900, power = 100, max_power = 100, power_type = 1, dead = false }
    end
    memory.trained_at = o.level
    memory.heard = memory.heard or {}
    memory.heard.ragsyn = { time = o.time, needs = false, short = "-", map = o.map, start = letters }
    decide(o)
  end
  local trip
  for _, l in ipairs(said) do if string.find(l, "off to the smith") then trip = l end end
  wb.services = function() return {} end
  return trip
end
t = start_for("a", 200)
expect(t ~= nil and string.find(t, "ragsyn:a (to begin)", 1, true), "a hunter under two stacks, nothing else said: a round before the run", table.concat(said, " | "))
t = start_for("r", 200)
expect(t ~= nil, "under four free slots: a round before the run", table.concat(said, " | "))
t = start_for("t", 200)
expect(t ~= nil, "a level past their training, a smith 200 yards off: a round", table.concat(said, " | "))
t = start_for("t", 500)
expect(t == nil and not asked(), "a level past their training, no town: no round and nothing asked", table.concat(said, " | "))
t = start_for("-", 200)
expect(t == nil, "nothing lacking: no round", table.concat(said, " | "))
t = start_for("a", 200, { start_shop = 0 })
expect(t == nil, "a round already made since the last run: not again for the same lack", table.concat(said, " | "))
-- "shop" from a lead asks it again all the same.
do
  start_for("a", 200, { start_shop = 0 })
  on_input("shop")
  local again
  said = {}
  for tick = 31, 60 do
    local o = at(tick, -740.1, -2214.2)
    o.party = {}
    for i, n in ipairs({ "Ragmir", "Ragtok", "Ragsyn", "Ragbol" }) do
      o.party[i] = { name = n, guid = string.format("%016X", 0x157 + i), in_view = true, online = true, distance = 4, x = -742, y = -2214, z = 16.1,
                     health = 900, max_health = 900, power = 100, max_power = 100, power_type = 1, dead = false }
    end
    memory.trained_at = o.level
    memory.heard.ragsyn = { time = o.time, needs = false, short = "-", map = o.map, start = "a" }
    wb.services = function() return { { entry = 1669, x = -740.1 + 200, y = -2214, z = 16.1, distance = 200 } } end
    decide(o)
  end
  wb.services = function() return {} end
  for _, l in ipairs(said) do if string.find(l, "off to the smith") then again = l end end
  expect(again ~= nil, "a round already made, then \"shop\" from a lead: a round again", table.concat(said, " | "))
end
-- The mark outlives a restart through what is kept: a round made, memory
-- emptied, and no second round for the same lack; an hour later, or with a
-- kept value of another shape, a round again.
do
  local kept
  wb.keep = function(k) kept = k return true end
  wb.kept = function() return kept end
  t = start_for("a", 200)
  expect(t ~= nil and type(kept) == "table" and type(kept.shopped) == "number", "a round made: its time is kept", kept and tostring(kept.shopped))
  t = start_for("a", 200)   -- memory = {}: a restart
  local told
  for _, l in ipairs(said) do if string.find(l, "before a restart: no second round", 1, true) then told = l end end
  expect(t == nil and told ~= nil, "after a restart, the round a few seconds old: no second round, said", table.concat(said, " | "))
  kept = { shopped = -4000 }
  t = start_for("a", 200)
  expect(t ~= nil, "a kept round over an hour old: a round again", table.concat(said, " | "))
  kept = { shopped = "yes" }
  t = start_for("a", 200)
  expect(t ~= nil, "a kept mark of another shape: a round, no error", table.concat(said, " | "))
  wb.keep, wb.kept = nil, nil
end
t = start_for(nil, 200)
expect(t == nil, "a hi of the old shape (no start word): no round, no error", table.concat(said, " | "))
t = start_for("a", 1445)
expect(t == nil and asked() ~= nil, "under two stacks, the smith 1445 yards off: a town asked for", table.concat(said, " | "))
-- An ask left behind holds nobody: placed 300 yards away, or a table of
-- another shape in memory, and the leader walks on.
do
  local function left(mem_far, x)
    start_for("a", 1445)
    memory.shop_far = mem_far or memory.shop_far
    memory.shop = false   -- the shopping switched off: nothing renews the ask
    moves = {}
    for tick = 31, 60 do
      local o = at(tick, x, -2214.2)
      o.party = {}
      for i, n in ipairs({ "Ragmir", "Ragtok", "Ragsyn", "Ragbol" }) do
        o.party[i] = { name = n, guid = string.format("%016X", 0x157 + i), in_view = true, online = true, distance = 4, x = x - 2, y = -2214, z = 16.1,
                       health = 900, max_health = 900, power = 100, max_power = 100, power_type = 1, dead = false }
      end
      memory.trained_at = o.level
      decide(o)
    end
    return memory.shop_far == nil and #moves > 0
  end
  expect(left(nil, -440.1), "asked, then placed 300 yards off: the ask dropped, walking on", tostring(memory.shop_far) .. " moves " .. #moves)
  expect(left({ since = "x" }, -740.1), "an ask of another shape in memory: dropped, no error, walking on", tostring(memory.shop_far) .. " moves " .. #moves)
  expect(left(nil, -740.1), "asked, then the shopping switched off (noshop): the ask dropped at once, walking on", tostring(memory.shop_far) .. " moves " .. #moves)
  -- The dungeon's own door over 1,500 yards off on our map: asked for, not
  -- walked to; at 1,000 it is walked.
  local function door_at(off)
    said, moves = {}, {}
    memory = { shop = false }
    for k in pairs(inc) do inc[k] = nil end
    wb.name = "Ragdan"
    wb.services = function() return {} end
    wb.sellers = function() return {} end
    assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
    for tick = 1, 30 do
      local o = at(tick, -740.1 + off, -2214.2)
      o.party = {}
      for i, n in ipairs({ "Ragmir", "Ragtok", "Ragsyn", "Ragbol" }) do
        o.party[i] = { name = n, guid = string.format("%016X", 0x157 + i), in_view = true, online = true, distance = 4, x = o.x - 2, y = -2214, z = 16.1,
                       health = 900, max_health = 900, power = 100, max_power = 100, power_type = 1, dead = false }
      end
      memory.trained_at = o.level
      memory.shop = false
      decide(o)
    end
    local n = 0
    for _, l in ipairs(said) do if string.find(l, ": a placement, not a walk", 1, true) and string.find(l, "PLACE US ragdan", 1, true) then n = n + 1 end end
    return n
  end
  local n = door_at(2000)
  expect(n == 0 and #moves > 0, "the dungeon's door 2,000 yards off, no whole way known: the walk is tried, nothing asked", n .. " moves " .. #moves .. " | " .. table.concat(said, " | "):sub(1, 400))
  -- A whole way there: walked at once, nothing asked (Thrall, 2026-12-25 06:42).
  wb.path = function() return { length = 2100, partial = false, points = {} } end
  n = door_at(2000)
  expect(n == 0 and #moves > 0, "the door 2,000 yards off and a whole way: walked, nothing asked", n .. " moves " .. #moves .. " | " .. table.concat(said, " | "):sub(1, 400))
  wb.path = nil
  n = door_at(1000)
  expect(n == 0 and #moves > 0, "the dungeon's door 1,000 yards off: walked", n .. " moves " .. #moves .. " | " .. table.concat(said, " | "):sub(1, 400))
  -- No nearer for a minute: asked for, once, standing. Ten minutes on: tried again.
  door_at(2000)
  for tick = 31, 400 do
    local o = at(tick, -740.1 + 2000, -2214.2)
    o.party = {}
    for i, nm in ipairs({ "Ragmir", "Ragtok", "Ragsyn", "Ragbol" }) do
      o.party[i] = { name = nm, guid = string.format("%016X", 0x157 + i), in_view = true, online = true, distance = 4, x = o.x - 2, y = -2214, z = 16.1,
                     health = 900, max_health = 900, power = 100, max_power = 100, power_type = 1, dead = false }
    end
    memory.trained_at, memory.shop = o.level, false
    decide(o)
  end
  local w = 0
  for _, l in ipairs(said) do if string.find(l, "got no nearer for a minute", 1, true) and string.find(l, "PLACE US ragdan", 1, true) then w = w + 1 end end
  local n0 = #moves
  expect(w == 1 and n0 > 0 and memory.far_ask.stuck, "the walk no nearer for a minute: asked for, once", w .. " moves " .. #moves .. " | " .. table.concat(said, " | "):sub(-400))
  -- The door 5,000 yards off and the planner's way partial: not walked after
  -- a minute, asked for ten (dga, 2026-12-25 12:22:51: 12,001 yards walked
  -- after one minute, dead in the Burning Steppes); then walked, said once.
  local function later(since)
    memory.far_ask.since = since
    memory.cutoff = nil
    said, moves = {}, {}
    for tick = 31, 60 do
      local o = at(tick, -740.1 + 5000, -2214.2)
      o.party = {}
      for i, nm in ipairs({ "Ragmir", "Ragtok", "Ragsyn", "Ragbol" }) do
        o.party[i] = { name = nm, guid = string.format("%016X", 0x157 + i), in_view = true, online = true, distance = 4, x = o.x - 2, y = -2214, z = 16.1,
                       health = 900, max_health = 900, power = 100, max_power = 100, power_type = 1, dead = false }
      end
      memory.trained_at, memory.shop = o.level, false
      decide(o)
    end
  end
  wb.path = function() return { length = 900, partial = true, points = {} } end
  n = door_at(5000)
  expect(n == 1 and #moves == 0 and memory.far_ask.way == "unknown", "the door 5,000 yards off, no whole way: asked for, standing", n .. " " .. tostring(memory.far_ask.way))
  later(-300)
  expect(#moves == 0, "and after a minute still not walked", #moves .. " | " .. table.concat(said, " | "):sub(-300))
  later(-2500)
  w = 0
  for _, l in ipairs(said) do if string.find(l, "not placed in ten minutes: walking the", 1, true) then w = w + 1 end end
  expect(w == 1 and #moves > 0, "after ten minutes it is walked, said once", w .. " moves " .. #moves .. " | " .. table.concat(said, " | "):sub(-300))
  wb.path = nil
end
-- Not placed in a minute: said once, on as we are, and no second ask.
do
  start_for("a", 1445)
  for tick = 31, 400 do
    local o = at(tick, -740.1, -2214.2)
    o.party = {}
    for i, n in ipairs({ "Ragmir", "Ragtok", "Ragsyn", "Ragbol" }) do
      o.party[i] = { name = n, guid = string.format("%016X", 0x157 + i), in_view = true, online = true, distance = 4, x = -742, y = -2214, z = 16.1,
                     health = 900, max_health = 900, power = 100, max_power = 100, power_type = 1, dead = false }
    end
    memory.trained_at = o.level
    memory.heard.ragsyn = { time = o.time, needs = false, short = "-", map = o.map, start = "a" }
    wb.services = function() return { { entry = 1669, x = -740.1 + 1445, y = -2214, z = 16.1, distance = 1445 } } end
    decide(o)
  end
  wb.services = function() return {} end
  local on = 0
  for _, l in ipairs(said) do if string.find(l, "not placed in a town in a minute: on as we are", 1, true) then on = on + 1 end end
  expect(on == 1 and asks() == 1 and memory.shop_far == nil, "not placed in a minute: on as we are, said once, asked once", on .. " " .. asks() .. " | " .. table.concat(said, " | "):sub(1, 600))
end

-- At the smith, more stops to follow: one who said "b" is waited for; one
-- who said only "d" is not (dga Kharanos 12:09:36: "done trading" after 15
-- s, Degzan worn and Degmir's bags full).
local function at_smith(short, ticks, absent)
  said, moves = {}, {}
  memory = {}
  for k in pairs(inc) do inc[k] = nil end
  wb.name = "Ragdan"
  wb.services = function(_, _, n)
    local list = { { entry = 1669, x = -735, y = -2214, z = 16.1, distance = 5 } }
    if crowd then   -- four more of the same holiday, together, then the town's smith
      for k = 1, 4 do list[#list + 1] = { entry = 1669 + k, x = -735 + k * 3, y = -2214, z = 16.1, distance = 5 + k * 3 } end
      list[#list + 1] = { entry = 1700, x = -735, y = -2160, z = 16.1, distance = 55 }
    end
    while #list > (n or 99) do table.remove(list) end
    return list
  end
  wb.sellers = function() return { { entry = 8931, x = -735 + 60, y = -2214, z = 16.1 } } end
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  for tick = 1, ticks do
    local o = at(tick, -740.1, -2214.2)
    if not absent then
      o.units = o.units or {}
      o.units[#o.units + 1] = { guid = "f130000000000669", entry = 1669, name = "Smith", hostile = false, dead = false, is_player = false,
                                x = -735, y = -2214, z = 16.1, distance = 5, npc_flags = 4096, unit_flags = 0, health = 100, max_health = 100, level = 30 }
    end
    o.party = {}
    for i, n in ipairs({ "Ragmir", "Ragtok", "Ragsyn", "Ragbol" }) do
      o.party[i] = { name = n, guid = string.format("%016X", 0x157 + i), in_view = true, online = true, distance = 4, x = -742, y = -2214, z = 16.1,
                     health = 900, max_health = 900, power = 100, max_power = 100, power_type = 1, dead = false }
    end
    memory.trained_at = o.level
    memory.heard = memory.heard or {}
    memory.heard.ragmir = { time = o.time, needs = true, short = short, map = o.map }
    decide(o)
  end
  wb.services = function() return {} end
  wb.sellers = function() return {} end
  for _, t in ipairs(said) do if string.find(t, "done trading", 1, true) then return true end end
  return false
end
expect(at_smith("d", 200), "at the smith, only water wanted: on to the next stop after a while", table.concat(said, " | "))
expect(not at_smith("db", 400), "at the smith, gear worn: waited for there though more stops follow", table.concat(said, " | "))
expect(at_smith("db", 900), "gear worn and never mended: three minutes, then on", table.concat(said, " | "))
-- No smith standing at the smith's place (dga Kharanos 12:09-12:28: entry
-- 26752 in the data, nobody there): set aside within seconds, not traded with.
at_smith("db", 40, true)
local set_aside = false
for _, t in ipairs(said) do if string.find(t, "no smith at", 1, true) then set_aside = true end end
expect(set_aside and type(memory.shop_bad) == "table" and #memory.shop_bad == 1, "no smith standing at its place: set aside for the next", table.concat(said, " | "))
-- Set aside, and the next four stand within 20 yards of it (a holiday's):
-- the town's smith past them is still found (dga Kharanos 12:35:06).
crowd = true
at_smith("db", 120, true)
crowd = nil
local on = false
for _, t in ipairs(said) do if string.find(t, "off to the smith, 54 yards", 1, true) then on = true end end
expect(on, "smiths set aside stand together: the town's one past them is found", table.concat(said, " | "))

if bad > 0 then error("failed: " .. bad) end
