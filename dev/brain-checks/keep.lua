-- The protected list (keep.lua): what no rule gives away, and that the artisan's own rules ask it:
-- the junk sale, the sellers' board and the auction lots.
local inc = {}
inc.combat = { fight = function() end }
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua") or loadfile(BRAINS .. "/world/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
-- entry -> facts, as wb.item gives them.
local FACTS = {
  [2512] = { class = 6, subclass = 2, quality = 1 },                          -- Rough Arrow
  [13510] = { class = 0, subclass = 3, quality = 1, required_level = 50 },    -- a flask
  [13446] = { class = 0, subclass = 1, quality = 1, required_level = 45, sell_price = 250 },    -- Major Healing Potion
  [118] = { class = 0, subclass = 1, quality = 1, required_level = 1, sell_price = 5 },       -- Minor Healing Potion
  [929] = { class = 0, subclass = 1, quality = 1, required_level = 12 },      -- Healing Potion
  [16922] = { class = 4, subclass = 1, quality = 4, inventory_type = 5 },     -- an epic robe
  [2589] = { class = 7, subclass = 5, quality = 1 },                          -- Linen Cloth
  [17020] = { class = 5, subclass = 0, quality = 1 },                         -- Arcane Powder
  [18250] = { class = 13, subclass = 0, quality = 1 },                        -- a key
  [17333] = { class = 12, subclass = 0, quality = 1 },                        -- a quest item
  [14530] = { class = 0, subclass = 7, quality = 1 },                         -- a bandage
  [8928] = { class = 0, subclass = 8, quality = 1, classes = 8 },             -- a rogue's poison
  [6947] = { class = 0, subclass = 8, quality = 1, name = "Instant Poison" },   -- one the table does not limit to rogues
  [4000] = { class = 4, subclass = 2, quality = 1, inventory_type = 5, sell_price = 50 },   -- a plain white chest piece
}
local bag, kept, sold = {}, {}, {}
wb = setmetatable({ name = "Raider", log = none, item = function(e) return FACTS[e] end, items = function() return bag end,
  item_name = function(e) return "Item" .. e end, kept = function() return kept end, keep = function(k) kept = k return true end,
  recipes = function() return { { spell = 1, makes = 118, reagents = {} }, { spell = 2, makes = 13446, reagents = {} } } end,
  skills = function() return {} end, services = function() return {} end, sellers = function() return {} end,
  post = function(_, t) sold = t return true end }, { __index = function() return none end })
memory = {}
local keep = include("keep")
local mage, priest = { class = 8, level = 60 }, { class = 5, level = 60 }
local function why(obs, item) local k, w = keep.keep(obs, item) return k and w or "free" end

expect(why(mage, { entry = 118, worn = true }) == "worn", "what is worn is kept", why(mage, { entry = 118, worn = true }))
expect(why(mage, { entry = 2512 }) == "ammunition", "arrows and bullets", why(mage, { entry = 2512 }))
expect(why(mage, { entry = 13510 }) == "raid consumable" and why(mage, { entry = 13446 }) == "raid consumable", "flasks, and potions from level 45", why(mage, { entry = 13446 }))
expect(why(mage, { entry = 118 }) == "free" and why(mage, 929) == "free", "lesser potions are free to sell; an entry alone may be asked", why(mage, 929))
expect(why(mage, { entry = 17020 }) == "reagent" and why(priest, { entry = 17020 }) == "free", "the reagents of our own class, not another's", why(priest, { entry = 17020 }))
expect(why(mage, { entry = 8079 }) == "conjured" and why(mage, { entry = 5512 }) == "conjured", "conjured water and stones", why(mage, { entry = 8079 }))
expect(why(mage, { entry = 19802 }) == "raid token" and why(mage, { entry = 19707 }) == "raid token" and why(mage, { entry = 19698 }) == "raid token" and
       why(mage, { entry = 19716 }) == "raid token", "Hearts of Hakkar, Bijous, Coins and Primal Hakkari pieces", why(mage, { entry = 19716 }))
