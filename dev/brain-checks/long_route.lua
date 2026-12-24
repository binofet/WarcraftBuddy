-- A far goal walked a leg at a time (Thrall, 24 Dec: the client plans a goal
-- past 14 tiles, or past its node pool, as a partial route to the closest
-- point reached). travel.to takes a partial leg as progress and asks again
-- where it ends; it gives up only when the asks from there come no nearer.
local inc = {}
function include(n)
  if inc[n] == nil then
    local f = loadfile(BRAINS .. "/world/" .. n .. ".lua") or assert(loadfile(BRAINS .. "/" .. n .. ".lua"))
    inc[n] = f()
  end
  return inc[n]
end
memory = {}
local said = {}
local asks, leg_end = 0, 1500
wb = setmetatable({ log = function(t) said[#said + 1] = t end,
  move_to = function() asks = asks + 1 return true end },
  { __index = function() return function() end end })
local travel = include("travel")
local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

-- Walks 2 yd a tick toward the goal while a route is held, to the end of the
-- leg the last ask planned (the first ask: 1,500 yd; each later one: the goal).
local function journey(stop_at)
  memory, said, asks = {}, {}, 0
  local x, held_asks, how = 0, 0, nil
  local goal = { map = 0, x = 3000, y = 0, z = 0 }
  for t = 1, 6000 do
    local limit = asks <= 1 and leg_end or (stop_at or goal.x)
    local moving = asks > 0 and x < limit
    how = travel.to({ map = 0, x = x, y = 0, z = 0, guid = "0000000000001234", tick = t, level = 40, moving = moving, auras = {}, units = {} }, goal, 5)
    if how ~= "going" then return how, asks, t end
    if moving then x = math.min(limit, x + 2) end
  end
  return how, asks, 6000
end

local how, n = journey()
expect(how == "there", "a partial first leg, asked again at its end: there", how)
expect(n >= 2, "asked again from where the leg ended", n)
how, n = journey(1500)
expect(how == "stuck", "every ask from the leg's end no nearer: given up", how)

if bad > 0 then error(bad .. " wrong", 0) end
