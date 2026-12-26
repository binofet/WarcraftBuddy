-- What a tank keeps of its arms though it wears another: its best two-hander,
-- its best real one-hander and its best shield. A trade visit sold every weapon
-- and shield not worn; a tank of the Wailing Caverns put on its Skinning Knife
-- beside the shield, and its axe was goods for the next smith (ten of forty
-- tanks held the knife so, 2026-12-26; Muradin, #1418, for the world's side).
local M = {}

local SKILL = { [0] = "One-Handed Axes", "Two-Handed Axes", [4] = "One-Handed Maces", [5] = "Two-Handed Maces", [6] = "Polearms",
  [7] = "One-Handed Swords", [8] = "Two-Handed Swords", [10] = "Staves", [13] = "Fist Weapons", [15] = "Daggers" }

local count, skills
local function skilled(name)
  if wb.spell_count() ~= count or not skills then
    count, skills = wb.spell_count(), {}
    for _, s in ipairs(wb.spellbook() or {}) do skills[s.name] = true end
  end
  return skills[name] or false
end

-- "two", "one", "shield" and how good; nil for all else. A weapon of the kind
-- "miscellaneous" (subclass 14: knives, picks and hammers of the trades) is none.
local function kind(item, level)
  if (item.required_level or 0) > level then return nil end
  local f = wb.item(item.entry)
  if type(f) ~= "table" then return nil end
  local t = item.inventory_type or f.inventory_type
  if f.class == 4 and t == 14 then return skilled("Shield") and "shield" or nil, f.armor or 0 end
  if f.class ~= 2 or not SKILL[f.subclass or -1] or not skilled(SKILL[f.subclass]) then return nil end
  if t == 17 then return "two", f.dps or 0 end
  if t == 13 or t == 21 then return "one", f.dps or 0 end
end

-- The guids of what stays, worn or not. The worn one of two as good.
function M.kept(items, level)
  local best, most = {}, {}
  for _, item in ipairs(items) do
    local k, good = kind(item, level)
    if k and (not best[k] or good > most[k] or (good == most[k] and item.worn)) then best[k], most[k] = item, good end
  end
  local out = {}
  for _, item in pairs(best) do out[item.guid] = true end
  return out
end

return M
