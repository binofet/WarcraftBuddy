-- An artisan's work besides gathering (artisan_work.lua): brews what it holds
-- the herbs and vials for, counts only its own make as stock, buys the vials
-- it is held up by, trains a profession at its cap, sells greys and nothing
-- else, sees all it holds, and goes for the plants its potions lack.
local inc = {}
inc.combat = { fight = function() end }
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

local NAMES = { [785] = "Mageroyal", [3820] = "Stranglekelp", [3371] = "Empty Vial", [3385] = "Lesser Mana Potion", [2450] = "Briarthorn",
                [2453] = "Bruiseweed", [3372] = "Leaded Vial", [929] = "Healing Potion", [8079] = "Conjured Crystal Water", [2901] = "Mining Pick" }
local bag, money, skills = {}, 250000, {}
local casts, sold, bought, learned, moves, thrown, said, kept = {}, {}, {}, {}, {}, {}, {}, {}
local recipes = {
  { spell = 3173, makes = 3385, reagents = { { item = 785, count = 1 }, { item = 3820, count = 1 }, { item = 3371, count = 1 } } },
  { spell = 3447, makes = 929, reagents = { { item = 2453, count = 1 }, { item = 2450, count = 1 }, { item = 3372, count = 1 } } },
}
local spawns = {}
local TRAINER, VENDOR = { entry = 11, guid = "t", distance = 3 }, { entry = 12, guid = "v", distance = 3 }
local shown, lessons
local none = function() end
wb = setmetatable({
  name = "Brewer", log = function(t) said[#said + 1] = t end,
  items = function() return bag end, item_name = function(i) return NAMES[i] end,
  recipes = function() return recipes end, skills = function() return skills end,
  cast = function(id) casts[#casts + 1] = id return true end,
  move_to = function(x, y) moves[#moves + 1] = { x = x, y = y } return true end,
  destroy = function(g) thrown[#thrown + 1] = g return true end,
  kept = function() return kept end, keep = function(k) kept = k return true end,
  services = function(flag) return flag == 0x40 and { { entry = 11, x = 30, y = 0, z = 0 } } or { { entry = 12, x = 40, y = 0, z = 0 } } end,
  sellers = function(i) return (i == 3371 or i == 3372) and { { entry = 12, x = 40, y = 0, z = 0 } } or {} end,
  creature = function(e) return { subname = e == 11 and "Herbalism Trainer" or "Trade Supplies" } end,
  vendor = function(g) shown = { npc = g, items = { { entry = 3371, price = 4, stack = 1, available = 0 } } } return true end,
  vendor_items = function() return shown end,
  trainer = function(g) lessons = { npc = g, spells = { { spell = 2372, name = "Journeyman Herbalist", state = "available", cost = 500 } } } return true end,
  trainer_spells = function() return lessons end,
  learn = function(id) learned[#learned + 1] = id return true end,
  buy = function(e, n) bought[#bought + 1] = { e, n } return true end,
  sell = function(g) sold[#sold + 1] = g return true end,
  object = function(e) return e == 1621 and { name = "Briarthorn" } or e == 1618 and { name = "Peacebloom" } or nil end,
  object_spawns = function(e) return spawns[e] or {} end,
  ground_levels = function() return 10, 12 end, xp = function() return 0, 1000 end,
}, { __index = function() return none end })
memory = {}
local artisan = include("artisan")
artisan.input("artisan on")
expect(kept.artisan and kept.artisan.on, "the switch is kept", "")

local tick = 0
local function step(extra)
  tick = tick + 1
  local o = { tick = tick, time = 1000 + tick / 4, guid = "1", race = 1, level = 56, map = 0, x = 0, y = 0, z = 0, free_slots = 30,
              objects = {}, units = {}, party = {}, items = {}, errands = {}, money = money }
  for k, v in pairs(extra or {}) do o[k] = v end
  return artisan.step(o)
end
local function put(entry, n, quality)
  for _, i in ipairs(bag) do if i.entry == entry then i.count = i.count + n return end end
  bag[#bag + 1] = { guid = "g" .. entry, entry = entry, count = n, name = NAMES[entry], quality = quality or 1, sell_price = 5 }
end
local function count(entry) for _, i in ipairs(bag) do if i.entry == entry then return i.count end end return 0 end

-- Brewing: one at a time, each counted when it is in the bags.
put(785, 3) put(3820, 2) put(3371, 2) put(3385, 7)          -- the seven are the party's
expect(step() and casts[1] == 3173, "herbs and vial in hand: brews", casts[1])
for _ = 1, 8 do step() end
expect(#casts == 1, "and waits for it", #casts)
put(3385, 1) put(785, -1) put(3820, -1) put(3371, -1)
for _ = 1, 4 do step() end
expect(memory.artisan.made[3385] == 1 and #casts == 2, "one of our own, the seven not counted; the next begins", memory.artisan.made[3385])
put(3385, 1) put(785, -1) put(3820, -1) put(3371, -1)
for _ = 1, 50 do step() end
expect(kept.artisan.made[3385] == 2, "what is ours is kept", kept.artisan.made[3385])
expect(#casts == 2, "no herbs left: no more pressing", #casts)

-- One brewed from a lesser one of our own uses it up; a name the client lacks comes from the recipe.
do
  local before = recipes
  recipes = { { spell = 2337, name = "Lesser Healing Potion", makes = 858, reagents = { { item = 118, count = 1 }, { item = 2450, count = 1 } } } }
  casts, bag, memory.artisan.made[118], memory.artisan.brew = {}, {}, 1, nil
  put(118, 1) put(2450, 1)
  step() step()
  put(858, 1) put(118, -1) put(2450, -1)
  step()
  expect(memory.artisan.made[858] == 1 and memory.artisan.made[118] == 0, "a potion brewed from our own lesser one uses it up", memory.artisan.made[118])
  expect(string.find(table.concat(said, "\n"), "made 1 Lesser Healing Potion", 1, true), "and is named, even before the client knows the item", said[#said])
  recipes = before
end

-- A potion that never comes rests after three tries.
casts, bag = {}, {}
put(785, 5) put(3820, 5) put(3371, 5)
for _ = 1, 400 do step() end
expect(#casts == 3, "nothing made three times: left alone ten minutes", #casts)

-- Held up by vials alone: buys them.
memory.artisan.failed, bag, moves, tick = {}, {}, {}, 1000
memory.artisan.asked = nil
put(785, 8) put(3820, 8)
for _ = 1, 21 do step() end
expect(memory.artisan.job and memory.artisan.job.kind == "buy" and moves[1] ~= nil, "eight herbs and no vial: off to a vendor", memory.artisan.job and memory.artisan.job.kind)
step({ units = { VENDOR } }) step({ units = { VENDOR } })
expect(#bought == 1 and bought[1][1] == 3371 and bought[1][2] == 20, "buys a stack at a time, not eight", bought[1] and bought[1][2])
put(3371, 8)
step({ units = { VENDOR } })
expect(memory.artisan.job == nil, "and is done", "")
money = 50000                                               -- at the purse's floor
memory.artisan.later, bag, bought = {}, {}, {}
put(785, 8) put(3820, 8)
for _ = 1, 30 do step({ units = { VENDOR } }) end
expect(#bought == 0, "a companion's last five gold are not spent on trade", #bought)
money = 250000

-- A profession at its cap: the next rank, from a trainer of that craft.
bag = {}
skills = { { id = 182, name = "Herbalism", category = 11, value = 75, max = 75 } }
memory.artisan.later, memory.artisan.job, memory.artisan.brew = {}, nil, nil
for _ = 1, 21 do step() end
expect(memory.artisan.job and memory.artisan.job.craft == "Herbalism", "herbalism at 75 of 75: off to a trainer", "")
step({ units = { TRAINER } }) step({ units = { TRAINER } })
expect(learned[1] == 2372, "learns the next rank", learned[1])
skills[1].max = 150
step({ units = { TRAINER } })
expect(memory.artisan.job == nil, "and is done once the cap has risen", "")

-- The next rank is dearer than what may be spent: no way there, until the purse has it.
local later0, tick0 = memory.artisan.later, tick
skills = { { id = 182, name = "Herbalism", category = 11, value = 150, max = 150 } }
memory.artisan.later, memory.artisan.job, money = {}, nil, 54000
for _ = 1, 41 do step() end
expect(memory.artisan.job == nil and string.find(table.concat(said, ";"), "the next rank is 5000c, and we may spend 4000c", 1, true), "a rank of 5000c with 4000c to spend: no way there", memory.artisan.job and memory.artisan.job.kind)
money, memory.artisan.later = 55000, {}
for _ = 1, 21 do step() end
expect(memory.artisan.job and memory.artisan.job.craft == "Herbalism", "with 5000c: off to the trainer", "")
memory.artisan.job, memory.artisan.later, money, tick = nil, later0, 250000, tick0
skills = { { id = 182, name = "Herbalism", category = 11, value = 75, max = 150 } }

-- Bags near full: greys sold and nothing else.
bag = {}
for i = 1, 70 do bag[i] = { guid = "w" .. i, entry = 100000 + i, count = 1, quality = 1, sell_price = 50 } end
bag[71] = { guid = "grey", entry = 7, count = 3, quality = 0, sell_price = 5 }
for _ = 1, 21 do step({ free_slots = 5 }) end
expect(not memory.artisan.job, "one grey stack is not worth the way while there is some room", memory.artisan.job and memory.artisan.job.kind)
for _ = 1, 21 do step({ free_slots = 3 }) end
expect(memory.artisan.job and memory.artisan.job.kind == "sell", "a grey past the sixty-fourth thing held is seen", memory.artisan.job and memory.artisan.job.kind)
step({ free_slots = 3, units = { VENDOR } }) step({ free_slots = 3, units = { VENDOR } })
expect(#sold == 1 and sold[1] == "grey", "it is sold", sold[1])
table.remove(bag, 71)
for _ = 1, 12 do step({ free_slots = 3, units = { VENDOR } }) end
expect(#sold == 1 and memory.artisan.job == nil, "and nothing that is not grey", #sold)
-- A vendor the data has and the town has not: the next one, not an hour's wait.
bag = { { guid = "grey2", entry = 7, count = 3, quality = 0, sell_price = 5 } }
memory.artisan.later, memory.artisan.job, memory.travel = {}, nil, nil
local services = wb.services
wb.services = function(flag) return flag == 0x40 and {} or { { entry = 13, x = 2, y = 0, z = 0 }, { entry = 12, x = 40, y = 0, z = 0 } } end
for _ = 1, 45 do step({ free_slots = 3 }) end
expect(memory.artisan.job and memory.artisan.job.entry == 12, "nobody at the first vendor: off to the second", memory.artisan.job and memory.artisan.job.entry)
wb.services, memory.artisan.job, memory.artisan.later = services, nil, {}

-- Conjured water is stock for casters who ask: never thrown away.
bag = {}
for i = 1, 32 do bag[i] = { guid = "c" .. i, entry = 8079, count = 20, name = NAMES[8079], quality = 1 } end
for _ = 1, 40 do step({ free_slots = 2 }) end
expect(#thrown == 0 and #sold == 1, "bags full of conjured water: none thrown away or sold", #thrown)

-- Gathering: the plant the potions lack before a nearer one they do not.
bag, moves = {}, {}
memory.artisan.job, memory.artisan.place, memory.artisan.visited, memory.artisan.looked, memory.artisan.asked = nil, nil, {}, nil, nil
memory.travel = nil
spawns = { [1621] = { { x = 900, y = 0, z = 0 } }, [1618] = { { x = 100, y = 0, z = 0 } } }
expect(step({ free_slots = 30 }) and moves[1] and moves[1].x == 900, "briarthorn 900 yd off before peacebloom at 100", moves[1] and moves[1].x)
recipes = {}
moves, memory.artisan.place, memory.artisan.looked, memory.travel = {}, nil, nil, nil
step()
expect(moves[1] and moves[1].x == 100, "nothing lacking: the nearest that still teaches", moves[1] and moves[1].x)

-- A restart: the switch and our own make come back.
kept.artisan.made = { [3385] = 4 }
memory = {}
bag = {}
expect(step() == true and memory.artisan.on and memory.artisan.made[3385] == 4, "on and four of our own after a restart", "")

-- Called back from far off: mounted, and the log says how far and how long.
said, casts, moves = {}, {}, {}
local riding = false
wb.spellbook = function() return { { id = 458, name = "Brown Horse" } } end
wb.spell = function() return { auras = { 78, 32, 0 }, points = { 0, 60, 0 } } end
wb.outdoors, wb.mounted = function() return true end, function() return riding end
memory.artisan.mount, memory.artisan.saddled, memory.artisan.origin, memory.travel = nil, nil, { map = 0, x = 2000, y = 0, z = 0 }, nil
local function back(x) tick = tick + 1 return artisan.back({ tick = tick, time = 1000 + tick / 4, guid = "1", race = 1, level = 56, map = 0, x = x, y = 0, z = 0, units = {} }) end
expect(back(0) and casts[1] == 458 and #moves == 0, "2000 yd off: up on the mount first", casts[1])
riding = true
for _ = 1, 20 do back(0) end
expect(#moves > 0 and moves[1].x > 1980, "then the ride", moves[1] and moves[1].x)
expect(back(1995) == false and string.find(said[#said], "back after 2000 yd in", 1, true), "and the log says how far and how long", said[#said])

-- A better plant within reach goes before the commonest nearer by; too far off, it does not.
do
  local was = recipes
  NAMES[2447], NAMES[118] = "Peacebloom", "Minor Healing Potion"
  recipes = { { spell = 2330, makes = 118, reagents = { { item = 2447, count = 1 }, { item = 3371, count = 1 } } },
              { spell = 3447, makes = 929, reagents = { { item = 2453, count = 1 }, { item = 2450, count = 1 }, { item = 3372, count = 1 } } } }
  skills = { { id = 182, name = "Herbalism", category = 11, value = 150, max = 225 } }
  local function off_to(far)
    spawns = { [1618] = { { x = 100, y = 0, z = 11 } }, [1621] = { { x = far, y = 0, z = 11 } } }
    memory, bag, moves, riding = { artisan = nil }, {}, {}, true
    artisan.input("artisan on")
    for _ = 1, 12 do step() end
    return memory.artisan.place and memory.artisan.place.name
  end
  local got = off_to(500)
  expect(got == "Briarthorn", "Briarthorn 500 yd off before Peacebloom at 100", got)
  got = off_to(1500)
  expect(got == "Peacebloom", "but not 1500 yd for it", got)
  recipes, spawns, skills = was, {}, {}
end

-- Bags full of the better plants and none of the commonest: that one is gone for first, also for a potion made from
-- a lesser one; with a lot's worth of it held, the better plant again (25 Dec).
do
  local was, names, object = recipes, { NAMES[2447], NAMES[765], NAMES[118] }, wb.object
  NAMES[2447], NAMES[765], NAMES[118], NAMES[858] = "Peacebloom", "Silverleaf", "Minor Healing Potion", "Lesser Healing Potion"
  wb.object = function(e) return e == 1621 and { name = "Briarthorn" } or e == 1617 and { name = "Silverleaf" } or nil end
  skills = { { id = 182, name = "Herbalism", category = 11, value = 150, max = 225 } }
  local MINOR = { spell = 2330, makes = 118, reagents = { { item = 2447, count = 1 }, { item = 765, count = 1 }, { item = 3371, count = 1 } } }
  local LESSER = { spell = 2337, makes = 858, reagents = { { item = 118, count = 1 }, { item = 2450, count = 1 } } }
  local HEALING = { spell = 3447, makes = 929, reagents = { { item = 2453, count = 1 }, { item = 2450, count = 1 }, { item = 3372, count = 1 } } }
  local function off_to(held)
    spawns = { [1617] = { { x = 900, y = 0, z = 11 } }, [1621] = { { x = 100, y = 0, z = 11 } } }
    memory, bag, moves, riding = { artisan = nil }, {}, {}, true
    for e, n in pairs(held) do put(e, n) end
    artisan.input("artisan on")
    for _ = 1, 12 do step() end
    return memory.artisan.place and memory.artisan.place.name
  end
  recipes = { MINOR, LESSER, HEALING }
  local got = off_to({ [2447] = 20, [2450] = 30, [765] = 2 })
  expect(got == "Silverleaf", "plenty of the rest and two Silverleaf: Silverleaf, though Briarthorn is nearer", got)
  got = off_to({ [2447] = 20, [2450] = 30, [765] = 9 })
  expect(got == "Briarthorn", "nine Silverleaf held: the better plant again", got)
  got = off_to({})
  expect(got == "Briarthorn", "empty bags: the better plant, as before", got)
  -- None within 3,000 yd: gone for as far as 5,000 by who has the time and nobody waiting, and worked on from there.
  local function far_to(x, left, held)
    spawns = { [1617] = { { x = x, y = 0, z = 11 } }, [1621] = { { x = 100, y = 0, z = 11 } } }
    memory, bag, moves, riding = { artisan = nil }, {}, {}, true
    for e, n in pairs(held or { [2447] = 20, [2450] = 30 }) do put(e, n) end
    artisan.input("artisan on")
    for _ = 1, 12 do
      tick = tick + 1
      artisan.step({ tick = tick, time = 1000 + tick / 4, guid = "1", race = 1, level = 56, map = 0, x = 0, y = 0, z = 0, free_slots = 30,
                     objects = {}, units = {}, party = {}, items = {}, errands = {}, money = money }, {}, left)
    end
    return memory.artisan.place and memory.artisan.place.name, memory.artisan.origin.x
  end
  local where
  local sv1, inn_at = wb.services, 9000
  wb.services = function(flag, ...) return flag == 0x10000 and { { entry = 1, faction = 1, x = 0, y = 0, z = 0 }, { entry = 2, faction = 1, x = inn_at, y = 0, z = 0 } } or sv1(flag, ...) end
  got = far_to(3700, 1500)
  expect(got == "Briarthorn", "nobody to say whose an inn is: not that far", got)
  wb.friendly = function(f) return f == 1 end
  got = far_to(3700, 1500)
  expect(got == "Briarthorn", "no inn of ours by it (a hostile one is not listed): not gone for", got)
  inn_at = 3000
  got, where = far_to(3700, 1500)
  expect(got == "Silverleaf" and where == 3700, "Silverleaf 3,700 yd off, 25 minutes left: gone for, and the ground is there", tostring(got) .. " " .. tostring(where))
  memory.artisan.visited[memory.artisan.place.key], memory.artisan.place, memory.artisan.looked = tick + 9999, nil, nil
  tick = tick + 1
  artisan.step({ tick = tick, time = 1000 + tick / 4, guid = "1", race = 1, level = 56, map = 0, x = 0, y = 0, z = 0, free_slots = 30,
                 objects = {}, units = {}, party = {}, items = {}, errands = {}, money = money }, {}, 1500)
  got, where = memory.artisan.place and memory.artisan.place.name, memory.artisan.origin.x
  expect(got == "Briarthorn" and where == 0, "no way there: the ground is where we stand again", tostring(got) .. " " .. tostring(where))
  got, where = far_to(3700, 600)
  expect(got == "Briarthorn" and where == 0, "ten minutes left: not that far", tostring(got) .. " " .. tostring(where))
  got = far_to(3700, nil)
  expect(got == "Briarthorn", "a companion with a party: not that far", got)
  got = far_to(5200, 1500)
  expect(got == "Briarthorn", "5,200 yd: too far for anybody", got)
  got = far_to(3700, 1500, { [2447] = 20, [2450] = 30, [765] = 9 })
  expect(got == "Briarthorn", "with a lot's worth of it held: no far way", got)
  -- With the owner's leave: Superior Mana's plant 3,300 yd off is gone for, past the common one near by; not without.
  do
    local n0, m0, ob = NAMES[8839], NAMES[13443], wb.object
    NAMES[8839], NAMES[13443] = "Blindweed", "Superior Mana Potion"
    wb.object = function(e) return e == 142143 and { name = "Blindweed" } or ob(e) end
    skills = { { id = 182, name = "Herbalism", category = 11, value = 280, max = 300 } }
    recipes = { HEALING, { spell = 17553, makes = 13443, reagents = { { item = 8838, count = 2 }, { item = 8839, count = 2 }, { item = 8925, count = 1 } } } }
    local function to(x, leave, gone)
      spawns = { [142143] = { { x = x, y = 0, z = 11 } }, [1621] = { { x = 100, y = 0, z = 11 } } }
      memory, bag, moves, riding = { artisan = nil }, {}, {}, true
      artisan.input("artisan on")
      if leave then memory.artisan.leave = true end
      for _ = 1, 12 do
        tick = tick + 1
        artisan.step({ tick = tick, time = 1000 + tick / 4, guid = "1", race = 1, level = 56, map = 0, x = 0, y = 0, z = 0, free_slots = 30,
                       objects = {}, units = {}, party = {}, items = {}, errands = {}, money = money }, {}, nil, gone)
      end
      return memory.artisan.place and memory.artisan.place.name
    end
    got = to(3300, true, true)
    expect(got == "Blindweed", "with the owner's leave: Blindweed 3,300 yd off", got)
    got = to(3300, true, nil)
    expect(got == "Briarthorn", "the owner not known to be away: the plant near by", got)
    got = to(3300, false, true)
    expect(got == "Briarthorn", "without the leave: the plant near by", got)
    got = to(5200, true, true)
    expect(got == "Briarthorn", "5,200 yd: too far with leave too", got)
    -- The owner was here for a minute and we came back (artisan.back forgets the place): the ground starts anew here.
    to(3300, true, true)
    memory.artisan.origin, memory.artisan.place = nil, nil
    tick = tick + 200
    artisan.step({ tick = tick, time = 1000 + tick / 4, guid = "1", race = 1, level = 56, map = 0, x = 50, y = 0, z = 0, free_slots = 30,
                   objects = {}, units = {}, party = {}, items = {}, errands = {}, money = money }, {}, nil, true)
    expect(memory.artisan.origin and memory.artisan.origin.x == 50, "after a short visit of the owner: how far we go is measured from here", "")
    NAMES[8839], NAMES[13443], wb.object = n0, m0, ob
  end
  wb.services, wb.friendly = sv1, nil
  recipes, spawns, skills, wb.object = was, {}, {}, object
  NAMES[2447], NAMES[765], NAMES[118], NAMES[858] = names[1], names[2], names[3], nil
end

-- Gear worn out: a smith before anything else, the weapon first; and on us with broken gear, away instead of a fight
-- that cannot be won. Whole gear, or no smith: as before.
do
  local sv, un, cs, cb = wb.services, wb.repair, wb.creature, include("combat").fight
  local SMITH, mended, fought = { entry = 21, guid = "s", distance = 3 }, {}, 0
  local smith = true
  wb.services = function(flag) return flag == 0x1000 and smith and { { entry = 21, x = 300, y = 0, z = 0 } } or {} end
  wb.repair = function(_, g) mended[#mended + 1] = g for _, i in ipairs(bag) do if i.guid == g then i.durability = i.max_durability end end return true end
  include("combat").fight = function() fought = fought + 1 end
  local function dress(wand, robe)
    memory, moves, mended, fought, riding, recipes, skills = { artisan = nil }, {}, {}, 0, true, {}, {}
    bag = { { guid = "robe", entry = 1, worn = true, slot = 4, durability = robe, max_durability = 80, count = 1 },
            { guid = "wand", entry = 2, worn = true, slot = 17, durability = wand, max_durability = 65, count = 1 } }
    artisan.input("artisan on")
  end
  local function fight(n)
    for _ = 1, n do
      tick = tick + 1
      artisan.step({ tick = tick, time = 1000 + tick / 4, guid = "1", race = 1, level = 56, map = 0, x = 0, y = 0, z = 0, free_slots = 30, in_combat = true,
                     objects = {}, units = {}, party = {}, items = bag, errands = {}, money = money }, { { guid = "foe", target = "1", distance = 25 } })
    end
  end
  dress(10, 60)
  for _ = 1, 21 do step() end
  expect(memory.artisan.job and memory.artisan.job.kind == "mend", "a wand at 10 of 65: off to a smith", memory.artisan.job and memory.artisan.job.kind)
  for _ = 1, 40 do step({ units = { SMITH } }) end
  expect(mended[1] == "wand" and mended[2] == "robe" and memory.artisan.job == nil, "the weapon first, then the rest, and done", table.concat(mended, " "))
  dress(60, 40)
  for _ = 1, 21 do step() end
  expect(memory.artisan.job == nil, "gear half worn: no way for it yet", memory.artisan.job and memory.artisan.job.kind)
  dress(0, 60) fight(4)
  expect(fought == 0 and moves[1] and moves[1].x > 200, "on us with a broken wand: away to the smith, no fight", fought)
  dress(60, 60) fight(4)
  expect(fought == 4, "with whole gear: fought", fought)
  smith = false
  dress(0, 60) fight(4)
  expect(fought == 4, "broken, and no smith on the map: fought all the same", fought)
  wb.services, wb.repair, wb.creature, include("combat").fight = sv, un, cs, cb
  bag, recipes, skills = {}, {}, {}
end

-- A count of our own make that is too high comes down to what the bags hold.
do
  local work = include("artisan_work")
  recipes = { { spell = 3173, name = "Lesser Mana Potion", makes = 3385, reagents = { { item = 785, count = 1 } } } }
  bag = { { guid = "h", entry = 785, count = 9 }, { guid = "p", entry = 3385, count = 6 } }
  wb.mounted = function() return false end
  local s = { made = { [3385] = 112 }, failed = {}, later = {}, stat = {} }
  local function look(t) return { tick = t, time = t / 4, money = 0, free_slots = 9, x = 0, y = 0, z = 0, map = 0, units = {} } end
  work.craft(look(94000), s)
  expect(s.brew ~= nil, "six held, whatever the count says: brews on", s.brew)
  bag[2].count = 7
  work.craft(look(94008), s)
  expect(s.made[3385] == 7 and s.stat.crafted == 1, "seven of our own, one made", s.made[3385])
end

-- Plain white gear goes the way of greys; tools, green pieces and what is worn do not.
do
  local work = include("artisan_work")
  local item, was = wb.item, bag
  local KIND = { [10] = { class = 4, subclass = 2 }, [11] = { class = 4, subclass = 2 }, [2901] = { class = 2, subclass = 14 }, [6218] = { class = 2, subclass = 14 }, [12] = { class = 4, subclass = 2 } }
  wb.item = function(i) return KIND[i] end
  bag = { { guid = "worn", entry = 10, quality = 1, sell_price = 5, count = 1, inventory_type = 7, worn = true }, { guid = "pick", entry = 2901, quality = 1, sell_price = 5, count = 1, inventory_type = 21 },
          { guid = "rod", entry = 6218, quality = 1, sell_price = 5, count = 1, inventory_type = 13 }, { guid = "green", entry = 12, quality = 2, sell_price = 5, count = 1, inventory_type = 7 } }
  local s = { made = {}, failed = {}, later = {}, stat = {} }
  skills = {}
  local function look(t) return { tick = t, time = t / 4, money = 100000, free_slots = 3, x = 0, y = 0, z = 0, map = 0, units = {} } end
  for t = 1, 30 do work.town(look(95000 + t), s) end
  expect(not s.job, "worn, tools and green pieces are not for the vendor", s.job and s.job.kind)
  bag[#bag + 1] = { guid = "white", entry = 11, quality = 1, sell_price = 5, count = 1, inventory_type = 7 }
  for t = 1, 30 do work.town(look(95100 + t), s) end
  expect(s.job and s.job.kind == "sell", "a white piece in the bags is", s.job and s.job.kind)
  local before = memory.artisan
  memory.artisan, s.job, s.later = { made = { [11] = 1 } }, nil, {}
  for t = 1, 30 do work.town(look(95200 + t), s) end
  expect(not s.job, "but not one we made to sell", s.job and s.job.kind)
  -- Trade goods without a use to us, once the bags are nearly full: meat goes; cloth stays with a tailor, a reagent with who uses it, a dear thing with anybody.
  memory.artisan = before
  local cooking = recipes
  recipes = { { spell = 1, makes = 900, reagents = { { item = 21, count = 1 } } } }
  skills = { { id = 197, value = 150, max = 150 } }
  KIND = { [20] = { class = 7, subclass = 5 }, [21] = { class = 7, subclass = 8 }, [22] = { class = 7, subclass = 10 }, [23] = { class = 7, subclass = 8 } }
  bag = { { guid = "cloth", entry = 20, quality = 1, sell_price = 5, count = 1 }, { guid = "reagent", entry = 21, quality = 1, sell_price = 5, count = 1 }, { guid = "dear", entry = 22, quality = 1, sell_price = 400, count = 1 } }
  s.job, s.later = nil, { ["recipes of Tailoring"] = 1e9, Tailoring = 1e9 }
  for t = 1, 30 do work.town(look(95300 + t), s) end
  expect(not (s.job and s.job.kind == "sell"), "cloth of a tailor, a reagent and a dear thing are kept", s.job and s.job.kind)
  bag[#bag + 1], s.job = { guid = "meat", entry = 23, quality = 1, sell_price = 5, count = 1 }, nil
  local roomy = look(95400) roomy.free_slots = 9
  for _ = 1, 5 do work.town(roomy, s) end
  expect(not (s.job and s.job.kind == "sell"), "meat is kept while there is room", s.job and s.job.kind)
  for t = 1, 30 do work.town(look(95410 + t), s) end
  expect(s.job and s.job.kind == "sell" and s.job.all, "and sold when there is none", s.job and s.job.kind)
  wb.item, bag, recipes, skills = item, was, cooking, {}
end

-- Plain bags nobody carries as bags go when we are full and our four places are taken; the four themselves never.
do
  local work, item, was, had = include("artisan_work"), wb.item, bag, memory.artisan
  wb.item = function() return { class = 1, subclass = 0 } end
  memory.artisan = { made = {} }
  local function first(places, all, quality)
    bag = {}
    for i = 1, places do bag[i] = { guid = "worn" .. i, entry = 805, quality = 1, sell_price = 250, count = 1, bag = 255, slot = 18 + i, inventory_type = 18 } end
    bag[#bag + 1] = { guid = "spare", entry = 828, quality = quality or 1, sell_price = 250, count = 1, bag = 19, slot = 3, inventory_type = 18 }
    tick = tick + 1
    local it, n = work.junk({ tick = tick, class = 4, items = bag }, all)
    return it and it.guid or "none", n
  end
  local g, n = first(4, true)
  expect(g == "spare" and n == 1, "full, four bags carried: the spare one is sold and none of the four", g .. " " .. n)
  expect(first(3, true) == "none", "a place for a bag free: it is kept", (first(3, true)))
  expect(first(4, false) == "none", "with room in the bags: it is kept", (first(4, false)))
  expect(first(4, true, 2) == "none", "a green bag is kept", (first(4, true, 2)))
  wb.item, bag, memory.artisan = item, was, had
end

-- What a customer was promised is not brewed into something better.
do
  local work = include("artisan_work")
  local r0, b0, m0 = recipes, bag, memory.supply
  recipes = { { spell = 2337, name = "Lesser Healing Potion", makes = 858, reagents = { { item = 118, count = 1 }, { item = 2450, count = 1 } } } }
  bag = { { guid = "h", entry = 2450, count = 9 }, { guid = "p", entry = 118, count = 3 } }
  memory.supply = { jobs = { { to = "x", entry = 118, count = 3, price = 60, at = 0 } } }
  local s = { made = { [118] = 3 }, failed = {}, later = {}, stat = {} }
  local function look(t) return { tick = t, time = t / 4, money = 0, free_slots = 9, x = 0, y = 0, z = 0, map = 0, units = {} } end
  work.craft(look(97000), s)
  expect(not s.brew, "three promised, three held: not used up", s.brew)
  memory.supply.jobs[1].count = 2
  work.craft(look(97100), s)
  expect(s.brew ~= nil, "one to spare: brewed", s.brew)
  recipes, bag, memory.supply = r0, b0, m0
end

-- The last two of a stock held up by thread alone: thread is bought for two as well. More than a hundred of one thing is sold when full.
do
  local work = include("artisan_work")
  local r0, b0, k0, i0, m0 = recipes, bag, skills, wb.item, memory.supply
  memory.supply = nil
  recipes = { { spell = 12044, name = "Simple Linen Pants", makes = 10045, reagents = { { item = 2996, count = 1 }, { item = 2320, count = 1 } } } }
  bag = { { guid = "b", entry = 2996, count = 20 } }
  skills = {}
  local s = { made = {}, failed = {}, later = {}, stat = {} }
  local function look(t) return { tick = t, time = t / 4, money = 100000, free_slots = 30, x = 0, y = 0, z = 0, map = 0, units = {} } end
  local _, blocked, whole = work.short(look(98000), s)
  expect(blocked[2320] == 2 and whole[2320], "two threads would finish the stock: worth an errand", blocked[2320])
  bag[1].count = 1
  _, blocked, whole = work.short(look(98010), s)
  expect(blocked[2320] == 1 and not whole[2320], "one of two would not", blocked[2320])
  wb.item = function() return { class = 7, subclass = 5 } end
  skills = { { id = 197, value = 150, max = 150 } }
  s.later = { ["recipes of Tailoring"] = 1e9, Tailoring = 1e9 }
  bag = {}
  for i = 1, 5 do bag[i] = { guid = "c" .. i, entry = 2589, quality = 1, sell_price = 13, count = 20 } end
  local function full(t) local o = look(t) o.free_slots = 2 return o end
  for t = 1, 30 do work.town(full(98100 + t), s) end
  expect(not (s.job and s.job.kind == "sell"), "a hundred pieces of cloth are kept by a tailor", s.job and s.job.kind)
  bag[6], s.job = { guid = "c6", entry = 2589, quality = 1, sell_price = 13, count = 20 }, nil
  for t = 1, 30 do work.town(full(98200 + t), s) end
  expect(s.job and s.job.kind == "sell", "what is over that is sold when the bags are full", s.job and s.job.kind)
  recipes, bag, skills, wb.item, memory.supply = r0, b0, k0, i0, m0
end

-- A recipe the trainer does not teach at our skill yet is no reason for the way there; one it does, is.
do
  local work = include("artisan_work")
  local r0, b0, k0, c0, sp0 = recipes, bag, skills, wb.creature, wb.spell
  recipes, bag = { { spell = 2330, name = "Minor Healing Potion", makes = 118, reagents = {} } }, {}
  wb.creature = function(e) return { subname = e == 11 and "Alchemy Trainer" or "Trade Supplies" } end
  wb.spell = function(id) return { name = "recipe " .. id } end
  local function chosen(value, t)
    skills = { { id = 171, name = "Alchemy", category = 11, value = value, max = 75 } }
    local s = { made = {}, failed = {}, later = {}, stat = {} }
    for i = 1, 30 do work.town({ tick = t + i, time = (t + i) / 4, money = 100000, free_slots = 30, x = 0, y = 0, z = 0, map = 0, units = {} }, s) end
    return s.job ~= nil and s.job.kind == "train" and s.job.recipes ~= nil
  end
  local early, due = chosen(20, 99000), chosen(30, 99100)
  expect(early == false and due == true, "no way to a trainer before a recipe can be learned (Minor Mana Potion at 25)", tostring(early) .. " " .. tostring(due))
  -- The near trainer has no way to it: the next, 14,000 yd off, is no answer; one 4,000 yd off is.
  local sv0, next_at = wb.services, 14000
  wb.services = function(flag) return flag == 0x40 and { { entry = 11, x = 30, y = 0, z = 0 }, { entry = 15, x = next_at, y = 0, z = 0 } } or {} end
  wb.creature = function() return { subname = "Alchemy Trainer" } end
  local function second(t)
    skills = { { id = 171, name = "Alchemy", category = 11, value = 75, max = 75 } }
    local s = { made = {}, failed = {}, later = { ["trainer 11"] = t + 10000, ["recipes of Alchemy"] = t + 10000 }, stat = {} }
    for i = 1, 30 do work.town({ tick = t + i, time = (t + i) / 4, money = 100000, free_slots = 30, x = 0, y = 0, z = 0, map = 0, units = {} }, s) end
    return s.job and s.job.entry, s.later.Alchemy
  end
  local far, rest = second(99200)
  expect(far == nil and rest ~= nil, "a trainer 14,000 yd off is not set out for; asked again in an hour", far)
  next_at = 4000
  far = second(99300)
  expect(far == 15, "one 4,000 yd off is", far)
  wb.services = sv0
  recipes, bag, skills, wb.creature, wb.spell = r0, b0, k0, c0, sp0
end

-- A druid who comes to work as a cat: out of the form first, then the brew (reason 68, 25 Dec).
do
  local r0, b0, c0, sp0 = recipes, bag, rawget(wb, "cancel_aura"), rawget(wb, "spell")
  local function brews(class, holds)
    local form = true
    memory.artisan.brew, memory.artisan.job, memory.artisan.unshaped, memory.artisan.failed, memory.artisan.made = nil, nil, nil, {}, {}
    recipes = { { spell = 3173, makes = 3385, reagents = { { item = 785, count = 1 }, { item = 3820, count = 1 }, { item = 3371, count = 1 } } } }
    bag = { { guid = "a", entry = 785, count = 5 }, { guid = "b", entry = 3820, count = 5 }, { guid = "c", entry = 3371, count = 5 } }
    wb.spell = function(id) return id == 768 and { auras = { 36, 0, 0 } } or nil end
    wb.cancel_aura = function(id) if id == 768 and not holds then form = false end return true end
    casts = {}
    local as_cat
    for _ = 1, 20 do
      step({ class = class, auras = form and { { spell = 768 } } or {} })
      if #casts > 0 and as_cat == nil then as_cat = form end
    end
    return #casts, as_cat
  end
  local n, as_cat = brews(11)
  expect(n > 0 and as_cat == false, "a druid leaves the cat's form before it brews", n .. " " .. tostring(as_cat))
  n = brews(11, true)
  expect(n > 0, "a form that will not go holds nobody up for good", n)
  n, as_cat = brews(1)
  expect(n > 0 and as_cat == true, "a warrior's stance is left as it is", n .. " " .. tostring(as_cat))
  recipes, bag, wb.cancel_aura, wb.spell = r0, b0, c0, sp0
end

-- Looked for in vain by a customer: before what stands first on our own list, in picking and in brewing (26 Dec).
do
  -- Superior Mana: for who plays for itself; an old store without the word, and a companion, leave it alone.
  do
    local work, r0, b0, k0, sp0, m0 = include("artisan_work"), recipes, bag, skills, wb.spell, money
    recipes, bag = { { spell = 17553, makes = 13443, reagents = { { item = 8838, count = 2 }, { item = 8839, count = 2 }, { item = 8925, count = 1 } } } }, {}
    local o = { items = bag, time = 1, tick = 1, race = 1 }
    expect(#work.plan(o, { made = {} }) == 0, "Superior Mana known: not brewed by a companion", "")
    local l = work.plan(o, { made = {}, alone = true })
    expect(#l == 1 and l[1].makes == 13443 and l[1].missing == 20, "brewed by who plays for itself", #l)
    l = work.plan(o, { made = {}, superior = true })
    expect(#l == 1 and l[1].makes == 13443 and l[1].missing == 20, "and by a companion with the owner's leave, while the owner is away", #l)
    -- The leave: kept over a restart, missing in an old store, and good only while the policy says that the owner is away.
    do
      local mem, kept0, keep0, file = memory.artisan, rawget(wb, "kept"), rawget(wb, "keep"), { artisan = { on = true } }
      wb.kept, wb.keep = function() return file end, function(k) file = k return true end
      local function goes(away)
        tick = tick + 1
        artisan.step({ tick = tick, time = 1000 + tick / 4, guid = "1", race = 1, level = 56, map = 0, x = 0, y = 0, z = 0, free_slots = 30, objects = {}, units = {}, party = {}, items = {}, errands = {}, money = 0 }, {}, nil, away)
        return memory.artisan.superior == true
      end
      memory.artisan = { on = true, made = {} }                -- a store from before the word
      expect(not goes(true), "no leave given: not even while the owner is away", "")
      expect(artisan.input("artisan superior on") and goes(true) and not goes(nil) and not goes(false), "leave given: only while the owner is known to be away", "")
      memory.artisan = nil
      expect(goes(true) and file.artisan.leave == true, "after a restart the leave still stands", "")
      artisan.input("artisan superior off")
      expect(not goes(true) and file.artisan.leave == nil, "taken back: at once, and for good", "")
      memory.artisan, wb.kept, wb.keep = mem, kept0, keep0
    end
    recipes = {}
    wb.spell = function(id) return { name = "s" .. id } end
    local creature0 = wb.creature
    wb.creature = function() return { subname = "Alchemy Trainer" } end
    local function lesson(alchemy, herbs, alone)
      skills = { { id = 171, name = "Alchemy", category = 11, value = alchemy, max = 300 }, { id = 182, name = "Herbalism", category = 11, value = herbs, max = 300 } }
      memory.artisan.job, memory.artisan.later, memory.artisan.brew = nil, {}, nil
      for _ = 1, 21 do tick = tick + 1 artisan.step({ tick = tick, time = 1000 + tick / 4, guid = "1", race = 1, level = 40, map = 0, x = 0, y = 0, z = 0, free_slots = 30, objects = {}, units = {}, party = {}, items = {}, errands = {}, money = 250000 }, {}, alone and 1500 or nil) end
      return memory.artisan.job and memory.artisan.job.recipes or {}
    end
    expect(lesson(260, 235, true).s17553, "at 260 and with the herbalism: the lesson", "")
    local r = lesson(259, 235, true)
    expect(not r.s17553 and r.s11457, "at 259: Superior Healing, not yet Superior Mana", "")
    r = lesson(260, 225, true)
    expect(r.s11448 and not r.s11457 and not r.s17553, "plants we cannot pick yet: those lessons wait", "")
    r = lesson(260, 235, nil)
    expect(r.s11448 and not r.s17553, "a companion does not go for it", "")
    wb.creature = creature0
    recipes, bag, skills, wb.spell, money, memory.artisan.job, memory.artisan.later = r0, b0, k0, sp0, m0, nil, {}
  end
  local work, sup, r0, b0, was = include("artisan_work"), include("supply"), recipes, bag, include("supply").wished
  recipes = { { spell = 3173, makes = 3385, reagents = { { item = 785, count = 1 }, { item = 3820, count = 1 }, { item = 3371, count = 1 } } },
              { spell = 3447, makes = 929, reagents = { { item = 2453, count = 1 }, { item = 2450, count = 1 }, { item = 3372, count = 1 } } } }
  bag = { { guid = "a", entry = 785, count = 9 }, { guid = "b", entry = 3820, count = 9 }, { guid = "c", entry = 3371, count = 9 }, { guid = "d", entry = 2450, count = 9 }, { guid = "e", entry = 3372, count = 9 } }
  local s = { made = {}, grows = { Bruiseweed = true, Briarthorn = true, Mageroyal = true } }
  local o = { items = bag, time = 1, tick = 1, race = 1 }
  expect(work.plan(o, s)[1].makes == 3385 and next((work.asked_for(o, s))) == nil, "nothing wished for: our own order", "")
  sup.wished = function(_, can) return can[929] and { [929] = 8 } or {} end
  local lacks = work.asked_for(o, s)
  expect(work.plan(o, s)[1].makes == 929 and lacks.Bruiseweed and not lacks.Briarthorn, "wished for: first, and the plant it lacks is known", "")
  sup.wished = function() return { [929] = 8, [3385] = 20 } end
  local _, rows = work.asked_for(o, s)
  expect(#rows == 2 and rows[1].lacks.Mageroyal and rows[2].lacks.Bruiseweed, "two wished for: the plants of the better one first", #rows)
  sup.wished = function(_, can) return can[929] and { [929] = 247 } or {} end
  expect(work.plan(o, s)[1].asked == 10, "however many are wished for: a row of ten at a time", work.plan(o, s)[1].asked)
  sup.wished = function(_, can) return can[929] and { [929] = 8 } or {} end
  s.made[929] = 8 bag[#bag + 1] = { guid = "f", entry = 929, count = 8 }
  expect(work.plan(o, s)[1].makes == 3385, "eight in stock: our own order again", "")
  -- Brewed as soon as there is a lot of it, not when ten in a row are ready.
  local show, watched = rawget(wb, "show"), rawget(wb, "watched")
  wb.show, wb.watched = none, function() return nil end
  local offers = sup.offers
  sup.offers = function() return true end
  local function begins(n, wish)
    sup.wished = function() return wish and { [929] = 8 } or {} end
    memory.artisan.brew, memory.artisan.job, memory.artisan.row, memory.artisan.hold, memory.artisan.called, memory.artisan.failed, memory.artisan.made = nil, nil, nil, nil, nil, {}, {}
    bag = { { guid = "a", entry = 2453, count = n }, { guid = "b", entry = 2450, count = n }, { guid = "c", entry = 3372, count = n } }
    casts = {}
    for _ = 1, 5 do step() end
    return casts[1] == 3447
  end
  expect(not begins(5, false), "five ready and nobody asks: we pick on", "")
  expect(begins(5, true), "five ready and wished for: brewed at once", "")
  expect(not begins(3, true), "three of eight: not yet", "")
  recipes, bag, sup.wished, sup.offers, wb.show, wb.watched = r0, b0, was, offers, show, watched
end

if bad > 0 then error(bad .. " wrong") end
