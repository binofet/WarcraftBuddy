-- One who has come under the stair goes back along its own steps and up anew (dungeon/own_steps.lua): the steps, the places and
-- what the map says of each are Zul'Farrak's, 30 Dec 2026, 01:13:20 to 01:13:29.
local inc = {}
function include(n) if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end return inc[n] end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local LEAD = { x = 1884.0, y = 1260.0, z = 39.9 }
local STEPS = { { 1865.7, 1179.4, 8.9 }, { 1869.8, 1193.6, 8.9 }, { 1873.3, 1208.5, 8.9 }, { 1876.4, 1223.0, 9.1 }, { 1877.5, 1230.5, 9.3 }, { 1876.8, 1237.4, 8.9 }, { 1878.2, 1244.9, 8.9 }, { 1880.2, 1252.0, 9.0 }, { 1883.5, 1258.5, 9.1 } }
local M, said, moved, stepped
local function under(y, z) return z < 12 and y > 1231 end
local function way(y, z)
  if under(y, z) then return { length = 0.5, partial = true, points = { { 1884, y, z }, { 1884.0, 1260.0, 9.4 } } } end
  return { length = 42, partial = false, points = { { 1877, y, z }, { LEAD.x, LEAD.y, LEAD.z } } }
end
-- opt: lead (changes), combat, walls (no step taken), slow (the planner's ticks), ticks
local function run(opt)
  M, said, moved, stepped, memory = assert(loadfile(BRAINS .. "/dungeon/own_steps.lua"))(), {}, 0, 0, opt.memory or {}
  local at, tick, asks = { x = STEPS[1][1], y = STEPS[1][2], z = STEPS[1][3] }, 100, 0
  wb = { path = function() return way(at.y, at.z) end,
    path_from = function(x, y, z) asks = asks + 1 if opt.slow and asks % 3 ~= 0 then return nil, "planning" end return way(y, z) end,
    move_to = function(x, y, z) moved = moved + 1 if under(at.y, at.z) then at = { x = 1877.0, y = 1231.5, z = 9.5 } end return true end,
    step = function(x, y, z) stepped = stepped + 1 if not opt.walls then at = { x = x, y = y, z = z } end return true end }
  local busy = 0
  local function look()
    tick = tick + 1
    local lead = { name = "Huldan", in_view = true, dead = false, x = LEAD.x, y = LEAD.y, z = LEAD.z }
    for k, v in pairs(opt.lead or {}) do lead[k] = v end
    local b = M.back({ tick = tick, map = 209, x = at.x, y = at.y, z = at.z, moving = false, in_combat = opt.combat or false }, lead, function(t) said[#said + 1] = t end)
    if b then busy = busy + 1 end
    return b
  end
  for _, s in ipairs(STEPS) do
    at = { x = s[1], y = s[2], z = s[3] }
    for _ = 1, 4 do look() end
  end
  for _ = 1, opt.ticks or 200 do look() if at.y < 1231 then break end end
  return at, busy
end
local at = run({})
expect(math.abs(at.y - 1230.5) < 1.5 and moved >= 1 and stepped == 1, "back to the last step that had a way up, the last yards straight", at.x .. " " .. at.y .. " " .. moved .. " " .. stepped)
expect(string.find(said[1] or "", "no way to the leader, 31 yards above us: back 29 yards along our own steps, to 1878 1230", 1, true) or string.find(said[1] or "", "31 yards above us", 1, true), "and it is said", table.concat(said, " | "))
at = run({ slow = true })
expect(at.y < 1231, "the planner slow: the same, later", at.y)
local busy
at, busy = run({ walls = true, ticks = 400 })
expect(at.y > 1231 and stepped == 1 and string.find(said[#said], "no way back along our own steps either", 1, true) and busy < 40, "a wall between: given up, and the other rules have their turn", busy .. " " .. table.concat(said, " | "))
run({ lead = { z = 12 } })
expect(moved == 0 and stepped == 0 and #said == 0, "the leader on our floor: nothing", table.concat(said, " | "))
run({ combat = true })
expect(moved == 0 and stepped == 0, "in a fight: nothing", moved)
run({ lead = { in_view = false } })
expect(moved == 0, "the leader out of sight: nothing", moved)
at = run({ memory = { own_steps = "x", retrace = "y" } })
expect(at.y < 1231, "a memory of another shape: no fault", at.y)
if bad > 0 then error("failed: " .. bad) end
