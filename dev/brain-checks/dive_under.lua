-- A wall closes the surface of a lake, the water goes on under it: found and
-- swum (dungeon/dive.lua; Blackfathom Deeps before Lady Sarevess, 2026-12-25
-- 16:14:34, two minutes at the wall and the boss left out). The lake here:
-- surface 0, bed at -20, a wall at x = 0 from the surface down to `arch`.
local arch = -8
local function blocked(ax, az, bx, bz)
  if az < -21 or bz < -21 then return true end
  if (ax < 0) == (bx < 0) then return false end
  local t = (0 - ax) / (bx - ax)
  return az + (bz - az) * t > arch
end
local bad, said, swam, stopped = 0, {}, {}, 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
wb = {
  water = function(_, _, z) if z < 1 then return 20, 0 end end,
  sight = function(ax, _, az, bx, _, bz) return not blocked(ax, az + 2, bx, bz + 2) end,
  stop = function() stopped = stopped + 1 end,
}
local M = assert(loadfile(BRAINS .. "/dungeon/dive.lua"))()
local say = function(_, t) said[#said + 1] = t end
local function has(t) for _, s in ipairs(said) do if string.find(s, t, 1, true) then return true end end return false end
local o
local function start(goal, later, change)
  memory, said, swam = {}, {}, {}
  o = { x = -6, y = 0, z = -1, map = 48, tick = 1 }
  wb.swim_to = function(x, y, z)
    if blocked(o.x, o.z + 1, x, math.min(z + 1, 0)) then return false, "not swimming: a wall is in the way" end
    swam[#swam + 1] = { x = x, y = y, z = z } o.to = swam[#swam] return true
  end
  if change then change(o) end
  return M.start(o, goal, later, say)
end
-- Swims at 1.2 yards a tick; the most ticks it took.
local function swim(ticks)
  local low = 0
  for n = 1, ticks do
    o.tick = o.tick + 1
    local d = o.to and math.sqrt((o.to.x - o.x) ^ 2 + (o.to.y - o.y) ^ 2 + (o.to.z - o.z) ^ 2) or 0
    o.moving = d > 0.1
    if o.moving then
      local k = math.min(1, 1.2 / d)
      o.x, o.y, o.z = o.x + (o.to.x - o.x) * k, o.y + (o.to.y - o.y) * k, o.z + (o.to.z - o.z) * k
    end
    low = math.min(low, o.z)
    if not M.step(o, say) then return n, low end
  end
  return ticks, low
end
local far = { x = 10, y = 0, z = -0.5 }
expect(start(far), "a wall in the water: looked under")
local n, low = swim(200)
expect(o.x > 8 and low < -8 and has("dive: through"), "under it and up on the other side", table.concat(said, " | "))
expect(n < 80, "in under twenty seconds", n)
expect(memory.dive == nil, "and the tick is given back")
if M.behind then
  expect(M.behind(o, { x = -20, y = 0, z = 0 }) and not M.behind(o, { x = 20, y = 0, z = 0 }), "a place on the side we left is behind it, one ahead is not")
  M.landed()
  expect(not M.behind(o, { x = -20, y = 0, z = 0 }), "on the ground again: forgotten")
end

start({ x = -2, y = 0, z = -50 }, { far })
swim(200)
expect(o.x > 8, "the first cell in the rock: the one after it", table.concat(said, " | "))

arch = -30
start(far)
n = swim(400)
expect(not has("dive: under it") and has("no way under it") and memory.dive == nil and n < 60, "closed to the bed: given up", n .. table.concat(said, " | "))
o.tick = o.tick + 40
expect(M.start(o, far, nil, say) == false, "and not looked for again at once")
expect(M.start(o, { x = 17, y = 3, z = -0.5 }, nil, say) == false, "nor a place eight yards from it")
o.tick = o.tick + 240
expect(M.start(o, far, nil, say) == true, "a minute on: again")
arch = -8

expect(start(far, nil, function(x) x.in_combat = true end) == false, "not in a fight")
expect(start(far, nil, function(x) x.z = 5 end) == false, "not from the land above")
expect(start(far, nil, function(x) x.z = 0.2 end) and swim(200) and o.x > 8, "from the very surface, a hand over it: yes")
expect(start({ x = 200, y = 0, z = 0 }) == false, "not for a place 200 yards off")
start(far) swim(3) o.in_combat = true
expect(M.step(o, say) == false and memory.dive == nil, "a fight on the way: dropped")
start(far) swim(2)
wb.swim_to = function() return false, "not swimming: over" end
memory.dive.asked, o.to = nil, nil
for _ = 1, 40 do o.tick, o.moving = o.tick + 1, false M.step(o, say) end
expect(memory.dive == nil and has("dive: not to"), "refused four times: given up", table.concat(said, " | "))
wb.sight = function() return nil end
start(far)
expect(swim(10) < 10 and memory.dive == nil, "no geometry known: given up at once")
for _, v in ipairs({ 7, {}, { map = 48, since = 1, way = 3 }, { map = 48, since = 1, open = {}, seen = {} } }) do
  memory = { dive = v }
  expect(M.step({ x = 0, y = 0, z = 0, map = 48, tick = 5 }, say) == false and memory.dive == nil, "memory of another shape: dropped")
end
if bad > 0 then error("failed: " .. bad) end
