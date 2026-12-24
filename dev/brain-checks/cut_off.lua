-- Three different places, every way to them cut short from the same spot in
-- five minutes: off the walkable ground, home by hearthstone (Elnsyn, 19, on a
-- Burning Steppes mountainside: every errand "the way ends N yards short", 23
-- Dec). Not for two places, not in a fight, not after moving on.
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
  path = function(x, y, z) return { partial = true, points = { { -8019, -535, 176 }, { -8100, -500, 150 } } } end,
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
  return { map = 0, x = x or -8019, y = -535, z = 176, tick = t, level = 19, class = 4, units = {}, objects = {},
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
errand(100, 1) errand(104, 2) errand(108, 3, -7900)
expect(used == 0, "having moved 120 yd on: counted afresh", used)

fresh()
errand(100, 1) errand(104, 2) errand(1400, 3)
expect(used == 0, "over five minutes apart: no hearthstone", used)
if bad > 0 then error("failed: " .. bad) end
