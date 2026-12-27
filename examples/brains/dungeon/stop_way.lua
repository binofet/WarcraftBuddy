-- A stop of the shop round after the smith: is the way to it over ground far
-- above us? The smith's own way is asked before the round begins (party.lua,
-- shop_far); a trainer up to 2,500 yards from the smith was walked to
-- unasked. (The Alliance 29s, 2026-12-26 19:39:27: done at the smith by
-- Razorfen Kraul, "over ground up to level 23", and on to Theramore's
-- trainers through Dustwallow Marsh; Delzin killed 19:50:47 by level 37s, the
-- others run apart.)
-- Asked while we walk, so nobody waits for the answer. Deadly: the stop is
-- left out, and the round goes on with the next.
local field = include("field")
local M = {}

local FAR = 600     -- yards: past this the smith's way is asked too (party.lua)
local ABOVE = 8     -- levels: as for the smith and the dungeon's door (party.lua)
local ASK = 120     -- ticks an answer may take: as there

-- What the round's list is from now on: the next stop, or false when none is
-- left; nil while it stays as it is.
function M.step(obs, say)
  local shop = memory.shop
  if type(shop) ~= "table" or type(shop.x) ~= "number" or type(shop.y) ~= "number" or not rawget(wb, "path") then return end
  local s = shop.way
  if type(s) ~= "table" or type(s.since) ~= "number" or obs.tick < s.since then
    s = { since = obs.tick }
    shop.way = s
    if field.gap(obs, shop) <= FAR then s.known = true end
  end
  if s.known then return end
  local way, why = wb.path(shop.x, shop.y, shop.z or obs.z)
  if way == nil and why == "planning" and obs.tick - s.since < ASK then return end
  s.known = true
  local top = type(way) == "table" and field.way_top(obs, way) or nil
  if not top or top < obs.level + ABOVE then return end
  say(obs, string.format("the next stop at %.0f %.0f, %.0f yards off, lies over ground of level %d, far above our %d: left out", shop.x, shop.y,
                         field.gap(obs, shop), top, obs.level))
  return type(shop.after) == "table" and shop.after or false
end

return M
