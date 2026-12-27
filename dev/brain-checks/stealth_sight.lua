-- Who sees a stealthed rogue, by the server's rule (stealth_sight.lua), and
-- the way round a pack that it gives.
local M = assert(loadfile(BRAINS .. "/dungeon/stealth_sight.lua"))()
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local function mob(x, y, facing, level, reach) return { x = x, y = y, z = 0, facing = facing, level = level, reach = reach, name = "M" .. x .. "_" .. y } end

expect(math.abs(M.range(mob(0, 0, 0, 60, 1.5), 60) - 9) < 0.01, "one of our level: 7.5 yards and its reach", M.range(mob(0, 0, 0, 60, 1.5), 60))
expect(math.abs(M.range(mob(0, 0, 0, 58, 1.5), 60) - 6) < 0.01 and math.abs(M.range(mob(0, 0, 0, 62, 1.5), 60) - 12) < 0.01, "a level more or less: a yard and a half", "")
expect(M.range(mob(0, 0, 0, 20, 2), 60) == 2, "far below us: its reach alone", M.range(mob(0, 0, 0, 20, 2), 60))
local m = mob(0, 0, 0, 60, 1.5)
expect(M.sees(m, { x = 8, y = 0 }, 60) and not M.sees(m, { x = 11.5, y = 0 }, 60), "before it: eight yards seen", "")
expect(M.sees(m, { x = 1, y = 7 }, 60), "eighty degrees to its side: seen (sixty were looked at before)", "")
expect(not M.sees(m, { x = -2, y = 0 }, 60) and M.sees(m, { x = -1, y = 0 }, 60), "behind it: two yards not, one yard always", "")
expect(M.sees(m, { x = 11, y = 0 }, 60), "half noticed at eleven, it turns to look: as good as seen", "")
expect(not M.sees(m, { x = -3, y = 0 }, 60), "behind it nobody is half noticed", "")

-- Straight in from behind.
local t = mob(20, 0, 0, 58, 1.5)
local way = M.way(t, { x = 0, y = 0 }, { x = 16.5, y = 0 }, 60, 3, { t })
expect(way and #way == 1, "from behind: straight", way and #way)
-- Three abreast, facing us: round the whole of them, seen by none.
local pack = { mob(20, 0, math.pi, 58, 1.5), mob(20, 5, math.pi, 58, 1.5), mob(20, -5, math.pi, 58, 1.5) }
way = M.way(pack[1], { x = 0, y = 0 }, { x = 23.5, y = 0 }, 60, 3, pack)
expect(way and #way == 2 and math.abs(way[1].y) > 11 and not M.seen(pack, { x = 0, y = 0 }, way, 60), "three abreast facing us: round them all", way and way[1].y)
-- One behind the target looking at the spot: no way, and who.
local guard = mob(28, 0, math.pi, 60, 1.5)
local none, who = M.way(pack[1], { x = 0, y = 0 }, { x = 23.5, y = 0 }, 60, 3, { pack[1], guard })
expect(none == nil and who ~= nil, "one looks at the spot behind it: no way", none)
-- Another a yard from the spot, its back to it: always seen.
none = M.way(pack[1], { x = 0, y = 0 }, { x = 23.5, y = 0 }, 60, 3, { pack[1], mob(24.5, 0, 0, 58, 1.5) })
expect(none == nil, "one a yard from the spot, its back to us: no way", none)
if bad > 0 then error("failed: " .. bad) end
