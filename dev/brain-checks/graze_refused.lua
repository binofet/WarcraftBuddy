-- Hunting grounds all refused where we stand, each after two seconds of trying
-- ways round: after four, two minutes without (world/quest.lua, M.graze).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, t, x = {}, 1000, 0
local places = {}
for i = 1, 40 do places[i] = { x = 5000 + i * 50, y = 0, z = 0 } end
wb = setmetatable({ name = "Barmir", log = function(s) said[#said + 1] = s end, spawns = function() return places end }, { __index = function() return function() end end })
local quest
local function obs(moving) return { tick = t, map = 0, x = x, y = 0, z = 0, level = 40, class = 1, race = 3, health = 100, max_health = 100, units = {}, objects = {}, quests = {}, party = {}, presses = {}, items = {}, auras = {}, moving = moving, move_remaining = 50 } end
local function run(ticks, moving, go)
  inc, memory, said, t, x = {}, {}, {}, 1000, 0
  quest = include("quest")
  quest.contest(obs(), 9e5, 9e5, 1, 1)
  memory.quest.spots = { [77] = { level = 40, wild = true } }
  for _ = 1, ticks do t = t + 1 quest.graze(obs(moving), go) end
  local n = 0
  for _, s in ipairs(said) do if s:find("creatures of our level at", 1, true) then n = n + 1 end end
  return n
end
local since = {}
local function late(ticks, answer)                 -- "going" for so long, then the answer
  since = {}
  return function(_, g) since[g] = since[g] or t return t - since[g] >= ticks and answer or "going" end
end
local n = run(400, false, late(6, "stuck"))
expect(n == 4 and memory.quest.no_way, "refused after a second and a half each: four, then a rest", n)
n = run(400, false, late(1e9))
expect(n == 4, "no step made towards any: the same", n)
n = run(1000, false, late(6, "stuck"))
expect(n == 8 and memory.quest.no_way.prev, "and after two minutes four more: walled in twice, for life.lua to act on", n)
n = run(200, true, function(o, g) x = x + 2 return t % 10 == 0 and "stuck" or "going" end)
expect(n > 4, "given up on the way, twenty yards on: another at once, as before", n)
n = run(60, false, late(4, "there"))
expect(n > 4, "come there and gone on to the next: no refusal", n)
-- A camp ahead whichever way it turns: four, then other work; no wall for life.lua.
local plain = obs
local camp = {}
for i = 1, 4 do camp[i] = { guid = "c" .. i, entry = 9, level = 40, hostile = true, dead = false, distance = 35, bearing = 0, x = 35, y = i, z = 0, health = 100 } end
obs = function(moving) local o = plain(moving) o.units = camp return o end
n = run(400, true, late(1e9))
expect(n == 4 and not memory.quest.no_way, "a camp ahead at each choice: four, then a rest", n)
-- The same seen only after a few steps, one way and then the other.
local dir = 1
obs = function(moving) local o = plain(moving) o.units = t % 5 == 0 and camp or {} return o end
n = run(400, true, function() x = x + dir * 1.75 if t % 5 == 4 then dir = -dir end return "going" end)
expect(n == 4 and not memory.quest.no_way, "seen after a few steps, to and fro between two: four, then a rest", n)
if bad > 0 then error(bad .. " wrong") end
