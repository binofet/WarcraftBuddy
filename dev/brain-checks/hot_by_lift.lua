-- Ground over our level beyond a lift that makes the way much shorter: walked
-- as far as the lift (travel.lua's judge), where lifts.lua weighs the two.
-- Dunmir (29) was refused Freewind Post for a camp of 35 on the long way round
-- on foot (25 Dec). Points and landings as on the map.
local inc = {}
function include(n)
  if inc[n] == nil then
    local f = loadfile(BRAINS .. "/world/" .. n .. ".lua") or assert(loadfile(BRAINS .. "/" .. n .. ".lua"))
    inc[n] = f()
  end
  return inc[n]
end
memory = {}
local said, goes = {}, 0
local carries, early = true, false
wb = setmetatable({
  log = function(t) said[#said + 1] = t end, name = "Dunmir", kept = function() return {} end, creature_name = function() return "?" end,
  path = function(x, y, z)
    if x > -4700 then return { length = 300, points = { { x, y, z } } } end       -- to the landing itself
    return { length = 5000, points = { { -2380, -1900, 95 }, { -4117, -1984, 92 }, { -4708, -2271, 92 }, { -4821, -2219, 84 }, { -5002, -1888, 5 },
             { -5205, -1941, -61 }, { -5900, -2300, 30 }, { -5607, -2486, 30 }, { x, y, z } } }
  end,
  path_from = function(_, _, _, x, y, z) return { length = 1900, points = { { x, y, z } } } end,
  ground_levels = function(_, x, y)
    if early and x < -3000 and x > -3300 then return 38, 38 end
    if x > -4900 and x < -4720 and y < -2180 then return 33, 35 end
    return 25, 26
  end,
  quest = function() return carries and { players = 1 } or {} end,
  transports = function() return {} end, board = function() return true end, alight = function() return true end, riding = function() end,
  move_to = function() goes = goes + 1 return true end,
  cooldown = function() return 999 end,
}, { __index = function() return function() end end })
local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local function count(t) local n = 0 for _, l in ipairs(said) do if string.find(l, t, 1, true) then n = n + 1 end end return n end
local TOWN = { map = 1, x = -5455, y = -2443, z = 90 }
local function run(x, y, z, kept)
  inc, memory, said, goes = {}, { travel = kept }, {}, 0
  local travel, how = include("travel"), nil
  for t = 1000, 1030 do
    how = travel.to({ map = 1, x = x, y = y, z = z, tick = t, guid = "0000000000000a11", moving = true, level = 29, race = 8, units = {}, objects = {}, items = {} }, TOWN, 5)
  end
  return how
end
local how = run(-2380, -1900, 95)
expect(how == "going" and goes > 0 and count("not taken") == 0 and count("round it") == 0, "from the Barrens: on, as far as the Great Lift", tostring(how) .. " " .. table.concat(said, " | "))
early = true
run(-2380, -1900, 95)
expect(count("not taken") == 1, "hot ground before the lift: refused as ever", table.concat(said, " | "))
early, carries = false, false
run(-2380, -1900, 95)
expect(count("not taken") == 1, "a client that shows no lifts: refused as ever", table.concat(said, " | "))
carries = true
run(-2380, -1900, 95, { lifts = { rest = { [5] = 9000, [6] = 9000, [7] = 9000, [8] = 9000 } } })
expect(count("not taken") == 1, "the lift given up a while ago: refused as ever", table.concat(said, " | "))
run(-4600, -2100, 90)
expect(count("lift: down by the Great Lift") == 1 and count("not taken") == 0, "near it: down by it", table.concat(said, " | "))
run(-4600, -2100, 90, { lifts = { look = { at = 1000, x = TOWN.x, y = TOWN.y, z = TOWN.z, ends = {}, done = true } } })
expect(count("not taken") == 1, "near it, and the lift weighed and not chosen: the camp stays forbidden", table.concat(said, " | "))
expect(pcall(run, -2380, -1900, 95, { lifts = { rest = "x" } }), "a memory of another shape: no error")
if bad > 0 then error(bad .. " wrong") end
