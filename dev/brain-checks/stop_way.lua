-- A stop of the shop round beyond ground far above us is left out
-- (dungeon/stop_way.lua; the Alliance 29s in Dustwallow Marsh, 2026-12-26 19:50).
local inc, bad = {}, 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local said, asked, level, late, partial = {}, 0, 37, 0, false
wb = { log = function() end,
  path = function(x, y, z) asked = asked + 1 if asked <= late then return nil, "planning" end return { partial = partial, length = 2000, points = { { 0, 0, 0 }, { x / 2, y / 2, z }, { x, y, z } } } end,
  ground_levels = function() return 20, level end }
local M = include("stop_way")
local function run(shop, ticks, tick0)
  said, asked, memory = {}, 0, { shop = shop }
  for t = 1, ticks or 1 do local on = M.step({ tick = (tick0 or 100) + t, x = 0, y = 0, z = 0, map = 1, level = 29, race = 1 }, function(_, s) said[#said + 1] = s end) if on ~= nil then memory.shop = on end end
  return memory.shop
end
expect(run({ x = 1500, y = 0, z = 0 }) == false and #said == 1 and string.find(said[1], "level 37, far above our 29", 1, true), "the last stop, level 37 between: left out, the round over", table.concat(said))
local got = run({ x = 1500, y = 0, z = 0, after = { x = 50, y = 0, z = 0 } }, 20)
expect(type(got) == "table" and got.x == 50 and #said == 1, "with another after it: on to that one", got)
late = 10
got = run({ x = 1500, y = 0, z = 0 }, 5)
expect(type(got) == "table", "no answer yet: we walk on meanwhile", got)
expect(run({ x = 1500, y = 0, z = 0 }, 20) == false, "the answer comes later: left out then", memory.shop)
late = 0
partial = true
expect(run({ x = 1500, y = 0, z = 0 }) == false, "only part of the way known, and that deadly: left out")
-- No way there at all: from Auberdine to Felwood (29 Dec 2026).
level = 20
local real = wb.path
local ends = 400
wb.path = function(x, y, z) asked = asked + 1 return { partial = true, length = 900, points = { { 0, 0, 0 }, { ends, y, z } } } end
expect(run({ x = 1500, y = 0, z = 0 }) == false and #said == 1 and string.find(said[1], "ends 1100 yards short", 1, true), "no way there: left out", table.concat(said))
got = run({ x = 1500, y = 0, z = 0, after = { x = 50, y = 0, z = 0 } }, 20)
expect(type(got) == "table" and got.x == 50, "and on to the next", got)
ends = 1300
expect(type(run({ x = 1500, y = 0, z = 0 }, 20)) == "table" and #said == 0, "it ends in the stop's own town, by a lift: walked", table.concat(said))
wb.path = function() asked = asked + 1 return nil, "no path" end
expect(type(run({ x = 1500, y = 0, z = 0 }, 20)) == "table", "no answer from the planner: walked as before")
wb.path = real
partial, level = false, 36
got = run({ x = 1500, y = 0, z = 0 }, 30)
expect(type(got) == "table" and asked == 1 and #said == 0, "seven levels above: walked, and asked once", asked)
level = 60
got = run({ x = 500, y = 0, z = 0 }, 30)
expect(type(got) == "table" and asked == 0, "near by, as in a town: not asked", asked)
expect(pcall(run, { x = 1500, y = 0, way = "x" }) and pcall(run, { x = "a" }) and pcall(run, false) and pcall(run, nil), "memory of another shape: no error")
if bad > 0 then error("failed: " .. bad) end
