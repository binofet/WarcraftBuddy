-- Doors the instance keeps shut until a boss is dead, that the ground maps
-- know nothing of (instances.lua `shut`: { entry, by = the boss, x, y }): no
-- way is planned through one while it is shut. The ground about it is made
-- dear to the planner (wb.avoid), which then goes round where there is a way
-- round. (The Horde 61s, the Blood Furnace, 2026-12-25 19:04:30 to 19:05:02:
-- back in after deaths, the way from the entrance to the lever 778 yards
-- through both of Keli'dan's exit doors against 851 by the Maker; the five
-- walked through them into his channelers, the last boss first; a wipe.)
local M = {}

local ROUND = 12   -- yards about a door

function M.keep(obs, here, down, say)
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
  if key == (memory.shut_key or "") then return end
  memory.shut_key = key
  wb.avoid(rings)
  say(obs, #rings > 0 and string.format("%d doors a boss keeps shut: no way through them till then", #rings) or "no door is shut by a boss any more: any way will do")
end

return M
