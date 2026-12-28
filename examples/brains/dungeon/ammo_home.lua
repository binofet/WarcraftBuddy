-- Ammunition that nobody sells where we would shop, and that our home does: home by
-- the hearthstone for it. (Guxdan's five at the Razorfen Kraul, 2026-12-27 23:59:27 to
-- 2026-12-28 00:21:22: out for arrows, 1,200 yards to a smith in whose town nobody
-- sells them, back in with none; at 00:40:20 the same walk before the next run.
-- Arrows are sold in Ratchet, where all five are bound.)
local camp = include("camp")
local M = {}

local TOWN, REACH = 300, 1500   -- by the smith, and about us: as party.lua makes its list

local function sold(obs, place, yards) return camp.shop_for(obs, place, yards, "a") or camp.shop_for_shot(obs, place, yards) end

-- True: home for it. `kinds`: what is lacked; `far`: party.lua's record of this place,
-- which keeps that the stone did not take us from here.
function M.step(obs, kinds, place, far)
  if type(place) ~= "table" or not string.find(kinds, "a", 1, true) then return false end
  if type(far) == "table" and far.no_ammo_home then return false end
  if sold(obs, place, TOWN) or sold(obs, obs, REACH) then return false end
  local ok, map, x, y = pcall(wb.home)
  if not ok or map ~= obs.map or type(x) ~= "number" or type(y) ~= "number" or not sold(obs, { x = x, y = y }, REACH) then return false end
  local st = memory.home_by
  if type(st) == "table" and type(far) == "table" and type(far.stone) == "number" and far.stone == st.since then
    if not st.failed then return true end   -- under way
    far.no_ammo_home, far.way, far.stone = true, nil, nil   -- to the smith after all
    return false
  end
  local has = false
  for _, item in ipairs(camp.holdings(obs)) do if item.entry == 6948 then has = true end end
  local known, cd = pcall(wb.cooldown, 8690)
  return has and known and cd == 0
end

return M
