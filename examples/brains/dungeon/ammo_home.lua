-- Ammunition that nobody sells where we would shop, and that our home does: home by
-- the hearthstone for it. (Guxdan's five at the Razorfen Kraul, 2026-12-27 23:59:27 to
-- 2026-12-28 00:21:22: out for arrows, 1,200 yards to a smith in whose town nobody
-- sells them, back in with none; at 00:40:20 the same walk before the next run.
-- Arrows are sold in Ratchet, where all five are bound.)
local camp = include("camp")
local M = {}

local TOWN, REACH = 300, 1500   -- by the smith, and about us: as party.lua makes its list

local SAY, HEARD = 4, 15        -- ticks between two words, a second; seconds one counts, as with "hi"

-- Which kind we lack, arrows (2) or bullets (3): told to the leader, whose list knows
-- only that ammunition is lacked.
function M.tell(obs, leader, tell)
  if obs.tick % SAY ~= 0 then return end
  local kind = camp.ammo_kind(obs)
  if kind and (string.find(camp.start_lacks(obs) or "", "a", 1, true) or string.find(camp.short_kinds(obs) or "", "a", 1, true)) then
    if leader then tell(leader, "ammo " .. kind) else M.heard("", "ammo " .. kind) end
  end
end
function M.heard(peer, text)
  local kind = string.match(text, "^ammo ([23])$")
  if not kind then return false end
  if type(memory.ammo_lacked) ~= "table" then memory.ammo_lacked = {} end
  memory.ammo_lacked[peer] = { kind = tonumber(kind), time = memory.now or 0 }
  return true
end

-- Every kind that is lacked is sold there. Nobody told which: either will do, as in
-- the list itself.
local function sold(obs, place, yards)
  local told, all = false, true
  local arrows, shot = camp.shop_for(obs, place, yards, "a") ~= nil, camp.shop_for_shot(obs, place, yards) ~= nil
  for _, w in pairs(type(memory.ammo_lacked) == "table" and memory.ammo_lacked or {}) do
    if type(w) == "table" and type(w.time) == "number" and (memory.now or 0) - w.time < HEARD then
      told = true
      if not (w.kind == 3 and shot or w.kind == 2 and arrows) then all = false end
    end
  end
  if told then return all end
  return arrows or shot
end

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
