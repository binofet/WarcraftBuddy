-- Aboard, over the deck and ashore on foot, where the client can (world/ride.lua, wb.deck_walk); a lift is no ship.
local inc, lift = {}, 0
function include(n)
  if n == "journey" then return { tick = function() end } end
  if n == "lifts" then return { aboard = function() lift = lift + 1 return true end } end
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local w, calls
local function say(name, ...) local a = { ... } for i, v in ipairs(a) do a[i] = type(v) == "number" and string.format("%g", v) or tostring(v) end calls[#calls + 1] = name .. " " .. table.concat(a, " ") end
wb = setmetatable({ name = "Ann", log = function() end, transports = function() return { w.ship } end, riding = function() return w.on end,
  stop = function() say("stop") end,
  board = function(g, ...) say("board", ...) if w.no then return false, "no" end w.on = g return true end,
  alight = function(...) say("alight", ...) if select("#", ...) == 3 then w.on = nil elseif w.lame then return false, "rooted" end return true end,
  deck_walk = function(...) say("walk", ...) return true end,
  deck = function() if w.on then return w.x, w.y, -17.8, w.walking end end,
  deck_offset = function(_, x, y, z) return 100 + x % 1, 0, z end }, { __index = function() return function() end end })
local ride, clock = include("ride"), 0
local function route(name, back) for _, r in ipairs(ride.ROUTES) do if r.name:find(name, 1, true) then return { name = r.name, from = back and r.b or r.a, to = back and r.a or r.b } end end end
local function step(rt, x, y, map) clock = clock + 1 return ride.step({ tick = clock, time = clock / 4, map = map, x = x, y = y, z = map == rt.from.map and rt.from.z or rt.to.z, moving = w.walking }, rt, function() return "going" end) end
local function begin(entry, map, sx, sy, rt) w, calls, clock = { ship = { guid = "z", entry = entry, map = map, x = sx, y = sy, waiting = true, stops = { { map = rt.from.map, x = rt.from.x, y = rt.from.y }, { map = rt.to.map, x = rt.to.x, y = rt.to.y } } } }, {}, clock + 100 memory = { on_deck = true } end

local iron = route("Orgrimmar-Grom'gol")
begin(175080, 1, 1361, -4631, iron)
step(iron, 1362.5, -4636.5, 1)
expect(calls[1] and calls[1]:match("^board 100.5 0 53.6 %-5 %-2 %-17.8$"), "aboard from where we stand, on foot", calls[1])
w.walking, w.x, w.y = true, 0, 0
calls = {} step(iron, 1364, -4635, 1)
expect(#calls == 0, "on the way: nothing stops it", calls[1])
w.walking, w.x, w.y, w.ship.waiting = false, -5, -2, false
step(iron, 1300, -4000, 1)
expect(#calls == 0, "before the map changes: we stand", calls[1])
w.ship.map, w.ship.x, w.ship.y = 0, -12300, 400
step(iron, -12300, 400, 0)
expect(calls[1] == "walk 1.5 -4 -17.9 1.5 -12 -17.9 -5 -14 -17.8", "the far side leaves by the other opening: across", calls[1])
w.walking = true step(iron, -12310, 390, 0)
w.walking, w.x, w.y, calls = false, -5, -14, {}
step(iron, -12320, 380, 0)
expect(#calls == 0, "once", calls[1])
w.ship.waiting, w.ship.x, w.ship.y = true, -12464, 232
step(iron, -12454, 220.6, 0)
expect(calls[1] and calls[1]:match("^alight %-12450.9 218.9 31.6 %-5 %-14 %-17.8 100.1 0 31.6$"), "ashore on foot", calls[1])
w.walking, calls = true, {} step(iron, -12453, 220, 0)
expect(#calls == 0, "and not disturbed", calls[1])
w.walking = false step(iron, -12453, 220, 0)
expect(calls[1] == "alight -12450.9 218.9 31.6", "the walk came to nothing: the plain step", calls[1])

local iron2 = route("Orgrimmar-Grom'gol", true)
begin(175080, 1, 1361, -4631, iron2)
w.on, w.x, w.y = "z", -5, -14
step(iron2, 1365, -4634, 1)
expect(calls[1] == "walk 1.5 -12 -17.9 1.5 -4 -17.9 -5 -2 -17.8", "the other way about too", calls[1])
begin(175080, 1, 1361, -4631, iron2)
w.on, w.x, w.y = "z", -18, -8
step(iron2, 1365, -4634, 1)
expect(#calls == 1 and calls[1] == "alight 1362.4 -4636.3 53.9", "beside the crew, whence no way is known: the plain step", calls[1])

local boat = route("Auberdine-Stormwind")
begin(176310, 1, 6406, 823, boat)
step(boat, 6420.9, 822.1, 1)
expect(calls[1] and calls[1]:match(" %-3.5 12.9 5.8 %-3.5 9 6.1$"), "a boat: over the sill", calls[1])
w.ship.map, w.ship.x, w.ship.y, w.x, w.y, calls = 0, -8651, 1346, -3.5, 9, {}
step(boat, -8644, 1340, 0)
expect(calls[1] and calls[1]:match("^alight %-8641.7 1334.2 5.7 %-3.5 9 6.1 %-3.5 12.9 5.8 "), "and off over it", calls[1])
local cross = route("Menethil-Theramore")
begin(176231, 1, -4016, -4741, cross)
w.on, w.x, w.y = "z", -1, 9
w.ship.waiting = false
step(cross, -4010, -4735, 1)
expect(calls[1] == "walk -5 6 6.1 -5 -6 6.1 -1 -9 6.1", "a boat that leaves by the other side: round the mast", calls[1])
local elves = route("Azuremyst-Auberdine")
begin(181646, 1, 6550, 938, elves)
w.on, w.x, w.y, w.ship.waiting = "z", 3, -8.5, false
step(elves, 6550, 930, 1)
expect(calls[1] == "walk 3 8.5 5", "the elves' boat: straight across", calls[1])

local princess = route("Undercity-Grom'gol")
begin(176495, 0, 2063, 235, princess)
memory.on_deck = nil
step(princess, 2054.6, 241.7, 0)
expect(calls[1] == "board ", "not told, where nobody has looked yet: as before", calls[1])
local thunder = route("Undercity-Orgrimmar")
begin(164871, 0, 2062, 293, thunder)
memory.on_deck = nil
expect(step(thunder, 2064, 289, 0) == "going", "the Thundercaller, not told: to the gate as well")
step(thunder, 2066.8, 290.2, 0)
expect(calls[1] and calls[1]:match("^board 100.8 0 97 %-5 %-2 %-17.8$"), "aboard on foot, by everybody", calls[1])
begin(175080, 1, 1361, -4631, iron)
memory.on_deck = nil
w.ship.map, w.ship.x, w.ship.y, w.ship.waiting, w.on, w.x, w.y = 0, -12300, 400, false, "z", -5, -2
step(iron, -12300, 400, 0)
expect(calls[1] == "walk 1.5 -4 -17.9 1.5 -12 -17.9 -5 -14 -17.8", "and over the deck of the Iron Eagle", calls[1])
begin(175080, 1, 1361, -4631, iron)
wb.deck_walk = nil
step(iron, 1362.5, -4636.5, 1)
expect(calls[1] == "board -5 -2 -17.8", "an older client: the plain step", calls[1])
begin(11898, 1, 1361, -4631, iron)
w.on, w.ship.lift = "z", true
expect(step(iron, 500, 500, 1) == "going" and lift == 1 and #calls == 0 and memory.ride.stage ~= "riding", "on a lift: the lift's own rule, no ship", lift)
-- Aboard for us and not for the server: the ship goes over the sea and comes back, and we are still on this side.
local round = route("Undercity-Orgrimmar", true)
if round.from.map ~= 1 then round = route("Undercity-Orgrimmar") end
begin(164871, 1, 1318, -4650, round)
memory.on_deck = nil
w.on, w.x, w.y = "z", -5, -2
step(round, 1316, -4653, 1)
w.ship.waiting = false step(round, 1270, -4965, 1)
w.ship.map, w.ship.x, w.ship.y, w.ship.waiting = 0, 2062, 293, true
step(round, 1270, -4965, 1)
expect(#calls == 0 and w.on, "while it is away: aboard", calls[1])
w.ship.map, w.ship.x, w.ship.y = 1, 1318, -4650
local how = step(round, 1316, -4653, 1)
expect(#calls == 1 and calls[1] == "alight 1320.6 -4652.6 53.9" or calls[1] and calls[1]:match("^alight 13%d%d%S* %-46%d%d%S* 53.9$") and #calls == 1, "a full round: off where we came on, by the plain step", calls[1])
expect(step(round, 1319, -4653, 1) == "failed" and step(round, 1319, -4653, 1) == "failed" and memory.ride.failed_till, "and not the same ship again for half an hour")
begin(164871, 1, 1318, -4650, round)
w.on = "z"
wb.alight = function() say("alight") return false, "not now" end
step(round, 1316, -4653, 1) w.ship.waiting = false step(round, 1316, -4700, 1) w.ship.waiting = true
step(round, 1316, -4653, 1) step(round, 1316, -4653, 1)
expect(#calls == 2 and not memory.ride.around, "refused: asked again while it lies there", #calls)
-- Aboard with an empty memory: off at the next stop on this map.
begin(164871, 1, 1270, -4965, round)
memory = {}
expect(ride.stray({ tick = 1, map = 1, x = 1316, y = -4653, z = 54 }) == false, "not aboard: nothing to do")
w.on, w.ship.waiting = "z", false
wb.alight = function(...) say("alight", ...) w.on = nil return true end
expect(ride.stray({ tick = 1, map = 1, x = 1270, y = -4965, z = 53, moving = true }) and #calls == 1 and calls[1] == "stop ", "under way: it stands", calls[1])
w.ship.waiting, w.ship.x, w.ship.y, calls = true, 1318, -4650, {}
expect(ride.stray({ tick = 9, map = 1, x = 1316, y = -4653, z = 54 }) and calls[1] and calls[1]:match("^alight 13%d%d%S* %-46%d%d%S* 53.9$"), "it lies at a dock: off", calls[1])
w.on, w.ship.stops, calls = "z", { { map = 1, x = 6420, y = 820 }, { map = 1, x = 8550, y = 1020 } }, {}
expect(ride.stray({ tick = 10, map = 1, x = 1316, y = -4653, z = 54 }) == false and #calls == 0, "a ship that is not ours to ride: left alone", calls[1])
if bad > 0 then error(bad .. " wrong") end
