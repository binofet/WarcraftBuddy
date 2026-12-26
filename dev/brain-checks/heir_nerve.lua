-- The nerve a life begins with (world/quest.lua): an heir's own number, else 1; a new level is only a floor.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
wb = setmetatable({ name = "Ann" }, { __index = function() return function() end end })
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local quest = include("quest")
local function obs(level) return { tick = 100, time = 25, level = level, class = 1, map = 1, x = 0, y = 0, z = 0, health = 100, max_health = 100, power = 0, max_power = 100, power_type = 1,
  units = {}, objects = {}, party = {}, auras = {}, items = {}, quests = {}, presses = {}, errands = {} } end
-- One win adds 0.02 to what it was.
local function after_win(genes, level, q) memory = { genes = genes, quest = q } quest.fought(obs(level), true, 1) return memory.quest.nerve end
local function near(a, b) return math.abs(a - b) < 0.001 end
local n = after_win(nil, 1)
expect(near(n, 1.02), "nobody's heir: begins with 1, as before", n)
for _, own in ipairs({ 0.4, 0.7, 0.897, 1.1 }) do
  n = after_win({ nerve = own }, 1)
  expect(near(n, own + 0.02), "an heir of " .. own .. ": begins with it", n)
end
n = after_win({ wary = 0.8 }, 1)
expect(near(n, 1.02), "genes without a nerve: 1", n)
local function old(nerve) local q = { from = {}, givers = {}, spots = {}, drops = {}, cells = {}, skip = {}, opened = {}, done = 0, wrong = {} } q.nerve, q.nerve_level = nerve, 9 return q end
n = after_win({ nerve = 0.8 }, 10, old(0.7))
expect(near(n, 0.82), "a new level: losses forgotten up to its number", n)
n = after_win({ nerve = 0.8 }, 10, old(1.1))
expect(near(n, 1.12), "and what it has won is kept", n)
n = after_win({ nerve = 0.7 }, 9, old(1))
expect(near(n, 1.02), "one that began before this: goes on with what it has", n)
n = after_win(nil, 10, old(0.7))
expect(near(n, 0.92), "nobody's heir at a new level: 0.9 at least, as before", n)
if bad > 0 then error(bad .. " wrong") end
