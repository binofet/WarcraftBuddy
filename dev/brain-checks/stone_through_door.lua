-- Through a dungeon's door with the hearthstone under way: no placement (homes.lua, by_door).
local M = assert(loadfile(BRAINS .. "/dungeon/homes.lua"))()
local rows, bad = { bfd = { map = 48, exit = { x = -149, y = 121 }, outside = { map = 1, door = { x = 4247, y = 746 } } } }, 0
local function case(want, what, map, m)
  local got = M.by_door({ tick = 100, map = map, x = -152, y = 107 }, m, rows)
  print(got == want and "ok   " or "WRONG", what) if got ~= want then bad = bad + 1 end
end
case(true, "in by the door, 20 yards walked in 12 s", 48, { since = 52, map = 1, x = 4230, y = 735 })
case(true, "out by the door", 1, { since = 52, map = 48, x = -140, y = 110 })
case(false, "a thousand yards from the door a moment ago: placed", 48, { since = 96, map = 1, x = 3200, y = 700 })
case(false, "from another land: placed", 48, { since = 52, map = 0, x = 4247, y = 746 })
case(false, "to a map with no door of ours: placed", 530, { since = 52, map = 1, x = 4247, y = 746 })
case(false, "on the same map: not by a door", 1, { since = 52, map = 1, x = 4247, y = 746 })
if bad > 0 then error("failed: " .. bad) end
