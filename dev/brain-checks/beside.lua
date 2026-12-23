-- Spots beside a quest giver (world/quest.lua): by name, within reach, spread.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
memory = {}
wb = { name = "Kinsyn", log = function() end }
local quest = include("quest")
local giver = { guid = 9, x = 100, y = 200, z = 5, npc_flags = 2, distance = 30 }
local spots, near, within = {}, 0, true
for i = 1, 100 do
  wb.name = "Born" .. i .. "x"
  local x, y = quest.beside(giver, 5)
  local d = math.sqrt((x - 100) ^ 2 + (y - 200) ^ 2)
  if d < 1.4 or d > 3.6 then within = false end
  for _, s in ipairs(spots) do if math.abs(s[1] - x) < 0.3 and math.abs(s[2] - y) < 0.3 then near = near + 1 end end
  spots[#spots + 1] = { x, y }
end
expect(within, "every spot 1.5-3.5 yd from the giver, inside reach")
expect(near < 60, "a hundred names mostly on spots of their own", near)
wb.name = "Born7x"
local x1, y1 = quest.beside(giver, 5)
local x2, y2 = quest.beside(giver, 5)
expect(x1 == x2 and y1 == y2, "the same name, the same spot")
expect(quest.beside({ guid = 3, x = 1, y = 1, npc_flags = 0, distance = 9 }, 5) == nil, "no spot by a creature that offers nothing")
expect(quest.beside({ guid = 3, x = 1, y = 1, npc_flags = 2, distance = 9 }, 2) == nil, "no spot when reach is too short")
local bx, by = quest.beside({ guid = 4, x = 0, y = 0, npc_flags = 2 }, 20)
expect(math.sqrt(bx * bx + by * by) <= 4.5, "a long reach keeps the spot close")
if bad > 0 then error(bad .. " wrong") end
