-- A run left by the hearthstone ends as one left on foot: its line is written
-- when all are out, whatever the leader waited for while the stone was cast.
-- (Maldan's five, Stratholme, 2026-12-27 17:42:52 to 18:05, and Ourdan's, the
-- Slave Pens, 17:51:43: home, no "run N end", and asked for the old door.)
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
local OUT = 54   -- the tick the stone has us home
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
  memory.phase, memory.since, memory.stop = "ready", 0, #wc.stops + 1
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
    if opt.each then opt.each(tick, four) end
    for i, m in ipairs(four) do
      if tick % 8 == 1 then on_message(string.lower(m.name), string.format("hi %d %s 0 0 - 0 0 0 0", tick <= OUT and (opt.map or 43) or 1, i == 1 and "healer" or "dps")) end
      if tick > OUT then m.x, m.y, m.z = -6866, 731, 46 end
    end
    for n, h in pairs(opt.homes or {}) do if tick == 4 then on_message(n, h) end end
    if opt.member then on_message("baxhil", "st leave 0 509 1634 125 - 509 1634 125 - 0 0 0") end
    decide({ tick = tick, time = tick / 4, guid = "0000000000000156", map = tick <= OUT and (opt.map or 43) or 1, x = tick <= OUT and -192 or -6868, y = tick <= OUT and 76.5 or 730, z = tick <= OUT and z or 46, facing = 0, health = 900,
             max_health = 900, power = 100, max_power = 100, power_type = 1, level = 21, race = 6, class = 1, money = 1000, free_slots = 20,
             items = (opt.no_stone or opt.beyond) and {} or { STONE }, units = {}, objects = {}, party = four, errands = {}, presses = {}, auras = {},
             base_mana = 100, in_combat = opt.combat or false, moving = false, move_remaining = 0, dead = false, ghost = false })
  end
end

-- One of the four as `change` makes it while the stone is cast, well again at home.
local function cast(change, extra)
  scene(136.8, 100, { key = "strat", map = 329, memory = extra, each = function(t, four)
    local m = four[1]
    m.power, m.health, m.distance, m.dead = 100, 900, 3, false
    if #used > 0 and t <= OUT then change(m) end
  end })
end
local function ended(what)
  expect(#used == 1 and has("run 1 end strat") and not has("PLACE US"), what, #used .. " | " .. table.concat(said, " | "))
end
cast(function() end)
ended("all well: the run ends at home")
cast(function(m) m.health = 300 end)
ended("one hurt while the stone is cast: the run ends at home, nobody asks for the old door")
cast(function(m) m.dead, m.health = true, 0 end)
ended("one dead while the stone is cast: the same")
-- A run whose last stop is not reached goes on, whoever stands outside.
cast(function(m) m.health = 300 end, { stop = 1, phase = "ready", since = 0 })
expect(not has("run 1 end"), "stops left: outside is not the end", has("run 1 end"))
cast(function(m) m.health = 300 end, { stop = 1, phase = "ready", since = 0, run = { n = 1, at = 1, down = {}, back = {}, leaving = true } })
expect(not has("run 1 end"), "the mark of an earlier leaving, a stop taken up again: not the end", has("run 1 end"))
cast(function() end, { run = { n = 1, at = 1, down = {}, back = { true, true, true, true, true, true, true, true, true, true, true, true }, leaving = "x" } })
expect(true, "a mark of another shape: no error")
if bad > 0 then error("failed: " .. bad) end
