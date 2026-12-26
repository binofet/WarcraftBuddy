-- Searching for a quest where every way is refused after some seconds of trying
-- ways round: each counts as refused, and four use up a third of the search
-- (world/quest.lua, M.explore and M.step).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
wb = setmetatable({ name = "Dunhil", log = function() end }, { __index = function() return function() end end })
local t, x
local function run(ticks, step, go)
  inc, memory, t, x = {}, {}, 1000, 0
  local quest = include("quest")
  local function obs() return { tick = t, map = 1, x = x, y = 0, z = 0, level = 32, class = 1, race = 6, health = 100, max_health = 100, units = {}, objects = {}, quests = {}, party = {}, presses = {}, items = {}, auras = {}, moving = step > 0, move_remaining = 50 } end
  quest.contest(obs(), 9e5, 9e5, 1, 1)
  memory.quest.cells = {}
  local most = 0
  for _ = 1, ticks do
    t, x = t + 1, x + step
    quest.explore(obs(), go, { map = 1, x = 0, y = 0, z = 0 }, 220)
    most = math.max(most, memory.quest.refusals or 0)
  end
  return most
end
local function late(ticks, answer)
  local since = {}
  return function(_, g) since[g] = since[g] or t return t - since[g] >= ticks and answer or "going" end
end
local n = run(60, 0, late(7, "stuck"))
expect(n >= 4, "refused after two seconds each, on the spot: counted", n)
n = run(60, 0, late(1e9))
expect(n >= 4, "no step made towards any: counted", n)
n = run(60, 0, late(0, "stuck"))
expect(n >= 4, "refused at once: counted, as before", n)
n = run(100, 2, late(8, "stuck"))
expect(n == 0, "given up sixteen yards on: not", n)
n = run(60, 0, late(7, "there"))
expect(n == 0, "come there: not", n)
if bad > 0 then error(bad .. " wrong") end
