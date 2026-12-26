-- The zeppelins to Grom'gol: by order only until ridden once, and never the wrong one of a tower's two.
function include() return {} end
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
expect(not (r and r.name:find("Grom")), "not ridden yet: not of our own accord", r and r.name)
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
if bad > 0 then error(bad .. " wrong") end
