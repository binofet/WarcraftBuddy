-- Drink bought leaves five slots for loot (Hoxtok, 2026-12-25 23:40:47).
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local free, held, DEW = 10, 0, 8766
wb = setmetatable({ name = "Hoxtok", log = none, kept = function() return nil end, spellbook = function() return {} end, spell_count = function() return 0 end,
  services = function() return {} end, spawns = function() return {} end, item_name = function() return "Dew" end,
  sellers = function(e) return e == DEW and { { entry = 77, item = DEW, map = 0, x = 0, y = 0, z = 0, distance = 2 } } or {} end,
  vendor_items = function() return { npc = "seller", items = { { entry = DEW, price = 200, stack = 5 } } } end,
  item = function(e) return e == DEW and { class = 0, subclass = 5, required_level = 45, use_spell = 1137 } or nil end,
  spell = function() return { name = "Drink", effects = { 6 }, auras = { 85 } } end,
  buy = function()
    if held % 20 == 0 then if free == 0 then return false end free = free - 1 end
    held = held + 5 return true
  end }, { __index = function() return none end })
local function shop(raider, slots, had, other)
  for k in pairs(inc) do inc[k] = nil end
  memory = {}
  local camp = include("camp")
  camp.keep_all, camp.run_drinks, free, held = raider, 130, slots, had
  for t = 1000, 1200 do
    if other and held >= 50 then camp.run_drinks = other end
    local items, n = {}, held
    while n > 0 do items[#items + 1] = { guid = "d" .. #items, entry = DEW, slot = #items, bag = 0, worn = false, count = math.min(n, 20), use_spell = 1137, required_level = 45 } n = n - 20 end
    wb.items = function() return items end
    camp.draw({ tick = t, time = t / 4, guid = "me", map = 0, x = 0, y = 0, z = 0, level = 60, class = 3, power_type = 0, max_power = 4000, power = 4000, money = 500000,
      free_slots = free, in_combat = false, moving = false, items = items, errands = {}, party = {}, auras = {}, bar = {},
      units = { { guid = "seller", entry = 77, distance = 2, dead = false, hostile = false } } })
  end
  return free, held
end
local f, h = shop(true, 10, 0)
expect(f == 5 and h >= 80, "a raider, ten free: five are left", f .. " free, " .. h)
f, h = shop(true, 4, 0)
expect(f == 2 and h == 40, "four free and dry: two stacks all the same", f .. " free, " .. h)
f, h = shop(true, 5, 60)
expect(f == 5 and h == 60, "five free and three stacks: none bought", f .. " free, " .. h)
f, h = shop(nil, 10, 0)
expect(f == 3 and h == 130, "a party of our own: a run's worth first", f .. " free, " .. h)
f, h = shop(nil, 30, 0)
expect(h == 260, "with room: twice a run's worth, as before", f .. " free, " .. h)
f, h = shop(nil, 30, 0, 80)
expect(h == 160, "a shorter dungeon named while buying: twice a run of that one", f .. " free, " .. h)
if bad > 0 then error("failed: " .. bad) end
