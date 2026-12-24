-- Three near places, every way to them cut short from the same spot in five
-- minutes: off the walkable ground, home by hearthstone. Not for two places,
-- not in a fight, not after moving on. A far trader whose way ends short is
-- the planner's search running out (Elnsyn's rogue trainers, 3,300 yd off,
-- 23 Dec): walked on, not dropped, and no hearthstone.
local inc = {}
function include(n)
  if inc[n] == nil then
    local f = loadfile(BRAINS .. "/world/" .. n .. ".lua") or assert(loadfile(BRAINS .. "/" .. n .. ".lua"))
    inc[n] = f()
  end
  return inc[n]
end
memory = {}
local used = 0
wb = setmetatable({ log = function() end, name = "Elnsyn",
  path = function(x, y, z) return { partial = true, points = { { -8650, 350, 100 }, { -8660, 360, 100 } } } end,
  use_item = function() used = used + 1 return true end,
  cooldown = function() return 0 end,
  home = function() return 0, -9460, 60 end,
  creature_name = function(e) return tostring(e) end },
  { __index = function() return function() end end })
local errands = include("errands")
local travel = include("travel")
local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local function obs(t, x, fight)
  return { map = 0, x = x or -8650, y = 350, z = 100, tick = t, level = 19, class = 4, units = {}, objects = {},
           items = { { entry = 6948, guid = 9 } }, quests = {}, errands = {}, money = 600, free_slots = 5,
           in_combat = fight, health = 100, max_health = 100, power = 100, max_power = 100 }
end
local TRAINERS = { { 917, -8800, 600 }, { 918, -8750, 380 }, { 13283, -8700, 450 } }
local function errand(t, i, x, fight)
  local m = memory.errands
  local n = TRAINERS[i]
  m.npcs[n[1]] = { entry = n[1], map = 0, x = n[2], y = n[3], z = 100, teaches = true, met = true }
  m.job = { entry = n[1], name = tostring(n[1]), wanted = { train = "strong" }, since = t }
  errands.step(obs(t, x, fight), {}, 900)
end
local function fresh() memory, used = {}, 0 errands.see(obs(1)) end

fresh()
errand(100, 1) errand(104, 2)
expect(used == 0, "two trainers cut short: not yet", used)
errand(108, 3)
expect(used == 1, "a third, from the same spot: the hearthstone", used)

fresh()
errand(100, 1) errand(104, 1) errand(108, 1)
expect(used == 0, "the same trainer three times: one place, no hearthstone", used)

fresh()
errand(100, 1) errand(104, 2) errand(108, 3, nil, true)
expect(used == 0, "in a fight: no hearthstone", used)

fresh()
errand(100, 1) errand(104, 2) errand(108, 3, -8530)
expect(used == 0, "having moved 120 yd on: counted afresh", used)

fresh()
errand(100, 1) errand(104, 2) errand(1400, 3)
expect(used == 0, "over five minutes apart: no hearthstone", used)
fresh()
local logged = {}
wb.log = function(t) logged[#logged + 1] = t end
for i = 1, 3 do errand(100 + 4 * i, i, -8019) end
local dropped = false
for _, t in ipairs(logged) do if t:find("dropped", 1, true) then dropped = true end end
expect(used == 0 and not dropped and memory.errands.job, "three far trainers, ways cut short: walked on, nothing dropped, no hearthstone", tostring(dropped))
wb.log = function() end
if bad > 0 then error("failed: " .. bad) end
