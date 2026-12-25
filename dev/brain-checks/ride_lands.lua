-- The Eastern Kingdoms, two lands to one on foot: a dock serves its own side
-- only, for the walk to it and the walk from it (world/ride.lua).
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
memory = {}
wb = setmetatable({ name = "Elngor" }, { __index = function() return function() end end })
function include() return {} end
local ride = assert(loadfile(BRAINS .. "/world/ride.lua"))()
ride.side = "alliance"
ride.ROUTES = { { name = "north boat", proven = true, side = "alliance", a = { map = 0, x = -3896, y = -596 }, b = { map = 1, x = -4006, y = -4730 } },
                { name = "harbor boat", proven = true, side = "alliance", a = { map = 1, x = 6420, y = 823 }, b = { map = 0, x = -8650, y = 1331 } } }
local shore, isle = { map = 1, x = 6407, y = 516 }, { map = 1, x = -3616, y = -4471 }
local elwynn, loch = { map = 0, x = -9465, y = 65 }, { map = 0, x = -5378, y = -2974 }
local menethil, dark = { map = 0, x = -3828, y = -832 }, { map = 0, x = -10516, y = -1161 }
local function name(obs, to, trial) local r = ride.route(obs, to, trial) return r and r.name end
expect(name(elwynn, shore) == "harbor boat" and name(elwynn, isle) ~= "north boat", "from Elwynn: the harbor's boat, never the north's", name(elwynn, isle))
expect(name(loch, isle) == "north boat" and name(loch, shore) ~= "harbor boat", "from Loch Modan: never the harbor's", name(loch, shore))
expect(name(loch, shore, true) == "harbor boat", "by order: as asked", name(loch, shore, true))
expect(name(shore, dark) == "harbor boat", "to Darkshire: by the harbor", name(shore, dark))
expect(name(shore, menethil) ~= "harbor boat", "to Menethil: not by the harbor", name(shore, menethil))
expect(name(isle, menethil) == "north boat" and name(isle, dark) ~= "north boat", "from Theramore: to Menethil, not to Darkshire", name(isle, dark))
-- Teldrassil, an island: no pier of Darkshore's serves it.
local dolanaar = { map = 1, x = 9823, y = 966 }
expect(name(elwynn, dolanaar) == nil, "from Goldshire to Dolanaar: no ride", name(elwynn, dolanaar))
expect(name(dolanaar, elwynn) == nil, "from Dolanaar to Goldshire: no ride", name(dolanaar, elwynn))
expect(name({ map = 1, x = 8055, y = -1100 }, elwynn) == "harbor boat", "from Darkshore's northern tip: a ride")
if bad > 0 then error(bad .. " wrong") end
