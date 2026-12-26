-- A raider with more than 64 things: obs.items ends there, and what lies further back must count too.
-- (26 Dec: 38 of forty carried more; the gear past the 64th was not sold, arrows there not seen.)
memory = {}
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local BOW, ARROW, CLOTH, BELT = 1, 2, 3, 4
local FACTS = {
  [BOW] = { name = "Bow", class = 2, subclass = 2, inventory_type = 15, quality = 3, item_level = 60, sell_price = 9 },
  [ARROW] = { name = "Arrow", class = 6, subclass = 2, inventory_type = 24, quality = 1, required_level = 40 },
  [CLOTH] = { name = "Cloth", class = 7, subclass = 5, inventory_type = 0, quality = 1, sell_price = 9 },
  [BELT] = { name = "Grey Belt", class = 4, subclass = 4, inventory_type = 6, quality = 0, item_level = 50, sell_price = 9 },
}
local all, sold, listed = {}, {}, nil
all[1] = { entry = BOW, guid = "bow", worn = true, slot = 17, count = 1 }
for i = 2, 68 do all[i] = { entry = CLOTH, guid = "c" .. i, slot = i, count = 1 } end
all[69] = { entry = ARROW, guid = "arrows", slot = 3, count = 999 }
all[70] = { entry = BELT, guid = "belt", slot = 4, count = 1 }
wb = setmetatable({ log = function() end, item = function(e) return FACTS[e] end, items = function() return all end,
  vendor = function(g) listed = { npc = g } return true end, vendor_items = function() return listed end,
  sell = function(g) sold[#sold + 1] = g for i, v in ipairs(all) do if v.guid == g then table.remove(all, i) break end end return true end },
  { __index = function() return function() end end })
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua") or loadfile(BRAINS .. "/raid/" .. n .. ".lua"))() or true end
  return inc[n]
end
local function obs(tick)
  local first = {}
  for i = 1, 64 do first[i] = all[i] end
  return { tick = tick, time = tick / 4, items = first, class = 3, level = 61, party = {}, auras = {}, objects = {},
    units = { { guid = "v", npc_flags = 0x1080, distance = 3 } } }
end
local buffs, spare = include("raid/buffs"), include("raid/spare")
local what, n = buffs.low(obs(1))
expect(what == nil, "999 arrows, the 69th thing held: not short of arrows", tostring(what) .. " " .. tostring(n))
spare.order("sell")
for t = 2, 30 do spare.run(obs(t)) end
expect(#sold == 1 and sold[1] == "belt", "a grey belt, the 70th thing held: sold", table.concat(sold, " "))
if bad > 0 then error("failed: " .. bad) end
