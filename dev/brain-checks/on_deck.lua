-- One told "on deck" boards a ship at a spot on its open deck (world/ride.lua, DECK); everybody else as before.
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
local function board(entry)
  got, ship.entry, memory.ride = nil, entry, nil
  ride.step({ tick = 100, time = 25, map = 1, x = 1331, y = -4649, z = 54 }, ROUTE, function() return "there" end)
  return got
end
memory = {}
expect(board(164871) and got.n == 1, "not told: beside the crew, as before", got and got.n)
expect(sea.input("on deck") == true, "told: on deck")
expect(board(164871) and got.n == 4 and got[2] == -5.20 and got[4] == -17.60, "at the spot of the Thundercaller", got and got.n)
expect(board(175080) and got.n == 1, "a ship without a spot: as before", got and got.n)
expect(sea.input("below deck") == true and board(164871) and got.n == 1, "and back again", got and got.n)
if bad > 0 then error(bad .. " wrong") end
