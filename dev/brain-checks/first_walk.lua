-- Too timid for any creature that gives experience: a walk past places that give experience for being found
-- (world/first_walk.lua, first_walks.lua). The real table, nerve and measure; only the walking is a stand-in: it goes
-- where it is sent at once, or says the way is refused.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said = {}
wb = setmetatable({ name = "Ann", log = function(t) said[#said + 1] = t end, xp = function() return 0, 400 end, map_kind = function() return "world" end, cooldown = function() return 0 end },
  { __index = function() return function() end end })
local first, quest, walks = include("first_walk"), include("quest"), include("first_walks")
local o
local function fresh(nerve, over)
  memory, said = { genes = nerve and { nerve = nerve }, stats = { deaths = 0, stuck = 0, idle = 0 } }, {}
  o = { tick = 1, time = 0, guid = "00000000000008ff", level = 1, class = 4, race = 4, map = 1, x = 10311, y = 832, z = 1326, health = 60, max_health = 60, power = 100, max_power = 100, power_type = 3,
    units = {}, objects = {}, party = {}, auras = {}, items = {}, presses = {}, errands = {}, quests = {} }
  for k, v in pairs(over or {}) do o[k] = v end
end
local went, refuse
local function go(obs, p)
  went[#went + 1] = p
  if refuse and refuse(p) then return "stuck" end
  if obs.x == p.x and obs.y == p.y then return "there" end
  obs.x, obs.y, obs.z = p.x, p.y, p.z
  return "going"
end
local function run(n) went = {} for _ = 1, n do o.tick = o.tick + 1 if not first.step(o, go) then return false end end return true end
local function count(what) local n = 0 for _, l in ipairs(said) do if l:find(what, 1, true) then n = n + 1 end end return n end
local function points(race) for _, w in ipairs(walks) do for _, r in ipairs(w.races) do if r == race then return w.points, w.map end end end end

-- The table.
for _, race in ipairs({ 1, 2, 3, 4, 5, 6, 7, 8, 10, 11 }) do
  local t, xp, far = points(race), 0, 0
  for i, p in ipairs(t or {}) do
    xp = xp + (p[4] or 0)
    if i > 1 then far = math.max(far, math.sqrt((p[1] - t[i - 1][1]) ^ 2 + (p[2] - t[i - 1][2]) ^ 2)) end
  end
  expect(xp >= 400, "race " .. race .. ": enough on its walk for level 2", xp)
  expect(far < 150, "race " .. race .. ": no leg that travel.lua would judge", far)
end

-- Who goes.
fresh(0.491)
expect(run(1) and #went == 1, "a rogue of nerve 0.49 (0.93): on the walk")
fresh(0.662, { class = 9, race = 5, map = 0, x = 1676, y = 1678 })
expect(run(1), "a warlock of 0.66 (0.99): on it")
fresh(0.58, { class = 1 })
expect(not run(1) and #went == 0, "a warrior of 0.58 (1.10) fights: not")
fresh(nil)
expect(not run(1), "nobody's heir: not")
fresh(0.58, { class = 1 }) memory.errands = { broken = true }
expect(run(1), "the same warrior with a broken weapon (0.66): on it")
fresh(0.491, { level = 2 })
expect(not run(1), "at level 2 there are weaker ones: not")
fresh(0.3, { level = 2 })
expect(run(1), "but of nerve 0.3 (0.57) it dares not even those (0.75): on it")
fresh(0.491, { in_combat = true })
expect(not run(1), "in a fight: not")

-- The whole of it, in order, each place once; then life as before.
fresh(0.491)
local t, areas = points(4), 0
for _, p in ipairs(t) do if p[4] then areas = areas + 1 end end
expect(run(5 * #t) == false and count(": seen") == areas and count("no more places") == 1, "all its places seen, each once", count(": seen"))
local off = false
for i = 2, #went do if math.sqrt((went[i].x - went[i - 1].x) ^ 2 + (went[i].y - went[i - 1].y) ^ 2) > 150 then off = true end end
expect(not off, "and by the walk, no step of it left out")
expect(not run(3), "done: not again")
fresh(0.491) run(3) o.level = 2
expect(not run(1) and memory.first_walk == nil, "level 2 on the way: over")

-- Killed on the way: that place is left, and back to the walk where it is nearest.
fresh(0.491) run(3)
local to = memory.first_walk.area
memory.stats.deaths, o.x, o.y, o.z = 1, t[1][1], t[1][2], t[1][3]
run(1)
expect(memory.first_walk.area > to and count("killed on the way") == 1 and went[1].x == t[1][1], "killed: the next place, from the start of the walk", memory.first_walk.area)
-- A giver in sight of the walk is spoken to first.
fresh(0.491)
local real, asked = quest.talk, 0
quest.talk = function() asked = asked + 1 return asked == 1 end
expect(run(1) and #went == 0 and run(1) and #went == 1, "a giver in sight: the quest first, then on")
quest.talk = real
-- A place there is no way to.
fresh(0.491)
local shut = t[to]
refuse = function(p) return p.x == shut[1] and p.y == shut[2] end
run(2 * to + 4)
expect(count("no way there") == 1 and memory.first_walk.area > to, "no way to one: the next", count("no way there"))
-- Far off it, and no way back: not asked again from the same spot, but from another.
fresh(0.491, { x = 9000, y = 2500 })
refuse = function() return true end
expect(not run(1) and #went == 1, "far off, no way back: what else life has")
expect(not run(1) and #went == 0, "not asked again from there")
o.x, refuse = 9300, nil
expect(run(1) and #went == 1, "from elsewhere: asked, and back to the walk")

-- The way round is longer than the leg. From Camp Narache's edge to the ground below it: the router's own way, 827 yards
-- (wb route, map 1), walked at 7 yards a second. Hakoda turned round 150 yards from its end, again and again.
local ROUND = { { -2857, -137 }, { -2952, -139.5 }, { -3008, -128 }, { -3025.6, -116.8 }, { -3072, -85.3 }, { -3093.3, -42.7 }, { -3066.4, 8 },
  { -3063.2, 48.3 }, { -3046.1, 79.5 }, { -3026.4, 97.9 }, { -3000.3, 117.1 }, { -2970.7, 121.3 }, { -2916.3, 104.5 }, { -2882.9, 74.7 },
  { -2849.6, 32.8 }, { -2840.8, 17.3 }, { -2831.5, -68.3 }, { -2827, -107 } }
local function toward(obs, x, y, yards)
  local d = math.sqrt((x - obs.x) ^ 2 + (y - obs.y) ^ 2)
  if d <= yards then obs.x, obs.y = x, y return true end
  obs.x, obs.y = obs.x + (x - obs.x) / d * yards, obs.y + (y - obs.y) / d * yards
end
local leg
local function afoot(obs, p)
  if obs.x == p.x and obs.y == p.y then leg = nil return "there" end
  if p.x == -2827 and p.y == -107 then
    leg = leg or 2
    if toward(obs, ROUND[leg][1], ROUND[leg][2], 1.75) and leg < #ROUND then leg = leg + 1 end
  else leg = nil toward(obs, p.x, p.y, 1.75) end
  return "going"
end
local function narache() fresh(0.58, { class = 1, race = 6, x = -2917, y = -257, z = 53 }) memory.errands, leg = { broken = true }, nil end
local function steps(n, each)
  for i = 1, n do
    o.tick = o.tick + 1
    if each then each(i) end
    first.step(o, afoot)
    if memory.first_walk.to > 3 then return i end
  end
end
narache()
local took = steps(1200)
expect(took and took < 700, "Camp Narache: down by the way round, without turning", took or string.format("still at %.0f %.0f", o.x, o.y))
-- Kept from before this was mended, in the middle of the turning.
narache()
memory.first_walk = { to = 3, area = 12, deaths = 0 } o.x, o.y = -2960, -138
took = steps(1200)
expect(took, "with what an older file kept: down all the same", took)
-- A fight on the way round moves us a little: on, not back.
narache()
took = steps(1200, function(i) if i == 250 then o.x, o.y, o.tick = o.x + 15, o.y + 10, o.tick + 80 end end)
expect(took and took < 750, "a fight on the way round: on with it", took)
-- Carried off for good: to where the walk is nearest, and that place is kept till we are there.
narache()
local chosen = {}
steps(250)
o.x, o.y = -2437, 200
for _ = 1, 20 do o.tick = o.tick + 1 first.step(o, afoot) chosen[memory.first_walk.to] = true end
local n = 0 for _ in pairs(chosen) do n = n + 1 end
expect(n == 1 and not chosen[3], "carried off: one place, the nearest", n)
if bad > 0 then error(bad .. " wrong") end
