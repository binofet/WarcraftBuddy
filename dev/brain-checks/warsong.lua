-- warsong_play.lua against a stand-in for the harness: an escort far behind a
-- carrier on the move runs for where the carrier will be, not where it was.
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

local none = function() return false end
local moved
wb = setmetatable({ world_state = function() return 2 end, match_ended = none, mounted = none, auras = function() return {} end,
                    move_to = function(x, y, z) moved = { x = x, y = y } return true end },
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
              health = 100, max_health = 100, in_combat = false, moving = false, units = {}, objects = {}, auras = {},
              party = {}, battlefields = { { status = "in_progress", type = 2, map = 489, time = 300 } } }
  for k, v in pairs(t) do o[k] = v end
  return o
end
-- The carrier heard at `first` and, a second later, at `last`; one tick as a
-- warrior at 1300, 1470; where it runs.
local function run(first, last)
  memory = { warsong = { now = 99, queued_at = -100, deaths = 0, told_end = false } }
  local at = "at 0000000000000201 1 %.1f %.1f 330.0 0.90 1"
  warsong.heard("m1", string.format(at, first[1], first[2]))
  memory.warsong.now = 100
  warsong.heard("m1", string.format(at, last[1], last[2]))
  moved = nil
  warsong.play(obs({ x = 1300, y = 1470 }))
  return memory.warsong.duty, moved
end

local duty, to = run({ 1250, 1470 }, { 1243, 1470 })
expect(duty == "escort", "the one fighter escorts", duty)
expect(to and math.abs(to.x - 1228) < 0.5 and math.abs(to.y - 1470) < 0.5,
       "and runs 15 yd ahead of a carrier going 7 yd/s", to and (to.x .. " " .. to.y))
duty, to = run({ 1243, 1470 }, { 1243, 1470 })
expect(to and math.abs(to.x - 1243) < 0.5, "a carrier standing still is run to", to and to.x)

if bad > 0 then error(bad .. " wrong") end
