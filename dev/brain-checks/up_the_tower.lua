-- A ride is waited for on the platform, not at the foot of the tower under it (world/ride.lua).
local inc = {}
function include(n)
  if n == "journey" then return { tick = function() end } end
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad, logs, boarded, asked = 0, {}, 0, 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local ship
wb = setmetatable({ name = "Ann", log = function(s) logs[#logs + 1] = s end, transports = function() return { ship } end, riding = function() end,
  board = function() boarded = boarded + 1 return true end }, { __index = function() return function() end end })
local ride, clock, answer = include("ride"), 100, "going"
local ROUTE = { name = "Undercity-Orgrimmar zeppelin", from = { map = 0, x = 2064, y = 289, z = 97, at = "Zapetta's tower" }, to = { map = 1, x = 1331, y = -4649, z = 54, at = "b" } }
ship = { guid = "z", entry = 164871, map = 0, x = 2062, y = 293, z = 115, waiting = true, stops = { { map = 0, x = 2062, y = 293 }, { map = 1, x = 1318, y = -4658 } } }
local function step(x, y, z) clock = clock + 1 return ride.step({ tick = clock, time = clock / 4, map = 0, x = x, y = y, z = z }, ROUTE, function() asked = asked + 1 return answer end) end
memory = {}
expect(step(2053, 285, 57) == "going" and boarded == 0 and asked == 1, "at the foot: up the stairs, though the ship lies there", boarded)
expect(step(2061, 276, 96) == "going", "on the platform's edge, 13 yd off: on")
expect(step(2064, 288, 97) == "waiting" and boarded == 1 and asked == 2, "by the master: boards", asked)
memory, boarded, asked, answer, logs = {}, 0, 0, "stuck", {}
for _ = 1, 10 do step(2063, 288, 57) end
expect(boarded == 1 and asked == 1, "no way up: from the foot, asked once", asked)
expect(#logs == 3, "said once, not every tick", table.concat(logs, "|"))
memory, answer = {}, "going"
ROUTE.from.z = nil
expect(step(2063, 288, 57) == "waiting", "a dock without a height: by the ground plan")
if bad > 0 then error(bad .. " wrong") end
