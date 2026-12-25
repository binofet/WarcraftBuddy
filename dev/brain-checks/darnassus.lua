-- The way up to Darnassus (travel.lua, by_portal): the flight from Auberdine
-- lands at Rut'theran, and the portal leads up; and down again. And a night
-- elf in another land rides to Auberdine for its mount (mount.lua).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local NODES = { [26] = { id = 26, name = "Auberdine", map = 1, x = 6343, y = 561, z = 16, alliance = true, horde = false },
                [27] = { id = 27, name = "Rut'theran Village", map = 1, x = 8640, y = 841, z = 23, alliance = true, horde = false } }
local me, target, aloft, errands, flights, said, t, travel, broken
local function setup(x, y, z)
  inc, memory = {}, {}
  me, target, aloft, errands, flights, said, t, broken = { x = x, y = y, z = z }, nil, nil, {}, 0, {}, 1000, false
  wb = setmetatable({ log = function(l) said[#said + 1] = l end, name = "Elnmir", cooldown = function() return 999 end,
    path = function(a, b, c) return { points = { { a, b, c } }, length = 1 } end, ground_levels = function() return 5, 5 end,
    move_to = function(a, b, c) target = { x = a, y = b, z = c } return true, 1 end, stop = function() target = nil end,
    taxi_nodes = function() return { NODES[26], NODES[27] } end,
    taxi_ask = function(g) table.insert(errands, 1, { id = #errands + 1, kind = "taxi_ask", stage = "sent", guid = g, age = 0, code = 0 }) end,
    taxi = function(g, n) flights = flights + 1 table.insert(errands, 1, { id = #errands + 1, kind = "taxi_go", stage = "sent", guid = g, arg = n, age = 0, code = 0 }) end,
    taxi_board = function()
      local l = {}
      for id, n in pairs(NODES) do l[#l + 1] = { id = id, name = n.name, map = 1, x = n.x, y = n.y, z = n.z, legs = id == 26 and 0 or 1, cost = 110 } end
      return { here = 26, nodes = l }
    end }, { __index = function() return function() end end })
  travel = include("travel")
end
local function o(more)
  local d = math.sqrt((me.x - 6343) ^ 2 + (me.y - 561) ^ 2)
  local r = { map = 1, x = me.x, y = me.y, z = me.z, tick = t, level = 30, race = 4, money = 60000, objects = {}, items = {}, errands = errands, auras = {}, guid = "0000000000000001",
              moving = target ~= nil, units = d < 80 and { { guid = "f130000b3a000001", x = 6343, y = 561, z = 16, distance = d, npc_flags = 0x2001 } } or {} }
  for k, v in pairs(more or {}) do r[k] = v end
  return r
end
local function go(place, ticks)
  for _ = 1, ticks do
    local how = travel.to(o(), place, 5)
    local e = errands[1]
    if e and e.stage == "sent" then e.stage = "done" if e.kind == "taxi_go" then aloft = NODES[e.arg] end end
    local to, step = aloft or target, aloft and 60 or 6
    if to then
      local gap = math.sqrt((to.x - me.x) ^ 2 + (to.y - me.y) ^ 2)
      if gap <= step then me = { x = to.x, y = to.y, z = to.z or me.z } if aloft then aloft = nil else target = nil end
      else me.x, me.y = me.x + (to.x - me.x) / gap * step, me.y + (to.y - me.y) / gap * step end
    end
    if not broken and not aloft then
      local function at(x, y, z) return math.sqrt((me.x - x) ^ 2 + (me.y - y) ^ 2) < 5 and math.abs(me.z - z) < 20 end
      if at(8799.4, 969.8, 30.2) then me, target = { x = 9945.1, y = 2616.9, z = 1316.5 }, nil
      elseif at(9947.5, 2630, 1318.6) then me, target = { x = 8786, y = 967, z = 30.5 }, nil end
    end
    t = t + 1
    if how ~= "going" then return how end
  end
  return "still going"
end
local JARTSAM, DOCK = { map = 1, x = 10126, y = 2529, z = 1324 }, { map = 1, x = 8553, y = 1020, z = 6 }

setup(6440, 500, 7)
expect(go(JARTSAM, 1500) == "there" and flights == 1 and me.z > 1000, "Auberdine to Darnassus: by the flight, then the portal", flights .. " flown, at " .. me.x .. " " .. me.z)
expect(go(DOCK, 1500) == "there" and me.z < 100, "and down to the dock by the portal", me.x .. " " .. me.z)
setup(9947.5, 2500, 1317)
expect(travel.by_portal(o(), JARTSAM) == nil and travel.by_portal(o(), { map = 1, x = 9800, y = 950, z = 1307 }) == nil, "within the land on top: no portal")
expect(travel.by_portal(o(), { map = 1, x = 9800, y = 950 }) == nil, "nor to a town given without its height")
setup(8553, 1020, 6)
expect(travel.by_portal(o(), { map = 1, x = 8640, y = 841, z = 23 }) == nil, "within Rut'theran: no portal")
expect(travel.by_portal(o({ ghost = true }), JARTSAM) == nil, "a ghost: no portal")
setup(8790, 965, 30) broken = true
expect(go(JARTSAM, 200) == "stuck" and go(JARTSAM, 2) == "stuck", "a portal that does not carry us: given up and rested", "going")

-- For its mount, from Stormwind.
setup(0, 0, 0)
local asked
inc.ride = { allowed = function() return true end, resting = function() return false end, route = function(_, p) asked = p return { name = "Auberdine-Stormwind boat" } end }
inc.trades = { free = function() return true end }
wb.skills, wb.spellbook, wb.spell_count = function() return {} end, function() return {} end, function() return 0 end
memory = { life = {}, quest = {} }
local mount = include("mount")
local far = o({ map = 0, x = -8833, y = 622, z = 94, class = 1, health = 100, max_health = 100, in_combat = false })
mount.step(far, function() return "going" end)
expect(memory.life.ride and asked and asked.x < 8000 and asked.map == 1, "a night elf in Stormwind with the money: by boat to Auberdine first", asked and asked.x)
expect(mount.bound(far) and mount.bound(far).at == "Darnassus", "and bound for Darnassus")
if bad > 0 then error(bad .. " wrong") end
