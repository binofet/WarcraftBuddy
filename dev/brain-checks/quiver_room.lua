-- dungeon/camp.lua: arrows with no free slot in the bags. They go onto a stack
-- begun; what the seller refuses ends the buying for ten minutes, it is not
-- asked four times a second (dg4h, Durtok, 2026-12-26 03:01).
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local BOW, ROUGH, DEW = 2504, 2512, 159
local held, room, buys, said
local INFO = { [BOW] = { class = 2, subclass = 2 }, [ROUGH] = { class = 6, subclass = 2, required_level = 1 },
               [DEW] = { class = 0, subclass = 5, required_level = 1, use_spell = 430 } }
local SELLS
wb = setmetatable({ name = "Durtok", log = function(s) said[#said + 1] = s end, kept = function() return nil end, spellbook = function() return {} end,
  spell_count = function() return 0 end, services = function() return {} end, spawns = function() return {} end, item_name = function() return "Thing" end,
  sellers = function(e) return e == SELLS and { { entry = 77, item = e, map = 1, x = 0, y = 0, z = 0, distance = 2 } } or {} end,
  vendor_items = function() return { npc = "seller", items = { { entry = SELLS, price = 10, stack = 200 } } } end,
  item = function(e) return INFO[e] end, spell = function() return { name = "Drink", effects = { 6 }, auras = { 85 } } end,
  buy = function() buys = buys + 1 if room >= 200 then room, held = room - 200, held + 200 end return true end }, { __index = function() return none end })
local function shop(what, class, had, left)
  for k in pairs(inc) do inc[k] = nil end
  memory, said, SELLS, held, room, buys = {}, {}, what, had, left, 0
  local camp = include("camp")
  for t = 1000, 1200 do
    local items = { { guid = "bow", entry = BOW, slot = 17, worn = true, count = 1 } }
    if held > 0 then items[2] = { guid = "s", entry = what, slot = 0, bag = 19, worn = false, count = held, use_spell = INFO[what].use_spell, required_level = 1 } end
    wb.items = function() return items end
    camp.draw({ tick = t, time = t / 4, guid = "me", map = 1, x = 0, y = 0, z = 0, level = 26, class = class, power_type = 0, max_power = 1000, power = 1000,
      money = 9000, free_slots = 0, in_combat = false, moving = false, items = items, errands = {}, party = {}, auras = {}, bar = {},
      units = { { guid = "seller", entry = 77, distance = 2, dead = false, hostile = false } } })
  end
end
shop(ROUGH, 3, 481, 519)
expect(held == 881, "full bags, 481 arrows on a stack of a thousand: two more bundles", held)
expect(buys <= 10 and #said <= 2, "then refused: over, not asked on and on", buys .. " presses, " .. #said .. " lines")
shop(ROUGH, 3, 1000, 0)
expect(held == 1000 and buys <= 7 and #said <= 2, "no room at all: tried, then over", buys .. " presses, " .. #said .. " lines")
shop(DEW, 8, 0, 0)
expect(buys == 0 and #said == 1, "water with full bags: over at once, said once", buys .. " presses, " .. #said .. " lines")
if bad > 0 then error("failed: " .. bad) end