expect(why(mage, { entry = 16922 }) == "epic", "anything epic", why(mage, { entry = 16922 }))
expect(why(mage, { entry = 2589 }) == "free", "cloth is free", why(mage, { entry = 2589 }))
expect(why(mage, { entry = 77777 }) == "unknown" and why(mage, nil) == "unknown", "what the client does not know is kept", why(mage, { entry = 77777 }))
expect(why(mage, { entry = 18250 }) == "quest item or key" and why(mage, { entry = 17333 }) == "quest item or key", "quest items and keys", why(mage, { entry = 18250 }))
expect(why(mage, { entry = 14530 }) == "bandage", "bandages", why(mage, { entry = 14530 }))
expect(why({ class = 4, level = 60 }, { entry = 8928 }) == "our class's own" and why(mage, { entry = 8928 }) == "free", "a rogue's poison for the rogue, not for the mage", why(mage, { entry = 8928 }))
expect(why({ class = 4, level = 60 }, { entry = 6947 }) == "poison" and why(mage, { entry = 6947 }) == "free", "a poison with no class limit, by its kind and name, for the rogue alone", why({ class = 4, level = 60 }, { entry = 6947 }))
expect(why({ class = 9, level = 60 }, { entry = 19008 }) == "conjured" and why({ class = 9, level = 60 }, { entry = 41193 }) == "conjured", "talented Healthstones and Spellstones", "free")
keep.set = function(_, item) return item.guid == "second" end
expect(why(mage, { entry = 4000, guid = "second" }) == "gear set" and why(mage, { entry = 4000, guid = "other" }) == "free", "a piece of the second gear set, by the policy's word", why(mage, { entry = 4000, guid = "second" }))

-- The artisan's rules ask it. The junk sale: a plain white piece goes, the same piece of the second set stays.
local work = include("artisan_work")
local function plain(guid) return { entry = 4000, guid = guid, count = 1, quality = 1, inventory_type = 5, sell_price = 50 } end
local function obs() return { class = 8, level = 60, tick = 4, time = 1, free_slots = 2, items = bag, units = {}, objects = {}, errands = {}, money = 5000, map = 0, x = 0, y = 0, z = 0, guid = "1", race = 1 } end
bag = { plain("second") }
local _, n = work.junk(obs())
expect(n == 0, "the junk sale leaves a piece of the second gear set", n)
bag = { plain("other") }
_, n = work.junk(obs())
expect(n == 1, "and sells the same piece when it is no one's set", n)

-- The sellers' board: a potion we made that is the raid's own is not offered; a lesser one is.
local supply = include("supply")
bag = { { entry = 118, guid = "a", count = 5, quality = 1 }, { entry = 13446, guid = "b", count = 5, quality = 1 } }
supply.GOODS[13446] = supply.GOODS[13446] or { "heal", 45 }
supply.shop(obs(), { made = { [118] = 5, [13446] = 5 }, stat = {}, grows = {} })
local offered = {}
for _, g in ipairs(sold.goods or {}) do offered[g.entry] = true end
expect(offered[118] and not offered[13446], "the board offers the lesser potion and not the raid's own", tostring(offered[118]) .. " " .. tostring(offered[13446]))

-- The Seal of Ascension is a ring by its kind and a key by its use: never given away, and not worn even with a finger bare.
do
  local plain = wb.item
  local ring = { class = 4, subclass = 0, inventory_type = 11, quality = 3, item_level = 61, stats = { [7] = 20 }, resist = { 0, 0, 0, 0, 0, 0 } }
  wb.item = function(e) if e == 12344 or e == 4999 then return ring end return plain(e) end
  expect(why(mage, { entry = 12344 }) == "opens a way" and why(mage, { entry = 4999 }) == "free", "the Seal of Ascension is kept, a like ring is not")
  inc.combat = nil      -- the real one
  local combat = include("combat")
  local function put_on(entry)
    local held = { entry = entry, guid = "r", count = 1, quality = 3, inventory_type = 11, bag = 255, slot = 30 }
    return combat.upgrade({ class = 1, level = 60, tick = 9, items = { held }, units = {} }, held)
  end
  expect(put_on(4999) == true, "a ring goes on a bare finger")
  expect(put_on(12344) == false, "the Seal does not")
  wb.item = plain
end
if bad > 0 then error(bad .. " wrong") end
