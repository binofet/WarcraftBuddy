-- travel.lua, GAPS: a place the walking map cuts off is reached, and left
-- again, by a straight step over a gap one of ours has walked (Stormwind
-- Keep, quest 343, 25 Dec).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
-- The world: behind x = -8469.3, above 100, is the keep's own piece of the
-- map; the street is another. A plan leads through one piece only.
local SEAM = -8469.3
local function piece(x, z) return x < -8900 and z < 40 and "sanctum" or x > SEAM and z > 100 and "keep" or "street" end
-- The two triggers of the mage tower, as the server carried Elnzin.
local PORTALS = { { -9017.1, 877, 148.6, -9018.6, 887.7, 29.6 }, { -9020.4, 889.1, 29.6, -9015.8, 874.9, 148.6 } }
local carried, broken = 0, false
local me, target, straight, steps, asked, said, t, travel, late, wall
local function setup(x, y, z)
  inc, memory = {}, {}
  me, target, straight, steps, asked, said, t, late, wall = { x = x, y = y, z = z }, nil, nil, {}, 0, {}, 1000, 0, false
  local waits = {}
  local function plan(fx, fz, x2, y2, z2)
    asked = asked + 1
    local k = string.format("%.0f %.0f %.0f %.0f", fx, x2, y2, z2)
    waits[k] = (waits[k] or 0) + 1
    if waits[k] <= late then return nil, "planning" end
    if piece(fx, fz) == piece(x2, z2) then return { points = { { x2, y2, z2 } }, partial = false } end
    return { points = { { x2, y2, 59.5 } }, partial = true }
  end
  wb = setmetatable({ log = function(l) said[#said + 1] = l end, name = "Elnzin", cooldown = function() return 999 end,
    path = function(a, b, c) return plan(me.x, me.z, a, b, c) end,
    path_from = function(a, _, c, d, e, f) return plan(a, c, d, e, f) end,
    move_to = function(a, b, c)
      if piece(me.x, me.z) == piece(a, c) then target = { x = a, y = b, z = c } else target = { x = me.x, y = me.y, z = me.z } end
      return true, 1
    end,
    step = function(a, b, c)
      steps[#steps + 1] = { a, b, c, math.sqrt((a - me.x) ^ 2 + (b - me.y) ^ 2) }
      if wall then return nil, "Stormwind.wmo is in the way" end
      target = { x = a, y = b, z = c }
      return true, 1
    end }, { __index = function() return function() end end })
  travel = include("travel")
end
local function o() return { map = 0, x = me.x, y = me.y, z = me.z, tick = t, level = 23, race = 1, money = 0, guid = "0000000000000632", units = {}, objects = {}, items = {},
                            errands = {}, moving = target ~= nil } end
local function go(place, ticks, within)
  for i = 1, ticks do
    local how = travel.to(o(), place, within or 4)
    if how ~= "going" then return how, i end
    if target then
      local d = math.sqrt((target.x - me.x) ^ 2 + (target.y - me.y) ^ 2)
      if d <= 2 then me, target = { x = target.x, y = target.y, z = target.z }, nil
      else me = { x = me.x + (target.x - me.x) / d * 2, y = me.y + (target.y - me.y) / d * 2, z = me.z + (target.z - me.z) / d * 2 } end
    end
    for _, p in ipairs(broken and {} or PORTALS) do
      local now = math.abs(me.x - p[1]) < 1.5 and math.abs(me.y - p[2]) < 1.5 and math.abs(me.z - p[3]) < 3
      if now and not p.within then me, target, carried = { x = p[4], y = p[5], z = p[6] }, nil, carried + 1 PORTALS[1].within, PORTALS[2].within = true, true break end
      if not now then p.within = false end
    end
    t = t + 1
  end
  return "still going"
end
local function has(p) for _, l in ipairs(said) do if string.find(l, p, 1, true) then return true end end return false end
local MILTON, GATE = { map = 0, x = -8346, y = 384, z = 122.4 }, { map = 0, x = -8600, y = 500, z = 96 }

setup(-8560, 460, 104)
expect(go(MILTON, 400) == "there" and #steps == 1 and has("over the gap"), "from the street to the taker in the keep: one step over the gap, and there", #steps .. " steps, at " .. me.x .. " " .. me.y)
expect(steps[1] and steps[1][1] == -8465 and steps[1][4] < 10, "the step goes to the inner point, under ten yards", steps[1] and steps[1][4])
expect(go(GATE, 400) == "there" and #steps == 2 and steps[2][1] == -8472, "and out again to the street by the same gap", #steps .. " steps")

setup(-8560, 460, 104)
late = 6
expect(go(MILTON, 500) == "there" and #steps == 1, "the planner answers late: waited for, and there", #steps)

setup(-8560, 460, 104)
expect(go({ map = 0, x = -8480, y = 390, z = 110 }, 200) == "there" and #steps == 0, "a place on the street by the keep: no step", #steps)
setup(-8560, 460, 104)
local asked_path, asked_move = wb.path, wb.move_to
wb.path = function(x, y, z, ...) if math.abs(z - 59.5) > 9 then return nil, "the destination is not on walkable ground" end return asked_path(x, y, 59.5, ...) end
wb.move_to = function(x, y, z, ...) if math.abs(z - 59.5) > 9 then return nil, "the destination is not on walkable ground" end return asked_move(x, y, z, ...) end
expect(go({ map = 0, x = -8346, y = 384, z = 59.5 }, 300) == "stuck" and #steps == 0, "a place under the keep, on ground no player is meant to reach: no step, and not gone to", #steps)
setup(-8400, 420, 122)
expect(go(MILTON, 200) == "there" and #steps == 0, "both within the keep: no step", #steps)
setup(-9600, 300, 60)
local before = asked
expect(travel.gap_to(o(), { map = 0, x = -9400, y = 60, z = 60 }) == false and asked == before, "far from every gap: nothing asked of the planner", asked - before)
expect(travel.gap_to(o(), { map = 1, x = -8346, y = 384, z = 122 }) == false, "another map: no gap")

setup(-8560, 460, 104)
wall = true
for _ = 1, 300 do go(MILTON, 1) end
expect(#steps == 1 and has("no step over the gap"), "the step refused: said, and not asked again within ten minutes", #steps)

-- Thrown off course in mid-step (a fight): it begins again, from the near end.
setup(-8472, 416, 112.2)
go(MILTON, 1)
t = t + 60
me, target = { x = -8480, y = 416, z = 111 }, nil
expect(go(MILTON, 300) == "there" and #steps == 2, "a fight in the middle of it: walked back to the near end and over", #steps)

-- The mage tower: walked into, set down below, and out again.
local JENNEA, INN = { map = 0, x = -8990, y = 863, z = 29.6 }, { map = 0, x = -8867, y = 673, z = 97.9 }
setup(-8900, 800, 90)
expect(go(JENNEA, 500) == "there" and carried == 1 and #steps == 0 and has("through the portal"), "from the city to Jennea below the tower: by the portal, no step", carried .. " carried, at " .. me.x .. " " .. me.y .. " " .. me.z)
expect(go(INN, 700) == "there" and carried == 2 and me.z > 90, "and out to the city by the other", carried .. " carried")
setup(-8900, 800, 90)
broken, carried = true, 0
go(JENNEA, 300)
for _ = 1, 100 do go(JENNEA, 1) end
expect(has("does not carry us") and carried == 0 and travel.gap_to(o(), JENNEA) == false, "a portal that does not carry us: said, and rested", said[#said])
broken = false

-- Every row: both ends given, a step's length, and who walked it.
for _, g in ipairs(travel.gaps) do
  local d = math.sqrt((g.out.x - g.into.x) ^ 2 + (g.out.y - g.into.y) ^ 2 + (g.out.z - g.into.z) ^ 2)
  if g.trial then expect(type(g.dive) == "table" and travel.gap_to({ map = g.map, x = g.out.x, y = g.out.y, z = g.out.z, tick = 1 }, g.into) == false, g.name .. ": a trial is no way of a resident's")
  else expect((d < 25 or g.enter and g.leave) and type(g.walked) == "string" and g.walked ~= "" and type(g.map) == "number" and g.name, g.name .. ": within a step or a portal, and walked by " .. tostring(g.walked), d) end
end
if bad > 0 then error(bad .. " wrong") end
