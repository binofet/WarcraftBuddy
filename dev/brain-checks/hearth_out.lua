-- Leaving an instance by the hearthstone where its row says the exit cannot
-- be walked to from this height (the Wailing Caverns' upper level; Thrall,
-- 2026-12-25: hearth out, then the walk back in).
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, used, moves = {}, {}, 0
local none = function() end
local told, off = {}, false
local function has(t) for _, s in ipairs(said) do if string.find(s, t, 1, true) then return s end end end
local STONE = { entry = 6948, guid = "4000000000044429", count = 1 }
local function scene(z, ticks, opt)
  opt = opt or {}
  said, used, moves, told, off = {}, {}, 0, {}, false
  for k in pairs(inc) do inc[k] = nil end
  wb = setmetatable({ name = opt.member and "Durtok" or "Baxhil", log = function(s) said[#said + 1] = s end,
    kept = function() return { cleared = { bfd = true, dm = true } } end,   -- nothing else left for them to clear
    home = function() if opt.home then return opt.home[1], opt.home[2], opt.home[3], 0 end end,
    tell = function(n, t) told[#told + 1] = t end, mounted = function() return opt.mounted and not off end, dismount = function() off = true end,
    path = opt.whole ~= nil and function() return { length = 200, points = {}, partial = not opt.whole } end or nil,
    move_to = function() moves = moves + 1 if opt.refuse then return false, "no path: the destination is not on walkable ground" end return true end,
    use_item = function(g) used[#used + 1] = g end,
    items = opt.beyond and function() return { STONE } end or nil,   -- all we hold; obs.items stops at 64
    spellbook = function() return {} end, spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end,
    spawns = function() return {} end }, { __index = function() return none end })
  memory = { shop = false }
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance " .. (opt.key or "wc"))
  local wc = include("instances").instances[opt.key or "wc"]
  local down = {}
  for _, s in ipairs(wc.stops) do if s.boss then down[s.boss] = true end end
  memory.shop, memory.woke, memory.inside = false, "used", true
  memory.phase, memory.stop = "leave", #wc.stops + 1
  memory.run = { n = 1, at = 1, down = down, back = {} }
  if opt.memory then for k, v in pairs(opt.memory) do memory[k] = v end end
  local four = {}
  for i, n in ipairs({ "Baxbel", "Bonzin", "Dorfay", "Durtok" }) do
    four[i] = { name = n, guid = string.format("%016X", 0x157 + i), online = true, in_view = true, health = 900, max_health = 900, power = 100,
                max_power = 100, power_type = 1, dead = false, distance = 3, x = -191, y = 76, z = z, level = 21 }
  end
  if opt.member then four[4] = { name = "Baxhil", guid = "000000000000015B", online = true, in_view = false, health = 900, max_health = 900,
                                 power = 100, max_power = 100, power_type = 1, dead = false, distance = 999, level = 21 } end
  for tick = 1, ticks do
    memory.now = tick / 4
    for n, h in pairs(opt.homes or {}) do if tick == 4 then on_message(n, h) end end
    if opt.member then on_message("baxhil", "st leave 0 509 1634 125 - 509 1634 125 - 0 0 0") end
    decide({ tick = tick, time = tick / 4, guid = "0000000000000156", map = opt.map or 43, x = -192, y = 76.5, z = z, facing = 0, health = 900,
             max_health = 900, power = 100, max_power = 100, power_type = 1, level = 21, race = 6, class = 1, money = 1000, free_slots = 20,
             items = (opt.no_stone or opt.beyond) and {} or { STONE }, units = {}, objects = {}, party = four, errands = {}, presses = {}, auras = {},
             in_combat = opt.combat or false, moving = false, move_remaining = 0, dead = false, ghost = false })
  end
end
-- 1. On the upper level, leaving: the stone, once in fifteen seconds, and no walk.
scene(-47.4, 40)
expect(#used == 1 and used[1] == STONE.guid and moves == 0 and has("out by the hearthstone"), "upper level, leaving: the hearthstone is used once, standing, said",
       #used .. " used, " .. moves .. " moves | " .. table.concat(said, " | "))
-- 2. Still there after three tries: said once, the walk to the exit.
scene(-47.4, 400)
expect(#used == 3 and moves > 0 and has("did not take us out in three tries"), "three tries and still inside: the walk to the exit, said", #used .. " used, " .. moves .. " moves")
-- 3. Below that height: the exit on foot, no stone.
scene(-80, 40)
expect(#used == 0 and moves > 0, "below the height: the exit on foot", #used .. " used, " .. moves .. " moves")
-- 4. In a fight: no stone.
scene(-47.4, 40, { combat = true })
expect(#used == 0, "in a fight: the stone is not used", #used)
-- 5. No stone in the bags: the walk, no error.
scene(-47.4, 40, { no_stone = true })
expect(#used == 0 and moves > 0, "no hearthstone: the walk as before", #used .. " used, " .. moves .. " moves")
-- 5b. The stone the 77th thing we hold: used all the same (Vendan's five, Stratholme, 2026-12-26 02:25:52).
scene(-47.4, 40, { beyond = true })
expect(#used == 1 and moves == 0, "the stone beyond the list's 64: used", #used .. " used, " .. moves .. " moves")
-- 6. A value of another shape in memory: no error, the stone.
scene(-47.4, 40, { memory = { hearth = { at = "x" } } })
expect(#used == 1, "memory of another shape: as fresh", #used)
-- 6b. Stratholme's main gate: the only door out is through the undead side
-- (Hoxdan's five, 2026-12-26 00:53): the stone, from street level too.
scene(136.8, 40, { key = "strat", map = 329 })
expect(#used == 1 and moves == 0 and has("out by the hearthstone"), "Stratholme, the main gate done: out by the hearthstone", #used .. " used, " .. moves .. " moves")
-- 6c. The five stones lead to one place, or not (Hoxdan's five, 2026-12-26 00:58).
do
  local N, S = "home 0 -8950 -132", "home 1 10311 832"
  local HOME = { 0, -8950, -132 }
  local opt = { key = "strat", map = 329, home = HOME, whole = true }
  local function with(a, b, c, d, t) local o = { homes = { baxbel = a, bonzin = b, dorfay = c, durtok = d } } for k, v in pairs(opt) do o[k] = v end
    for k, v in pairs(t or {}) do o[k] = v end return o end
  scene(136.8, 40, with(N, N, N, N))
  local n = 0
  for _, t in ipairs(told) do if t == N then n = n + 1 end end
  expect(#used == 1 and moves == 0 and n >= 4, "all five homes one place: said to the others, then the stone", #used .. " " .. moves .. " " .. n)
  scene(136.8, 40, with(N, S, N, N))
  expect(#used == 0 and moves > 0 and has("the hearthstones lead apart") and has("bonzin's to 10311 832 on map 1"), "one of them elsewhere, the way out whole: on foot, said",
         #used .. " " .. moves .. " | " .. table.concat(said, " | "))
  scene(136.8, 40, with(N, S, N, N, { whole = false }))
  expect(#used == 1 and moves == 0 and has("by the stone all the same"), "elsewhere and no whole way: the stone, said", #used .. " " .. moves)
  scene(136.8, 30, with(N, N))
  expect(#used == 0 and moves == 0, "two have not said theirs: we wait", #used .. " " .. moves)
  scene(136.8, 60, with(N, N))
  expect(#used == 1, "ten seconds of it at most, then the stone", #used)
  scene(136.8, 40, with(N, N, N, N, { memory = { homes = 5, homes_heard = "x" } }))
  expect(#used == 1, "memory of another shape: as fresh", #used)
  scene(136.8, 40, with(N, N, N, N, { mounted = true }))
  expect(#used == 1 and off, "mounted: off the mount first", #used .. " " .. tostring(off))
end
-- 7. A member the stone took to another continent, the leader there too and still saying
-- leave: no walk to the exit's numbers there, said once.
scene(57, 120, { member = true, map = 0, refuse = true })
expect(moves == 0 and has("out already, on map 0: no walk to the exit"), "a member out already on another map: no walk to the exit, said",
       moves .. " moves | " .. table.concat(said, " | "))
-- 8. The run's end outside, all five out (dg4h 2026-12-25 07:13:13: the
-- party disbanded, and the Disciple's walk met a new copy): with the four
-- fanglords dead the party stays formed and goes on to the second visit;
-- one of them alive, or a row with no second visit, disbands as ever; the
-- second visit's own end disbands and comes back to the first row.
do
  local function out(opt)
    opt = opt or {}
    local heard = {}
    for _, n in ipairs({ "baxbel", "bonzin", "dorfay", "durtok" }) do heard[n] = { time = 0.25, map = 1, role = n == "baxbel" and "healer" or "dps", close = true } end
    local m = { heard = heard }
    for k, v in pairs(opt.memory or {}) do m[k] = v end
    scene(96, 16, { map = 1, memory = m })   -- twelve ticks of standing after the stone, then the end
  end
  out()
  expect(memory.instance == "wcd" and memory.reset == nil and has("the party stays formed and the copy is kept") and has("run 1 end wc"),
         "the four dead, a run's end: no disband, on to the Disciple's walk", tostring(memory.instance) .. " " .. tostring(memory.reset) .. " | " .. table.concat(said, " | "))
  expect(type(memory.second) == "table", "and where we came from is kept", type(memory.second))
  out({ memory = { run = { n = 1, at = 1, down = { [3671] = true, [3669] = true, [3670] = true }, back = {} } } })
  expect(memory.instance == "wc" and memory.reset ~= nil, "Serpentis not dead in this run: the party disbands as ever", tostring(memory.instance) .. " " .. tostring(memory.reset))
  -- The second visit's end.
  local function back(second)
    said = {}
    on_input("instance wcd")
    memory.second = second
    memory.phase, memory.stop, memory.inside, memory.woke, memory.shop = "leave", 3, true, "used", false
    memory.run = { n = 2, at = 1, down = { [3654] = true }, back = {} }
    for _, n in ipairs({ "baxbel", "bonzin", "dorfay", "durtok" }) do memory.heard[n] = { time = 4.25, map = 1, role = "dps", close = true } end
    local four = {}
    for i, n in ipairs({ "Baxbel", "Bonzin", "Dorfay", "Durtok" }) do
      four[i] = { name = n, guid = string.format("%016X", 0x157 + i), online = true, in_view = true, health = 900, max_health = 900, power = 100,
                  max_power = 100, power_type = 1, dead = false, distance = 3, x = -191, y = 76, z = 96, level = 21 }
    end
    memory.now = 4.25
    decide({ tick = 17, time = 4.25, guid = "0000000000000156", map = 1, x = -192, y = 76.5, z = 96, facing = 0, health = 900,
             max_health = 900, power = 100, max_power = 100, power_type = 1, level = 21, race = 6, class = 1, money = 1000, free_slots = 20,
             items = { STONE }, units = {}, objects = {}, party = four, errands = {}, presses = {}, auras = {},
             in_combat = false, moving = false, move_remaining = 0, dead = false, ghost = false })
  end
  out()
  back(memory.second)
  expect(memory.instance == "wc" and memory.reset ~= nil and memory.second == nil and has("back to Wailing Caverns"),
         "the second visit's end: the party disbands, back to the first row", tostring(memory.instance) .. " " .. tostring(memory.reset) .. " | " .. table.concat(said, " | "))
  out()
  local ok, err = pcall(back, "x")
  expect(ok and memory.instance == "wc" and memory.reset ~= nil, "a mark of another shape (or none, after a restart): back all the same, no error", tostring(err) .. " " .. tostring(memory.instance))
end
if bad > 0 then error("failed: " .. bad) end
