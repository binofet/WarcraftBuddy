-- travel.to on a way that first leads away from the goal: walked to its end,
-- while walking to and fro is still given up (world/travel.lua).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local me, path, said, plan, travel, slow, late, asides
local function len(a, b) return math.sqrt((a[1] - b[1]) ^ 2 + (a[2] - b[2]) ^ 2) end
local function setup(planner)
  inc, memory, me, path, said, plan, slow, late, asides = {}, {}, { 0, 0 }, {}, {}, planner, nil, nil, 0
  wb = setmetatable({ name = "Dungor", log = function(l) said[#said + 1] = l end,
    path = function(x, y, z) return { points = { { x, y, z } } } end,
    ground_levels = function() return 5, 5 end,
    move_to = function(x, y)
      if len({ x, y }, me) < 13 and len({ x, y }, { 400, 0 }) > 30 then asides = asides + 1 path = { { x, y } } return true end
      if slow then late = late or slow return true, 2 end      -- the client's answer while it plans off the loop
      path = plan(x, y)
      return true, 1
    end,
    stop = function() path = {} end, cooldown = function() return 999 end },
    { __index = function() return function() end end })
  travel = include("travel")
end
local function left() local n, at = 0, me for _, p in ipairs(path) do n, at = n + len(at, p), p end return n end
local function step(far)              -- 7 yd a second, a quarter of it a tick
  while path[1] and far > 0 do
    local d = len(me, path[1])
    if d <= far then me, far = { path[1][1], path[1][2] }, far - d table.remove(path, 1)
    else me, far = { me[1] + (path[1][1] - me[1]) / d * far, me[2] + (path[1][2] - me[2]) / d * far }, 0 end
  end
end
local GOAL = { map = 1, x = 400, y = 0, z = 0 }
local function walk(ticks)
  for t = 1000, 1000 + ticks do
    local how = travel.to({ tick = t, map = 1, x = me[1], y = me[2], z = 0, level = 14, race = 2, guid = "0000000000000279", moving = #path > 0,
      move_remaining = left(), units = {}, objects = {}, items = {}, errands = {}, auras = {}, health = 100, max_health = 100, money = 0 }, GOAL, 5)
    if how ~= "going" then return how, t - 1000 end
    if late then late = late - 1 if late <= 0 then late, path = nil, plan(GOAL.x, GOAL.y) end end
    step(1.75)
  end
  return "going", ticks
end
local function has(t) for _, l in ipairs(said) do if string.find(l, t, 1, true) then return true end end return false end

-- South 900 yd, east 400, north 900: 2,200 yd to a goal 400 yd off. Planned
-- anew from wherever we stand, the way is what is left of it.
local ROUND = { { 0, -900 }, { 400, -900 }, { 400, 0 } }
local function round()
  local from = me[1] > 399 and 3 or me[2] < -899 and 2 or 1
  local p = {}
  for i = from, 3 do p[#p + 1] = { ROUND[i][1], ROUND[i][2] } end
  return p
end
setup(round)
local how, took = walk(3000)
expect(how == "there" and not has("no nearer"), "2,200 yd round to a goal 400 yd off: walked to its end", how .. " after " .. took .. ": " .. tostring(said[#said]))
expect(asides == 0, "with no step aside", asides)

-- The same with every route ready six ticks after it is asked for, and an old
-- path of three yards still being walked when we set out.
setup(round)
slow, path = 6, { { 3, 0 } }
how, took = walk(3000)
expect(how == "there" and not has("no nearer"), "the same, planned off the loop, an old path under our feet: walked to its end", how .. " after " .. took .. ": " .. tostring(said[#said]))

-- Two dead ends 200 yd apart, each planned to in turn: to and fro.
local turn = 0
setup(function()
  if len(me, { 0, -200 }) < 5 then turn = 1 elseif len(me, { 0, 0 }) < 5 then turn = 0 end
  return turn == 0 and { { 0, -200 } } or { { 0, 0 } }
end)
how, took = walk(3000)
expect(how == "stuck" and took < 900, "to and fro between two dead ends: given up inside four minutes", how .. " after " .. took)

-- The new way always a little longer than what was left: no progress by it.
setup(function() return { { me[1], me[2] - 60 }, { me[1], me[2] } } end)
how, took = walk(3000)
expect(how == "stuck" and took < 900, "each new plan as long as the last: given up", how .. " after " .. took)
if bad > 0 then error(bad .. " wrong") end
