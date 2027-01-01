-- What fills the bags and is used by nobody: scrolls (none of our brains reads one) and
-- food well below what else we carry. (Ragmir and Degmir, 2026-12-27 02:50: no free slot,
-- seven stacks of food for levels 1 and 5 and nine kinds of scroll on Ragmir at 37; "no mana
-- potions to ragmir: no room in those bags", and the smith had just bought all he was offered.)
local M = {}

-- `food(item)`: it restores health and no mana. Of food the best rank we can eat stays, by
-- the level it asks for, and the next one below; the rest goes. A hunter's all stays: the
-- pet eats it.
function M.list(items, obs, food)
  local scrolls, eats, ranks, seen = {}, {}, {}, {}
  for _, item in ipairs(items) do
    if not item.worn and (item.sell_price or 0) > 0 and (item.required_level or 0) <= (obs.level or 0) then
      local info = wb.item(item.entry)
      if info and info.class == 0 and info.subclass == 4 then scrolls[#scrolls + 1] = item
      elseif obs.class ~= 3 and food(item) then
        local rank = item.required_level or 0
        eats[#eats + 1] = item
        if not seen[rank] then seen[rank] = true ranks[#ranks + 1] = rank end
      end
    end
  end
  table.sort(ranks, function(a, b) return a > b end)
  for _, item in ipairs(eats) do
    if ranks[2] and (item.required_level or 0) < ranks[2] then scrolls[#scrolls + 1] = item end
  end
  return scrolls
end

-- Drink over `keep` pieces, whole stacks, the cheapest first: what goes when the
-- bags must take in the gear we wear (camp.lua, bare_soon).
function M.drinks(items, keep, drink)
  local all, have = {}, 0
  for _, item in ipairs(items) do
    if not item.worn and drink(item) then
      have = have + (item.count or 1)
      if (item.sell_price or 0) > 0 then all[#all + 1] = item end
    end
  end
  table.sort(all, function(a, b) if a.sell_price ~= b.sell_price then return a.sell_price < b.sell_price end return tostring(a.guid) < tostring(b.guid) end)
  local out = {}
  for _, item in ipairs(all) do
    if have - (item.count or 1) >= keep then out[#out + 1] = item have = have - (item.count or 1) end
  end
  return out
end

-- Before a run, with fewer places free than wanted: drink over a run's worth, then loose gems, the cheapest stack
-- first. (Ragdan's five before their second Sunken Temple, 1 January 2027: 2, 3 and 4 places free for 14 bosses, and five
-- to seven stacks of gems each.) No gem a quest of ours asks for, none `kept(item)`.
function M.room(items, obs, keep, drink, kept, gems_stay)
  local out, gems = M.drinks(items, keep, drink), {}
  if gems_stay then return out end
  local wanted = include("wanted").by_quests(obs)
  for _, item in ipairs(items) do
    local f = not item.worn and (item.sell_price or 0) > 0 and not wanted[item.entry] and not (kept and kept(item)) and wb.item(item.entry)
    if f and f.class == 3 and (f.quality or 9) <= 2 then gems[#gems + 1] = item end
  end
  local function worth(i) return i.sell_price * (i.count or 1) end
  table.sort(gems, function(a, b) if worth(a) ~= worth(b) then return worth(a) < worth(b) end return tostring(a.guid) < tostring(b.guid) end)
  for _, item in ipairs(gems) do out[#out + 1] = item end
  return out
end

return M
