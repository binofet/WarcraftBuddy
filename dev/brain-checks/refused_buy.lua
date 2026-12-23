-- A drink we cannot pay for is given up after a few refusals, and not asked
-- for again at once; one we can pay for is bought until we have enough.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local function scene(sells)
  local held, buys = 20, 0
  local bags = function() return { { entry = 8766, count = held, use_spell = 900, required_level = 45, slot = 23, bag = 255, worn = false } } end
  wb = setmetatable({
    item = function(id) return { entry = id, class = 0, subclass = 5, level = 45, required_level = 45, name = "Dew" } end,
    spell = function() return { auras = { 85, 0, 0 } } end,
    items = bags,
    item_name = function() return "Dew" end,
    sellers = function() return { { entry = 7, x = 0, y = 0, z = 0 } } end,
    vendor_items = function() return { npc = "f130000000000007" } end,
    buy = function() buys = buys + 1 if sells then held = held + 5 end return true end,
  }, { __index = function() return none end })
  memory = {}
  local camp = assert(loadfile(BRAINS .. "/dungeon/camp.lua"))()
  for tick = 1, 400 do
    camp.draw({ tick = tick, time = tick / 4, guid = "1", class = 2, level = 60, x = 0, y = 0, z = 0, map = 0, money = 1045, free_slots = 40, power_type = 0,
      power = 100, max_power = 100, health = 1, max_health = 1, in_combat = false, moving = false, items = bags(), errands = {}, auras = {}, party = {}, presses = {},
      units = { { guid = "f130000000000007", entry = 7, dead = false, distance = 2 } } })
  end
  return buys, held
end
local buys = scene(false)
expect(buys > 0 and buys <= 8, "a refused drink is given up", buys)
local n, held = scene(true)
expect(held >= 80, "one that is sold is bought to twice a run's worth", held .. " after " .. n)
if bad > 0 then error("failed: " .. bad) end
