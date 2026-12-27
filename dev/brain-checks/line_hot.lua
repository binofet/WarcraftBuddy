-- travel.line_hot: is the ground on the straight line between two places of any map too high for us.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
memory = {}
local asked = {}
local HOT = { map = 1, x = 1000, level = 34 }
wb = setmetatable({ log = function() end, ground_levels = function(map, x, y, side)
  asked[#asked + 1] = { map = map, x = x, side = side }
  if map == HOT.map and math.abs(x - HOT.x) < 75 then return HOT.level, HOT.level end
  return 10, 12
end }, { __index = function() return function() end end })
local travel = include("travel")
local me = { map = 0, x = 5, y = 5, level = 27, race = 2 }       -- on another map, far from both
local A, B = { x = 0, y = 0 }, { x = 2400, y = 0 }
local x, y, level = travel.line_hot(me, 1, A, B)
expect(x and math.abs(x - 1000) < 75 and y == 0 and level == 34, "ground of 34 on the line, we are 27: where, and how high", tostring(x) .. " " .. tostring(level))
local other = false
for _, a in ipairs(asked) do other = other or a.map ~= 1 or a.side ~= "horde" end
expect(not other and #asked > 20 and #asked <= 32, "asked of that map only, for our side, once in 75 yd", #asked)
me.level = 30 expect(travel.line_hot(me, 1, A, B) == nil, "four over us: fair")
me.level = 27 expect(travel.line_hot(me, 0, A, B) == nil, "the same line on another map: fair")
expect(travel.line_hot(me, 1, { x = 950, y = 0 }, B) == nil or travel.line_hot(me, 1, { x = 950, y = 0 }, B) > 1025, "the place it begins at is left out")
expect(travel.line_hot(me, 1, A, A) == nil, "no way at all: fair")
expect(me.map == 0 and me.x == 5, "what we see is left as it was")
wb.ground_levels = false
expect(travel.line_hot(me, 1, A, B) == nil, "a client that knows no levels: nothing said")
if bad > 0 then error(bad .. " wrong") end
