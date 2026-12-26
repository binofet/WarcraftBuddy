-- From Tirisfal to Hillsbrad by Silverpine when the short way is over us (travel.lua): the planner's next way leads
-- through the Western Plaguelands, and Kerzin (55) and Varbel (50) died there (26 Dec). Points as on the map.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = (loadfile(BRAINS .. "/world/" .. n .. ".lua") or assert(loadfile(BRAINS .. "/" .. n .. ".lua")))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local MILL, SEPULCHER = { map = 0, x = -27, y = -890, z = 56 }, { x = 507, y = 1622 }
local said, went, slot, hills, silent, me
local function flat(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end
-- One answer at a time, a tick late, as the client plans.
local function plan(key, points)
  if slot ~= key then slot = key return nil, "planning" end
  return { length = 4000, points = points }
end
wb = setmetatable({ log = function(t) said[#said + 1] = t end, name = "Kerzin", kept = function() return {} end, creature_name = function() return "?" end, quest = function() return {} end,
  path = function(x, y, z)
    local key = "path" .. x .. y
    if x == SEPULCHER.x then return plan(key, { { 1601, 652, 60 }, { 972, 1241, 60 }, { x, y, z } }) end
    if me.x < 1000 then return plan(key, { { 120, 1152, 60 }, { -549, 612, 60 }, { x, y, z } }) end
    if #(wb.told or {}) > 0 then return plan(key, { { 1700, -700, 60 }, { 1386, -1237, 60 }, { 467, -1300, 60 }, { x, y, z } }) end      -- round the guards: east
    return plan(key, { { 998, 725, 60 }, { 196, -145, 60 }, { x, y, z } })
  end,
  path_from = function(fx, fy, _, x, y, z) if silent then return nil, "planning" end return plan("from" .. fx .. x, { { 120, 1152, 60 }, { -549, 612, 60 }, { x, y, z } }) end,
  ground_levels = function(_, x, y)
    if math.abs(x - 196) < 100 and math.abs(y + 145) < 100 then return 33, 61 end
    if y < -900 and x > 1000 then return 51, 55 end
    if x < 0 and y > 500 then return hills, hills end
    return 10, 13
  end,
  avoid = function(l) wb.told = l end, move_to = function(x, y) went = { x = x, y = y } return true end, cooldown = function() return 999 end }, { __index = function() return function() end end })
local function run(x, y, level, goal, race, kept)
  inc, memory, said, went, slot, wb.told, me = {}, { travel = kept or {} }, {}, nil, nil, {}, { x = x, y = y }
  local travel, how, east = include("travel"), nil, false
  for t = 1000, 7000 do
    how = travel.to({ map = 0, x = me.x, y = me.y, z = 60, tick = t, guid = "0000000000000a11", moving = went ~= nil, level = level, race = race or 5, units = {}, objects = {}, items = {}, money = 0 }, goal or MILL, 5)
    if how ~= "going" then break end
    if went then local d = flat(me, went) local s = math.min(2, d) if d > 0 then me.x, me.y = me.x + (went.x - me.x) / d * s, me.y + (went.y - me.y) / d * s end end
    if flat(me, SEPULCHER) < 101 then me.sepulcher = true end
  end
  return how
end
local function log() return table.concat(said, " | ") end
local function has(t) return log():find(t, 1, true) ~= nil end
hills = 20
local how = run(1676, 1678, 55)
expect(has("by the Sepulcher: taken") and me.sepulcher and not has("round it"), "level 55 from Tirisfal to Tarren Mill: by Silverpine", log())
expect(has("on to the south") and how == "there", "and from the Sepulcher on to the end", tostring(how) .. " " .. log())
how = run(1676, 1678, 25)
expect(me.sepulcher and how == "there", "level 25, refused altogether before: the same way", log())
run(1676, 1678, 60)
expect(not has("Sepulcher") and not me.sepulcher, "level 60, to whom the short way is fair: straight on", log())
hills = 40
run(1676, 1678, 25)
expect(has("ground of level 40") and has("not taken") and not me.sepulcher, "that way over us too: refused where we stand, not at its end", log())
hills = 20
run(1676, 1678, 55, { map = 0, x = 1386, y = -1237, z = 60 })
expect(not has("Sepulcher"), "a goal in the Plaguelands: nothing to do with it", log())
run(700, 1000, 55)
expect(not has("Sepulcher"), "from Silverpine itself: straight on", log())
silent = true
run(1676, 1678, 55)
expect(has("none told") and has("round it"), "never an answer: as before after ten seconds", log())
silent = nil
expect(pcall(run, 1676, 1678, 55, nil, nil, { west = "x", west_ask = "y" }) and pcall(run, 1676, 1678, 55, nil, nil, { west = {}, west_ask = { gx = "a" } }), "a memory of another shape: no error")
if bad > 0 then error(bad .. " wrong") end
