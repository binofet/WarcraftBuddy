-- Flights by nodes no board has shown us yet: the one our race begins with,
-- and a master of our side near us, whom asking teaches us (travel.lua, plan).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local NODES = { [2] = { id = 2, name = "Stormwind", map = 0, x = 0, y = 0, z = 0, alliance = true, horde = false },
                [6] = { id = 6, name = "Ironforge", map = 0, x = 5000, y = 0, z = 0, alliance = true, horde = false },
                [12] = { id = 12, name = "Stonard", map = 0, x = -600, y = 0, z = 0, alliance = false, horde = true } }
local me, target, aloft, errands, asks, flights, said, server, linked, t, travel
local function setup(x, knows, link)
  inc, memory = {}, {}
  me, target, aloft, errands, asks, flights, said, server, linked, t = { x = x, y = 0 }, nil, nil, {}, 0, {}, {}, knows, link ~= false, 1000
  wb = setmetatable({ log = function(l) said[#said + 1] = l end, name = "Elnzin", cooldown = function() return 999 end,
    path = function(a, b, c) return { points = { { a, b, c } } } end, ground_levels = function() return 5, 5 end,
    move_to = function(a, b) target = { x = a, y = b } return true, 1 end,
    taxi_nodes = function() local l = {} for _, n in pairs(NODES) do l[#l + 1] = n end return l end,
    taxi_ask = function(g) asks = asks + 1 table.insert(errands, 1, { id = #errands + 1, kind = "taxi_ask", stage = "sent", guid = g, age = 0, code = 0 }) end,
    taxi = function(g, n) flights[#flights + 1] = n table.insert(errands, 1, { id = #errands + 1, kind = "taxi_go", stage = "sent", guid = g, arg = n, age = 0, code = 0 }) end,
    taxi_board = function()
      local l = {}
      for id in pairs(server) do local n = NODES[id] l[#l + 1] = { id = id, name = n.name, map = 0, x = n.x, y = n.y, z = 0, legs = id == 2 and 0 or linked and 1 or nil, cost = 110 } end
      return { here = 2, nodes = l }
    end }, { __index = function() return function() end end })
  travel = include("travel")
end
local function o(race)
  local d = math.abs(me.x)
  return { map = 0, x = me.x, y = me.y, z = 0, tick = t, level = 17, race = race, money = 9000, objects = {}, items = {}, errands = errands, auras = {},
           units = d < 80 and { { guid = "f130000b3a000001", x = 0, y = 0, z = 0, distance = d, npc_flags = 0x2001 } } or {} }
end
local function go(race, place, ticks)
  for _ = 1, ticks do
    local how = travel.to(o(race), place, 5)
    local e = errands[1]
    if e and e.stage == "sent" then e.stage = "done" if e.kind == "taxi_ask" then server[2] = true else aloft = NODES[e.arg] end end
    local to, step = aloft or target, aloft and 60 or 5
    if to then
      local gap = math.sqrt((to.x - me.x) ^ 2 + (to.y - me.y) ^ 2)
      if gap <= step then me.x, me.y, aloft = to.x, to.y, nil if to == target then target = nil end
      else me.x, me.y = me.x + (to.x - me.x) / gap * step, me.y + (to.y - me.y) / gap * step end
    end
    t = t + 1
    if how ~= "going" then return how end
  end
  return "still going"
end
local TAKER = { map = 0, x = 5100, y = 200, z = 0 }

setup(-1000, { [6] = true })
expect(travel.flies(o(3), TAKER) == true, "a dwarf 1,000 yd from a master it never met, bound for Ironforge: a flight")
local up, land = travel.by_air(o(3), TAKER)
expect(up and type(land) == "table" and math.sqrt((land.x - TAKER.x) ^ 2 + (land.y - TAKER.y) ^ 2) < travel.distance(o(3), TAKER) / 2, "and it says where it sets down, by the goal", land and land.x)
expect(go(3, TAKER, 1500) == "there" and asks == 1 and #flights == 1 and flights[1] == 6, "walks to him, asks once, flies, and there", asks .. " asked, " .. #flights .. " flown, at " .. me.x)

setup(-1000, { [2] = true })
expect(travel.flies(o(1), TAKER) == false, "a human who never saw Ironforge: no flight, for its node is not known")
for _ = 1, 100 do go(1, TAKER, 1) end
expect(asks == 0 and me.x > -1000, "and it walks as before", me.x)

setup(-4000, { [6] = true })
expect(travel.flies(o(3), { map = 0, x = 3500, y = 0, z = 0 }) == false, "the master over 2,500 yd off: not sought", "sought")

setup(-1000, { [6] = true }, false)
for _ = 1, 900 do go(3, TAKER, 1) end
expect(asks == 1 and #flights == 0 and me.x > 100, "he knows no way there: asked once, and on by foot", asks .. " asked, at " .. me.x)

setup(-700, { [23] = true })
expect(travel.flies(o(2), TAKER) == false, "an orc: the Alliance's nodes are not weighed")
-- Points on the client's list with no master: a scene, a quest's flight.
for id, name in pairs({ [168] = "Filming", [392] = "CC Prologue - GT - Quest - Vent Horizon - Start" }) do
  setup(-1000, { [6] = true })
  NODES[2].x = -90000
  NODES[id] = { id = id, name = name, map = 0, x = -900, y = 0, z = 0, alliance = true, horde = true }
  expect(travel.flies(o(3), TAKER) == false, name .. ": nobody to walk to")
  NODES[id], NODES[2].x = nil, 0
end

if bad > 0 then error(bad .. " wrong") end
