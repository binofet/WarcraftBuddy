-- The Deeprun tunnel (travel.lua): Stormwind to Ironforge and back on foot,
-- and the ground under Stormwind that no way may take.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local me, target, t, said, way, dead_door, avoided, travel
local function setup(map, x, y, z)
  inc, memory = {}, {}
  me, target, t, said, way, dead_door, avoided = { map = map, x = x, y = y, z = z }, nil, 1000, {}, nil, false, nil
  wb = setmetatable({ log = function(l) said[#said + 1] = l end, name = "Elnzin", cooldown = function() return 999 end,
    path = function(a, b, c) return { points = way or { { a, b, c } }, length = 1 } end, ground_levels = function() return 5, 5 end,
    avoid = function(l) avoided = l end, stop = function() target = nil end,
    move_to = function(a, b, c) target = { x = a, y = b, z = c } return true, 1 end }, { __index = function() return function() end end })
  travel = include("travel")
  travel.tunnels = true
end
local function o(more)
  local r = { map = me.map, x = me.x, y = me.y, z = me.z, tick = t, level = 17, race = 1, faction = 1, money = 0, objects = {}, items = {}, errands = {},
              auras = {}, units = {}, quests = {}, moving = target ~= nil, guid = "0000000000000001" }
  for k, v in pairs(more or {}) do r[k] = v end
  return r
end
local function near(x, y, r) return math.sqrt((me.x - x) ^ 2 + (me.y - y) ^ 2) < r end
local function world()                          -- a tick of the world: we walk, and the doors carry us
  if target then
    local gap = math.sqrt((target.x - me.x) ^ 2 + (target.y - me.y) ^ 2)
    if gap <= 6 then me.x, me.y, me.z, target = target.x, target.y, target.z or me.z, nil
    else me.x, me.y, me.z = me.x + (target.x - me.x) / gap * 6, me.y + (target.y - me.y) / gap * 6, me.z + ((target.z or me.z) - me.z) / gap * 6 end
  end
  local to
  if dead_door then return end
  if me.map == 0 and near(-8346.5, 514, 5) then to = { 369, 68.3, 2490.9, -4.3 }
  elseif me.map == 0 and near(-4840.3, -1330.5, 5) then to = { 369, 69.3, 10.3, -4.3 }
  elseif me.map == 369 and near(76, 10.5, 4) then to = { 0, -4839, -1318.5, 501.9 }
  elseif me.map == 369 and near(80.2, 2490.9, 5) then to = { 0, -8354, 530, 91.8 } end
  if to then me = { map = to[1], x = to[2], y = to[3], z = to[4] } target = nil end
end
local seen369
local function go(place, ticks)
  seen369 = false
  for _ = 1, ticks do
    if me.map == 369 then seen369 = true end
    if not travel.tunnel(o()) then
      local how = travel.to(o(), place, 5)
      if how ~= "going" then return how end
    end
    world() t = t + 1
  end
  return "still going"
end
local TAKER, GOLDSHIRE = { map = 0, x = -4914, y = -976, z = 501.5 }, { map = 0, x = -9465, y = 65, z = 56 }

setup(0, -8833, 622, 94)
expect(travel.flies(o(), TAKER) == true, "Stormwind to Ironforge: not a matter of the ground between")
expect(go(TAKER, 3000) == "there" and seen369 and me.map == 0, "and there by the tunnel", me.map .. " " .. me.x)
expect(go(GOLDSHIRE, 3000) == "there" and seen369, "and back to Goldshire the same way", me.map .. " " .. me.x)

-- The index has level 41 in the middle of the tunnel: Elngor turned back there.
setup(0, -8833, 622, 94)
wb.ground_levels = function(map) if map == 369 then return 41, 41 end return 5, 5 end
expect(go(TAKER, 3000) == "there" and seen369, "creatures of level 41 told of in the tunnel: walked all the same", me.map .. " " .. me.x)
local told = table.concat(said, "|")
expect(string.find(told, "through the Deeprun tunnel to Ironforge", 1, true) and not string.find(told, "not at", 1, true), "and said so", told)

setup(369, 68.3, 2490.9, -4.3)
travel.tunnel(o())
me = { map = 0, x = -9227, y = -2156, z = 65 } target = nil t = t + 40
travel.tunnel(o())
told = table.concat(said, "|")
expect(not string.find(told, "through the", 1, true) and string.find(told, "not at Ironforge", 1, true), "home by the stone: not called through", told)
expect(travel.to(o(), TAKER, 5) == "stuck", "and the tunnel is rested")

setup(0, -8833, 622, 94)
expect(not travel.flies(o(), GOLDSHIRE) and go(GOLDSHIRE, 1000) == "there" and not seen369, "Goldshire from Stormwind: no tunnel")
setup(0, -7900, -2000, 130)
expect(travel.by_tunnel(o(), TAKER) == nil, "from the Burning Steppes: no tunnel")
setup(0, -6900, -1200, 250)
expect(travel.by_tunnel(o(), GOLDSHIRE) == nil, "nor from the Searing Gorge")
-- The Badlands open on Loch Modan. From so far off the city's gate comes before the door.
setup(0, -6877, -2938, 243)
expect(travel.by_tunnel(o(), GOLDSHIRE) == "north", "from the Badlands: by the tunnel", travel.by_tunnel(o(), GOLDSHIRE))
travel.to(o(), GOLDSHIRE, 5)
expect(target and target.x == -5030 and target.y == -830, "to the gate of Ironforge first", target and target.x .. " " .. target.y)
expect(go(GOLDSHIRE, 4000) == "there" and seen369, "then the door, and to Goldshire", me.map .. " " .. me.x)
setup(0, -5600, -480, 397)
travel.to(o(), GOLDSHIRE, 5)
expect(target and target.x == -4840.3, "from Kharanos straight to the door", target and target.x)
setup(0, -8833, 622, 94) travel.tunnels = nil
expect(travel.by_tunnel(o(), TAKER) == nil, "a policy that does not hand over map 369: no tunnel")
setup(0, -8833, 622, 94)
expect(travel.by_tunnel(o({ ghost = true }), TAKER) == nil, "a ghost: no tunnel")
wb.ground_levels = function() return 30, 40 end
expect(travel.by_tunnel(o(), TAKER) == "south" and travel.flies(o(), { map = 0, x = -5350, y = -3950, z = 300 }) == false, "a place itself on ground of level 40: the tunnel leads there, but it is not vouched for")

setup(0, -8346, 530, 91.8) dead_door = true
expect(go(TAKER, 200) == "stuck", "a door that does not carry us: given up", "going")
expect(go(TAKER, 2) == "stuck", "and rested")

-- Each leg's straight line keeps to the floor: over the slopes lies another layer, 35 yd up.
local function floor(y)
  local b = travel.tunnel_bends
  if y <= b[1][1] then return b[1][2] end
  for i = 2, #b do if y <= b[i][1] then local f = (y - b[i - 1][1]) / (b[i][1] - b[i - 1][1]) return b[i - 1][2] + f * (b[i][2] - b[i - 1][2]) end end
  return b[#b][2]
end
for _, way in ipairs({ { 68.3, 2490.9, "Ironforge" }, { 69.3, 10.3, "Stormwind" } }) do
  setup(369, way[1], way[2], -4.3)
  local worst, legs, tx, ty, fx, fy, fz = 0, 0, nil, nil, me.x, me.y, me.z
  for _ = 1, 2000 do
    travel.tunnel(o())
    if me.map ~= 369 then break end
    if target and (target.x ~= tx or target.y ~= ty) then
      tx, ty, fx, fy, fz, legs = target.x, target.y, me.x, me.y, me.z, legs + 1
      for i = 1, 9 do
        local y = fy + (ty - fy) * i / 10
        if y > 60 and y < 2440 then worst = math.max(worst, math.abs(fz + (target.z - fz) * i / 10 - (travel.tunnel_bends and floor(y) or -135))) end
      end
    end
    world() t = t + 1
  end
  expect(me.map == 0 and legs >= 14 and worst < 6, "to " .. way[3] .. " from bend to bend, never far off the floor", legs .. " legs, " .. worst .. " yd off, map " .. me.map)
end

setup(369, 5, 1200, -120)
memory.travel = { in_tunnel = { out = "south", at = 900 } }
travel.tunnel(o())
expect(target and target.y > 1300, "after a fight in the middle: on to the end it was bound for", target and target.y)
expect(travel.tunnel(o({ in_combat = true })) == false, "in a fight the tick is not ours")
setup(369, 75, 2490, -4.2) memory.travel = { in_tunnel = { out = "south", at = 900 } } dead_door = true
local least = 1e9
for _ = 1, 60 do travel.tunnel(o()) world() t = t + 1 least = math.min(least, me.x) end
expect(least < 60 and me.x > 70, "stood in the exit and still here: back off and in again", least .. ", then " .. me.x)

-- The ground under the city.
local UNDER = { { -7100, 537.6, 122.7 }, { -7168, 576, 60.5 }, { -7488, 597.3, 59.5 }, { -8833, 622, 94 } }
setup(0, -7089, 447, 171) way = UNDER
expect(travel.to(o(), { map = 0, x = -8833, y = 622, z = 94 }, 5) == "stuck" and not target, "a way down the slope and under Stormwind: refused")
setup(0, -8600, 1250, 5) way = { { -8512, 1002.7, 59.5 }, { -8833, 622, 94 } }
expect(travel.to(o(), { map = 0, x = -8833, y = 622, z = 94 }, 5) == "going" and target, "the harbor's ramp, at the same height: taken")
setup(0, -8346, 584, 59.5) way = { { -8512, 700, 59.5 }, { -8789, 1173, 89.6 }, { -8833, 622, 94 } }
expect(travel.to(o(), { map = 0, x = -8833, y = 622, z = 94 }, 5) == "going" and target, "one who stands under the city walks out")
-- As the client has it: one slot, planned off the loop, and an answer is read once.
do
  local function client(route)
    local slot
    wb.path = function(a, b, c)
      if slot and slot[1] == a and slot[2] == b and slot[3] == c and t > slot.at then slot = nil if route then return { points = route, length = 1 } end return nil, "no way" end
      if not (slot and slot[1] == a and slot[2] == b and slot[3] == c) then slot = { a, b, c, at = t } end
      return nil, "planning"
    end
  end
  local function walks(route, falls)
    setup(0, -8840, 475, 110)
    memory.quest = { falls = falls }
    client(route)
    local moved
    for _ = 1, 40 do travel.to(o(), GOLDSHIRE, 5) moved = moved or target and target.x == GOLDSHIRE.x and target t = t + 1 end     -- (not a step aside)
    return moved and true or false
  end
  local FALLS = { { map = 0, x = -9900, y = -2500, level = 17, times = 2, tick = 900 } }
  expect(walks({ { -8919, 518, 94 }, { -9465, 65, 56 } }, nil), "by Stormwind's gryphons, nothing closed: walks off")
  expect(walks({ { -8919, 518, 94 }, { -9465, 65, 56 } }, FALLS), "and with ground closed far off, where we died twice: walks off as well")
  expect(walks(nil, FALLS), "a route refused with closed ground known: handed to the walk, not asked for ever")
end
-- A goal in the keep with nothing to stand on at its own height: the next heights are tried, but never the ground below.
local KEEP = { map = 0, x = -8332, y = 394 }      -- its height not known: ours, then others
local sent_z
local function keep(top)
  wb.path = function(x, y, z)
    if z > 120 and top then return { points = { { -8465, 419, 113.8 }, { x, y, 122 } }, length = 1 } end
    if z > 50 and z < 80 then return { points = { { -8789, 1173, 89.6 }, { -8554, 850, 59.5 }, { x, y, 59.5 } }, length = 1 } end
    return nil, "the destination is not on walkable ground"
  end
  sent_z = nil
  wb.move_to = function(x, y, z)
    local r = wb.path(x, y, z)
    if not r then return nil, "the destination is not on walkable ground" end
    sent_z = r.points[#r.points][3]
    target = { x = x, y = y, z = sent_z }
    return true, 1
  end
end
setup(0, -8588, 822, 97) keep(true)
expect(go(KEEP, 300) == "there" and sent_z == 122, "a goal in the keep, height wrong: the floor of the keep, not the ground under it", sent_z)
setup(0, -8588, 822, 97) keep(false)
expect(go(KEEP, 300) == "stuck" and sent_z == nil, "nothing but the ground under it: not gone to", sent_z)
setup(0, -8414, 613, 59.5) keep(true)
expect(go(KEEP, 300) == "there" and sent_z == 122, "one already down there: not on to a goal down there", sent_z)
setup(0, -8833, 622, 94) travel.beware(o())
expect(avoided and #avoided == 1 and avoided[1][1] == -7168, "the planner is told of the slope")
-- Flights and the tunnel: only a master on our own side is walked to.
local STORMWIND, IRONFORGE, DARKSHIRE = { id = 2, name = "Stormwind, Elwynn", map = 0, x = -8841, y = 490, z = 110, alliance = true },
  { id = 6, name = "Ironforge, Dun Morogh", map = 0, x = -4822, y = -1155, z = 502, alliance = true }, { id = 12, name = "Darkshire, Duskwood", map = 0, x = -10515, y = -1262, z = 41, alliance = true }
local function flying(x, y, known)            -- how far south on foot before the tunnel, and whether by it
  setup(0, x, y, 502)
  wb.taxi_ask, wb.taxi, wb.taxi_board = function() end, function() end, function() end
  wb.taxi_nodes = function() return { STORMWIND, IRONFORGE, DARKSHIRE } end
  memory.travel = { air = { asked = {}, known = known } }
  local south, by = 0, false
  for _ = 1, 3000 do
    if me.map == 369 then by = true end
    if not by then south = math.min(south, me.x) end
    if not travel.tunnel(o({ money = 90000 })) and travel.to(o({ money = 90000 }), { map = 0, x = -11568, y = -566, z = 30 }, 5) ~= "going" then break end
    world() t = t + 1
  end
  return south, by
end
local south, by = flying(-4858, -1031, { [2] = STORMWIND, [12] = DARKSHIRE })
expect(by and south > -4900, "in Ironforge, knowing Stormwind's master and Darkshire's: by the tunnel, not on foot to Stormwind's", south)
south, by = flying(-4700, -1155, { [6] = IRONFORGE, [12] = DARKSHIRE })
expect(by and south > -4900, "a flight planned and nobody there to fly us: the tunnel at once, not the road round", south)

if bad > 0 then error(bad .. " wrong") end
