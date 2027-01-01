-- The leader waiting on one who stays far goes to them after two minutes:
-- they may have no way to us (dgh at the Wailing Caverns, 2026-12-23
-- 10:50-11:50: Ragmir 28 yards off, "cannot get closer", an hour of waiting).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, kept, moves = {}, nil, {}
local none = function() end
wb = setmetatable({
  name = "Degdan",
  log = function(t) said[#said + 1] = t end,
  keep = function(t) kept = t return true end, kept = function() return kept end,
  spellbook = function() return {} end, spell_count = function() return 0 end,
  services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end,
  combo_points = function() return 0 end, cooldown = function() return 0 end,
  move_to = function(x, y, z) moves[#moves + 1] = { tick = memory.now, x = x, y = y } return true end,
  approach = function() return true end,
  path = function(x, y, z) return { length = 10, partial = false, points = {} } end,
}, { __index = function() return none end })
local first
local ALL, WAY, FOE = nil, nil, nil   -- all four far; the way is partial; where one stands
local function run(far_of, ticks, shape, dist)
  said, moves, first = {}, {}, nil
  for k in pairs(inc) do inc[k] = nil end
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance stocks")
  memory.woke, memory.inside, memory.phase = "used", true, "ready"
  memory.run = { n = 1, at = 0, last_fight = 0, pulls = 5, down = {} }
  memory.stop, memory.since = 2, 1000
  if shape then memory.far_wait = shape end
  for tick = 1, ticks do
    local t = tick + 8000
    local o = { tick = t, time = t / 4, guid = "0000000000000300", map = 34, x = 0, y = 0, z = 0, facing = 0,
                health = 900, max_health = 900, power = 0, max_power = 1000, power_type = 1, level = 25, class = 1,
                money = 10000, free_slots = 20, items = {}, units = {}, party = {}, errands = {}, presses = {}, auras = {}, objects = {},
                in_combat = false, moving = false, move_remaining = 0, dead = false, ghost = false }
    for i, n in ipairs({ "Degmir", "Degzan", "Degvar", "Degbel" }) do
      local far = ALL or n == far_of(tick)
      o.party[i] = { name = n, guid = string.format("%016X", 0x400 + i), unit = 100 + i, in_view = not far, online = true, distance = far and 45 or 3,
                     x = far and (dist and dist(tick) or 30) or -3, y = far and (dist and 0 or 33) or 0, z = 0, health = 900, max_health = 900, power = 900, max_power = 900,
                     power_type = 0, level = 25, dead = false }
      memory.now = o.time
      on_message(n, string.format("hi 34 %s 0 0 0 1 0 0 - 0", n == "Degmir" and "healer" or "dps"))
    end
    if FOE then o.units[1] = { guid = "f130001000000001", entry = 1707, name = "Defias Captive", hostile = true, dead = false, is_player = false, health = 900, max_health = 900,
      level = 25, distance = FOE, x = FOE, y = 0, z = 0, unit_flags = 0, facing = 0, reach = 1.5 } end
    wb.path = function(x, y, z) return { length = 10, partial = WAY or false, points = { { x, y, z } } } end
    local before = #moves
    decide(o)
    if not first and #moves > before and (dist or moves[#moves].x == 30) then first = tick end
  end
end
run(function() return "Degmir" end, 560)
local line
for _, t in ipairs(said) do if string.find(t, "degmir has stayed", 1, true) then line = t end end
expect(first and first > 400, "two minutes of waiting, then the leader walks to her", tostring(first))
expect(line ~= nil, "said", table.concat(said, " | "))
-- Two of ours far by turns, a minute and a quarter each: one wait, and the
-- leader goes after two minutes of it, not never.
run(function(tick) return math.floor(tick / 300) % 2 == 0 and "Degmir" or "Degzan" end, 700)
expect(first and first > 400 and first < 560, "two far by turns: one wait of two minutes, then to the one far now", tostring(first))
-- A wait of long ago left in memory (no word of it for half a minute): a new wait, not at once.
run(function() return "Degmir" end, 300, { name = "degmir", tick = 100, seen = 100 })
expect(first == nil, "an old wait left in memory: the two minutes begin anew", tostring(first))
do
  local ok, err = pcall(run, function() return "Degmir" end, 100, "x")
  expect(ok, "a wait of another shape in memory: no error", tostring(err))
  ok, err = pcall(run, function() return "Degmir" end, 100, { name = "degmir", tick = "x" })
  expect(ok, "a wait of the old shape with a bad tick: no error", tostring(err))
end
-- On the way to us, 605 yards and nearer by four each second: waited for, however long
-- (Ouldan, the Slave Pens, 2026-12-26 14:06:41). And once they stop: two minutes.
run(function() return "Degmir" end, 560, nil, function(tick) return 605 - tick end)
expect(first == nil, "on the way to us: not gone to", tostring(first))
run(function() return "Degmir" end, 900, nil, function(tick) return 605 - math.min(tick, 300) end)
expect(first and first > 700 and first < 860, "they stop on the way: two minutes from then", tostring(first))
-- Two yards nearer every forty seconds, and standing between (Ragbol, the Sunken Temple, 1 January 2027, 16:12 to 16:19): gone to.
run(function() return "Degmir" end, 900, nil, function(tick) return 123 - 2 * math.floor(tick / 160) end)
expect(first and first > 480 and first < 560, "creeping nearer, two yards in forty seconds: to them after two minutes of standing", tostring(first))
-- On a winding way, nearer for five seconds and as far again for five: waited for all the while it gains on the whole.
run(function() return "Degmir" end, 900, nil, function(tick) local s = tick % 40 return 605 - math.floor(tick / 40) * 10 - (s < 20 and s or 40 - s) end)
expect(first == nil, "by a winding way, walking: waited for", tostring(first))
-- Two on their way side by side, the farther one by turns: waited for (Uther's reading of PR 2132).
for _, turn in ipairs({ 1, 2, 3, 5 }) do
  run(function(tick) return math.floor(tick / turn) % 2 == 0 and "Degmir" or "Degzan" end, 900, nil, function(tick) return 905 - tick end)
  expect(first == nil, "two on their way, the farther one by turns of " .. turn .. ": waited for", tostring(first))
end
-- Alone, the four 311 yards off and not coming (Ouldan, the Slave Pens, 2026-12-26 14:06:41):
-- by a whole way nobody watches, or not at all, and then all of us out.
local function far_off() return 311 end
local function out() return memory.stop end
ALL = true
run(function() return "Degmir" end, 560, nil, far_off)
expect(first and first > 400 and moves[#moves].x == 311, "alone, the way whole and free: to them after two minutes", tostring(first))
local function stayed() for _, t in ipairs(said) do if string.find(t, "not going there alone, all of us out", 1, true) then return t end end return nil end
local function toward() for _, m in ipairs(moves) do if m.x == 311 then return true end end return false end
FOE = 80
run(function() return "Degmir" end, 560, nil, far_off)
expect(stayed() and string.find(stayed(), "Defias Captive stands by the way", 1, true) and not toward() and out() > 5, "one stands on the way: not alone past it, all out", tostring(stayed()) .. " " .. tostring(out()))
FOE, WAY = nil, true
run(function() return "Degmir" end, 560, nil, far_off)
expect(stayed() and string.find(stayed(), "no way there on foot", 1, true) and not toward(), "no whole way to them: all out", tostring(stayed()))
ALL, FOE = nil, 20
run(function() return "Degmir" end, 560)
expect(not stayed(), "with three of ours by us: as before", tostring(stayed()))
if bad > 0 then error("failed: " .. bad) end
