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
local function has(t) for _, s in ipairs(said) do if string.find(s, t, 1, true) then return s end end end
local STONE = { entry = 6948, guid = "4000000000044429", count = 1 }
local function scene(z, ticks, opt)
  opt = opt or {}
  said, used, moves = {}, {}, 0
  for k in pairs(inc) do inc[k] = nil end
  wb = setmetatable({ name = opt.member and "Durtok" or "Baxhil", log = function(s) said[#said + 1] = s end,
    move_to = function() moves = moves + 1 if opt.refuse then return false, "no path: the destination is not on walkable ground" end return true end,
    use_item = function(g) used[#used + 1] = g end,
    spellbook = function() return {} end, spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end,
    spawns = function() return {} end }, { __index = function() return none end })
  memory = { shop = false }
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance wc")
  local wc = include("instances").instances.wc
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
    if opt.member then on_message("baxhil", "st leave 0 509 1634 125 - 509 1634 125 - 0 0 0") end
    decide({ tick = tick, time = tick / 4, guid = "0000000000000156", map = opt.map or 43, x = -192, y = 76.5, z = z, facing = 0, health = 900,
             max_health = 900, power = 100, max_power = 100, power_type = 1, level = 21, class = 1, money = 1000, free_slots = 20,
             items = opt.no_stone and {} or { STONE }, units = {}, objects = {}, party = four, errands = {}, presses = {}, auras = {},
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
-- 6. A value of another shape in memory: no error, the stone.
scene(-47.4, 40, { memory = { hearth = { at = "x" } } })
expect(#used == 1, "memory of another shape: as fresh", #used)
-- 7. A member the stone took to another continent, the leader there too and still saying
-- leave: no walk to the exit's numbers there, said once.
scene(57, 120, { member = true, map = 0, refuse = true })
expect(moves == 0 and has("out already, on map 0: no walk to the exit"), "a member out already on another map: no walk to the exit, said",
       moves .. " moves | " .. table.concat(said, " | "))
if bad > 0 then error("failed: " .. bad) end
