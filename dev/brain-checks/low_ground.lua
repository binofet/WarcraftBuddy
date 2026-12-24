-- Up to level 5 a route is bent round ground four levels over us, not five:
-- nineteen newcomers of level 1-2 died by the Northshire-Goldshire road to
-- level 5-6 Mangy Wolves and Defias Cutpurses in half an hour (23 December).
local inc = {}
function include(n)
  if inc[n] == nil then
    local f = loadfile(BRAINS .. "/world/" .. n .. ".lua") or assert(loadfile(BRAINS .. "/" .. n .. ".lua"))
    inc[n] = f()
  end
  return inc[n]
end
memory = {}
local said, moved = {}, 0
wb = setmetatable({
  log = function(t) said[#said + 1] = t end, name = "Jeldan",
  -- Northshire Abbey to Goldshire, about 460 yd down the road.
  path = function() return { points = { { -8960, -130, 85 }, { -9100, -40, 85 }, { -9230, 0, 75 }, { -9460, 60, 58 } } } end,
  -- Wolves and Cutpurses of level 6 by the middle of the road, level 3 elsewhere.
  ground_levels = function(map, x, y) if x < -9080 and x > -9300 then return 5, 6 end return 1, 3 end,
  move_to = function() moved = moved + 1 return true end,
}, { __index = function() return function() end end })
local travel = include("travel")
travel.faction = "horde"         -- the observations here carry no race

local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local goldshire = { map = 0, x = -9460, y = 60, z = 58 }
local function walk(level)
  memory, said, moved = {}, {}, 0
  local o = { map = 0, x = -8920, y = -160, z = 82, tick = 1000, level = level, units = {}, objects = {}, items = {} }
  return travel.to(o, goldshire, 5)
end
local function told(s) for _, t in ipairs(said) do if string.find(t, s, 1, true) then return true end end end

expect(walk(2) == "going" and told("crosses ground of level 6") and moved == 0, "level 2: the road past level-6 ground is bent round", said[1])
expect(walk(1) == "going" and told("round it") and moved == 0, "level 1: bent round too", said[1])
expect(walk(5) == "going" and not told("crosses ground") and moved == 1, "level 5 past level 6: walked", said[1])
wb.ground_levels = function(map, x, y) if x < -9080 and x > -9300 then return 4, 5 end return 1, 3 end
expect(walk(2) == "going" and not told("crosses ground") and moved == 1, "level 2 past level 5 (Henmir into Shadowglen): walked", said[1])
expect(walk(1) == "going" and told("crosses ground of level 5"), "level 1 past level 5: bent round", said[1])
expect(walk(8) == "going" and not told("crosses ground") and moved == 1, "level 8: walked", said[1])
wb.ground_levels = function(map, x, y) if x < -9080 and x > -9300 then return 9, 10 end return 1, 3 end
expect(walk(6) == "going" and not told("crosses ground") and moved == 1, "level 6 past level 10 (four over): walked, as before", said[1])
expect(walk(5) == "going" and told("crosses ground of level 10"), "level 5 past level 10: bent round", said[1])
if bad > 0 then error("failed: " .. bad) end
