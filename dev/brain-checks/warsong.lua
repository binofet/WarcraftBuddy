-- warsong_play.lua against a stand-in for the harness: a post with nothing at
-- it (no enemy in reach, out of combat for 15 s) is left for the nearest
-- teammate's fight. One guard, the sentry, always stays; the others go no
-- further than midfield and stay home when an enemy is seen in our room.
-- Attackers leave the enemy's flag room, never the road to it.
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

local moves, logs = {}, {}
local none = function() return false end
wb = setmetatable({ world_state = function() return 1 end, match_ended = none, mounted = none, auras = function() return {} end,
                    move_to = function(x, y) moves[#moves + 1] = { x = x, y = y } return true end,
                    log = function(t) logs[#logs + 1] = t end },
  { __index = function() return function() return true end end })
local combat = setmetatable({
  pick = function(o, is_enemy, range)
    for _, u in ipairs(o.units) do if u.distance <= range and is_enemy(u) then return u end end
  end,
  spot = function(_, place) return place end,
}, { __index = function() return none end })
local inc = {}
function include(n)
  if n == "combat" then return combat end
  if n == "class" then return {} end
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local warsong = include("warsong_play")

-- An Alliance character of class `class` at (x, y), alone in sight unless `units`.
local function obs(t)
  local o = { tick = 1, time = 0, guid = "0000000000000101", race = 1, class = 9, map = 489, x = 1530, y = 1478, z = 352,
              health = 100, max_health = 100, in_combat = false, units = {}, objects = {}, auras = {}, party = {},
              battlefields = { { status = "in_progress", type = 2, map = 489, time = 300 } } }
  for k, v in pairs(t) do o[k] = v end
  return o
end
-- Nine teammates: a hunter and a priest beside our flag, six in midfield, and
-- one at (fx, fy) who says it is fighting (or not, or in the old format).
local function team(now, fx, fy, fighting)
  local mates = { { 3, 1528, 1476 }, { 5, 1526, 1480 }, { 1, 1250, 1470 }, { 1, 1250, 1472 }, { 2, 1250, 1474 },
                  { 4, 1250, 1476 }, { 8, 1250, 1478 }, { 11, 1250, 1480 }, { 7, fx, fy } }
  for i, m in ipairs(mates) do
    local tail = i == 9 and (fighting == "old" and "" or " " .. (fighting and 1 or 0)) or " 0"
    warsong.heard("m" .. i, string.format("at 00000000000002%02x %d %.1f %.1f 330.0 0.90 0%s", i, m[1], m[2], m[3], tail))
  end
end
-- Runs `seconds` of ticks from `t0`, the team heard every second; returns the
-- last move ordered and whether a "quiet" line was logged.
local function run(t0, seconds, o, fx, fy, fighting)
  moves, logs = {}, {}
  for s = 0, seconds do
    o.time, o.tick = t0 + s, (t0 + s) * 4
    warsong.play(o)
    team(o.time, fx, fy, fighting)
  end
  local said = false
  for _, l in ipairs(logs) do if l:find("^quiet") then said = true end end
  return moves[#moves], said
end
local function toward(m, x) return m and math.abs(m.x - x) < 20 end

-- A warlock guard (the hunter is the sentry), a teammate fighting in midfield.
memory = {}
local o = obs{}
local m, said = run(100, 10, o, 1300, 1470, true)
expect(not said and not toward(m, 1300), "a guard holds the room for its first quiet seconds")
m, said = run(111, 8, o, 1300, 1470, true)
expect(said and toward(m, 1300), "after 15 quiet seconds it goes to the fight", m and m.x)
expect(memory.warsong.duty == "guard+join", "and says so in its duty", memory.warsong.duty)

-- The fight is beyond midfield: the guard stays.
memory = {}
o = obs{}
m, said = run(100, 20, o, 1000, 1440, true)
expect(not said, "a guard does not go past midfield")

-- Nobody is fighting: the guard stays.
memory = {}
o = obs{}
m, said = run(100, 20, o, 1300, 1470, false)
expect(not said, "with no fight anywhere the guard stays")

-- An old file's report (no fighting field) is still read, as not fighting.
memory = {}
o = obs{}
m, said = run(100, 20, o, 1300, 1470, "old")
local known = 0
for _ in pairs(memory.warsong.team) do known = known + 1 end
expect(not said and known == 9, "reports without the new field still count", known)

-- An enemy seen in our room keeps the guards home.
memory = {}
o = obs{}
run(100, 10, o, 1300, 1470, true)
warsong.heard("m3", "raid 1535.0 1480.0 352.0")
m, said = run(111, 3, o, 1300, 1470, true)
expect(not said, "a raid on our room keeps the guard home")

-- The sentry never leaves.
memory = {}
o = obs{ class = 3, guid = "0000000000000100" }
m, said = run(100, 30, o, 1300, 1470, true)
expect(not said, "the sentry stays")

-- An attacker on the road keeps going; in the enemy's flag room it joins.
memory = {}
o = obs{ class = 4, x = 1200, y = 1460 }
m, said = run(100, 20, o, 1300, 1470, true)
expect(not said, "an attacker on the road is not at a post")
memory = {}
o = obs{ class = 4, x = 930, y = 1437 }
m, said = run(100, 20, o, 1300, 1470, true)
expect(said and toward(m, 1300), "an attacker idle in their flag room goes to the fight", m and m.x)
o.x, o.y = 1100, 1450      -- out of their room, on the way
m, said = run(121, 10, o, 1300, 1470, true)
expect(not said and toward(m, 1300), "and keeps going once out of the room, without starting again", m and m.x)

-- An enemy in reach resets the count.
memory = {}
o = obs{ class = 4, x = 930, y = 1437 }
run(100, 10, o, 1300, 1470, true)
o.units = { { guid = "e", is_player = true, dead = false, health = 50, max_health = 100, race = 2, distance = 35,
              x = 960, y = 1437, z = 345 } }
m, said = run(111, 10, o, 1300, 1470, true)
expect(not said, "an enemy within 40 yd is something at the post")

if bad > 0 then error(bad .. " wrong") end
