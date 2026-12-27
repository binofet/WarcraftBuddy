-- The flight master we are on our way to is kept (world/travel.lua, plan): by Ironforge's gate the one in Thelsamar and the
-- city's own, not known yet, were chosen in turn once a minute, one way out of the gate and one way in (27 Dec).
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local KNOWN = { [2] = { map = 0, x = -8840.6, y = 489.7, z = 110, name = "Stormwind" }, [8] = { map = 0, x = -5421.9, y = -2930, z = 347, name = "Thelsamar" },
                [5] = { map = 0, x = -9429.1, y = -2231.4, z = 69, name = "Lakeshire" }, [4] = { map = 0, x = -10629.3, y = 1037, z = 34, name = "Sentinel Hill" } }
local CITY = { id = 6, map = 0, x = -4821.8, y = -1155.4, z = 502, name = "Ironforge", alliance = true }
local OUT, IN, ROAD = { x = -5150, y = -740 }, { x = -5007, y = -853 }, { x = -5600, y = -480 }
local POSTER, OTHER = { map = 0, x = -9247, y = -2152, z = 64 }, { map = 0, x = -9300, y = -2600, z = 64 }
local travel, me, t, goal, block
local function world()
  inc, memory, me, t, block = {}, { travel = { air = { known = {}, asked = {} } } }, { x = IN.x, y = IN.y }, 1000, nil
  for id, n in pairs(KNOWN) do memory.travel.air.known[id] = n end
  wb = setmetatable({ name = "Mulmir", log = function() end, ground_levels = function() return 5, 5 end, taxi_nodes = function(m) return m == 0 and { CITY } or {} end,
    taxi_board = function() end, taxi_ask = function() end, cooldown = function() return 999 end,
    path = function(x, y, z) if block then return nil, "no path" end return { points = { { x, y, z } }, length = 3000 } end,
    move_to = function(x, y) goal = { x = x, y = y } return true end }, { __index = function() return function() end end })
  travel = include("travel")
  travel.tunnels = true
end
local function obs() return { guid = "00000000000003e8", map = 0, x = me.x, y = me.y, z = 490, tick = t, level = 23, race = 4, money = 27618, units = {}, objects = {}, items = {}, auras = {}, errands = {} } end
-- Out of the gate and down the road for Thelsamar, which leads away from it first; in for the city: 7 yd a second.
local function pace(ticks, place)
  local turns, last, out = 0, nil, nil
  for _ = 1, ticks do
    travel.to(obs(), place or POSTER, 5)
    local plan = memory.travel.air.plan
    local from = plan and plan.from
    if from and last and from ~= last then turns = turns + 1 end
    last = from or last
    if me.x < OUT.x + 5 then out = true elseif me.x > IN.x - 5 then out = false end
    local to = from == 6 and (out and OUT or CITY) or out and ROAD or OUT
    local d = math.sqrt((to.x - me.x) ^ 2 + (to.y - me.y) ^ 2)
    if d > 1.75 then me.x, me.y = me.x + (to.x - me.x) / d * 1.75, me.y + (to.y - me.y) / d * 1.75 end
    t = t + 1
  end
  return turns, last
end
world()
local turns, from = pace(480)
expect(turns == 0 and from == 8, "two minutes from the gate: one master, Thelsamar's, all the way", turns)
world() me.x, me.y = OUT.x, OUT.y
turns, from = pace(480)
expect(turns == 0 and from == 6, "begun farther out: the city's own, all the way", from)
world() pace(120) me.x, me.y = OUT.x, OUT.y t = t + 241
turns, from = pace(120)
expect(from == 6, "off about something else for over a minute: chosen anew", from)
world() pace(120) memory.travel.air.no_way = { ["8>5"] = 4 } memory.travel.air.plan = nil
turns, from = pace(120)
expect(from == 6, "no way from the one we were going to: let go", from)
world() pace(120)
expect(memory.travel.air.heading and memory.travel.air.heading.from == 8, "held", memory.travel.air.heading)
pace(5, OTHER)
expect((memory.travel.air.heading or {}).x == OTHER.x, "another goal: held for that one")
-- Raxhil, Hexhil and Hisdan on the road below the gate, bound for Lakeshire: Menethil's, the city's and Thelsamar's by turns.
do
  local seen, n = {}, 0
  world()
  KNOWN[7] = { map = 0, x = -3792.3, y = -782.3, z = 9, name = "Menethil Harbor" }
  memory.travel.air.known[7] = KNOWN[7]
  for _, p in ipairs({ { -5022, -827 }, { -5396, -915 }, { -5548, -1074 }, { -5552, -1314 }, { -5540, -1500 } }) do
    me.x, me.y = p[1], p[2]
    for _ = 1, 8 do travel.to(obs(), POSTER, 5) t = t + 1 end
    memory.travel.air.plan = nil                                              -- its minute is over
    travel.to(obs(), POSTER, 5) t = t + 1
    local from = (memory.travel.air.plan or {}).from
    if from and not seen[from] then seen[from], n = true, n + 1 end
  end
  expect(n == 1, "down the road from the gate to -5540 -1500: one master, not three", n)
  KNOWN[7] = nil
end
for _, odd in ipairs({ "x", 7, { from = 8 }, { map = 0, x = "a", y = 1, from = 99, to = 5, seen = 1000 } }) do
  world() memory.travel.air.heading = odd
  local ok, why = pcall(pace, 5)
  expect(ok, "a memory of another shape: no fault", why)
end
if bad > 0 then error(bad .. " wrong") end
