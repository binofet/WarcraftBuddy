-- Set upon with sleepers near: back along our own way to where none is near; with none near, we stay.
local f = assert(loadfile(BRAINS .. "/raid/fallback.lua"))()
local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local function back(y) return { x = -y, y = 0, z = 0 } end
expect(f.place({}, back, 0, 0) == nil, "nobody near: we stay")
expect(f.place({ { x = 47, y = 0 } }, back, 0, 0) == nil, "47 yards off is not near")
local p, yards, n = f.place({ { x = 30, y = 0 } }, back, 0, 0)
expect(p and p.x == -25 and yards == 25 and n == 1, "one thirty yards off: twenty-five back", yards)
p, yards = f.place({ { x = 10, y = 0 } }, back, 0, 0)
expect(yards == 40, "one ten yards off: forty back", yards)
p, yards = f.place({ { x = 30, y = 0 }, { x = -60, y = 0 } }, back, 0, 0)
expect(p == nil, "never to where as many sleep", yards)
expect(f.place({ { x = 10, y = 0 } }, function() return nil end, 0, 0) == nil, "no way back known: we stay")
assert(bad == 0, "raid_fallback failed")
