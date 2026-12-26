-- Inside one dungeon with the next one another: out by this one's own exit
-- first. (The Horde 61s, 2026-12-25 18:01:15: "instance bf" sent just inside
-- the Ramparts' door; "no way on foot to The Blood Furnace from here (map
-- 543, its door on map 530)", and they stood ten yards from the way out,
-- asking to be placed at a door 120 yards from it.)
local M = {}

-- The dungeon we stand in that is not `here`: of several on one map (the
-- Monastery's wings) the one whose exit is nearest. nil: in none, or in ours.
function M.inside(obs, instances, here)
  if type(here) ~= "table" or obs.map == here.map or type(here.outside) ~= "table" or obs.map == here.outside.map then return nil end
  local best, gap
  for _, inst in pairs(instances or {}) do
    local e = type(inst) == "table" and inst.map == obs.map and inst.exit
    if type(e) == "table" and type(e.x) == "number" and type(inst.outside) == "table" then
      local d = (e.x - obs.x) ^ 2 + (e.y - obs.y) ^ 2
      if not gap or d < gap then best, gap = inst, d end
    end
  end
  return best
end

-- True while we walk out of it.
function M.out(obs, instances, here, through)
  local inst = M.inside(obs, instances, here)
  if not inst then return false end
  memory.waited = obs.tick
  through(obs, inst.exit, inst.stops and inst.stops[1], "out: the next dungeon is another")
  return true
end

return M
