-- warsong_play.lua against a stand-in for the harness, while both flags are
-- out: a carrier waiting at home keeps two healers and a fighter; one still on
-- its way home, where carriers die, keeps two healers and three fighters.
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

local none = function() return false end
wb = setmetatable({ world_state = function() return 2 end, match_ended = none, mounted = none, auras = function() return {} end },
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

local function obs(t)
  local o = { tick = 1, time = 100, guid = "0000000000000101", race = 1, class = 1, map = 489, x = 1300, y = 1478, z = 316,
              health = 100, max_health = 100, in_combat = false, units = {}, objects = {}, auras = {}, party = {},
              battlefields = { { status = "in_progress", type = 2, map = 489, time = 300 } } }
  for k, v in pairs(t) do o[k] = v end
  return o
end
-- Teammates {class, x, y, carrying}; then one tick as `me`; our duty.
local function duty(me, mates)
  memory = { warsong = { now = 100, queued_at = -100, deaths = 0, told_end = false } }
  for i, m in ipairs(mates) do
    warsong.heard("m" .. i, string.format("at 00000000000002%02x %d %.1f %.1f 330.0 0.90 %d", i, m[1], m[2], m[3], m[4] and 1 or 0))
  end
  warsong.play(obs(me))
  return memory.warsong.duty
end

-- On the way home: the carrier in midfield, fighters at 5, 10 and 18 yd, healers at 3 and 8.
local way = { { 1, 1250, 1470, true }, { 1, 1255, 1470 }, { 4, 1260, 1470 }, { 5, 1253, 1470 }, { 7, 1258, 1470 },
              { 9, 1268, 1470 }, { 8, 1300, 1470 }, { 11, 1310, 1470 } }
expect(duty({ class = 3, x = 1265, y = 1470 }, way) == "escort", "on the way home the third-nearest fighter runs with it")
expect(duty({ class = 3, x = 1280, y = 1470 }, way) == "hunt", "the fourth does not")
expect(duty({ class = 5, x = 1262, y = 1470 }, way) == "hunt", "nor a third healer")
-- At home: the same team around a carrier in our flag room.
local home = { { 1, 1530, 1478, true }, { 1, 1525, 1478 }, { 4, 1520, 1478 }, { 5, 1527, 1478 }, { 7, 1522, 1478 },
               { 8, 1480, 1478 }, { 11, 1470, 1478 } }
expect(duty({ class = 3, x = 1515, y = 1478 }, home) == "hunt", "at home only the nearest fighter stays")
expect(duty({ class = 3, x = 1529, y = 1478 }, home) == "escort", "and it does")

if bad > 0 then error(bad .. " wrong") end
