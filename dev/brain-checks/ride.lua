-- A ride on a scheduled transport (world/ride.lua): off unless allowed; walk
-- to the dock; board only a transport that is docked here and stops by the far
-- dock; ride without walking; step off at the far dock; arrive; and give up
-- (not loop) after four refused boardings.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

local FROM = { map = 0, x = 2064, y = 289, z = 97 }
local TO = { map = 1, x = 1331, y = -4649, z = 54 }
local w, said
local function world(refuse)
  said = {}
  w = { boarded = nil, boards = 0, alights = 0, stops = 0, refuse = refuse,
        transports = {
          -- Another zeppelin docked beside us, bound elsewhere: never boarded.
          { guid = "z-elsewhere", map = 0, x = 2058, y = 240, z = 100, waiting = true,
            stops = { { map = 0, x = -12400, y = 200, z = 31 } } },
          { guid = "z-orgrimmar", map = 0, x = 2070, y = 290, z = 98, waiting = false,
            stops = { { map = 1, x = 1320, y = -4655, z = 54 }, { map = 0, x = 2070, y = 290, z = 98 } } } } }
  wb = {
    name = "Dunbel",
    log = function(t) said[#said + 1] = t end,
    transports = function() return w.transports end,
    board = function(guid)
      w.boards = w.boards + 1
      if w.refuse then return false, "too far" end
      w.boarded = guid
      return true
    end,
    alight = function() w.alights = w.alights + 1 w.boarded = nil w.off = true return true end,
    riding = function() return w.boarded end,
    stop = function() w.stops = w.stops + 1 end,
  }
  memory = {}
  inc = {}
end
local function obs_at(tick, map, x, y, z)
  return { tick = tick, map = map, x = x, y = y, z = z, moving = false, in_combat = false }
end
local walked = 0
local function walk(obs, place, within)
  walked = walked + 1
  return "going"
end
local function has(text)
  for _, t in ipairs(said) do if t:find(text, 1, true) then return true end end
  return false
end

-- Off by default.
world()
local ride = include("ride")
expect(ride.allowed() == false, "off unless allowed", ride.allowed())
ride.allow = { Dunbel = true }
ride.side = "horde"
expect(ride.allowed() == true, "on for a character named in allow")

local route = ride.route(obs_at(1, 0, 0, 0, 0), 1)
expect(route and route.from.map == 0 and route.to.map == 1, "a route from map 0 to map 1", route and route.name)
local back = ride.route(obs_at(1, 1, 0, 0, 0), 0)
expect(back and back.from.map == 1 and back.to.map == 0, "the same route the other way")

-- Far from the dock: walk there.
expect(ride.step(obs_at(1, 0, 1800, 300, 60), route, walk) == "going" and walked == 1, "walks to the dock when far from it")

-- At the dock, nothing docked for us: wait, board nothing.
expect(ride.step(obs_at(2, 0, 2064, 289, 97), route, walk) == "waiting" and w.boards == 0,
  "waits at the dock; the other docked zeppelin is not ours", w.boards)
expect(has("waiting at"), "says it waits")

-- Ours docks: board it.
w.transports[2].waiting = true
ride.step(obs_at(30, 0, 2064, 289, 97), route, walk)
expect(w.boarded == "z-orgrimmar", "boards the docked zeppelin that stops by the far dock", w.boarded)

-- Aboard and under way: still, no walking.
w.transports[2].waiting = false
local before = walked
expect(ride.step(obs_at(40, 0, 2200, 0, 150), route, walk) == "riding" and walked == before, "rides without walking")
expect(has("aboard the"), "says it is aboard")

-- Across the map change, docked at the far tower: step off.
w.transports[2].map, w.transports[2].x, w.transports[2].y, w.transports[2].waiting = 1, 1320, -4655, true
ride.step(obs_at(500, 1, 1322, -4652, 54), route, walk)
expect(w.alights == 1 and w.boarded == nil, "steps off at the far dock", w.alights)
expect(ride.step(obs_at(501, 1, 1331, -4649, 54), route, walk) == "there" and memory.ride == nil, "arrives, and forgets the ride")
expect(has("off the"), "says where it got off")

-- Refused four times: gives up for half an hour rather than loop.
world(true)
ride = include("ride")
ride.allow = { Dunbel = true }
ride.side = "horde"
route = ride.route(obs_at(1, 0, 0, 0, 0), 1)
w.transports[2].waiting = true
local state
for t = 1, 200 do state = ride.step(obs_at(t, 0, 2064, 289, 97), route, walk) end
expect(state == "failed" and w.boards == 4, "four refusals, then it stops trying", w.boards)
expect(ride.step(obs_at(1000, 0, 2064, 289, 97), route, walk) == "failed" and w.boards == 4, "and stays off for a while", w.boards)

-- Routes by place: one staying on a map (an island boat), and two from one
-- dock to docks on one map, chosen by the far dock nearest the place.
local saved = ride.ROUTES
ride.ROUTES = {
  { name = "island boat", proven = true, side = "both", a = { map = 1, x = 0, y = 0, z = 0, at = "the island" }, b = { map = 1, x = 0, y = 2000, z = 0, at = "the shore" } },
  { name = "north boat", proven = true, side = "both", a = { map = 0, x = 5000, y = 0, z = 0, at = "the port" }, b = { map = 1, x = 0, y = 2100, z = 0, at = "the north dock" } },
  { name = "south boat", proven = true, side = "both", a = { map = 0, x = 5010, y = 0, z = 0, at = "the port" }, b = { map = 1, x = 0, y = -4000, z = 0, at = "the south dock" } },
}
local isle = ride.route(obs_at(1, 1, 10, 10, 0), { map = 1, x = 0, y = 2500 })
expect(isle and isle.name == "island boat" and isle.to.at == "the shore", "an island boat on one map, to a place across the water", isle and isle.name)
expect(ride.route(obs_at(1, 1, 0, 1900, 0), { map = 1, x = 0, y = 2500 }) == nil, "no boat when the place is nearer on foot")
expect(ride.route(obs_at(1, 1, 10, 10, 0), 1) == nil, "a map number never takes a boat within the map")
local s = ride.route(obs_at(1, 0, 5000, 0, 0), { map = 1, x = 0, y = -3800 })
expect(s and s.name == "south boat", "two docks on one map: the one nearest the place", s and s.name)
local n = ride.route(obs_at(1, 0, 5000, 0, 0), 1)
expect(n and n.name == "north boat", "to a map number: the nearest dock here", n and n.name)
ride.ROUTES[1].proven = nil
expect(ride.route(obs_at(1, 1, 10, 10, 0), { map = 1, x = 0, y = 2500 }) == nil, "an unproven route: not of our own accord")
expect(ride.route(obs_at(1, 1, 10, 10, 0), { map = 1, x = 0, y = 2500 }, true), "an unproven route: by order")
ride.ROUTES = saved
-- The real list: only the zeppelin is taken unprompted; the Menethil boat by order only.
world()
ride = include("ride")
ride.allow, ride.side = true, "horde"
local m = ride.route(obs_at(1, 0, -3800, -600, 5), 1)
expect(m and m.name == "Undercity-Orgrimmar zeppelin", "Horde at Menethil: not the Alliance boat", m and m.name)
local mh = ride.route(obs_at(1, 0, -3800, -600, 5), { map = 1, x = -3900, y = -4500 }, true)
expect(not mh or mh.name ~= "Menethil-Theramore boat", "Horde, even by order: never the Menethil boat")
local th = ride.route(obs_at(1, 1, -4000, -4700, 5), 0, true)
expect(not th or th.name ~= "Menethil-Theramore boat", "Horde at Theramore, by order: never the Menethil boat")
ride.side = "alliance"
for _, o in ipairs({ obs_at(1, 0, 2064, 289, 97), obs_at(1, 1, 1331, -4649, 54) }) do
  for _, trial in ipairs({ false, true }) do
    local z = ride.route(o, o.map == 0 and 1 or 0, trial)
    expect(not z or z.name ~= "Undercity-Orgrimmar zeppelin", "Alliance on a zeppelin tower" .. (trial and ", by order" or "") .. ": never the zeppelin", z and z.name)
  end
end
local back = ride.route(obs_at(1, 1, -4000, -4700, 5), 0)
expect(back and back.name == "Menethil-Theramore boat", "Alliance at Theramore: the boat (that way proven)", back and back.name)
local there = ride.route(obs_at(1, 0, -3800, -600, 5), 1)
expect(there and there.name == "Menethil-Theramore boat", "Alliance at Menethil: the boat")
-- The Azuremyst boat: by order until its watched ride, both ways.
do
  local was = ride.side
  ride.side = "alliance"
  local blood, shore = obs_at(1, 530, -1900, -11900, 10), obs_at(1, 1, 6407, 516, 8)
  expect(ride.route(blood, 1) == nil, "Azuremyst: not of our own accord yet")
  local out, back = ride.route(blood, 1, true), ride.route(shore, 530, true)
  expect(out and out.to.at == "the Auberdine pier" and back and back.to.at == "the Azuremyst pier", "by order, both ways", out and out.to.at)
  -- Walks at both ends out of proportion: not of our own accord.
  local thel = { map = 0, x = -5378, y = -2974 }
  expect(ride.route(thel, { map = 1, x = 6407, y = 516 }) == nil, "Loch Modan by Theramore to Auberdine, 14,500 yd of walking: no ride")
  expect(ride.route(thel, { map = 1, x = 6407, y = 516 }, true) ~= nil, "by order: as asked")
  expect(ride.route(thel, { map = 1, x = -3616, y = -4471 }) ~= nil, "Loch Modan to Theramore: a ride")
  ride.side = "horde"
  expect(ride.route(blood, 1, true) == nil, "not for the Horde, even by order")
  expect(ride.route({ map = 0, x = -912, y = -3525 }, { map = 1, x = -5478, y = -2460 }) ~= nil, "Hammerfall to Freewind Post, 12,000 yd: a ride still")
  expect(ride.route({ map = 1, x = 1331, y = -4649 }, { map = 0, x = -12434, y = 212 }) == nil, "Orgrimmar by Undercity to Grom'gol: none")
  ride.side = was
end
-- A route proven one way only ("b": leaving its b end).
ride.ROUTES[2].proven = "b"
expect(ride.route(obs_at(1, 0, -3800, -600, 5), 1) == nil, "proven from b only: not from a unprompted")
expect(ride.route(obs_at(1, 0, -3800, -600, 5), 1, true), "proven from b only: from a by order")
expect(ride.route(obs_at(1, 1, -4000, -4700, 5), 0), "proven from b only: from b unprompted")
ride.ROUTES[2].proven = true
-- A neutral boat: both sides; a route with no side: nobody.
ride.ROUTES = { { name = "neutral boat", proven = true, side = "both", a = { map = 1, x = 0, y = 0, z = 0, at = "Ratchet" }, b = { map = 0, x = 0, y = 0, z = 0, at = "Booty Bay" } },
  { name = "sideless boat", proven = true, a = { map = 1, x = 10, y = 0, z = 0, at = "x" }, b = { map = 0, x = 10, y = 0, z = 0, at = "y" } } }
for _, sd in ipairs({ "horde", "alliance" }) do
  ride.side = sd
  local nb = ride.route(obs_at(1, 1, 10, 0, 0), 0, true)
  expect(nb and nb.name == "neutral boat", sd .. ": the neutral boat, never one with no side", nb and nb.name)
end
ride.side = nil
expect(ride.route(obs_at(1, 0, 2000, 300, 90), 1) and ride.route(obs_at(1, 0, 2000, 300, 90), 1).name == "neutral boat", "no side set: only a neutral route")
-- A tower beyond one route: by a stone within reach of both (Dunhil at Camp
-- Taurajo: "destination is too far for one route" to Frezza's tower).
world()
ride = include("ride")
ride.allow, ride.side = true, "horde"
ride.stones = { { name = "The Crossroads", map = 1, x = -440, y = -2640, z = 96 },
                { name = "Camp Taurajo", map = 1, x = -2376, y = -1996, z = 97 },
                { name = "Brill", map = 0, x = 2267, y = 245, z = 34 } }
local to_place
local function walk_to(obs, place) to_place = place return "going" end
local far = obs_at(1, 1, -2354, -1579, 66)
local zr = ride.route(far, 0, true)
expect(zr and zr.from.at == "Frezza's tower in Orgrimmar", "from the Barrens: the zeppelin from Orgrimmar", zr and zr.from.at)
memory.ride = nil
ride.step(far, zr, walk_to)
expect(to_place and to_place.name == "The Crossroads", "Taurajo to the tower: by the Crossroads", to_place and to_place.name)
expect(has("by The Crossroads"), "and says so")
to_place = nil
ride.step(obs_at(2, 1, -440, -2640, 96), zr, walk_to)
expect(to_place and to_place.x == zr.from.x, "from the Crossroads: straight to the tower", to_place and to_place.name)
to_place = nil
ride.stones = {}
ride.step(far, zr, walk_to)
expect(to_place and to_place.x == zr.from.x, "no stones: straight on as before")
if bad > 0 then error(bad .. " wrong") end
