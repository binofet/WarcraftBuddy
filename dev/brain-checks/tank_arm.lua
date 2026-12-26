-- A tank's one-hander (errands.lua). Ten tanks of 21 to 24 held a Skinning Knife beside the shield in the Wailing
-- Caverns, and the knife with the shield's armour outweighed every axe afterwards (26 Dec). Items as in the game.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local function arm(sub, kind, dps, level, needs, price) return { class = 2, subclass = sub, inventory_type = kind, dps = dps, item_level = level, required_level = needs, quality = 1, sell_price = math.floor(price / 5), buy_price = price, name = "arm" } end
local KNIFE, AXE, HAMMER, SCIMITAR, SWORD, SHIELD = 7005, 15268, 2028, 2027, 25, 6447
local FACTS = { [KNIFE] = arm(14, 13, 1.2, 4, 1, 82), [AXE] = arm(1, 17, 10.7, 16, 11, 5120), [HAMMER] = arm(4, 13, 9.6, 21, 16, 5065),
  [SCIMITAR] = arm(7, 13, 8.7, 19, 14, 3816), [SWORD] = arm(7, 13, 1.9, 2, 1, 35),
  [SHIELD] = { class = 4, subclass = 6, inventory_type = 14, armor = 513, item_level = 20, required_level = 15, quality = 2, sell_price = 1124, name = "shield" } }
local none = function() end
wb = setmetatable({ name = "Tank", log = none, item = function(i) return FACTS[i] end, item_name = function(i) return "Item" .. i end, spell_count = function() return 4 end,
  spellbook = function() return { { name = "Shield" }, { name = "One-Handed Maces" }, { name = "One-Handed Swords" }, { name = "Two-Handed Axes" } } end,
  kept = function() return {} end, keep = function() return true end }, { __index = function() return none end })
wb.items = false
memory = {}
local errands = include("errands")
local tick = 1000
-- main hand, other hand, bags; tank: company.lua has asked for the shield.
local function obs(main, off, bag, money, class, tank)
  tick = tick + 1
  memory.company = tank ~= false and { shield = SHIELD } or nil
  local items = {}
  local function add(e, worn, slot) items[#items + 1] = { guid = "g" .. #items, entry = e, worn = worn, bag = 255, slot = slot, count = 1, inventory_type = FACTS[e].inventory_type, quality = FACTS[e].quality, sell_price = FACTS[e].sell_price, required_level = FACTS[e].required_level } end
  if main then add(main, true, 15) end
  if off then add(off, true, 16) end
  for i, e in ipairs(bag or {}) do add(e, false, 24 + i) end
  return { tick = tick, time = tick, guid = "1", level = 22, class = class or 1, items = items, money = money or 9000, map = 1, x = 0, y = 0, z = 0, power_type = 1, free_slots = 9,
           units = {}, objects = {}, party = {}, errands = {}, presses = {}, auras = {}, quests = {} }
end
local function find(o, e) for _, i in ipairs(o.items) do if i.entry == e then return i end end end
local SHOP = { arms = { { entry = SCIMITAR, price = 3816 }, { entry = HAMMER, price = 5065 } } }
local function buys(o) local a = errands.better_arm and errands.better_arm(o, memory.errands or {}, SHOP) return a and a.entry end
local function junk(o, e) return errands.junk(o, find(o, e), {}) end
memory.errands = {}
expect(buys(obs(AXE, nil, { SHIELD, KNIFE })) == HAMMER, "axe in hand, shield and knife in the bags: buys the hammer", "none")
expect(buys(obs(AXE, nil, { SHIELD })) == HAMMER, "no knife either: the same", "none")
expect(buys(obs(AXE, nil, { SHIELD, SWORD })) == HAMMER, "a beginner's sword of 1.9: the same", "none")
expect(buys(obs(AXE, nil, { SHIELD, SCIMITAR })) == nil, "one nearly as good carried: nothing", "bought")
expect(buys(obs(AXE, nil, { SHIELD, KNIFE }, 4500)) == SCIMITAR, "45 silver: the scimitar", "other")
expect(buys(obs(AXE, nil, { SHIELD, KNIFE }, 3000)) == nil, "30 silver: nothing", "bought")
expect(buys(obs(AXE, nil, { KNIFE })) == nil, "no shield held: nothing", "bought")
expect(buys(obs(AXE, nil, { SHIELD, KNIFE }, 9000, 1, false)) == nil, "no tank of a company: nothing", "bought")
expect(buys(obs(KNIFE, SHIELD, {})) == HAMMER, "knife in hand, nothing else: buys", "none")
expect(junk(obs(AXE, nil, { SHIELD, HAMMER }), HAMMER) == false, "the hammer is not sold again", "sold")
expect(junk(obs(AXE, nil, { SHIELD, HAMMER, SCIMITAR }), SCIMITAR) == true, "a second, poorer one is", "kept")
expect(junk(obs(AXE, nil, { HAMMER }, 9000, 1, false), HAMMER) == true, "nor is it kept by one who is no tank", "kept")
expect(junk(obs(KNIFE, SHIELD, { AXE }), AXE) == false, "knife and shield on: the axe is not sold", "sold")
expect(errands.betters(obs(KNIFE, SHIELD, { AXE }), AXE, true) == 15, "and it is put on again", "left")
expect(errands.betters(obs(HAMMER, SHIELD, { AXE }), AXE, true) == nil, "beside a real one-hander the old rule stands", "changed")
memory.company = "x"
expect(pcall(function() memory.company = "x" return errands.junk({ tick = 1, level = 22, class = 1, items = {}, quests = {}, free_slots = 3 }, { entry = AXE, bag = 255, slot = 25, sell_price = 5, quality = 1 }, {}) end), "a memory of another shape: no error")
if bad > 0 then error(bad .. " wrong") end
