-- Gear broken, the mender out here given up, home by the stone (world/errands.lua): the smith at home is asked for at once.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, W = {}, nil
wb = setmetatable({ log = function(l) said[#said + 1] = l end, name = "Zagbel", item = function() return { item_level = 40, class = 4, subclass = 1, inventory_type = 5, quality = 2 } end,
  home = function() return 0, 0, 0, 60 end, creature_name = function(e) return "smith " .. e end, kept = function() return {} end, keep = function() return true end,
  spell_count = function() return 1 end, spellbook = function() return {} end }, { __index = function() return function() end end })
local errands
local function obs(t) return { map = 0, x = W.x, y = 0, z = 60, tick = t, time = t / 4, level = 51, class = 5, race = 5, money = 3400, units = {}, objects = {}, auras = {}, quests = {}, errands = {}, party = {},
  items = { { entry = 9, guid = "w", worn = true, slot = 15, bag = 255, count = 1, durability = 0, max_durability = 100 } }, free_slots = 20, health = 100, max_health = 100, power = 100, max_power = 100, in_combat = false } end
local function out(home)
  inc, memory, said, W = {}, {}, {}, { x = 3000 }
  errands = include("errands")
  local travel = include("travel")
  travel.home = function() return home end
  travel.homing = function() return false end
  travel.to = function() return "going" end
  errands.see(obs(1))
  local m = memory.errands
  m.npcs = { [1] = { entry = 1, map = 0, x = 3100, y = 0, z = 60, mends = true, sells = true, met = true, stock = {}, camp = true },
             [2] = { entry = 2, map = 0, x = 60, y = 0, z = 60, mends = true, sells = true, met = true, stock = {} } }
  m.job = { entry = 1, name = "Mu'uta", wanted = { repair = "urgent" }, since = 1 }
  errands.step(obs(4), {}, 900)
  return m
end
local function smith(m, from, to) for t = from, to, 4 do errands.step(obs(t), {}, 900) if m.job then return m.job.entry == 2 and t end end end
local m = out(true)
expect(not m.job and m.cool.repair, "given up out there: a mender waits three minutes", m.cool.repair)
expect(not smith(m, 8, 60), "still out there, the stone being cast: none", m.job and m.job.entry)
W.x = 10
local at = smith(m, 64, 200)
expect(at == 64, "home: to the smith at once", at)
m = out(false) W.x = 10
expect(not smith(m, 8, 200), "no stone: it rests as before", m.job and m.job.entry)
-- The town at home closed to us for its players: the smith all the same, once we stand in it; from outside not.
local town = function(_, p) return p.x < 500 end
m = out(true) errands.closed, m.npcs[2].x, W.x = town, 180, 10
at = smith(m, 64, 200)
expect(at == 64, "landed in a town closed to us, the smith 170 yd off: to him", at)
m = out(true) errands.closed, m.npcs[2].x, m.cool.repair, W.x = town, 180, nil, 600
expect(not smith(m, 8, 200), "from outside: not into it", m.job and m.job.entry)
m = out(true) m.stoned = "old" W.x = 10
expect(pcall(smith, m, 8, 60), "another shape in the memory: left aside")
if bad > 0 then error(bad .. " wrong") end
