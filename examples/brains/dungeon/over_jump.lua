-- A stop with a jump (instances.lua, jump = the landing): whether we would
-- live through the fall, and the same jump once more for whoever came back
-- to life on this side of it.
local M = {}

-- The server's fall (Player::HandleFall): from 13.48 yards on, 1.8% of full
-- health a yard, less 24.26%. It counts from the highest point: a jump rises
-- 7.955547^2 / (2 * 19.291105) yards (Mover::jump).
local RISE = 7.955547 ^ 2 / (2 * 19.291105)
function M.fall(from, to)
  if type(from.z) ~= "number" or type(to.z) ~= "number" then return 0 end
  local drop = from.z + RISE - to.z
  return drop >= 13.48 and math.max(0, 0.018 * drop - 0.2426) or 0
end

-- We would be alive after it.
function M.safe(obs, to)
  return (obs.health or 0) > M.fall(obs, to) * (obs.max_health or 1)
end

-- "way": known whole; "none": short of it, or none; nil: not answered yet.
local function way(p)
  local path, no = wb.path(p.x, p.y, p.z)
  if type(path) == "table" then return path.partial and "none" or "way" end
  if no and string.find(tostring(no), "planning", 1, true) then return nil end
  return "none"
end

-- The jump (its number among the stops, below `before`) that `goal` lies
-- behind for us: no whole way on foot to the goal, one to the take-off.
-- Nil: none such. Second value true: the planner has not answered yet.
function M.behind(here, goal, before)
  for i = math.min(before or #here.stops, #here.stops), 1, -1 do
    local s = here.stops[i]
    if type(s.jump) == "table" and type(goal.z) == "number" then
      local on = way(goal)
      if on == nil then return nil, true end
      if on == "way" then return nil end
      local off = way(s)
      if off == nil then return nil, true end
      if off == "way" then return i end
    end
  end
  return nil
end

-- The jump itself. The dry ground we came from is above us then and no way
-- back, and there is none in the air: noted again only once we have come to
-- rest. (The Slave Pens, 2026-12-26 06:40:31: all ten over the bridge and in
-- the pool below, then two minutes of "out of the water ... to the ground at
-- -196 -402 20", a place of their own fall, twelve yards above the water.)
function M.leap(obs, to)
  local ok, why = wb.jump(to.x, to.y, to.z)
  if ok then memory.leaping, memory.ground = { x = obs.x, y = obs.y, z = obs.z }, nil end
  return ok, why
end

-- Whether we are still in the air from it: until two looks find us at one place.
function M.falling(obs)
  local l = memory.leaping
  if type(l) ~= "table" then return false end
  if l.x == obs.x and l.y == obs.y and l.z == obs.z then memory.leaping = nil return false end
  memory.leaping = { x = obs.x, y = obs.y, z = obs.z }
  return true
end

return M
