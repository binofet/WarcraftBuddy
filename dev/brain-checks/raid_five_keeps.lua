-- The raid's fives on the dungeon policy sell, throw away and put on nothing:
-- a raider's bags hold what is worn against one boss (Uther's forty,
-- 2026-12-25). A party of our own does all three, as before.
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local KINDS = { [1] = { class = 2, dps = 40, item_level = 60 }, [2] = { class = 2, dps = 50, item_level = 70 }, [3] = { class = 4, item_level = 80, armor = 2000 },
                [4] = { class = 7, item_level = 1 }, [5] = { class = 2, dps = 1, item_level = 1 } }
local sold, worn, destroyed
local function load_as(name)
  sold, worn, destroyed = 0, 0, 0
  for k in pairs(inc) do inc[k] = nil end
  wb = setmetatable({ name = name, log = none, kept = function() return nil end, spellbook = function() return {} end, spell_count = function() return 0 end,
    services = function() return { { entry = 77, x = 0, y = 0, z = 0, distance = 2 } } end, sellers = function() return {} end, spawns = function() return {} end,
    item = function(e) return KINDS[e] end, vendor_items = function() return { npc = "smith", items = {} } end,
    sell = function() sold = sold + 1 return true end, equip = function() worn = worn + 1 return true end, destroy = function() destroyed = destroyed + 1 return true end },
    { __index = function() return none end })
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  return include("camp")
end
local function obs(t)
  return { tick = t, time = t / 4, guid = "0000000000000300", map = 0, x = 0, y = 0, z = 0, level = 60, class = 1, money = 100, free_slots = 1, in_combat = false, moving = false,
    errands = {}, party = {}, auras = {}, units = { { guid = "smith", entry = 77, name = "Smith", distance = 2, hostile = false, dead = false, npc_flags = 4224 } },
    items = {
      { guid = "a", entry = 1, slot = 15, bag = 255, worn = true, inventory_type = 13, required_level = 60, sell_price = 500, durability = 5, max_durability = 100 },
      { guid = "b", entry = 2, slot = 1, bag = 0, worn = false, inventory_type = 13, required_level = 60, sell_price = 500, quality = 4, count = 1 },
      { guid = "c", entry = 3, slot = 2, bag = 0, worn = false, inventory_type = 14, required_level = 60, sell_price = 500, quality = 4, count = 1 },
      { guid = "d", entry = 4, slot = 3, bag = 0, worn = false, inventory_type = 0, required_level = 0, sell_price = 400, quality = 2, count = 1 },
      { guid = "e", entry = 5, slot = 4, bag = 0, worn = false, inventory_type = 13, required_level = 1, sell_price = 5, quality = 1, count = 1 } } }
end
local function through(name)
  local camp = load_as(name)
  for t = 1000, 1100 do
    local o = obs(t)
    wb.items = function() return o.items end
    camp.dress(o) camp.shield(o) camp.room(o) camp.trade(o, true)
  end
  return string.format("sold %d, put on %d, thrown away %d", sold, worn, destroyed), sold, worn, destroyed
end
local said, s, w, d = through("Hoxdan")
expect(s == 0 and w == 0 and d == 0, "a raider at a smith with full bags: nothing sold, put on or thrown away", said)
expect(memory.gear_kept == true, "nor dressed by combat.lua", memory.gear_kept)
expect(memory.traded ~= nil, "and still mended", "no trade ended")
said, s, w, d = through("Degdan")
expect(s > 0 and w > 0 and d > 0 and memory.gear_kept == nil, "a party of our own does all three", said)
if bad > 0 then error("failed: " .. bad) end
