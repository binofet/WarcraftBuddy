-- One told "on deck" boards a ship by the opening in its rail (world/ride.lua, a dock's gate); everybody else as before.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local got
local ship = { guid = "z", map = 1, x = 1318, y = -4658, z = 72, waiting = true, stops = { { map = 0, x = 2062, y = 293 }, { map = 1, x = 1318, y = -4658 } } }
wb = setmetatable({ name = "Ann", log = function() end, transports = function() return { ship } end, riding = function() end,
  board = function(...) got = { n = select("#", ...), ... } return true end }, { __index = function() return function() end end })
local ride, sea = include("ride"), include("over_sea")
local ROUTE = { name = "Undercity-Orgrimmar zeppelin", from = { map = 1, x = 1331, y = -4649, z = 54, at = "b" }, to = { map = 0, x = 2064, y = 289, z = 97, at = "a" } }
for _, r in ipairs(ride.ROUTES) do
  for _, d in ipairs({ r.a, r.b }) do
    if not d.gate or #d.gate.deck ~= 3 or (math.sqrt((d.x - d.gate.x) ^ 2 + (d.y - d.gate.y) ^ 2) > 25 or math.abs(d.z - d.gate.z) > 1) then expect(false, "a gate by every dock", d.at) end
  end
end
local function board(entry)
  got, ship.entry, memory.ride = nil, entry, nil
  ride.step({ tick = 100, time = 25, map = 1, x = 1331, y = -4649, z = 54 }, ROUTE, function() return "there" end)
  return got
end
memory = {}
expect(board(164871) and got.n == 1, "not told: beside the crew, as before", got and got.n)
expect(sea.input("on deck") == true, "told: on deck")
ROUTE = ride.ROUTES[1].name:find("Undercity") and { name = ride.ROUTES[1].name, from = ride.ROUTES[1].b, to = ride.ROUTES[1].a }
local walked, how = {}, "going"
local function at(x, y, map, z) return ride.step({ tick = 200 + #walked, time = 50, map = map or 1, x = x, y = y, z = z or 54 }, ROUTE, function(_, p, w) walked[#walked + 1] = { p.x, w } return how end) end
got, ship.entry, memory.ride = nil, 164871, nil
expect(at(1331, -4649) == "going" and got == nil and walked[1][1] == 1319.1 and walked[1][2] == 1.5, "beside the master: on to the gate", walked[1] and walked[1][1])
expect(at(1319.5, -4652) == "waiting" and got and got.n == 4 and got[2] == -5 and got[3] == -2 and got[4] == -17.8, "at the gate: into the opening of the rail", got and got.n)
got, memory.ride, how, walked = nil, nil, "stuck", {}
expect(at(1331, -4649) == "waiting" and got and #walked == 1, "no way to the gate: from the master's side", #walked)
at(1331, -4649)
expect(#walked == 1, "and not asked every tick", #walked)
walked, memory.ride = {}, nil
how = nil
local asked = {}
local function far() return ride.step({ tick = 300 + #asked, time = 75, map = 1, x = 1400, y = -4500, z = 30 }, ROUTE, function(_, p) asked[#asked + 1] = p.x return p.x == 1331 and "going" or "stuck" end) end
expect(far() == "going" and far() == "going" and table.concat(asked, " ") == "1319.1 1331 1331", "far off and no way to the gate: to the master, the gate not asked again", table.concat(asked, " "))
local off
wb.riding, wb.alight = function() return "z" end, function(...) off = { ... } return true end
ship.map, ship.x, ship.y = 0, 2062, 293
at(2067, 293, 0, 97)
expect(off and off[1] == 2066.8 and off[2] == 290.2, "off to the gate on the other side", off and off[1])
sea.input("below deck") off = nil
at(2067, 293, 0, 97)
expect(off and #off == 3 and off[1] == 2066.8, "not told: by the gate too, where it has been seen to be right", off and off[1])
ROUTE.to.gate.seen, off = nil, nil
at(2067, 293, 0, 97)
expect(off and off[1] == 2064, "where it has not: off to the master, as before", off and off[1])
sea.input("on deck")
wb.riding, ship.map, ship.x, ship.y = function() end, 1, 1318, -4658
ROUTE = { name = "x", from = { map = 1, x = 1331, y = -4649, z = 54, at = "b" }, to = { map = 0, x = 2064, y = 289, z = 97, at = "a" } }
expect(board(175080) and got.n == 1, "a ship without a spot: as before", got and got.n)
expect(sea.input("below deck") == true and board(164871) and got.n == 1, "and back again", got and got.n)
if bad > 0 then error(bad .. " wrong") end
