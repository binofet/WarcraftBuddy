-- A bigger bag goes on in the place of the smallest, and a bag there is no
-- place for goes to the vendor (dungeon/bags.lua, camp.lua; the Alliance 24s'
-- mage, 2026-12-25 21:33: a sack of ten carried beside two pouches of six).
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local put, items
memory = {}
wb = setmetatable({ items = function() return items end, log = function() end, item = function() return { class = 1 } end,
  equip = function(g, slot) put[#put + 1] = g .. ":" .. tostring(slot) return true end }, { __index = function() return function() end end })
local POUCH, RED, SACK, QUIVER = 4496, 2657, 5575, 2101
local function bag(entry, where, slot, guid) return { guid = guid, entry = entry, name = guid, inventory_type = 18, bag = where, slot = slot, count = 1, sell_price = 100, quality = 1 } end
local camp = include("camp")
local function room(tick) put = {} camp.room({ tick = tick, in_combat = false, free_slots = 1, items = items, units = {}, level = 25 }) return table.concat(put, " ") end
local function worn(a, b, c, d) return { bag(a, 255, 19, "w19"), bag(b, 255, 20, "w20"), bag(c, 255, 21, "w21"), bag(d, 255, 22, "w22") } end

items = worn(RED, RED, POUCH, POUCH)
items[5] = bag(SACK, 20, 0, "sack")
expect(room(3) == "sack:21", "a sack of ten for a pouch of six", room(3))
expect(room(11) == "", "asked once, not again at the next look", room(11))
expect(room(14411) == "sack:21", "but after an hour", "nothing")
memory = {}
items = worn(RED, RED, POUCH, RED)
items[5] = bag(SACK, 21, 0, "sack")
expect(room(3) == "sack:19", "never for the bag it lies in", room(3))
memory = {}
items = worn(QUIVER, RED, RED, RED)
items[5] = bag(RED, 255, 23, "red")
expect(room(3) == "", "no bigger than what is on: stays as it is; a quiver is left alone", room(3))
memory = { rebagged = 7 }
items = worn(RED, RED, POUCH, POUCH)
items[5] = bag(SACK, 20, 0, "sack")
expect(room(3) == "sack:21", "memory of another shape: no fault", "nothing")
local spare = include("bags").spare
items = worn(RED, RED, SACK, SACK)
items[5] = bag(POUCH, 255, 23, "pouch")
expect(spare(items) and spare(items).guid == "pouch", "a pouch with four bigger on: for the vendor", "kept")
items[5] = bag(SACK, 255, 23, "sack")
expect(not spare(items), "one bigger than a bag that is on: kept", "sold")
items = { bag(RED, 255, 19, "w19"), bag(POUCH, 255, 23, "pouch") }
expect(not spare(items), "a place still free: kept", "sold")
if bad > 0 then error("failed: " .. bad) end
