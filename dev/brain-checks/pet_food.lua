-- A hunter feeds its pet only what that kind of pet eats: a cat is given meat,
-- never the water, juice or cheese in the bags, and nothing far below its level.
local inc
function include(n) if inc[n] == nil then inc[n] = assert(loadfile(BRAINS.."/"..n..".lua"))() end return inc[n] end
local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local function run(family, bag, pet_level)
  inc, memory = { bars = false }, {}
  local fed = {}
  local none = function() return nil end
  local names = { [201] = "Feed Pet" }
  local levels = { [117] = 5, [3770] = 25, [1707] = 35, [1645] = 45, [3771] = 35, [159] = 1 }
  wb = setmetatable({
    spell_count = function() return 1 end, spellbook = function() return { { id = 201, name = "Feed Pet", level = 10 } } end,
    spell = function(i) return names[i] and { name = names[i], cost = 0, cost_percent = 0, power_type = 0, cooldown = 0, cast_time = 0,
                                              range = 30, range_friend = 40, range_min = 0, effects = { 0, 0, 0 }, points = { 0, 0, 0 }, auras = { 0, 0, 0 } } end,
    creature = function() return { family = family, type = 1, tameable = true, rank = 0 } end,
    pet = function() return "pet", 1 end, combo_points = function() return 0 end, cooldown = function() return 0 end,
    mounted = function() return false end, auras = function() return {} end, spawns = none,
    item = function(e) return { class = 0, subclass = 5, item_level = levels[e], name = "food " .. e } end,
    cast = function(_, guid) fed[#fed + 1] = guid return #fed end,
  }, { __index = function() return none end })
  local class = include("class")
  local items = {}
  for i, e in ipairs(bag) do items[i] = { guid = "item" .. e, entry = e, count = 5, worn = false, bag = 255, slot = 22 + i } end
  wb.inventory = function() return items end
  for t = 1, 40 do
    class.pet_errand({ guid = "me", class = 3, tick = t, time = t / 4, level = 30, health = 900, max_health = 900, power = 900, max_power = 900,
      power_type = 0, base_mana = 600, x = 0, y = 0, z = 0, in_combat = false, moving = false, auras = {}, presses = {}, items = items, inventory = items,
      units = { { guid = "pet", entry = 7, level = pet_level, health = 500, max_health = 500, dead = false, x = 1, y = 0, z = 0, distance = 1, bearing = 0 } } })
  end
  return table.concat(fed, " ")
end
local got = run(2, { 1645, 1707, 3770, 159 }, 28)
expect(got:find("item3770") and not got:find("item1645") and not got:find("item1707") and not got:find("item159"), "a cat: the meat, not juice, cheese or water", got)
got = run(12, { 3770, 1707 }, 28)
expect(got:find("item1707") and not got:find("item3770"), "a tallstrider: the cheese, not the meat", got)
got = run(2, { 117 }, 28)
expect(got == "", "a cat of 28: not jerky of level 5", got)
local food = include("petfood")
expect(food.eats(2, 20, 159, 1) == false and food.eats(nil, 20, 3770, 25) == nil, "water is never food; an unknown kind: cannot say")
assert(bad == 0, "failed: " .. bad)
