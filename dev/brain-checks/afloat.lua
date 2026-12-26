-- Afloat and bound for dry ground, the way from here ending a floor below it:
-- first to a spot of the water whence the way is whole (dungeon/afloat.lua;
-- dg3h, Blackfathom Deeps, 2026-12-26 03:14, under Kelris's hall).
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local A = assert(loadfile(BRAINS .. "/dungeon/afloat.lua"))()
local HALL = { x = -818.8, y = -155.6, z = -25.8 }
local said, swum, good, SWIM, WHY
local function short() return { points = { { -810.7, -152.3, -37.8 } }, length = 48, partial = true } end
local function world(whole_when)
  said, swum, SWIM, WHY, memory = {}, nil, true, nil, {}
  good = whole_when
  local at
  wb = {
    water = function(x, y, z) if z < -30 and y < -100 and y > -160 and x > -820 and x < -800 then return 6, -31.8, -38 end end,
    swimming = function() return SWIM end, stop = function() end,
    swim_to = function(x, y, z) swum = { x = x, y = y, z = z } return true end,
    path = function() if WHY then return nil, WHY end return good(at.x, at.y) and { points = { { -818.8, -155.6, -24.5 } }, length = 119, partial = false } or short() end,
    path_from = function(x, y) return good(x, y) and { points = { { -818.8, -155.6, -24.5 } }, length = 119, partial = false } or short() end,
  }
  return function(o) at = o return A.step(o, HALL, function(_, s) said[#said + 1] = s end) end
end
local function obs(tick, x, y) return { tick = tick, map = 48, x = x, y = y, z = -33, in_combat = false, dead = false, ghost = false, moving = false } end
local function north(_, y) return y > -140 end

-- 1. Under the hall: to the nearest spot with a whole way, then on foot.
local step = world(north)
local held = true
for t = 1, 20 do if not swum then held = step(obs(100 + t * 4, -812, -155.6)) and held end end
expect(held and swum and swum.y > -140 and swum.y < -130, "under the hall: swum to a spot whence the way is whole", swum and swum.y)
expect(#said == 1 and string.find(said[1], "from there it is whole", 1, true), "said once", table.concat(said, " | "))
expect(step(obs(200, swum.x, swum.y)) == false, "there: the walk is the ordinary one")
-- 2. A whole way from where we float: nothing of this.
step = world(function() return true end)
expect(step(obs(100, -812, -120)) == false and not swum, "a whole way from here: not held")
-- 3. On dry ground, in a fight, or a way that ends beside the goal: not ours.
step = world(north)
SWIM = false
expect(step(obs(100, -812, -155.6)) == false and not swum, "not swimming: not held")
SWIM = true
local o = obs(100, -812, -155.6) o.in_combat = true
expect(step(o) == false and not swum, "in a fight: not held")
-- 4. No spot is better: said once, then as before, and looked at again later.
step = world(function() return false end)
local ended
for t = 1, 60 do if step(obs(100 + t * 4, -812, -155.6)) == false then ended = ended or t end end
expect(ended and ended < 45 and #said == 1 and string.find(said[1], "as before", 1, true), "no better spot: said once, as before", table.concat(said, " | "))
-- 5. Spots that prove no better once there: five, then as before.
step = world(north)
local real = wb.path
wb.path = function() return short() end
local n = 0
for t = 1, 400 do swum = nil step(obs(100 + t, -812, -155.6)) if swum then n = n + 1 end end
expect(n == 5 and string.find(said[#said], "5 spots swum to", 1, true), "five spots at most", n .. " " .. tostring(said[#said]))
-- 6. Still planning: held, not for ever.
step = world(north)
WHY = "planning"
expect(step(obs(100, -812, -155.6)) == true and step(obs(104, -812, -155.6)) == true and step(obs(400, -812, -155.6)) == false, "planning: waited for, not for ever")
-- 7. A kept value of another shape begins anew.
step = world(north)
memory.afloat = { key = 7, off = "x" }
expect(pcall(step, obs(100, -812, -155.6)), "another shape: no error")

if bad > 0 then error("failed: " .. bad) end
