-- A resident on watch puts on what is better in its bags before it takes the post again: Merdan stood by the inn of
-- Southshore with a chest piece of 567 armour in the bags and one of 235 on (27 Dec). resident.lua and combat.lua as
-- they are; the watch is a stand-in that always wants the tick, so this proves the order, not the watch.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

local INN = { entry = 2352, x = -857, y = -570, z = 11 }
-- As the client tells them (wb ctl merdan inventory, 27 Dec, 15:33).
local FACTS = {
  [7688] = { name = "Ironspine's Ribcage", class = 4, subclass = 3, inventory_type = 5, required_level = 30, item_level = 43, quality = 3, armor = 235, sell_price = 5320 },
  [13067] = { name = "Hydralick Armor", class = 4, subclass = 3, inventory_type = 5, required_level = 49, item_level = 54, quality = 3, armor = 567, sell_price = 25098 },
}
local function piece(guid, entry, worn, bag, slot)
  local f = FACTS[entry]
  return { guid = guid, entry = entry, name = f.name, worn = worn, bag = bag, slot = slot, count = 1, quality = f.quality, inventory_type = f.inventory_type,
           required_level = f.required_level, sell_price = f.sell_price, durability = 100, max_durability = 120 }
end
local old, new = piece("a311", 7688, true, 255, 4), piece("626172", 13067, false, 19, 10)
local items, equipped = { old, new }, {}
local none = function() end
wb = setmetatable({
  name = "Merdan",
  services = function(flags) if flags == 0x10000 then return { { entry = INN.entry, x = INN.x, y = INN.y, z = INN.z, distance = 20 } } end return {} end,
  creature = function() return { name = "Innkeeper Anderson" } end,
  home = function() return 0, INN.x, INN.y, INN.z, 1 end,
  item = function(entry) return FACTS[entry] end, items = function() return items end,
  equip = function(guid) equipped[#equipped + 1] = guid return true end,
  path = function(x, y, z) return { length = 20, points = { { x, y, z } }, partial = false } end,
  spellbook = function() return {} end, spell_count = function() return 0 end,
  sellers = function() return {} end, spawns = function() return {} end, cooldown = function() return 0 end,
  xp = function() return 0, 100 end, quest_givers = function() return {} end, mail = function() return {} end,
}, { __index = function() return none end })
memory = {}
assert(loadfile(BRAINS .. "/world/resident.lua"))()
local watched = 0
include("watch").step = function() watched = watched + 1 return true end
include("life").decide = none

local function tick(n, fight)
  decide({ tick = n, time = n / 4, guid = "00000000000001d7", map = 0, x = INN.x + 10, y = INN.y, z = 11, facing = 0, race = 1,
           health = 3000, max_health = 3000, power = 0, max_power = 100, power_type = 1, level = 51, class = 1,
           money = 0, free_slots = 23, items = items, units = {}, party = {}, errands = {}, presses = {}, auras = {}, quests = {}, objects = {},
           in_combat = fight or false, moving = false, move_remaining = 0, dead = false, ghost = false })
end
tick(1)
memory.resident.home_done = true
memory.resident.post = { due = false, takes = 0, skip = {}, checked = 0 }      -- the post is seen to
equipped, watched, memory.tried, memory.tries = {}, 0, nil, nil

for n = 100, 110 do tick(n, true) end
expect(#equipped == 0, "in a fight nobody dresses", #equipped)
watched = 0
for n = 200, 230 do tick(n) end
expect(#equipped == 1 and equipped[1] == new.guid, "on watch: the better chest piece is put on, asked once", #equipped)
expect(watched >= 29, "and the watch has every other tick", watched)
new.worn, new.bag, new.slot, old.worn, old.bag, old.slot = true, 255, 4, false, 19, 10
items = { new, old }
equipped, watched = {}, 0
for n = 1000, 1060 do tick(n) end
expect(#equipped == 0 and watched == 61, "once it is on, the old one is left in the bags and the watch goes on", #equipped .. " " .. watched)
if bad > 0 then error(bad .. " wrong") end
