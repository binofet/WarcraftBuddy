-- A ride told to the stream (world/journey.lua): from the ship in sight until shortly before the map changes, again on the
-- other side until we step off; one of those aboard tells it; nothing while it is switched off.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local TO = { map = 0, x = 2064, y = 289, z = 97, at = "Tirisfal" }
local FROM = { map = 1, x = 1331, y = -4649, z = 54, at = "Orgrimmar" }
local ROUTE = { name = "Undercity-Orgrimmar zeppelin", from = FROM, to = TO }
local board, shown, w = {}, {}, nil
local function wear(name)
  wb = { name = name, log = function() end, stop = function() end, board = function(g) w.aboard = g return true end,
         alight = function() w.aboard = nil return true end, riding = function() return w.aboard end,
         transports = function() return w.ship and { w.ship } or {} end,
         posters = function(b) assert(b == "journey") local l = {} for n in pairs(board) do l[#l + 1] = n end return l end,
         posted = function(_, n) return board[n] or {} end, post = function(b, e) assert(b == "journey") board[string.lower(wb.name)] = e return true end,
         show = function(kind, s) shown[#shown + 1] = { who = wb.name, kind = kind, s = s } end }
end
-- The Thundercaller by its timetable: s seconds after it leaves Orgrimmar (68.0 s to the other stop, the change at 35.0).
local PERIOD = 239.3
local function ship(s, map)
  local there = map == 0
  w.ship = { guid = "z1", entry = 164871, map = map, x = there and 2062 or 1318, y = there and 293 or -4658, z = 0, waiting = s <= 0 or s >= 68,
             stops = { { map = 1, x = 1318, y = -4658, z = 72, arrives_in = (-60 - s) % PERIOD, leaves_in = -s % PERIOD },
                       { map = 0, x = 2062, y = 293, z = 115, arrives_in = (68 - s) % PERIOD, leaves_in = (128 - s) % PERIOD } } }
end
local clock = 0
local function obs(s, map) clock = clock + 1 return { tick = clock, time = 1000 + s, map = map, x = map == 0 and 2064 or 1331, y = map == 0 and 289 or -4649, z = 54, moving = false } end
local ride
local function begin(on)
  inc, board, shown, w, memory = {}, {}, {}, {}, {}
  wear("Ann")
  ride = include("ride")
  include("journey").on = on
end
local walk = function() return "there" end
begin(false)
expect(include("journey").on == false and assert(loadfile(BRAINS .. "/world/journey.lua"))().on == false, "off as shipped")
ship(-20, 1) ride.step(obs(-20, 1), ROUTE, walk)
expect(#shown == 0, "off: nothing told")
begin(true)
w.ship = nil
ride.step(obs(-90, 1), ROUTE, walk)
expect(#shown == 0, "no ship in sight: nothing yet")
ship(-70, 1)
ride.step(obs(-70, 1), ROUTE, walk)
expect(#shown == 1 and shown[1].kind == "journey" and math.abs(shown[1].s - (70 + 35 - 5)) < 0.2, "in sight, ten seconds before it stops: until five seconds before the change", shown[1] and shown[1].s)
ship(-30, 1) ride.step(obs(-30, 1), ROUTE, walk)
expect(w.aboard == "z1", "aboard")
for s = -29, 34 do ship(s, 1) ride.step(obs(s, 1), ROUTE, walk) end
expect(#shown == 1, "told once for this side", #shown)
ship(36, 0) ride.step(obs(36, 0), ROUTE, walk)
expect(#shown == 2 and math.abs(shown[2].s - 32) < 0.2, "on the other side: again, until it stops", shown[2] and shown[2].s)
ship(50, 0) ride.step(obs(50, 0), ROUTE, walk)
ship(60, 0) w.aboard = nil
local how = ride.step(obs(60, 0), ROUTE, walk)
expect(how == "there" and #shown == 3 and shown[3].kind == nil and memory.journey == nil and board.ann == nil, "stepped off before its time: taken back", how)
begin(true)
ship(-20, 1) ride.step(obs(-20, 1), ROUTE, walk)
local anns = memory
wear("Bob") memory = {}
local aboard = w.aboard w.aboard = nil
ride.step(obs(-19, 1), ROUTE, walk)
w.aboard = aboard
for s = -18, 30 do ship(s, 1) ride.step(obs(s, 1), ROUTE, walk) end
expect(#shown == 1 and shown[1].who == "Ann", "two aboard: one tells it", #shown)
board.ann = nil
memory = {} w.aboard = nil
ship(-20, 1) ride.step(obs(-20, 1), ROUTE, walk)
expect(#shown == 2 and shown[2].who == "Bob", "she is not there: the other", #shown)
begin(true)
ship(-20, 1) ride.step(obs(-20, 1), ROUTE, walk)
clock, w.aboard, memory.ride = clock + 5000, nil, nil
ship(-20, 1)
local late = obs(-20, 1) late.time = late.time + 1250
ride.step(late, ROUTE, walk)
expect(#shown == 2, "a ride broken off, the same ship later: told anew", #shown)
begin({ Bob = true })
ship(-20, 1) ride.step(obs(-20, 1), ROUTE, walk)
expect(#shown == 0, "switched on for another by name: not us")
begin(true)
w.ship = { guid = "z2", entry = 175080, map = 1, x = 1361, y = -4631, z = 0, waiting = true, stops = { { map = 1, x = 1361, y = -4631, arrives_in = 200, leaves_in = 20 }, { map = 0, x = -12464, y = 232, arrives_in = 80, leaves_in = 140 } } }
ride.step(obs(0, 1), ROUTE, walk)
expect(#shown == 0, "the tower's other zeppelin: nothing")
begin(true)
wb.show = nil
ship(-20, 1)
expect(pcall(ride.step, obs(-20, 1), ROUTE, walk), "a client that has no wb.show: no fault")
if bad > 0 then error(bad .. " wrong") end
