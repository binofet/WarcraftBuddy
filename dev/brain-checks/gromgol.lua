-- The zeppelins to Grom'gol: taken where they shorten the way, and never the wrong one of a tower's two.
function include(n) return n == "journey" and { tick = function() end } or {} end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
memory = {}
local boarded
local ORG = { guid = "O", waiting = true, map = 1, x = 1360.9, y = -4631.3, z = 71.9, stops = { { map = 1, x = 1360.9, y = -4631.3 }, { map = 0, x = -12464, y = 231.6 } } }
local UC = { guid = "U", waiting = true, map = 1, x = 1318.1, y = -4658, z = 71.9, stops = { { map = 1, x = 1318.1, y = -4658 }, { map = 0, x = 2062.4, y = 293 } } }
local fleet = { UC, ORG }
wb = { log = function() end, stop = function() end, riding = function() end, alight = function() return true end, transports = function() return fleet end, board = function(g) boarded = g return true end }
local ride = assert(loadfile(BRAINS .. "/world/ride.lua"))()
ride.side = "horde"
local function at(map, x, y) return { tick = 10, map = map, x = x, y = y, z = 54, moving = false } end
local dm = { map = 0, x = -11208, y = 1673, z = 24 }
local r = ride.route(at(1, 1340, -4640), dm)
expect(r and r.name == "Orgrimmar-Grom'gol zeppelin", "ridden each way: of our own accord too", r and r.name)
r = ride.route(at(1, 1340, -4640), dm, true)
expect(r and r.name == "Orgrimmar-Grom'gol zeppelin", "by order from Orgrimmar toward the Deadmines", r and r.name)
expect(r and ride.step(at(1, r.from.x, r.from.y), r, function() return "there" end) == "waiting" and boarded == "O", "of the tower's two, the one that stops at Grom'gol", boarded)
fleet, boarded, memory = { UC }, nil, {}
ride.step(at(1, r.from.x, r.from.y), r, function() return "there" end)
expect(boarded == nil, "the Undercity's alone at the tower: waited past", boarded)
r = ride.route(at(0, 2064, 280), dm, true)
expect(r and r.name == "Undercity-Grom'gol zeppelin", "from the Undercity, on one map", r and r.name)
r = ride.route(at(0, -12400, 200), { map = 1, x = 1600, y = -4400, z = 10 }, true)
expect(r and r.name == "Orgrimmar-Grom'gol zeppelin" and r.to.map == 1, "and home from Grom'gol", r and r.name)
ride.side = "alliance"
r = ride.route(at(1, 1340, -4640), dm, true)
expect(not (r and r.name:find("Grom")), "never the Alliance's", r and r.name)
-- The order names a place (horde.lua's "ride 0 -12441 215"), so that the Undercity's line can be told too.
do
  local inc = {}
  function include(n) if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end return inc[n] end
  local said = {}
  wb = setmetatable({ name = "Ann", log = function(t) said[#said + 1] = t end, spawns = function() return {} end, items = function() return {} end, transports = function() return {} end }, { __index = function() return function() end end })
  memory = {}
  assert(loadfile(BRAINS .. "/world/horde.lua"))()
  memory = { shown = at(0, 2064, 280), life = { landed = 5 } }
  on_input("ride 0 -12441 215")
  expect(memory.life.ride and memory.life.ride.name == "Undercity-Grom'gol zeppelin", "the order from the Undercity: Grom'gol", table.concat(said, " | "))
  expect(memory.life.landed == nil, "and no walk to town before it")
  memory = { shown = at(1, 1340, -4640), life = {} }
  on_input("ride 0 -12441 215")
  expect(memory.life.ride and memory.life.ride.name == "Orgrimmar-Grom'gol zeppelin", "from Orgrimmar: Grom'gol, not the Undercity", table.concat(said, " | "))
  memory = { shown = at(0, -12400, 200), life = {} }
  on_input("ride 0 2064 289")
  expect(memory.life.ride and memory.life.ride.to.at:find("Tirisfal"), "and back to the Undercity", table.concat(said, " | "))
end
do      -- a home among creatures we would not pull: Kargath not before 37, Stonard not before 38
  local from = {}
  for _, h in ipairs(include("ride").stones) do from[h.name] = h.from end
  expect(from["Kargath"] == 37 and from["Stonard"] == 38 and from["Grom'gol Base Camp"] == 30, "towns by the levels round them", tostring(from["Kargath"]))
end
if bad > 0 then error(bad .. " wrong") end
