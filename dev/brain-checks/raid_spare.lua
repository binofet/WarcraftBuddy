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
  [10] = { name = "Low Blue Boots", class = 4, subclass = 4, inventory_type = 8, quality = 3, sell_price = 9, item_level = 45 },
  [11] = { name = "Low Cold Boots", class = 4, subclass = 4, inventory_type = 8, quality = 3, sell_price = 9, item_level = 45, resist = { 0, 0, 5 } },
  [12] = { name = "Shield", class = 4, subclass = 6, inventory_type = 14, quality = 2, sell_price = 9, item_level = 40 },
  [13] = { name = "Worse Shield", class = 4, subclass = 6, inventory_type = 14, quality = 2, sell_price = 9, item_level = 30 },
  [14] = { name = "Great Axe", class = 2, subclass = 1, inventory_type = 17, quality = 3, sell_price = 9, item_level = 80 },
  [15] = { name = "Blue Staff", class = 2, subclass = 10, inventory_type = 17, quality = 3, sell_price = 9, item_level = 60 },
  [16] = { name = "Other Purple", class = 4, subclass = 4, inventory_type = 8, quality = 4, sell_price = 9, item_level = 40 },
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
expect(table.concat(sold, " ") == "g1 g3", "second copies, green and purple; the one-hander a warrior should have stays", table.concat(sold, " "))
expect(memory.spare == nil and string.find(logs[#logs], "SOLD 2 pieces for 18 copper", 1, true), "then over, with the sum", logs[#logs])
-- Named with his place he is walked to, and needs not be in the list.
local walked, mended
wb.move_to = function(x) walked = x return true end
wb.repair = function(g) mended = g return true end
fill() sold = {}
expect(spare.order("sell to f130 100 -50.5 42"), "a vendor named with his place")
spare.run(obs(100, {}, { x = 60, y = -50, z = 42 }))
expect(walked == 100 and #sold == 0, "walked to first", walked)
for tick = 101, 140 do spare.run(obs(tick, {}, { x = 98, y = -50, z = 42 })) end
expect(table.concat(sold, " ") == "g1 g3" and mended == "f130" and memory.spare == nil, "there: sold and mended", table.concat(sold, " ") .. " " .. tostring(mended))
spare.order("sell to f130 100 -50.5 42")
for tick = 150, 400 do spare.run(obs(tick, {}, { x = 60, y = -50, z = 42, moving = true })) end
expect(memory.spare == nil, "never there: given up after a minute")
-- Each piece against the rule. what is worn: great axe (80) and blue boots (60).
local function goes(class, list)
  held = { { entry = 14, guid = "w14", worn = true }, { entry = 2, guid = "w2", worn = true } }
  for _, e in ipairs(list) do held[#held + 1] = { entry = e, guid = "g" .. e } end
  local out = {}
  for _, i in ipairs(held) do if spare.sells({ items = held, class = class }, i) then out[#out + 1] = i.guid end end
  return table.concat(out, " ")
end
expect(goes(1, { 10 }) == "g10", "blue, five levels below the worn: goes", goes(1, { 10 }))
expect(goes(1, { 11, 3, 16 }) == "", "resistance, a higher level, purple: stay", goes(1, { 11, 3, 16 }))
expect(goes(1, { 12, 13 }) == "g13", "a warrior keeps his best shield", goes(1, { 12, 13 }))
expect(goes(8, { 12, 13 }) == "g12 g13", "a mage none", goes(8, { 12, 13 }))
expect(goes(8, { 8, 15 }) == "g8", "a mage keeps one second weapon, the better", goes(8, { 8, 15 }))
expect(goes(4, { 14, 15 }) == "g14", "a second copy is not that second weapon", goes(4, { 14, 15 }))
expect(goes(1, { 4, 5, 9 }) == "", "tool, trinket and a set's piece stay", goes(1, { 4, 5, 9 }))
if bad > 0 then error("failed: " .. bad) end
