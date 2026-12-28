-- What a raider may leave in their own bank to have places free, and what stays in the bags.
--
--   local to_bank = include("raid/to_bank")
--   local yes, why = to_bank.allows(obs, item, tank)   -- item: a held thing (wb.items); tank: true for one who tanks
--
-- It only says yes or no, with a word for the log: it walks nowhere, opens nothing and puts nothing in.
-- Yes: blue armour and weapons not worn (nothing blue is sold: it waits in the bank for whoever can use
-- it), recipes and books, gems, trade goods. First asked is keep.lua, the list of what nobody gives away;
-- so what is worn, purple, reagents, arrows, raid potions, tokens, keys and quest items stay. Whether a
-- piece is bound the client does not say, so that is no part of it.
-- The list is what was done by hand for the eight fives on 27 and 28 December 2026, some thirteen things each.
local keep = include("keep")
local M = {}

local WEAPON, GEM, ARMOUR, GOODS, RECIPE = 2, 3, 4, 7, 9
local BLUE, WHITE = 3, 1
local SHIELD, SHIRT, TABARD = 14, 4, 19      -- inventory types
local FIRE = 2                               -- in `resist`: holy, fire, nature, ...

-- Used from the bags though they are trade goods, or worn for one place only.
M.STAYS = {
  [18232] = "the repair bot",                -- Field Repair Bot 74A
  [15138] = "worn in Blackwing Lair",        -- Onyxia Scale Cloak
}

function M.allows(obs, item, tank)
  if type(item) ~= "table" or not item.entry then return false, "unknown" end
  -- A bag that hangs in its place on us (slots 19 to 22) is in use, though it is not called worn.
  if item.bag == 255 and item.slot and item.slot >= 19 and item.slot <= 22 then return false, "a bag in use" end
  if M.STAYS[item.entry] then return false, M.STAYS[item.entry] end
  local kept, why = keep.keep(obs, item)
  if kept then return false, why end
  local f = wb.item(item.entry)
  if not f then return false, "unknown" end
  if f.class == WEAPON or f.class == ARMOUR then
    if f.quality ~= BLUE then return false, "not blue" end
    -- The kind and the resistances come with the server's full answer: before it, nothing is said of gear.
    if not f.inventory_type or not f.resist then return false, "not known in full yet" end
    if f.inventory_type == SHIRT or f.inventory_type == TABARD then return false, "shirt or tabard" end
    if (f.resist[FIRE] or 0) > 0 then return false, "resists fire" end      -- the second set for the fire raids
    if tank and (f.class == WEAPON or f.inventory_type == SHIELD) then return false, "a tank's weapon or shield" end
    return true, "blue, not worn"
  end
  if f.class == RECIPE then return true, "recipe or book" end
  if f.class == GEM then return true, "gem" end
  if f.class == GOODS and (f.quality or 0) >= WHITE then return true, "trade goods" end
  return false, "not for the bank"
end

return M
