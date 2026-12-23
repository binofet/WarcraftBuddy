-- warsong_play.lua against a stand-in for the harness, while both flags are
-- out: our carrier waits by the tunnel rather than in the open room (unless
-- it cannot walk there, or the enemy comes from that side), it keeps one
-- healer (else one fighter) there and a healer and two fighters on the way
-- home, and the hunters who storm the enemy's room wait
-- for each other but not for teammates on another errand.
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

local moves, path = {}, { points = {}, length = 40, partial = false }
local none = function() return false end
wb = setmetatable({ world_state = function() return 2 end, match_ended = none, mounted = none, auras = function() return {} end,
                    move_to = function(x, y) moves[#moves + 1] = { x = x, y = y } return true end,
                    path = function() return path end },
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

-- An Alliance character (a warrior unless said) at (x, y).
local function obs(t)
  local o = { tick = 1, time = 100, guid = "0000000000000101", race = 1, class = 1, map = 489, x = 1300, y = 1478, z = 316,
              health = 100, max_health = 100, in_combat = false, units = {}, objects = {}, auras = {}, party = {},
              battlefields = { { status = "in_progress", type = 2, map = 489, time = 300 } } }
  for k, v in pairs(t) do o[k] = v end
  return o
end
-- Teammates: {class, x, y, carrying, duty letter or nil for an older file}.
local function team(list)
  for i, m in ipairs(list) do
    warsong.heard("m" .. i, string.format("at 00000000000002%02x %d %.1f %.1f 330.0 0.90 %d%s", i, m[1], m[2], m[3],
                                          m[4] and 1 or 0, m[5] and " " .. m[5] or ""))
  end
end
local function tick(o) moves = {} warsong.play(o) return moves[#moves] end
local function near(m, x, y) return m and math.abs(m.x - x) < 3 and math.abs(m.y - y) < 3 end

-- The escort: our carrier at home, both flags out.
local home = { 1, 1525, 1478, true, "c" }
memory = { warsong = { now = 100, queued_at = -100, deaths = 0, told_end = false } }
team({ home, { 5, 1515, 1478, false, "e" }, { 7, 1500, 1478, false, "h" } })
tick(obs{ class = 1, x = 1520, y = 1478 })
expect(memory.warsong.duty == "hunt", "a fighter beside the carrier goes after our flag when a healer is near", memory.warsong.duty)
memory = { warsong = { now = 100, queued_at = -100, deaths = 0, told_end = false } }
team({ home, { 5, 1505, 1478, false, "h" } })
tick(obs{ class = 7, x = 1515, y = 1478 })
expect(memory.warsong.duty == "escort", "the nearest healer stays with it", memory.warsong.duty)
memory = { warsong = { now = 100, queued_at = -100, deaths = 0, told_end = false } }
team({ home, { 5, 1515, 1478, false, "e" } })
tick(obs{ class = 7, x = 1505, y = 1478 })
expect(memory.warsong.duty == "hunt", "and only the one", memory.warsong.duty)
memory = { warsong = { now = 100, queued_at = -100, deaths = 0, told_end = false } }
team({ home, { 1, 1505, 1478, false, "h" } })
tick(obs{ class = 4, x = 1515, y = 1478 })
expect(memory.warsong.duty == "escort", "with no healer near, the nearest fighter stays", memory.warsong.duty)

-- On the way home (midfield, both flags out) it keeps a healer and two fighters.
local way = { 1, 1250, 1470, true, "c" }
local function duty_on_way(me, others)
  memory = { warsong = { now = 100, queued_at = -100, deaths = 0, told_end = false } }
  team(others)
  tick(obs(me))
  return memory.warsong.duty
end
local mates = { way, { 1, 1255, 1470, false, "e" }, { 4, 1265, 1470, false, "e" }, { 5, 1258, 1470, false, "e" },
                { 5, 1262, 1470, false, "h" }, { 8, 1300, 1470, false, "h" } }
expect(duty_on_way({ class = 3, x = 1260, y = 1472 }, mates) == "escort", "on the way home the second-nearest fighter runs with it")
expect(duty_on_way({ class = 3, x = 1280, y = 1472 }, mates) == "hunt", "the third-nearest goes after our flag")
expect(duty_on_way({ class = 7, x = 1252, y = 1472 }, mates) == "escort", "the nearest healer runs with it")
expect(duty_on_way({ class = 7, x = 1268, y = 1472 }, mates) == "hunt", "a second healer does not")

-- The carrier waits by the tunnel.
local flag = { { spell = 23335 } }
memory = { warsong = { now = 100, queued_at = -100, deaths = 0, told_end = false } }
local m = tick(obs{ auras = flag, x = 1530, y = 1478, z = 352 })
expect(near(m, 1491, 1475), "a carrier waiting at home goes down by the tunnel", m and m.x)
local enemy = { guid = "e", is_player = true, dead = false, health = 50, max_health = 100, race = 2, distance = 40,
                x = 1470, y = 1470, z = 340 }
m = tick(obs{ auras = flag, x = 1500, y = 1476, z = 346, units = { enemy } })
expect(near(m, 1530, 1478.1), "not when the enemy comes up the tunnel", m and m.x)
memory, path = {}, { points = {}, length = 40, partial = true }
m = tick(obs{ auras = flag, x = 1520, y = 1490, z = 352 })
expect(near(m, 1530, 1478.1), "nor when it cannot walk there", m and m.x)
path = { points = {}, length = 40, partial = false }

-- The storm: hunters at the rally point go once every hunter who can come is
-- there, not waiting for the escort.
memory = { warsong = { now = 100, queued_at = -100, deaths = 0, told_end = false } }
team({ home, { 5, 1515, 1478, false, "e" }, { 1, 1305, 1478, false, "h" }, { 4, 1302, 1470, false, "h" } })
m = tick(obs{ x = 1300, y = 1478 })
expect(memory.warsong.duty == "hunt" and m and m.x < 1100, "hunters do not wait for the escort", m and m.x)
memory = { warsong = { now = 100, queued_at = -100, deaths = 0, told_end = false } }
team({ home, { 5, 1515, 1478, false, "e" }, { 1, 1305, 1478, false, "h" }, { 4, 1420, 1470, false, "h" } })
m = tick(obs{ x = 1300, y = 1478 })
expect(not m or near(m, 1300, 1478), "but do wait for a hunter on its way", m and m.x)
memory = { warsong = { now = 100, queued_at = -100, deaths = 0, told_end = false } }
team({ home, { 5, 1515, 1478, false }, { 1, 1305, 1478, false, "h" } })
m = tick(obs{ x = 1300, y = 1478 })
expect(not m or near(m, 1300, 1478), "and for one from an older file, whose errand is not said", m and m.x)

if bad > 0 then error(bad .. " wrong") end
