-- A hunting ground far off is given the time the walk takes, one near by five
-- minutes as before (world/quest.lua, M.graze). Dunmir, 26 Dec: a new ground
-- every five minutes, none reached, no experience in an hour.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, t, x = {}, 1000, 0
local FAR = 3000
local places = {}
for i = 1, 40 do places[i] = { x = FAR + i * 50, y = 0, z = 0 } end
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
local arrived                                       -- lines said (one a ground chosen) when we came to one
local function walk(speed)                         -- yards a tick towards the ground, there within 25
  arrived = nil
  return function(o, g)
    x = math.min(g.x, x + speed)
    if g.x - x < 25 then arrived = arrived or #said return "there" end
    return "going"
  end
end
places = { places[1], places[20] }
local n = run(1900, true, walk(7 / 4))
expect(arrived == 1, "3,050 yd at a run: one ground, and reached", n .. " " .. tostring(arrived))
n = run(4000, true, walk(1))
expect(arrived == 1, "slowed by fights and bends: still the one", n .. " " .. tostring(arrived))
n = run(4800, true, walk(0.01))
expect(n == 2, "no nearer in nineteen minutes: another", n)
places = { { x = 100, y = 0, z = 0 }, { x = 160, y = 0, z = 0 } }
n = run(1400, true, walk(0.01))
expect(n == 2, "one near by not reached in five minutes: another, as before", n)
run(2, true, walk(0.01))
memory.quest.graze.fx, memory.quest.graze.fy = nil, nil
expect(pcall(function() for _ = 1, 1300 do t = t + 1 quest.graze(obs(true), walk(0.01)) end end), "a ground kept from before, without where it was chosen: no error")
if bad > 0 then error(bad .. " wrong") end
