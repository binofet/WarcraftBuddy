-- On the road outside: round the places of the other side, whose guards fight us
-- on sight, where there is a way round (wb.avoid; towns.lua). (Ouldan's five,
-- level 66, 2026-12-27: the planner's way from Honor Hold to the Mana-Tombs, 4,046
-- yards, goes through Stonebreaker Hold, 38 of the Horde's of up to level 70, 57
-- yards from its middle; 4,290 yards lead round it, 425 from it.)
local field = include("field")
local M = {}

local HORDE = { [2] = true, [5] = true, [6] = true, [8] = true, [10] = true }
local function gap(ax, ay, bx, by) return math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2) end

-- The rings, at most `most` of them: those that lie least aside of the way from us
-- to `goal`. None on a way undressed through their land (enemy_ground.lua).
function M.rings(obs, goal, most)
  if type(obs.race) ~= "number" or type(obs.x) ~= "number" or type(memory.enemy_ground) == "table" then return {}, "" end
  local theirs, level = HORDE[obs.race] and "alliance" or "horde", obs.level or 60
  for _, m in ipairs(obs.party or {}) do   -- the lowest of us is noticed from farthest off
    if type(m.level) == "number" and m.level > 0 and m.level < level then level = m.level end
  end
  local to = type(goal) == "table" and type(goal.x) == "number" and goal or obs
  local list = {}
  for i, t in ipairs(include("towns")) do
    if t[1] == obs.map and t[2] == theirs then
      local r = t[5] + field.notice({ level = t[6] }, level)
      list[#list + 1] = { i = i, x = t[3], y = t[4], r = r, aside = gap(obs.x, obs.y, t[3], t[4]) + gap(t[3], t[4], to.x, to.y) - 2 * r }
    end
  end
  table.sort(list, function(a, b) if a.aside ~= b.aside then return a.aside < b.aside end return a.i < b.i end)
  for i = #list, most + 1, -1 do list[i] = nil end
  table.sort(list, function(a, b) return a.i < b.i end)   -- the same places are the same key, wherever we stand
  local rings, key = {}, ""
  for _, t in ipairs(list) do
    rings[#rings + 1] = { t.x, t.y, t.r }
    key = key .. t.i .. ":" .. string.format("%.0f ", t.r)
  end
  return rings, key
end

return M
