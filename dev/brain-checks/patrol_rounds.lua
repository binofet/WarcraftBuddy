-- A patrol that walks a round is let pass before the pack it passes is pulled
-- (dungeon/rounds.lua; the Alliance 61s in the Blood Furnace, 2026-12-25
-- 17:03:10: pulled 37 s after three guards had passed, back 19 s after it).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, kept, told, used, cast = {}, nil, {}, {}, {}
local none = function() end
local SPELLS = { [118] = "Polymorph", [12975] = "Last Stand", [2054] = "Heal", [6770] = "Sap", [355] = "Taunt", [1161] = "Challenging Shout",
                 [100] = "Charge", [1784] = "Stealth" }
local moved   -- the last place walked to
local function base(name, extra)
  said, kept, told, used, cast, moved = {}, nil, {}, {}, {}, nil
  local t = {
    name = name,
    log = function(s) said[#said + 1] = s end,
    keep = function(k) kept = k return true end, kept = function() if KEPT_BEATS then kept = kept or {} kept.beats = KEPT_BEATS end return kept end,
    spellbook = function() return {} end, spell_count = function() return 0 end,
    services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end,
    creature = function() return { type = 7, rank = 1 } end,
    combo_points = function() return 0 end, cooldown = function() return 0 end, mounted = function() return false end,
    move_to = function(x, y, z) moved = { x = x, y = y, z = z } return true end, approach = function(g) moved = { guid = g } return true end,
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
local function sap_said() for _, s in ipairs(said) do if string.match(s, "^DG [%d.]+ sap: ") then return s end end end
local function obs_of(tick, guid, class, extra)
  local o = { tick = tick, time = tick / 4, guid = guid, map = 34, x = 0, y = 0, z = 0, facing = 0,
              health = 900, max_health = 900, power = 300, max_power = 1000, power_type = class == 1 and 1 or 0, base_mana = 300,
              level = 25, class = class, money = 10000, free_slots = 20, items = {}, units = {}, party = {}, errands = {}, presses = {},
              auras = {}, objects = {}, in_combat = true, moving = false, move_remaining = 0, dead = false, ghost = false }
  for k, v in pairs(extra or {}) do o[k] = v end
  return o
end



local ME = "0000000000000300"
local GUARD = 77
-- Three guards, a round of 56 seconds (224 ticks), 18 yards from the pack at
-- its near end and some 70 at its far one.
local function guard_at(tick, i, still)
  local a = 2 * math.pi * ((still or tick) - 20) / 224 + i * 0.05
  return 60 - 26 * math.cos(a), 30 + 26 * math.sin(a) - 20
end
local function scene(ticks, opt)
  base("Degdan")
  include("field").patrols = function(u) return u.entry == GUARD end
  for _, p in ipairs(include("instances").parties) do p.one_wait_trial = opt.trial end
  memory.phase, memory.stop, memory.since = "ready", 2, -10000
  memory.on_map, memory.arrived = 34, 0
  memory.run = { n = 3, at = 1, last_fight = 0, pulls = 5, down = {} }
  if opt.shape then memory.rounds, memory.round_wait = { x = 3, y = { way = 1 } }, "x" end
  local pulled
  for tick = 1, ticks do
    local o = obs_of(50000 + tick, ME, 1, { in_combat = false, power = 0 })
    for i = 1, opt.pack or 3 do
      o.units[i] = { guid = "F13000060000002" .. i, entry = 1700 + i, name = "Summoner " .. i, hostile = true, dead = false, is_player = false, health = 1500,
                     max_health = 1500, x = 20 + i, y = i, z = 0, distance = 20 + i, moving = false, power_type = 1, max_power = 0, power = 0, unit_flags = 0,
                     level = 24, facing = 0 }
    end
    for i = 1, opt.guards or 3 do
      local x, y = guard_at(tick, i, opt.still)
      local d = math.sqrt(x * x + y * y)
      if d < 75 then
        o.units[#o.units + 1] = { guid = "F13000060000009" .. i, entry = GUARD, name = "Warden", hostile = true, dead = opt.dead and tick > 60 or false, is_player = false,
                                  health = 1500, max_health = 1500, x = x, y = y, z = 0, distance = d, moving = not opt.still, power_type = 1, max_power = 0, power = 0,
                                  unit_flags = 0, level = 24, facing = 0 }
      end
    end
    for i, n in ipairs({ "Degmir", "Degzan", "Degvar", "Degbel" }) do
      o.party[i] = { name = n, guid = string.format("%016X", 0x400 + i), unit = 100 + i, in_view = true, online = true, distance = 4, x = -4, y = 0, z = 0,
                     health = 900, max_health = 900, power = tick < 150 and 100 or 1500, max_power = 1500, power_type = 0, level = 25, dead = false }
      memory.now = o.time
      on_message(n, string.format("hi 34 %s 0 0 0 1 0 %d - 0", n == "Degmir" and "healer" or "damage", tick < 150 and 1 or 0))
    end
    decide(o)
    if not pulled and memory.phase == "pull" then pulled = tick end
  end
  return pulled
end
-- Passed at tick 20, the pull ready at 150: back at 244.
local at = scene(420, {})
expect(at and at > 244, "the round known, its next pass due: not pulled before it", tostring(at) .. " " .. table.concat(said, " | "))
expect(has("walk a round past Summoner 1") or has("walk a round past"), "and said", table.concat(said, " | "))
local gx, gy = guard_at(at or 0, 2)
expect(at and at < 330, "pulled when it has gone by", at)
at = scene(420, { guards = 0 })
expect(at and at < 200, "no patrol: pulled at once", at)
at = scene(420, { still = 132 })
expect(at and at < 200, "a patrol never seen near the pack: pulled at once", at)
at = scene(420, { dead = true })
expect(at and at < 200, "the patrol killed: pulled at once", at)
-- One wait for a pull, not two (one_wait.lua): the same guards, waited for by the
-- round, then again as they stand by the pack. The trial leaves the second out.
local before = scene(420, {})
at = scene(420, { trial = true })
expect(has("near after round, left out") and at and before and at < before, "a second wait for one pull left out: pulled sooner", tostring(at) .. " " .. tostring(before) .. " " .. table.concat(said, " | "))
at = scene(420, { shape = true })
expect(at and at > 244, "memory of another shape: no error", at)

-- The record alone: ninety seconds at most, and two in all are not waited for.
local M = assert(loadfile(BRAINS .. "/dungeon/rounds.lua"))()
local pack = { { guid = "p", x = 0, y = 0, name = "Pack" }, { guid = "q", x = 1, y = 0 } }
local function alone(n, far)
  memory = {}
  local lines = 0
  for t = 1, 20 do
    local o = { tick = 8 * t, units = {} }
    for i = 1, n do o.units[i] = { guid = "g" .. i, x = t < 5 and 20 or 40, y = i, hostile = true, name = "Warden" } end
    M.track(o, function() return true end)
  end
  local waited = 0
  for t = 161, 700 do if M.wait({ tick = t }, pack, function() lines = lines + 1 end) then waited = waited + 1 end end
  return waited, lines
end
local n, lines = alone(3)
expect(n > 200 and n <= 360 and lines <= 2, "waited for, ninety seconds at most, said twice at most", n .. " " .. lines)
expect(alone(1) == 0, "one guard and a pack of two: not waited for")
-- A pack that walks itself, eighteen yards to and fro: ninety seconds in all,
-- not anew at each place (Scholomance, 2026-12-28 10:59 to 12:20). After a fight
-- another place is another wait.
do
  memory = { run = { last_fight = 5 } }
  for t = 1, 20 do
    local o = { tick = 8 * t, units = {} }
    for i = 1, 3 do o.units[i] = { guid = "g" .. i, x = t < 5 and 20 or 40, y = i, hostile = true, name = "Warden" } end
    M.track(o, function() return true end)
  end
  local function walks(from, to)
    local waited = 0
    for t = from, to do
      local r = {} for i = 1, 3 do r[i] = { guid = "g" .. i, x = 40, y = i, hostile = true, name = "Warden" } end
      if t % 8 == 0 then M.track({ tick = t, units = r }, function() return true end) end
      local there = math.floor(t / 20) % 2 == 1
      local walking = { { guid = "p", x = there and 8 or 0, y = there and -16 or 0, name = "Pack" }, { guid = "q", x = 1, y = 0 } }
      for _, l in pairs(memory.rounds) do if l.way[1] then l.way[1] = { x = 20, y = 1, tick = t - 100 } end end   -- passed again and again
      if M.wait({ tick = t }, walking, function() end) then waited = waited + 1 end
    end
    return waited
  end
  local first = walks(161, 1200)
  expect(first == 360, "a pack that walks: ninety seconds in all", first)
  memory.run.last_fight = 300
  local again = walks(1201, 1300)
  expect(again > 50, "after a fight another place is another wait", again)
end
-- Three that circle the pack itself, once a minute at 23 to 29 yards (the
-- Blood Furnace, 2026-12-25 20:25:30): waited for at every place of their
-- round, the ninety seconds at most as ever.
local function circling(radius, watched, at)
  memory = {}
  for t = 1, watched do
    local o = { tick = t, units = {} }
    for i = 1, 3 do
      local a = 2 * math.pi * (at + t - watched) / 240 + i * 0.05
      o.units[i] = { guid = "g" .. i, x = 3 + radius * math.cos(a), y = radius * math.sin(a), hostile = true, name = "Warden" }
    end
    M.track(o, function() return true end)
  end
  return M.wait({ tick = watched + 1 }, pack, function() end)
end
local pulled = {}
for at = 0, 230, 10 do if not circling(26, 104, at) then pulled[#pulled + 1] = at end end
expect(#pulled == 0, "circling the pack: not pulled at any place of their round", table.concat(pulled, " "))
expect(not circling(60, 104, 0), "a round far about it, never near: pulled")
if bad > 0 then error("failed: " .. bad) end
