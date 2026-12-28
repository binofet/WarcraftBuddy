-- The tank pulls with a throwing weapon where walking up would wake others
-- (dungeon/throw.lua; the Cathedral, 2026-12-26 14:55:29), and a warrior with
-- nothing to throw buys one on the shop round (camp.lua, kind "w").
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local ME, CHAP, ABBOT = "0000000000000300", "f1300010cb000093", "f1300010cf00008e"
local none = function() end
local said, cast, stopped, approached, sight, items, sellers
local function start()
  said, cast, stopped, approached, sight, sellers = {}, {}, 0, 0, true, {}
  items = { { guid = "k", entry = 25876, worn = true, slot = 17, inventory_type = 25, count = 1 } }
  wb = setmetatable({ name = "Ragdan", log = function(s) said[#said + 1] = s end,
    spellbook = function() return { { id = 2764, name = "Throw", level = 1, passive = false }, { id = 3018, name = "Shoot", level = 1, passive = false } } end, spell_count = function() return 2 end,
    spell = function(id) return (id == 2764 or id == 3018) and { name = id == 2764 and "Throw" or "Shoot", cost = 0, cost_percent = 0, power_type = 0, cooldown = 0, cast_time = id == 3018 and 1 or 0, range = 30, range_min = 0, range_friend = 0,
                                                 effects = { 58, 0, 0 }, points = { 0, 0, 0 }, auras = { 0, 0, 0 }, targets = { 6, 0, 0 } } or nil end,
    cooldown = function() return 0 end, auras = function() return {} end, items = function() return items end, sight = function() return sight end,
    stop = function() stopped = stopped + 1 end, cast = function(id, g) cast[#cast + 1] = id .. "@" .. tostring(g) end,
    approach = function() approached = approached + 1 return true end, creature = function() return { type = 7, rank = 1 } end,
    services = function() return {} end, spawns = function() return {} end, sellers = function(e) return sellers[e] or {} end,
    item = function() return { class = 2, subclass = 16, item_level = 30, dps = 10 } end, item_name = function() return "?" end,
  }, { __index = function() return none end })
  for k in pairs(inc) do inc[k] = nil end
  memory = {}
end
local function unit(guid, name, x, y)
  return { guid = guid, entry = 4299, name = name, hostile = true, dead = false, health = 2900, max_health = 2900, x = x, y = y, z = 0, level = 39,
           distance = math.sqrt(x * x + y * y), unit_flags = 0, npc_flags = 0, dynamic_flags = 0, faction = 67, power = 0, max_power = 0, power_type = 1, moving = false }
end
local function obs(tick, units, extra)
  local o = { tick = tick, time = tick / 4, guid = ME, class = 1, map = 189, x = 0, y = 0, z = 0, health = 1800, max_health = 1800, power = 0, max_power = 100, power_type = 1,
              base_mana = 0, level = 36, money = 20000, free_slots = 10, units = units, party = {}, presses = {}, errands = {}, objects = {}, auras = {}, in_combat = false, moving = false }
  for k, v in pairs(extra or {}) do o[k] = v end
  return o
end
local function say(_, s) said[#said + 1] = s end
local function at(o) return include("throw").at(o, o.units[1], 15, say) end
local THROW = "2764@" .. CHAP
-- As it stood: the Chaplain 19 yards off, an Abbot of 39 eighteen beyond him.
local function both() return { unit(CHAP, "Scarlet Chaplain", 19, 0), unit(ABBOT, "Scarlet Abbot", 36, 6) } end

start()
expect(at(obs(100, both(), { moving = true })) and stopped == 1 and #cast == 0, "walking up, in reach, the next lot by it: stops first", #cast)
expect(at(obs(101, both())) and cast[1] == THROW and said[1] and said[1]:find("pulled with a throw: Scarlet Chaplain, 19 yards", 1, true), "and throws, said once", table.concat(cast, " ") .. " | " .. table.concat(said, " | "))
at(obs(102, both()))
expect(#cast == 1 and #said == 1, "one throw, not one a tick", #cast)
expect(not at(obs(112, both(), { presses = { { id = 1, spell = 2764, stage = "failed", reason = 97, age = 1 } } })), "refused: walked up to as before")
start()
expect(not at(obs(100, { unit(CHAP, "Scarlet Chaplain", 19, 0) })) and #cast == 0, "nobody else about: walked up to as before", #cast)
start()
expect(not at(obs(100, { unit(CHAP, "Scarlet Chaplain", 19, 0), unit(ABBOT, "Scarlet Abbot", 60, 0) })), "the others far from it: walked up to as before")
start()
expect(not at(obs(100, { unit(CHAP, "Scarlet Chaplain", 10, 0), unit(ABBOT, "Scarlet Abbot", 20, 10) })), "in their notice already: as before")
start()
expect(not at(obs(100, { unit(CHAP, "Scarlet Chaplain", 19, 0), unit(ABBOT, "Scarlet Abbot", 27, 0) })), "one of its own pack is no other: as before")
start() sight = false
expect(not at(obs(100, both())), "out of sight: walked on")
start() items = {}
expect(not at(obs(100, both())), "nothing to throw: walked up to as before")
-- A bow or a crossbow: shot, not thrown (Maldan, Stratholme, 2026-12-27 04:49:15).
for _, kind in ipairs({ 15, 26 }) do
  start() items[1].inventory_type = kind
  local set = {}
  items[2] = { guid = "a", entry = 18042, count = 999, worn = false, slot = 19, bag = 0 }
  items[3] = { guid = "b", entry = 2512, count = 100, worn = false, slot = 20, bag = 0 }
  items[4] = { guid = "c", entry = 2519, count = 100, worn = false, slot = 21, bag = 0 }
  wb.item = function(e) return ({ [18042] = { class = 6, subclass = 2, dps = 5.8, required_level = 30 }, [2512] = { class = 6, subclass = 2, dps = 1 },
                                  [2519] = { class = 6, subclass = 3, dps = 9 } })[e] or { class = 2, subclass = 18 } end
  wb.set_ammo = function(e) set[#set + 1] = e end
  expect(at(obs(100, both(), { moving = true })) and stopped == 1 and #cast == 0, "a bow (" .. kind .. "): stops first", #cast)
  expect(at(obs(100, both())) and #cast == 0 and set[1] == 18042, "sets the hardest arrows that fit", table.concat(set, " ") .. "/" .. #cast)
  expect(at(obs(101, both())) and #set == 1 and cast[1] == "3018@" .. CHAP and said[1]:find("pulled with a shot", 1, true), "and shoots", table.concat(cast, " "))
  expect(at(obs(103, both(), { casting_spell = 3018 })) and #cast == 1, "stands while the shot is under way", #cast)
  expect(not at(obs(112, both(), { presses = { { id = 1, spell = 3018, stage = "failed", reason = 1, age = 1 } } })), "refused (no arrows): walked up to as before")
end
start() items[1].inventory_type = 26
wb.set_ammo = none
wb.item = function() return { class = 2, subclass = 18 } end
expect(not at(obs(100, both())) and #cast == 0, "nothing in the bags that fits it: walked up to, nothing pressed", #cast)
start()
at(obs(100, both()))
expect(at(obs(102, both(), { presses = { { id = 1, spell = 2764, stage = "failed", reason = 67, age = 0.25 } } })), "refused, not ready: stands")
expect(at(obs(108, both())) and #cast == 2, "and throws again", #cast)
expect(not at(obs(116, both(), { presses = { { id = 2, spell = 2764, stage = "failed", reason = 67, age = 1 } } })), "not ready for longer than its cooldown: walked up to")
start()
local turned
wb.face = function(a) turned = a end
expect(at(obs(100, both(), { facing = math.pi })) and #cast == 0 and turned and (turned < 0.01 or turned > 6.27), "back to it: turned first", tostring(turned) .. "/" .. #cast)
expect(at(obs(101, both(), { facing = 0 })) and #cast == 1, "then thrown", #cast)
start() items[1].inventory_type = 28
expect(not at(obs(100, both())), "an idol or a libram: walked up to as before")
start() memory.thrown = "x"
expect(at(obs(100, both())), "memory of another shape: no error")

-- To be fought far back: from as far as it reaches, others about or not (Stratholme, 2026-12-27).
local function back_at(o) return include("throw").at(o, o.units[1], 15, say, { x = -30, y = 0, z = 0 }) end
start()
expect(back_at(obs(100, { unit(CHAP, "Scarlet Chaplain", 28, 0) }, { moving = true })) and stopped == 1, "alone, to be fought thirty yards back: stops in reach", stopped)
expect(back_at(obs(101, { unit(CHAP, "Scarlet Chaplain", 28, 0) })) and cast[1] == THROW and said[1]:find("28 yards off, to be fought 30 yards back", 1, true), "and throws from there, said", table.concat(said, " | "))
start()
expect(not back_at(obs(100, { unit(CHAP, "Scarlet Chaplain", 31, 0) })), "out of reach: walked on")
-- A bear: Faerie Fire, in that form alone.
local function bear(form)
  start() items = {}
  wb.spellbook = function() return { { id = 16857, name = "Faerie Fire (Feral)", level = 24, passive = false } } end
  wb.spell_count = function() return 1 end
  wb.spell = function(id) return id == 16857 and { name = "Faerie Fire (Feral)", cost = 0, cost_percent = 0, power_type = 3, cooldown = 6, cast_time = 0, range = 30, range_min = 0, range_friend = 30, effects = { 6, 0, 0 },
                                                   points = { 0, 0, 0 }, auras = { 101, 0, 0 }, targets = { 6, 0, 0 } } or id == 9634 and { name = "Dire Bear Form" } or nil end
  wb.auras = function() return form and { { spell = 9634, name = "Dire Bear Form", caster = ME } } or {} end
  return obs(100, { unit(CHAP, "Mangled Cadaver", 28, 0) }, { class = 11 })
end
local o = bear(true)
expect(back_at(o) and cast[1] == "16857@" .. CHAP and said[1]:find("Faerie Fire", 1, true), "a bear pulls with Faerie Fire", table.concat(cast, " ") .. " " .. table.concat(said, " | "))
o = bear(false)
expect(not back_at(o) and #cast == 0, "out of the form: walked up to as before", #cast)
-- The form known and not on: the bear first, then the pull (Nordan, Stratholme, 2026-12-27 09:03:01).
local function man(tick, extra, shape)
  local o = bear(shape)
  local was = wb.spell
  wb.spellbook = function() return { { id = 16857, name = "Faerie Fire (Feral)", level = 24, passive = false }, { id = 9634, name = "Dire Bear Form", level = 40, passive = false } } end
  wb.spell_count = function() return 2 end
  wb.spell = function(id) return id == 9634 and { name = "Dire Bear Form", cost = 0, cost_percent = 35, power_type = 0, cooldown = 0, cast_time = 0, effects = { 6, 0, 0 },
                                                   points = { 0, 0, 0 }, auras = { 36, 0, 0 }, targets = { 1, 0, 0 } } or was(id) end
  o.tick, o.base_mana, o.power, o.max_power, o.power_type = tick, 2000, 4000, 4000, shape and 1 or 0
  for k, v in pairs(extra or {}) do o[k] = v end
  return o
end
o = man(100)
expect(back_at(o) and cast[1] == "9634" or cast[1] == "9634@nil", "not yet a bear: becomes one in reach of the pull", table.concat(cast, " "))
local kept = memory
o = man(103) memory = kept
expect(back_at(o) and #cast == 0, "stands until it is on", #cast)
o = man(104, nil, true) memory = kept
expect(back_at(o) and cast[1] == "16857@" .. CHAP, "then pulls", table.concat(cast, " "))
o = man(100) back_at(o) kept = memory
o = man(109) memory = kept
expect(not back_at(o) and #cast == 0, "two seconds and no bear: walked up to", #cast)
o = man(100, { power = 300 })
expect(not back_at(o) and #cast == 0, "no mana for it: walked up to", #cast)

-- Bought by a warrior who has none.
local function short(o) local s = "" for _, n in ipairs(include("camp").short(o)) do s = s .. n.kind end return s end
start() items = {}
expect(short(obs(199, {})) == "", "nobody sells any near: no round for it", short(obs(199, {})))
sellers[25873] = { { entry = 3, x = 100, y = 0, z = 0 } }
expect(short(obs(200, {}, { x = 70 })) == "w", "a warrior with nothing to throw, come to where one is sold: wanted", short(obs(200, {}, { x = 70 })))
expect(short(obs(201, {}, { x = 70, money = 900 })) == "", "not with nine silver", short(obs(201, {}, { x = 70, money = 900 })))
expect(not short(obs(202, {}, { class = 5 })):find("w"), "not for a priest")
sellers[25876] = { { entry = 1, x = 10, y = 0, z = 0 } }
sellers[29013] = { { entry = 2, x = 12, y = 0, z = 0 } }
local p, e = include("camp").shop_for(obs(203, {}), { x = 0, y = 0 }, 600, "w")
expect(p and e == 25876, "the best for our level, from who sells it", e)
start() items = { { guid = "k", entry = 25876, worn = false, slot = 25, bag = 255, inventory_type = 25, count = 1 } }
expect(short(obs(204, {})) == "", "one in the bags: no second", short(obs(204, {})))
start() items = { { guid = "g", entry = 1, worn = true, slot = 17, inventory_type = 26, count = 1 } }
expect(short(obs(205, {})) == "", "a gun worn: none", short(obs(205, {})))
-- The one bought is the best this seller really offers, by the items' own data.
local FACTS = { [1] = { inventory_type = 25, required_level = 35, dps = 9 }, [2] = { inventory_type = 25, required_level = 50, dps = 14 },
                [3] = { inventory_type = 25, required_level = 35, dps = 11 }, [4] = { inventory_type = 13, required_level = 36, dps = 30 },
                [5] = { inventory_type = 25, required_level = 36, dps = 20 } }
start() items = {}
local bought
sellers[25876] = { { entry = 77, x = 2, y = 0, z = 0 } }
wb.item = function(e) return FACTS[e] end
wb.buy = function(e) bought = e end
wb.vendor_items = function() return { npc = "v", items = { { entry = 1, price = 800 }, { entry = 2, price = 800 }, { entry = 3, price = 800 }, { entry = 4, price = 5 },
                                                           { entry = 5, price = 90000 } } } end
local seller = unit("v", "General Goods", 2, 0) seller.entry, seller.hostile = 77, false
include("camp").draw(obs(300, { seller }))
expect(bought == 3, "of what the seller offers: thrown, for our level, within the purse, the hardest", bought)
bought, memory = nil, {}
wb.vendor_items = function() return { npc = "v", items = { { entry = 4, price = 5 } } } end
include("camp").draw(obs(301, { seller }))
expect(bought == 25876, "nothing of it described yet: the one we came for", bought)

-- Flash Powder, for a rogue's Vanish (the owner, 2026-12-27).
start() items = {}
local book = {}
wb.spellbook = function() return book end
wb.spell_count = function() return #book end
local was = wb.spell
wb.spell = function(id) return id == 1857 and { name = "Vanish", cost = 0, cost_percent = 0, power_type = 3, cooldown = 180, cast_time = 0, effects = { 64, 64, 79 }, points = { 0, 0, 0 },
                                                auras = { 0, 0, 0 }, targets = { 1, 1, 1 } } or was(id) end
sellers[5140] = { { entry = 9, x = 100, y = 0, z = 0 } }
expect(not short(obs(400, {}, { class = 4 })):find("f"), "a rogue without Vanish: no powder", short(obs(400, {}, { class = 4 })))
book = { { id = 1857, name = "Vanish", level = 42, passive = false } }
expect(short(obs(401, {}, { class = 4 })) == "f", "with Vanish and none: wanted", short(obs(401, {}, { class = 4 })))
expect(not short(obs(402, {}, { class = 4, x = 5000 })):find("f"), "not where nobody sells it", short(obs(402, {}, { class = 4, x = 5000 })))
expect(not short(obs(403, {})):find("f"), "not for a warrior")
local q, e2 = include("camp").shop_for(obs(404, {}), { x = 0, y = 0 }, 600, "f")
expect(q and e2 == 5140, "who sells it, for the leader's round", e2)
items = { { guid = "p", entry = 5140, count = 3, worn = false, slot = 25, bag = 255 } }
expect(short(obs(405, {}, { class = 4 })) == "", "some left: none", short(obs(405, {}, { class = 4 })))
if bad > 0 then error("failed: " .. bad) end
