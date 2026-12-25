-- Away from players where the town is closed to us: to a point we can stand on
-- (wb.walkable), the next one when it is refused, and the same one till we are
-- there (world/life.lua, spot_off and flee).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, moves, ground, refuse, asked, life = {}, {}, nil, nil, 0, nil
local function has(t) for _, l in ipairs(said) do if l:find(t, 1, true) then return true end end return false end
local hot
local function setup()
  inc, memory, said, moves, asked, refuse, hot = {}, { life = {}, quest = {}, stats = { stuck = 0 } }, {}, {}, 0, nil, nil
  -- The mesh: hill 25 yd over us beyond 200 yd east; the harness takes a goal only at its true height.
  ground = function(x, y) return x > 200 and 25 or 0 end
  wb = setmetatable({ name = "Ardtok", log = function(t) said[#said + 1] = t end,
    walkable = function(x, y, z, r) asked = asked + 1 local g = ground(x, y) if g and math.abs(g - z) <= r then return x, y, g end end,
    ground_levels = function(_, x, y) if hot and hot(x, y) then return 55, 55 end return 20, 30 end,
    move_to = function(x, y, z)
      if refuse and refuse(x, y) then return false, "the destination is not on walkable ground" end
      local g = ground(x, y)
      if not g or math.abs(g - z) > 5 then return false, "the destination is not on walkable ground" end
      moves[#moves + 1] = { x = x, y = y, z = z } return true
    end }, { __index = function() return function() end end })
  life = include("life")
  inc["class"].escape = function() return false end          -- the class files' own check
end
local function foe(i, x) return { guid = "f" .. i, is_player = true, hostile = true, targeting_me = true, level = 40, distance = 30, x = x or -30, y = 0, z = 0 } end
local function obs(t, x, fx) return { tick = t, map = 0, x = x or 0, y = 0, z = 0, level = 37, race = 2, in_combat = true, moving = #moves > 0, run_speed = 7, health = 100, max_health = 100,
  units = { foe(1, fx), foe(2, fx), foe(3, fx) }, objects = {}, auras = {}, party = {}, quests = {}, items = {} } end
local side = { hubs = { { name = "Tarren Mill", map = 0, x = 0, y = 400, z = 0, from = 20, to = 40 } } }
local function closed() include("quest").contest(obs(900), 0, 400, 1500, 14400) end
setup() closed()
expect(life.flee(obs(1000), side) == true and #moves == 1, "a hill 300 yd off: running all the same", said[#said])
expect(moves[1] and moves[1].x == 300 and moves[1].z == 25, "to the point on the hill, at its height", moves[1] and moves[1].z)
expect(has("running to away from them"), "said as before", said[#said])
local n = asked
for t = 1001, 1040 do life.flee(obs(t, (t - 1000) * 2), side) end
expect(moves[#moves].x == 300 and asked == n, "the same point on the way, not reckoned anew", moves[#moves].x)
life.flee(obs(1060, 150, 250), side)
expect(moves[#moves].x < 150, "they are at it before us: another way", moves[#moves].x)
setup() closed()
refuse = function(x) return x > 200 end
for t = 1000, 1040 do life.flee(obs(t), side) end
expect(#moves > 0 and moves[1].x <= 200, "the first refused: the next that is not", #moves)
setup() closed()
ground = function(x, y) return math.sqrt(x * x + y * y) < 100 and 0 or nil end
expect(life.flee(obs(1000), side) == true and moves[1] and math.abs(moves[1].x - 80) < 1, "ground for a hundred yards only: 80 yd off", moves[1] and moves[1].x)
setup() closed()
hot = function(x, y) return x > 200 end
life.flee(obs(1000), side)
expect(moves[1] and moves[1].x < 200, "guards of the enemy that way: turned aside", moves[1] and moves[1].x)
setup() closed()
ground = function() return nil end
expect(life.flee(obs(1000), side) == false and has("no way to run"), "nowhere to stand: fighting here, as before", said[#said])
setup() closed() memory.life.off = 5
expect(pcall(life.flee, obs(1000), side), "an odd value in memory: no fault")
if bad > 0 then error(bad .. " wrong") end
