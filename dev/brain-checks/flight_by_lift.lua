-- A flight whose master is a long way off by a lift is not worth it (world/travel.lua, flight; world/lifts.lua, chosen).
-- Zagdan at the top of the Great Lift, bound for Orgrimmar: Marshal's Refuge is the nearest master it knows in a straight line.
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local inc, said, moved = {}, {}, nil
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local REFUGE = { id = 79, map = 1, x = -6114, y = -1143, z = -186, name = "Marshal's Refuge, Un'Goro Crater", horde = true }
local ORGRIMMAR = { id = 23, map = 1, x = 1677, y = -4315, z = 62, name = "Orgrimmar, Durotar", horde = true }
local PIER = { map = 1, x = 1362, y = -4636, z = 54 }
local function has(t) for _, l in ipairs(said) do if l:find(t, 1, true) then return true end end return false end
local function start(below)               -- below: yards on foot from the lift's foot to the Refuge
  inc, said, moved = {}, {}, nil
  memory = { travel = { air = { known = { [79] = REFUGE, [23] = ORGRIMMAR }, asked = {} } } }
  local function low(x, y, z) return z < 0 end
  local function way(fx, fy, fz, gx, gy, gz)
    local d = math.sqrt((fx - gx) ^ 2 + (fy - gy) ^ 2)
    if low(fx, fy, fz) == low(gx, gy, gz) then return { points = { { fx, fy, fz }, { gx, gy, gz } }, length = low(fx, fy, fz) and below or d, partial = false } end
    return { points = { { fx, fy, fz }, { gx, gy, fz } }, length = d, partial = true }
  end
  wb = setmetatable({ quest = function() return { level = 26, players = 0 } end, log = function(t) said[#said + 1] = t end, ground_levels = function() return 5, 5 end,
    taxi_nodes = function() return { REFUGE, ORGRIMMAR } end, taxi = function() end, taxi_board = function() end, taxi_ask = function() end,
    path = function(x, y, z) return way(-4657, -1834, 85.9, x, y, z) end, path_from = way,
    move_to = function(x, y, z) moved = { x = x, y = y, z = z } return true end }, { __index = function() return function() end end })
  local travel = include("travel")
  for t = 1000, 1010 do
    travel.to({ map = 1, x = -4657, y = -1834, z = 85.9, tick = t, level = 62, race = 2, money = 97217, health = 100, max_health = 100, power = {}, units = {}, objects = {}, items = {}, auras = {}, errands = {} }, PIER, 8)
  end
end
start(8800)
expect(has("yd to walk to Marshal's Refuge") and not memory.travel.lifts.ride, "8,800 yd to walk to the master: no flight, and the lift let go", table.concat(said, " | "))
expect(moved and moved.x > -4657 and moved.z > 0, "on towards Orgrimmar on foot", moved and moved.x .. " " .. moved.z)
start(1700)
expect(has("lift: down by the Great Lift") and not has("flight: none"), "1,700 yd to walk to him: down, and flown", table.concat(said, " | "))
if bad > 0 then error(bad .. " wrong") end
