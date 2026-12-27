-- A town beyond the Deeprun tunnel is judged from the far door before the crossing, and once
-- refused over there it is not gone through for again at that level (world/life.lua).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, high, asked, planning = {}, 9, 0, false
wb = setmetatable({ log = function(t) said[#said + 1] = t end,
  ground_levels = function(_, x, y) if math.abs(x + 5208) < 80 and math.abs(y + 695) < 80 then return 5, high end return 3, 4 end,
  path_from = function(x, y, _, gx, gy)
    asked = asked + 1
    if planning then return nil, "planning" end
    return { points = { { x, y, 0 }, { -5030, -830, 0 }, { -5208, -695, 0 }, { gx, gy, 0 } }, length = 1200 }
  end }, { __index = function() return function() end end })
memory = {}
local life, travel = include("life"), include("travel")
travel.tunnels = true
local gold = { name = "Goldshire", map = 0, x = -9465, y = 65, z = 56, from = 5, to = 11 }
local khar = { name = "Kharanos", map = 0, x = -5605, y = -480, z = 397, from = 5, to = 11 }
local side = { hubs = { gold, khar } }
local function obs(t, level, north) return { tick = t, map = 0, race = 1, x = north and -5030 or -9400, y = north and -900 or 60, z = 60, level = level or 5 } end
local function fresh(air) memory = { life = { hubs = {} }, travel = { tunnel = { into = "south", x = khar.x, y = khar.y, at = 1, air = air or false } } } said, asked = {}, 0 end
local function goes(o) memory.life.hubs = { Goldshire = o.tick + 1 } return life.next_hub(o, side) == khar end

fresh()
expect(goes(obs(100)), "nothing known: Kharanos may be gone to")
expect(life.hot_beyond(obs(100), side, khar) and #said == 1 and said[1]:find("level 9", 1, true), "ground of 9 before it, at 5: off, and said", said[1])
expect(not goes(obs(5000)) and not goes(obs(500000)), "and not at this level")
expect(goes(obs(5000, 6)), "a level up: again")
expect(goes(obs(5000, 5, true)), "on that side already: judged as any other")
expect(not life.hot_beyond(obs(6000, 6), side, khar), "at 6 the ground of 9 is fair")

fresh()
high = 8
life.hot_beyond(obs(100), side, khar) life.hot_beyond(obs(101), side, khar)
expect(asked == 1 and goes(obs(102)), "fair ground: gone to, asked once", asked)
high, planning = 9, true
fresh()
expect(not life.hot_beyond(obs(100), side, khar), "the way is still planned: on to the door")
planning = false
expect(life.hot_beyond(obs(101), side, khar), "then judged")
fresh()
expect(not life.hot_beyond(obs(100), { hubs = { khar } }, khar) and asked == 0, "no town as good on this side: the crossing, as before")
fresh(true)
expect(not life.hot_beyond(obs(100), side, khar) and asked == 0, "by a flight: not judged")

fresh()
travel.to = function() return "going" end
life.to_town(obs(100), khar)
memory.travel.too_hot = { map = 0, x = khar.x, y = khar.y, at = 2000 }
life.not_reached(obs(2001, 5, true), khar)
expect(not goes(obs(9000)) and goes(obs(9000, 5, true)), "crossed and refused over there: not through again at 5", said[1])
fresh()
memory.travel.too_hot = { map = 0, x = khar.x, y = khar.y, at = 2000 }
life.not_reached(obs(2001, 5, true), khar)
expect(goes(obs(9000)), "refused without a crossing: ten minutes, as before", said[1])
-- A place gone to for its quests has no levels (quest_places.lua): judged the same, and no error (26 Dec: four stood on one).
local lok = { name = "Mountaineer Kadrell", map = 0, x = -5605, y = -480, z = 397, n = 3, ends = 0 }
local function to_lok() memory = { life = { hubs = {} }, travel = { tunnel = { into = "south", x = lok.x, y = lok.y, at = 1, air = false } } } said, asked = {}, 0 end
high = 9 to_lok()
local fine, off = pcall(life.hot_beyond, obs(100), side, lok)
expect(fine and off == true and #said == 1, "a quest place beyond, ground of 9 before it, at 5: no error, off, and said", off)
expect(life.hot_beyond(obs(3000), side, lok) == true and asked == 1, "chosen again at this level: off at once, not asked again", asked)
high = 6 to_lok()
expect(life.hot_beyond(obs(100), side, lok) == false and #said == 0, "fair ground before it: gone to")
if bad > 0 then error(bad .. " wrong") end
