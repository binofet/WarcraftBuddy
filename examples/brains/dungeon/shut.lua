-- Doors the instance keeps shut until a boss is dead, that the ground maps
-- know nothing of (instances.lua `shut`: { entry, by = the boss, x, y }): no
-- way is planned through one while it is shut. The ground about it is made
-- dear to the planner (wb.avoid), which then goes round where there is a way
-- round. (The Horde 61s, the Blood Furnace, 2026-12-25 19:04:30 to 19:05:02:
-- back in after deaths, the way from the entrance to the lever 778 yards
-- through both of Keli'dan's exit doors against 851 by the Maker; the five
-- walked through them into his channelers, the last boss first; a wipe.)
--
-- And in a fight: the notice of everyone about who is not in it. (The Horde
-- 36s, the Cathedral, 2026-12-26 16:02:38: the tank fetched a Wizard thirty
-- yards from Mograine and went back to his place across the corner, by 1134
-- 1411, twenty-four yards from him; level 40 to our 36, that is his notice to
-- the yard. He came, and the nave with him; all five dead.) The way back goes
-- round it, where there is a way round.
local field = include("field")
local M = {}

local MOST = 32    -- circles the planner takes (wb.avoid)
local ROUND = 12   -- yards about a door

function M.keep(obs, here, down, say, foes)
  local list = type(here) == "table" and here.map == obs.map and type(here.shut) == "table" and here.shut or nil
  local open = memory.shut_open
  if type(open) ~= "table" or not list then open = {} end
  memory.shut_open = open
  local rings, key = {}, ""
  if list then
    -- One seen open: its boss is dead, and with him all he keeps shut.
    for _, o in ipairs(obs.objects or {}) do
      for _, d in ipairs(list) do if o.entry == d.entry and o.ready == false then open[d.by] = true end end
    end
    for _, d in ipairs(list) do
      if not open[d.by] and not (type(down) == "table" and down[d.by]) then
        rings[#rings + 1] = { d.x, d.y, ROUND }
        key = key .. d.entry .. " "
      end
    end
  end
  local doors, idle = #rings, 0
  if type(foes) == "table" and #foes > 0 and type(here) == "table" and here.map == obs.map then
    local step = (obs.run_speed or 7) / 4   -- one tick's walk more: they look between two of our steps
    local list = {}
    for _, u in ipairs(field.others(obs, foes)) do
      if type(u.x) == "number" and type(u.y) == "number" and not field.in_fight(u) and math.abs((u.z or obs.z or 0) - (obs.z or 0)) < 10 then list[#list + 1] = u end
    end
    table.sort(list, function(a, b) return (a.distance or 0) < (b.distance or 0) end)
    for _, u in ipairs(list) do
      if #rings >= MOST then break end
      idle = idle + 1
      rings[#rings + 1] = { u.x, u.y, field.notice(u, obs.level or 60) + step }
      key = key .. string.format("%.0f:%.0f ", u.x, u.y)
    end
  end
  -- Outside, on the road: round the other side's places. Looked up every five
  -- seconds (how often is our cost alone: the places stand still).
  local road = type(here) == "table" and here.map ~= obs.map and type(here.outside) == "table" and here.outside
  if road then
    local at = memory.round_at
    if type(at) == "number" and obs.tick >= at and obs.tick - at < 20 and memory.round_map == obs.map then return end
    memory.round_at, memory.round_map = obs.tick, obs.map
    rings, key = include("round_towns").rings(obs, road.map == obs.map and road.door or nil, MOST)
  else
    memory.round_map = nil
  end
  if key == (memory.shut_key or "") then return end
  memory.shut_key = key
  wb.avoid(rings)
  if road and #rings > 0 then
    if memory.round_said ~= obs.map then
      memory.round_said = obs.map
      say(obs, string.format("our ways on this map go round the other side's places, where there is a way round: the %d nearest our road", #rings))
    end
    return
  end
  if idle > 0 or (memory.shut_doors or 0) == doors then
    if idle > 0 and memory.shut_said ~= memory.fighting then   -- once a fight
      memory.shut_said = memory.fighting
      say(obs, string.format("our ways in this fight go round the notice of %d who are not in it", idle))
    end
    return
  end
  memory.shut_doors = doors
  say(obs, doors > 0 and string.format("%d doors a boss keeps shut: no way through them till then", doors) or "no door is shut by a boss any more: any way will do")
end

return M
