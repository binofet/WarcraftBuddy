-- Drink is sold as junk only above the mark it is bought to (Malfurion, 24
-- Dec): water.lua stocks 40 before a battleground, and junk sold any stack
-- that left 20, so Gorfay bought 20 waters and sold them back three times in
-- four seconds.
local inc = {}
function include(n)
  if inc[n] == nil then
    local f = loadfile(BRAINS .. "/world/" .. n .. ".lua") or assert(loadfile(BRAINS .. "/" .. n .. ".lua"))
    inc[n] = f()
  end
  return inc[n]
end
memory = {}
local ITEMS = { [159] = { name = "Refreshing Spring Water", class = 0, item_level = 5, required_level = 1, sell_price = 1, use_spell = 430 } }
local SPELLS = { [430] = { auras = { 85 }, points = { 25 } } }
local held = {}
wb = setmetatable({ log = function() end, name = "Gorfay", item = function(e) return ITEMS[e] end, spell = function(id) return SPELLS[id] end,
  items = function() return held end }, { __index = function() return function() end end })
local errands = include("errands")
local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local function stacks(n)
  held = {}
  for i = 1, n do held[i] = { guid = "s" .. i, entry = 159, count = 20, worn = false, bag = 1, slot = i, sell_price = 1, quality = 1 } end
  return held
end
local function obs(class)
  return { tick = 100, map = 0, x = 0, y = 0, z = 0, level = 36, class = class or 9, money = 300, items = held, units = {}, objects = {},
           quests = {}, party = {}, auras = {}, presses = {}, errands = {}, free_slots = 10 }
end
memory.water_mode = "battleground"           -- been in one: 40 held
stacks(2)
expect(not errands.junk(obs(), held[1]), "40 held, 40 wanted: no stack is junk", "sold")
stacks(3)
expect(errands.junk(obs(), held[1]), "60 held, 40 wanted: a stack of 20 is", "kept")
memory.water_mode = nil                      -- the world, a seller near: 20 wanted
memory.errands = { npcs = { [1] = { entry = 1, map = 0, x = 50, y = 0, z = 0, met = true, stock = { drink = { entry = 159, price = 25 } } } } }
stacks(2)
expect(errands.junk(obs(), held[1]), "the world, 40 held: a stack of 20 is, as before", "kept")
stacks(1)
expect(not errands.junk(obs(), held[1]), "the world, 20 held: kept", "sold")
expect(errands.junk(obs(1), held[1]), "a warrior drinks no mana: sold, as before", "kept")
memory.errands = { npcs = {} }               -- no seller known within 400 yd: 30 wanted
stacks(2)
expect(not errands.junk(obs(), held[1]), "the world, no seller near, 40 held: 30 wanted, kept", "sold")
if bad > 0 then error(bad .. " wrong", 0) end
