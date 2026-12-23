-- Many characters sent to one trainer or trader each walk to their own spot
-- beside it, the same spot every time for one name (Joel's waves of fifty
-- newcomers in Northshire, 23 December, all stood on one point). A pier, a
-- dock or a corpse (no guid) and a tight reach keep the exact place.
local inc = {}
function include(n)
  if inc[n] == nil then
    local f = loadfile(BRAINS .. "/world/" .. n .. ".lua") or assert(loadfile(BRAINS .. "/" .. n .. ".lua"))
    inc[n] = f()
  end
  return inc[n]
end
memory = {}
local sent, refuse = {}, false
wb = setmetatable({ log = function() end, name = "Elnbel",
                    move_to = function(x, y, z)
                      sent[#sent + 1] = { x = x, y = y }
                      if refuse and #sent == 1 then return false, "no ground there" end
                      return true
                    end },
                  { __index = function() return function() end end })
local travel = include("travel")

local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local function obs(t)
  local o = { map = 0, x = -8900, y = -100, z = 80, tick = 1000, level = 1, units = {}, objects = {}, items = {},
              health = 100, max_health = 100 }
  for k, v in pairs(t or {}) do o[k] = v end
  return o
end
local trainer = { guid = 77, map = 0, x = -8920, y = -160, z = 82, distance = 63 }
local function d(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end

-- Fifty names, one trainer: each its own spot, within reach of it, never on it.
local spots, nearest = {}, math.huge
for i = 1, 50 do
  wb.name = "Born" .. i .. "a"
  local x, y = travel.beside(trainer, 4)
  local p = { x = x, y = y }
  expect(x and d(p, trainer) >= 1.4 and d(p, trainer) <= 2.6, "Born" .. i .. "a stands 1.5-2.5 yd from it", x and d(p, trainer))
  for _, q in ipairs(spots) do nearest = math.min(nearest, d(p, q)) end
  spots[#spots + 1] = p
end
local same = 0
for i = 1, #spots do for j = i + 1, #spots do if d(spots[i], spots[j]) < 0.05 then same = same + 1 end end end
expect(same <= 2, "fifty names: at most two pairs share a spot", same)
wb.name = "Elnbel"
local x1, y1 = travel.beside(trainer, 4)
local x2, y2 = travel.beside(trainer, 4)
expect(x1 == x2 and y1 == y2, "one name: the same spot every time")
expect(travel.beside({ map = 0, x = -3896, y = -596, z = 5.6 }, 6) == nil, "a pier (no guid): the exact place")
expect(travel.beside(trainer, 3) == nil, "a reach under 4 yd: the exact place")

-- The walk goes to that spot, not onto the trainer.
travel.to(obs(), trainer, 4)
expect(#sent >= 1 and math.abs(sent[#sent].x - x1) < 0.01 and math.abs(sent[#sent].y - y1) < 0.01, "the walk is sent to our spot", #sent)
-- No ground beside it: to the trainer itself at once.
sent, refuse, memory.travel = {}, true, nil
travel.to(obs({ tick = 2000 }), trainer, 4)
expect(#sent == 2 and sent[2].x == trainer.x and sent[2].y == trainer.y, "no ground at our spot: to the trainer itself", #sent)
refuse = false

-- Within reach but still walking to our spot: going, at most five seconds.
local o = obs({ tick = 3000, x = trainer.x + 3.5, y = trainer.y, moving = true })
local far = d(o, { x = x1, y = y1 }) > 1.5
expect(not far or travel.to(o, trainer, 4) == "going", "in reach, walking on to our spot: going")
expect(travel.to(obs({ tick = 3021, x = o.x, y = o.y, moving = true }), trainer, 4) == "there", "five seconds on: there")
expect(travel.to(obs({ tick = 3100, x = o.x, y = o.y, moving = false }), trainer, 4) == "there", "in reach and standing: there")
expect(travel.to(obs({ tick = 3200, x = -3896, y = -596, moving = true }), { map = 0, x = -3896, y = -596, z = 80 }, 6) == "there",
       "a pier in reach while moving: there at once")
if bad > 0 then error("failed: " .. bad) end
