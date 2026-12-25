-- No ride of our own accord with walks out of proportion at its two ends
-- (world/ride.lua).
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
memory = {}
wb = setmetatable({ name = "Elnfay" }, { __index = function() return function() end end })
function include() return {} end
local ride = assert(loadfile(BRAINS .. "/world/ride.lua"))()
ride.ROUTES = { { name = "boat", proven = true, side = "alliance", a = { map = 0, x = -3896, y = -596 }, b = { map = 1, x = -4006, y = -4730 } },
                { name = "zeppelin", proven = true, side = "horde", a = { map = 0, x = 2064, y = 289 }, b = { map = 1, x = 1331, y = -4649 } } }
ride.side = "alliance"
local loch, shore = { map = 0, x = -5378, y = -2974 }, { map = 1, x = 6407, y = 516 }
expect(ride.route(loch, shore) == nil, "Loch Modan by Theramore to Auberdine, 14,500 yd: no ride")
expect(ride.route(loch, shore, true) ~= nil, "by order: as asked")
expect(ride.route(loch, 1) ~= nil, "to a map, no place named: as before")
expect(ride.route(loch, { map = 1, x = -3616, y = -4471 }) ~= nil, "Loch Modan to Theramore: a ride")
ride.side = "horde"
expect(ride.route({ map = 0, x = -912, y = -3525 }, { map = 1, x = -5478, y = -2460 }) ~= nil, "Hammerfall to Freewind Post, 12,000 yd: a ride still")
expect(ride.route({ map = 1, x = 1331, y = -4649 }, { map = 0, x = -12434, y = 212 }) == nil, "Orgrimmar by Undercity to Grom'gol: none")
if bad > 0 then error(bad .. " wrong") end
