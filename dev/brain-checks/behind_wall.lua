-- The tank in the water and the walk back to where we fight ending behind a
-- wall: we fight where we are (dungeon/behind_wall.lua; dg3h, Blackfathom
-- Deeps, 2026-12-26 04:42:59).
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local B = assert(loadfile(BRAINS .. "/dungeon/behind_wall.lua"))()
local PLACE = { x = -404, y = 310, z = -57 }
local said, SWIM, WAY, WHY, SEES
local function world()
  said, SWIM, WHY, SEES = {}, true, nil, false
  WAY = { points = { { -408, 318, -55.8 }, { -400.5, 312.9, -55.4 } }, length = 9.2, partial = true }
  memory = {}
  wb = { swimming = function() return SWIM end, stop = function() end, path = function() if WHY then return nil, WHY end return WAY end,
         sight = function() return SEES end }
end
local function stop(tick) return B.stop({ tick = tick or 100, x = -408, y = 318, z = -61, moving = false }, PLACE, function(_, s) said[#said + 1] = s end) end

world()
expect(stop() == "here", "ends behind a wall: we fight here")
expect(#said == 1 and string.find(said[1], "behind a wall", 1, true), "said", table.concat(said, " | "))
world() SEES = true
expect(stop() == false, "the end sees the place: walked")
world() SEES = nil
expect(stop() == false, "sight not known: walked")
world() WAY.partial = false
expect(stop() == false, "a whole way: walked")
world() SWIM = false
expect(stop() == false, "on dry ground: walked")
world() WHY = "planning"
expect(stop(100) == "wait" and stop(108) == "wait" and stop(116) == false, "planning: waited for, not for ever")
world() WHY = "planning" memory.behind_wall = "x"
expect(pcall(stop, 100), "another shape: no error")
world() WHY = "no path"
expect(stop() == false, "no path at all: as before")
if bad > 0 then error("failed: " .. bad) end
