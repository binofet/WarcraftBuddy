-- warsong_play.lua against a stand-in for the harness: a flag thief behind a
-- wall (the class gave up on it for sight, or wb.sight says hidden) is walked
-- to, not fought; one hidden in its own base for a minute is gone in for only
-- with a teammate beside us.
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

local none = function() return false end
local moved, fought, sight, avoided
wb = setmetatable({ world_state = function() return 2 end, match_ended = none, mounted = none, auras = function() return {} end,
                    move_to = function(x, y, z) moved = { x = x, y = y } return true end,
                    sight = function() return sight end },
  { __index = function() return function() return true end end })
local combat = setmetatable({
  pick = function(o, is_enemy, range)
    for _, u in ipairs(o.units) do if u.distance <= range and is_enemy(u) then return u end end
  end,
  spot = function(_, place) return place end,
  fight = function(_, unit) fought = unit.guid return true end,
}, { __index = function() return none end })
local class = { avoided = function() return avoided end }
local inc = {}
function include(n)
  if n == "combat" then return combat end
  if n == "class" then return class end
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local warsong = include("warsong_play")

-- An Alliance warrior in the Horde base, 30 yd from a Horde thief by the flag.
local thief = { guid = "0000000000000301", is_player = true, dead = false, health = 100, max_health = 100, race = 2,
                x = 930, y = 1436, z = 346, distance = 30, auras = { { spell = 23333 } }, hostile = true }
local mate
local function tick(time)
  moved, fought = nil, nil
  memory.warsong.now = time
  if mate then warsong.heard("m1", string.format("at 0000000000000201 1 %.1f %.1f 346.0 0.90 0", mate[1], mate[2])) end
  warsong.play({ tick = 1, time = time, guid = "0000000000000101", race = 1, class = 1, map = 489,
                 x = 960, y = 1436, z = 346, health = 100, max_health = 100, in_combat = false, moving = false,
                 units = { thief }, objects = {}, auras = {}, party = {},
                 battlefields = { { status = "in_progress", type = 2, map = 489, time = 300 } } })
end
-- A fresh match; `mate` = {x, y}: a teammate heard from there.
local function start(near)
  memory = { warsong = { now = 100, queued_at = -100, deaths = 0, told_end = false } }
  mate = near
end
local function at(x, y) return moved and math.abs(moved.x - x) < 0.5 and math.abs(moved.y - y) < 0.5 end

sight, avoided = true, false
start() tick(100)
expect(fought == thief.guid, "a thief in sight is fought", fought)
sight = false
start() tick(100)
expect(fought == nil and at(930, 1436), "one behind a wall is walked to, not fought", fought or (moved and moved.x))
sight, avoided = nil, true
start() tick(100)
expect(fought == nil and at(930, 1436), "and so is one the class gave up on for sight", fought or (moved and moved.x))
start() tick(100) tick(161)
expect(fought == nil and at(1300, 1478), "a minute hidden in its base, nobody near: back to our rally", moved and moved.x)
start({ 1000, 1436 }) tick(100) tick(161)
expect(at(1000, 1436), "a teammate 40 yd off: to the teammate first", moved and moved.x)
start({ 965, 1436 }) tick(100) tick(161)
expect(fought == nil and at(930, 1436), "one beside us: in together", moved and moved.x)
start() tick(100) tick(150)
expect(at(930, 1436), "under a minute: still walked to", moved and moved.x)

if bad > 0 then error(bad .. " wrong") end
