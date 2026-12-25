-- A hunter keeps food its pet eats (Thrall, 24 Dec: 105 of 200 pets at the
-- lowest happiness; nobody bought what they eat). Ten at least, up to twenty,
-- bought with the ordinary food; not sold as junk; one kind for both where it
-- can be; the pet's family kept for when no pet is in sight.
local inc = {}
function include(n)
  if inc[n] == nil then
    local f = loadfile(BRAINS .. "/world/" .. n .. ".lua") or assert(loadfile(BRAINS .. "/" .. n .. ".lua"))
    inc[n] = f()
  end
  return inc[n]
end
memory = {}
local petfood = include("petfood")
local MEAT, BREAD
for e, k in pairs(petfood.KIND) do
  if k == 1 and (not MEAT or e < MEAT) then MEAT = e end
  if k == 4 and (not BREAD or e < BREAD) then BREAD = e end
end
local ITEMS = {
  [MEAT] = { name = "Meat", class = 0, subclass = 5, item_level = 25, required_level = 15, sell_price = 5, use_spell = 1 },
  [BREAD] = { name = "Bread", class = 0, subclass = 5, item_level = 25, required_level = 15, sell_price = 5, use_spell = 1 },
}
local SPELLS = { [1] = { auras = { 84 }, points = { 20 } } }
local held, kept, pet_out, buys = {}, {}, true, {}
local function bags()
  local out = {}
  for e, n in pairs(held) do out[#out + 1] = { entry = e, count = n, guid = "i" .. e, worn = false, bag = 0, slot = 1, quality = 1, sell_price = 5 } end
  return out
end
wb = setmetatable({ log = function() end, name = "Duntok",
  item = function(e) return ITEMS[e] end, spell = function(id) return SPELLS[id] end, items = bags,
  pet = function() if pet_out then return "pet", 1 end end,
  creature = function(e) return e == 99 and { family = 1 } or nil end,      -- a wolf: meat only
  keep = function(k) kept = k return true end, kept = function() return kept end,
  buy = function(e, n) buys[#buys + 1] = { entry = e, n = n } return true end },
  { __index = function() return function() end end })
local errands = include("errands")
local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local function obs(t, class)
  return { guid = "me", map = 0, x = 0, y = 0, z = 0, tick = t, level = 30, class = class or 3, money = 100000, health = 100, max_health = 100,
           power = 100, max_power = 100, power_type = 0, units = pet_out and { { guid = "pet", entry = 99, level = 30, hostile = false, distance = 2 } } or {},
           objects = {}, auras = {}, quests = {}, items = bags(), free_slots = 30, party = {}, presses = {}, in_combat = false, moving = false }
end

-- The pet in sight: its family and level, kept for later.
local d = errands.pet_diet(obs(1))
expect(d and d.family == 1 and d.level == 30, "a wolf of 30 in sight: its diet known", d and d.family)
expect(type(kept.errands) == "table" and kept.errands.pet and kept.errands.pet.family == 1, "the family kept across restarts", kept.errands and kept.errands.pet)
-- Mounted after a restart (memory gone): the kept family still counts.
memory, pet_out = {}, false
d = errands.pet_diet(obs(2))
expect(d and d.family == 1, "no pet in sight after a restart: the kept family", d and d.family)
-- No pet food: food needed; not a hunter: not for this.
held = { [BREAD] = 10 }
local n = errands.needs(obs(3), {})
expect(n.food ~= nil, "a hunter with bread but nothing its wolf eats: food needed", n.food)
memory, kept = {}, {}
n = errands.needs(obs(4, 1), {})
expect(n.food == nil, "a warrior with ten bread: no food needed", n.food)
-- At the vendor: meat for the wolf, not the bread, as many as reach twenty.
memory, pet_out, kept, held = {}, true, {}, {}
local npc = { entry = 1 }
errands.take_stock(obs(5), npc, { items = { { entry = BREAD, price = 10, stack = 5 }, { entry = MEAT, price = 25, stack = 5 } } })
local item = errands.offer(obs(6), npc, "food")
expect(item and item.entry == MEAT, "a vendor with bread and meat: the meat the wolf eats", item and item.entry)
memory.errands = memory.errands or {}
local job = { entry = 1, wanted = { food = "strong" } }
memory.errands.job = job
errands.buy_goods(obs(100), job, npc)
expect(buys[1] and buys[1].entry == MEAT and buys[1].n == 4, "bought four stacks of five: twenty for the pet", buys[1] and (buys[1].entry .. " x" .. buys[1].n))
-- Not sold: the pet's food under twenty; spare above it may go.
held = { [MEAT] = 15 }
local meat = bags()[1]
expect(errands.junk(obs(200), meat, {}) == false, "fifteen meat, the wolf's food: not junk")
-- A bread seller, a wolf, twenty bread of our own: nothing bought, and the
-- pet's need rests half an hour (Thrall's case: Gorfay's water again).
memory, pet_out, kept, buys = {}, true, {}, {}
held = { [BREAD] = 20 }
local bakery = { entry = 2 }
errands.take_stock(obs(300), bakery, { items = { { entry = BREAD, price = 10, stack = 5 } } })
memory.errands = memory.errands or {}
local visit = { entry = 2, wanted = { food = "strong" } }
memory.errands.job = visit
for t = 400, 440 do errands.buy_goods(obs(t), visit, bakery) end
expect(#buys == 0, "bread seller, wolf, twenty bread: nothing bought", #buys)
n = errands.needs(obs(500), {})
expect(n.food == nil, "after that visit: no food need for the pet", n.food)
n = errands.needs(obs(440 + 7300), {})
expect(n.food ~= nil, "half an hour later: the pet's need back", n.food)
-- A bread seller, a wolf, no food at all: bread bought for ourselves, once.
memory, kept, buys, held = {}, {}, {}, {}
errands.take_stock(obs(600), bakery, { items = { { entry = BREAD, price = 10, stack = 10 } } })
memory.errands = { job = { entry = 2, wanted = { food = "urgent" } } }
local v2 = memory.errands.job
for t = 700, 760 do
  for _, b in ipairs(buys) do if not b.seen then b.seen, held[BREAD] = true, (held[BREAD] or 0) + 10 * b.n end end
  errands.buy_goods(obs(t), v2, bakery)
end
expect(#buys == 1 and buys[1].entry == BREAD, "bread seller, wolf, no food: bread bought once, for us", #buys)
-- At a smith for a repair: the pet's need does not rest.
memory, kept, buys, held = {}, {}, {}, { [BREAD] = 20 }
local smith = { entry = 3, mends = true }
memory.errands = { job = { entry = 3, wanted = { repair = "strong" } } }
errands.buy_goods(obs(900), memory.errands.job, smith)
n = errands.needs(obs(950), {})
expect(n.food ~= nil, "a repair at a smith: the pet's food need stays", n.food)
-- Looted meat counts: twelve in the bags, no trip for the pet.
memory, kept, buys, pet_out = {}, {}, {}, true
held = { [MEAT] = 12 }
n = errands.needs(obs(3000), {})
expect(n.food == nil or n.food == "weak", "twelve looted meat: the pet needs no trip", n.food)
-- The butcher is the ninth trader: found by its stock, and preferred to the
-- baker nearer by; the baker alone still serves when no butcher is known.
do
  memory, kept, buys, held = {}, {}, {}, {}
  local asked = {}
  wb.services = function(flags, class, max)
    asked[#asked + 1] = max
    if max == 24 then return { { entry = 77, x = 150, y = 0, z = 0, distance = 150, npc_flags = 0x80, faction = 68 } } end
    return {}
  end
  wb.vendor_stock = function(entry) return entry == 77 and { MEAT } or entry == 2 and { BREAD } or {} end
  local o = obs(4000)
  errands.needs(o, {})                                   -- the state made
  local m = memory.errands
  m.npcs = m.npcs or {} m.bad = m.bad or {}
  m.npcs[2] = { entry = 2, map = 0, x = 20, y = 0, z = 0, sells = true }
  errands.take_stock(o, m.npcs[2], { items = { { entry = BREAD, price = 10, stack = 5 } } })
  expect(errands.serves_for(o, m.npcs[2], "food") == true, "no butcher known: the baker serves (our own food is short)")
  errands.look_up(o, m)
  expect(m.npcs[77] ~= nil, "short of pet food, no seller known: the butcher found among 24 by its stock", tostring(asked[#asked]))
  errands.take_stock(o, m.npcs[77], { items = { { entry = MEAT, price = 25, stack = 5 } } })
  local s = errands.pet_seller(o)
  expect(s and s.entry == 77, "the butcher is the pet's seller", s and s.entry)
  expect(errands.serves_for(o, m.npcs[2], "food") == false and errands.serves_for(o, m.npcs[77], "food") == true,
         "a butcher within 200 yd: the baker no longer serves a hunter short of pet food")
  -- Honest count: at the baker with our own food short, bread is bought and the line still said.
  local lines = {}
  wb.log = function(l) lines[#lines + 1] = l end
  m.npcs[77] = nil
  local job = { entry = 2, wanted = { food = "urgent" } }
  m.job = job
  for t = 4100, 4160 do
    for _, b in ipairs(buys) do if not b.seen then b.seen, held[BREAD] = true, (held[BREAD] or 0) + 10 * b.n end end
    errands.buy_goods(obs(t), job, m.npcs[2])
  end
  local said = false
  for _, l in ipairs(lines) do if l:find("nothing here the pet eats", 1, true) then said = true end end
  expect(#buys >= 1 and said, "bread bought for ourselves, and the line said all the same", #buys)
  wb.log = function() end
end
-- pet_seller is worked out once a tick (Muradin: choose() asks it for every
-- trader): a hundred asks on one tick walk the traders once.
do
  local o = obs(9000)
  local walks, was = 0, wb.item
  errands.pet_seller(o)
  wb.item = function(e) walks = walks + 1 return was(e) end
  for _ = 1, 100 do errands.pet_seller(o) end
  wb.item = was
  expect(walks == 0, "a hundred asks on one tick: no trader walked again", walks)
end
-- Counted and bought by the food's item level against the pet's level: a
-- wolf of 30 with twenty of a meat of item level 17 (a quarter of a meal
-- each) holds four meals, and at the counter takes the meat of 25.
do
  local LOW
  for e, k in pairs(petfood.KIND) do if k == 1 and e ~= MEAT and (not LOW or e < LOW) then LOW = e end end
  ITEMS[LOW] = { name = "Old Meat", class = 0, subclass = 5, item_level = 17, required_level = 5, sell_price = 2, use_spell = 1 }
  memory, kept, buys, pet_out = {}, {}, {}, true
  held = { [LOW] = 20 }
  local o = obs(12000)
  expect(errands.pet_stock(o) == 4, "twenty of a food that gives a quarter: four meals", errands.pet_stock(o))
  held = { [LOW] = 20, [MEAT] = 6 }
  o = obs(12001)
  expect(errands.pet_stock(o) == 10, "with six whole ones: ten", errands.pet_stock(o))
  held = { [BREAD] = 20 }
  o = obs(12002)
  errands.needs(o, {})
  local npc = { entry = 5, map = 0, x = 3, y = 0, z = 0, sells = true }
  errands.take_stock(o, npc, { items = { { entry = LOW, price = 5, stack = 5 }, { entry = MEAT, price = 60, stack = 5 } } })
  local it = errands.offer(o, npc, "food")
  expect(it and it.entry == MEAT, "at the counter: the meat of item level 25, not the cheap one of 17", it and it.entry)
end
-- Ground closed to us (errands.closed, set by life.lua): no trader in it is
-- gone to, but one we stand beside is used.
do
  memory, kept, buys, pet_out = {}, {}, {}, false
  held = {}
  local o = obs(20000, 1)
  errands.needs(o, {})
  local m = memory.errands
  m.npcs, m.bad = {}, m.bad or {}
  m.npcs[7] = { entry = 7, map = 0, x = 100, y = 0, z = 0, sells = true, grocer = true }
  errands.take_stock(o, m.npcs[7], { items = { { entry = BREAD, price = 10, stack = 5 } } })
  local got = errands.choose(o, { food = "urgent" })
  expect(got and got.entry == 7, "open ground: the baker 100 yd off is chosen", got and got.entry)
  errands.closed = function(_, place) return place.x > 50 end
  expect(errands.choose(o, { food = "urgent" }) == nil, "its ground closed to us: not gone to, short for the hour")
  errands.closed = function() return true end
  m.npcs[7].x = 20
  got = errands.choose(o, { food = "urgent" })
  expect(got and got.entry == 7, "closed, but we stand 20 yd from it: used", got and got.entry)
  errands.closed = nil
end
-- The pet's seller in closed ground is no seller (Muradin, #623): a hunter
-- with empty bags, a baker 100 yd off in open ground and a butcher 150 yd
-- off in closed ground goes to the baker, not hungry for the hour.
do
  memory, kept, buys, pet_out = {}, {}, {}, true
  held = {}
  local o = obs(30000)
  errands.needs(o, {})
  local m = memory.errands
  m.npcs, m.bad = {}, m.bad or {}
  m.npcs[7] = { entry = 7, map = 0, x = 100, y = 0, z = 0, sells = true, grocer = true }
  m.npcs[8] = { entry = 8, map = 0, x = 0, y = 150, z = 0, sells = true, grocer = true }
  errands.take_stock(o, m.npcs[7], { items = { { entry = BREAD, price = 10, stack = 5 } } })
  errands.take_stock(o, m.npcs[8], { items = { { entry = MEAT, price = 25, stack = 5 } } })
  local got = errands.choose(o, { food = "urgent" })
  expect(got and got.entry == 8, "open ground: the butcher, for the pet", got and got.entry)
  errands.closed = function(_, place) return place.y > 50 end
  o = obs(30001)
  expect(errands.pet_seller(o) == nil, "the butcher's ground closed: no pet seller known")
  got = errands.choose(o, { food = "urgent" })
  expect(got and got.entry == 7, "and the baker serves our own hunger", got and got.entry)
  errands.closed = nil
end
if bad > 0 then error(bad .. " wrong") end
