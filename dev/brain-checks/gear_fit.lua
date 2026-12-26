-- A piece is ordered from an artisan only if it betters what we wear by the rule that dresses us, and what the
-- bags hold. Four rogues and shamans in a Shepherd's Girdle, a Deviate Scale Belt in the bag, each ordered a
-- plainer belt (24 Dec). And an order whose parcel is on its way outlasts a long absence from the mailbox.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local function belt(level, armor, quality, needs) return { class = 4, subclass = 2, inventory_type = 6, item_level = level, armor = armor, quality = quality, required_level = needs or 0, sell_price = 9, stats = {} } end
local GIRDLE, DEVIATE, FINE, TORN = 3753, 6468, 4246, 1
local FACTS = { [GIRDLE] = belt(34, 56, 2), [DEVIATE] = belt(23, 51, 2, 18), [FINE] = belt(16, 40, 2, 11), [TORN] = belt(5, 9, 0) }
local lines = {}
local none = function() end
wb = setmetatable({ name = "Wearer", log = function(t) lines[#lines + 1] = t end, item = function(i) return FACTS[i] end, item_name = function(i) return "Item" .. i end,
  spell_count = function() return 1 end, spellbook = function() return { { name = "Leather" } } end, kept = function() return {} end, keep = function() return true end,
  posters = function() return {} end }, { __index = function() return none end })
wb.items = false
memory = {}
local errands = include("errands")
local tick = 1000
local function obs(worn, bag)
  tick = tick + 1
  local items = {}
  if worn then items[1] = { guid = "w", entry = worn, worn = true, bag = 255, slot = 5, count = 1, inventory_type = 6, quality = 2 } end
  if bag then items[#items + 1] = { guid = "b", entry = bag, worn = false, bag = 255, slot = 30, count = 1, inventory_type = 6, quality = 2 } end
  return { tick = tick, time = tick, guid = "1", level = 37, class = 4, items = items, money = 9000, map = 0, x = 0, y = 0, z = 0, power_type = 3, free_slots = 9,
           units = {}, objects = {}, party = {}, errands = {}, presses = {}, auras = {} }
end
expect(errands.betters(obs(GIRDLE), FINE) == nil, "no plainer belt than the one worn", "ordered")
expect(errands.betters(obs(TORN, DEVIATE), FINE) == nil, "nor than the one in the bag", "ordered")
expect(errands.betters(obs(nil, DEVIATE), FINE) == nil, "nor with none worn and a better one carried", "ordered")
expect(errands.betters(obs(TORN), FINE) == 5, "a better one is wanted", "refused")
expect(errands.betters(obs(TORN, TORN), FINE) == 5, "a poorer one in the bag does not matter", "refused")
-- What lies in the bags and is about to be put on is not for sale (resident.lua's lots, 26 Dec).
expect(errands.betters(obs(TORN, FINE), FINE, true) == 5, "a better one in our own bags is ours to wear", "for sale")
expect(errands.betters(obs(FINE, FINE), FINE, true) == nil, "but not a second of the one we wear", "kept")

local supply = include("supply")
local function left(stage, age)
  memory.supply = nil
  supply.open("gear")
  memory.supply.orders = { { kind = "gear", entry = FINE, count = 1, price = 218, seller = "tanner", at = 100000 - age, stage = stage } }
  local o = obs(GIRDLE)
  o.time = 100000
  supply.want(o, {})
  return #memory.supply.orders
end
expect(left("agreed", 3.2 * 3600) == 0, "promised three hours ago and never posted: given up", "kept")
expect(left("sent", 3.2 * 3600) == 1, "posted three hours ago: still awaited", "given up")
expect(left("sent", 25 * 3600) == 0, "posted a day ago: given up", "kept")
if bad > 0 then error(bad .. " wrong") end
