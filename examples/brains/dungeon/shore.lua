-- The water at hand leads nowhere: the other water we came past. (dg4h,
-- Blackfathom, 2026-12-25 20:41:59: the way on foot ends nearest Lady
-- Sarevess in a nook with a pool of its own, "6 cells flooded", and she was
-- given up. The lake that leads to her begins fifty yards back on our own
-- trail; the run before had crossed it from there.)
local field = include("field")
local M = {}

local FROM = 20      -- yards from here at least
local REACH = 10     -- yards from the trail to the water: where the flood begins (party.lua)
local EDGE = 5       -- and here too, better: we may stop two yards short
local KNOWN = 12     -- yards from a wet place already looked at: the same water

-- The latest crumb of our trail with deep water by it that `flood` (the water
-- looked over from here) does not hold; nil with none.
function M.other(obs, flood)
  local water, trail = rawget(wb, "water"), memory.trail
  if not water or type(trail) ~= "table" or trail.map ~= obs.map then return nil end
  local wet = {}
  for _, c in pairs(type(flood) == "table" and type(flood.cells) == "table" and flood.cells or {}) do
    if type(c) == "table" and not c.dry and type(c.x) == "number" then wet[#wet + 1] = c end
  end
  local function deep(t, a, yards)
    local x, y = t.x + yards * math.cos(a * math.pi / 4), t.y + yards * math.sin(a * math.pi / 4)
    for down = 0, 4.5, 1.5 do
      local depth = water(x, y, t.z - down)
      if type(depth) == "number" and depth >= 1.4 then return { x = x, y = y } end
    end
  end
  local second
  for i = #trail, 1, -1 do
    local t = trail[i]
    if type(t) == "table" and type(t.x) == "number" and type(t.y) == "number" and type(t.z) == "number" and field.gap(obs, t) >= FROM then
      for a = 0, 7 do
        local p = deep(t, a, REACH)
        for _, c in ipairs(p and wet or {}) do if field.gap(c, p) <= KNOWN then p = nil break end end
        if p then
          local place = { x = t.x, y = t.y, z = t.z }
          if deep(t, a, EDGE) then return place end
          second = second or place
        end
      end
    end
  end
  return second
end

return M
