-- A trade visit leaves a tank its best two-hander, real one-hander and shield
-- (the ten tanks with a Skinning Knife, 2026-12-26). Items as in the game.
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local KNIFE, AXE, HAMMER, SCIMITAR, POLE, SHIELD, OLD, PLATE = 7005, 15268, 2028, 2027, 9, 6447, 10, 11
local function arm(sub, t, dps) return { class = 2, subclass = sub, inventory_type = t, dps = dps, item_level = 16, required_level = 1 } end
local F = { [KNIFE] = arm(14, 13, 1.2), [AXE] = arm(1, 17, 10.7), [HAMMER] = arm(4, 13, 9.6), [SCIMITAR] = arm(7, 13, 8.7), [POLE] = arm(6, 17, 30),
  [SHIELD] = { class = 4, subclass = 6, inventory_type = 14, armor = 513, item_level = 20 }, [OLD] = { class = 4, subclass = 6, inventory_type = 14, armor = 200, item_level = 9 },
  [PLATE] = { class = 4, subclass = 3, inventory_type = 5, armor = 100, item_level = 9 } }
local BOOK = { { name = "Shield", id = 1, level = 1 }, { name = "Two-Handed Axes", id = 2, level = 1 }, { name = "One-Handed Maces", id = 3, level = 1 }, { name = "One-Handed Swords", id = 4, level = 1 } }
-- What is sold of `bag` with `worn` on, by `name` of the Alliance 36s.
local function sold(name, worn, bag)
  for k in pairs(inc) do inc[k] = nil end
  local gone, items = {}, {}
  local function add(e, on, slot) items[#items + 1] = { guid = "g" .. #items, entry = e, worn = on, bag = 255, slot = slot, count = 1, quality = 1, sell_price = 100, required_level = 1,
    inventory_type = F[e].inventory_type, durability = on and 5 or 0, max_durability = on and 100 or 0 } end
  for i, e in ipairs(worn) do add(e, true, 14 + i) end
  for i, e in ipairs(bag) do add(e, false, 22 + i) end
  wb = setmetatable({ name = name, log = none, kept = function() return nil end, keep = function() return true end, spellbook = function() return BOOK end, spell_count = function() return #BOOK end,
    services = function() return { { entry = 77, x = 0, y = 0, z = 0, distance = 2 } } end, sellers = function() return {} end, spawns = function() return {} end,
    item = function(e) return F[e] end, items = function() return items end, vendor_items = function() return { npc = "smith", items = {} } end,
    sell = function(g) for i, it in ipairs(items) do if it.guid == g then gone[#gone + 1] = it.entry table.remove(items, i) return true end end end },
    { __index = function() return none end })
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  local camp = include("camp")
  for t = 1000, 1040 do
    camp.trade({ tick = t, time = t / 4, guid = "1", map = 0, x = 0, y = 0, z = 0, level = 22, class = 1, money = 100, free_slots = 1, in_combat = false, moving = false, errands = {}, party = {},
      auras = {}, items = items, units = { { guid = "smith", entry = 77, name = "Smith", distance = 2, hostile = false, dead = false, npc_flags = 4224 } } })
  end
  table.sort(gone)
  return table.concat(gone, " ")
end
local function case(what, want, name, worn, bag) local got = sold(name, worn, bag) expect(got == want, what, "sold: " .. got) end
case("knife and shield on: the axe stays", "", "Degdan", { KNIFE, SHIELD }, { AXE })
case("the hammer beside it too, the poorer scimitar goes", "2027", "Degdan", { KNIFE, SHIELD }, { AXE, SCIMITAR, HAMMER })
case("the axe on: shield and hammer stay, the knife goes", "7005", "Degdan", { AXE }, { SHIELD, HAMMER, KNIFE })
case("a pole nobody taught us goes, the axe stays", "9", "Degdan", { KNIFE, SHIELD }, { POLE, AXE })
case("an older shield and a breastplate go", "10 11", "Degdan", { HAMMER, SHIELD }, { OLD, PLATE })
case("a second hammer as good as the one in hand goes", "2028", "Degdan", { HAMMER, SHIELD }, { HAMMER })
case("one of us who is no tank sells them as before", "2028 6447", "Degbel", { AXE }, { SHIELD, HAMMER })
if bad > 0 then error("failed: " .. bad) end
