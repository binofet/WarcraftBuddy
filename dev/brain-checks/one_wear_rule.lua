-- One rule for what is better to wear: errands (wear, sell, buy, orders) and
-- combat.gear_up ask class.gain, so they never undo each other. (24 Dec: rogues
-- put a Shepherd's Girdle on by item level, and a Deviate Scale Belt back on by
-- the stat score, every five minutes.)
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local GIRDLE, DEVIATE = 3753, 6468
local FACTS = {   -- stats by the server's types: 7 stamina, 5 intellect, 3 agility, 31 hit
  [GIRDLE] = { class = 4, subclass = 2, inventory_type = 6, item_level = 34, armor = 56, quality = 2, sell_price = 9, stats = { [7] = 5, [5] = 5 } },
  [DEVIATE] = { class = 4, subclass = 2, inventory_type = 6, item_level = 23, armor = 51, quality = 2, required_level = 18, sell_price = 9, stats = { [7] = 3, [3] = 4, [31] = 1 } },
}
local equipped
local none = function() end
wb = setmetatable({ name = "Wearer", item = function(i) return FACTS[i] end, item_name = function(i) return "Item" .. i end,
  spell_count = function() return 1 end, spellbook = function() return { { name = "Leather" } } end, kept = function() return {} end, keep = function() return true end,
  posters = function() return {} end, equip = function(g) equipped = g return true end }, { __index = function() return none end })
wb.items = false
memory = {}
local errands, combat = include("errands"), include("combat")
local function obs(worn, bag)
  return { tick = 1000, time = 250, guid = "1", level = 39, class = 4, money = 9000, map = 0, x = 0, y = 0, z = 0, power_type = 3, free_slots = 9,
           units = {}, objects = {}, party = {}, errands = {}, presses = {}, auras = {}, in_combat = false,
           items = { { guid = "w", entry = worn, worn = true, bag = 255, slot = 5, count = 1, inventory_type = 6, quality = 2 },
                     { guid = "b", entry = bag, worn = false, bag = 0, slot = 30, count = 1, inventory_type = 6, quality = 2 } } }
end
local function errands_wants(o, entry) return errands.score(entry, o) > (FACTS[entry].sell_price or 0) end
local function gear_up(o) memory, equipped = {}, nil combat.gear_up(o) return equipped == "b" end

local o = obs(GIRDLE, DEVIATE)
expect(errands_wants(o, DEVIATE) and gear_up(o), "a rogue in a Shepherd's Girdle: both put the Deviate Scale Belt on", tostring(errands_wants(o, DEVIATE)))
o = obs(DEVIATE, GIRDLE)
expect(not errands_wants(o, GIRDLE), "in the Deviate Scale Belt: errands never puts the Girdle back on", "it would")
expect(not gear_up(o), "nor does gear_up", "it would")
if bad > 0 then error(bad .. " wrong") end
