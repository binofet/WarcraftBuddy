-- raid/spare.lua: blue and purple are named and never sold; grey, white and green gear goes to a
-- vendor beside us, but no tool, trinket, resistance piece or thing that is kept.
memory = {}
local bad, logs, sold = 0, {}, {}
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local FACTS = {
  [1] = { name = "Old Boots", class = 4, subclass = 4, inventory_type = 8, quality = 2, sell_price = 9, item_level = 50 },
  [2] = { name = "Blue Boots", class = 4, subclass = 4, inventory_type = 8, quality = 3, sell_price = 9, item_level = 60 },
  [3] = { name = "Purple Boots", class = 4, subclass = 4, inventory_type = 8, quality = 4, sell_price = 9, item_level = 76 },
  [4] = { name = "Pick", class = 2, subclass = 14, inventory_type = 13, quality = 1, sell_price = 9 },
  [5] = { name = "Trinket", class = 4, subclass = 0, inventory_type = 12, quality = 2, sell_price = 9 },
  [6] = { name = "Fire Cloak", class = 4, subclass = 1, inventory_type = 16, quality = 2, sell_price = 9, resist = { 0, 20 } },
  [7] = { name = "Cloth", class = 7, subclass = 5, inventory_type = 0, quality = 1, sell_price = 9 },
  [8] = { name = "White Axe", class = 2, subclass = 0, inventory_type = 13, quality = 1, sell_price = 9 },
  [9] = { name = "Set Boots", class = 4, subclass = 4, inventory_type = 8, quality = 2, sell_price = 9 },
}
local held = {}
local listed
wb = setmetatable({ log = function(t) logs[#logs + 1] = t end, item = function(e) return FACTS[e] end,
  vendor = function(g) listed = { npc = g } return true end, vendor_items = function() return listed end,
  sell = function(g) sold[#sold + 1] = g for i, v in ipairs(held) do if v.guid == g then table.remove(held, i) break end end return true end },
  { __index = function() return function() end end })
local keep = assert(loadfile(BRAINS .. "/keep.lua"))()
keep.set = function(_, i) return i.entry == 9 end
function include() return keep end
local spare = assert(loadfile(BRAINS .. "/raid/spare.lua"))()
local function fill() held = {} for e = 1, 9 do held[e] = { entry = e, guid = "g" .. e } end held[10] = { entry = 3, guid = "w3", worn = true } held[11] = { entry = 1, guid = "w1", worn = true } end
local vendor = { guid = "v", npc_flags = 0x1080, distance = 3 }
local function obs(tick, units, more) local o = { tick = tick, items = held, units = units, class = 1 } for k, v in pairs(more or {}) do o[k] = v end return o end
fill()
expect(not spare.run(obs(1, { vendor })) and #sold == 0, "not asked: nothing")
expect(spare.order("spare") and not spare.run(obs(2, {})), "the list")
local all = table.concat(logs, "\n")
expect(string.find(all, "SPARE blue|Blue Boots|2|60|Purple Boots 76", 1, true) and string.find(all, "SPARE purple|Purple Boots|3|76|", 1, true) and string.find(all, "SPARE done: 2", 1, true), "blue and purple, with what is worn instead", all)
spare.order("sell")
expect(not spare.run(obs(3, {})) and #sold == 0 and memory.spare == nil, "no vendor beside us: said and over")
spare.order("sell")
spare.run(obs(4, { vendor }, { in_combat = true }))
expect(listed == nil, "not in a fight")
for tick = 5, 40 do spare.run(obs(tick, { vendor })) end
expect(table.concat(sold, " ") == "g1 g8", "the green boots and the white axe, and nothing else", table.concat(sold, " "))
expect(memory.spare == nil and string.find(logs[#logs], "SOLD 2 pieces for 18 copper", 1, true), "then over, with the sum", logs[#logs])
if bad > 0 then error("failed: " .. bad) end
