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
  memory.quest.spots = { [77] = { level = 40 } }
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
if bad > 0 then error(bad .. " wrong") end
