-- Trading at a smith, and with full bags at any vendor (Thrall, 2026-12-24
-- 12:20: dga placed 26 yards from Kharanos's smith, only the leader traded;
-- Degmir, 73 items and no free slot, a goods vendor 7 yards off).
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local calls = {}
local none = function() end
local open_npc
local function world(services)
  calls, open_npc = {}, nil
  for k in pairs(inc) do inc[k] = nil end
  wb = setmetatable({
    log = function() end,
    services = function() return services end,
    vendor = function(g) calls[#calls + 1] = "vendor " .. g open_npc = g end,
    vendor_items = function() return open_npc and { npc = open_npc } or nil end,
    sell = function(g) calls[#calls + 1] = "sell " .. g end,
    repair = function(g) calls[#calls + 1] = "repair " .. g end,
    approach = function(g) calls[#calls + 1] = "approach " .. g end,
    item = function(e) return e == 900 and { class = 15 } or nil end,
  }, { __index = function() return none end })
  memory = {}
  return include("camp")
end
local function o(t, free, worn, units)
  return { tick = t, time = t / 4, level = 28, in_combat = false, moving = false, free_slots = free, errands = {}, units = units,
           items = { { guid = "g1", entry = 900, sell_price = 40, worn = false, count = 1 },
                     { guid = "w1", entry = 901, worn = true, durability = worn, max_durability = 100 } } }
end
local VENDOR = { guid = "v1", entry = 1247, hostile = false, dead = false, distance = 3, npc_flags = 128 + 1 }
local SMITH = { guid = "s1", entry = 26752, hostile = false, dead = false, distance = 3, npc_flags = 4096 + 128 }
local function joined() return table.concat(calls, ", ") end

-- 1. Bags full, no smith, a goods vendor beside us: sold there, nothing mended.
local camp = world({})
for t = 1, 12 do camp.trade(o(t, 0, 90, { VENDOR })) end
expect(joined():find("sell g1", 1, true) and not joined():find("repair", 1, true), "bags full, a vendor beside us: sold there, not mended", joined())
-- 1a. Three slots free and one stack a smith buys, the rest kept (the mage
--     with 96 conjured waters, dgh 2026-12-25 03:16:00, a town asked for at
--     the dungeon's door): no errand. Three such stacks: one. Seven free and
--     one stack: one, as before.
do
  camp = world({})
  local function bags(free, stacks)
    local ob = o(1, free, 90, {})
    ob.items = { { guid = "w1", entry = 901, worn = true, durability = 90, max_durability = 100 } }
    for i = 1, stacks do ob.items[#ob.items + 1] = { guid = "g" .. i, entry = 900, sell_price = 40, worn = false, count = 1 } end
    for i = 1, 5 do ob.items[#ob.items + 1] = { guid = "k" .. i, entry = 2288, sell_price = 0, worn = false, count = 20 } end
    return ob
  end
  expect(not camp.needs(bags(3, 1)), "three free, one stack to sell among kept goods: no errand")
  expect(camp.needs(bags(3, 3)), "three free, three stacks to sell: an errand")
  expect(camp.needs(bags(7, 1)), "seven free, one stack to sell: an errand")
  expect(camp.needs(bags(1, 1)), "one free, one stack to sell: an errand")
  expect(not camp.needs(bags(0, 0)), "none free, nothing a smith buys: no errand")
end
-- 1b. The vendor 44 yards off (Kharanos: Kreg Bilmn 33, Golorn 44): walked to; at 70, not.
camp = world({})
local far = { guid = "v2", entry = 1247, hostile = false, dead = false, distance = 44, npc_flags = 128 + 1 }
camp.trade(o(1, 0, 90, { far }))
expect(joined():find("approach v2", 1, true), "bags full, a vendor 44 yards off: walked to", joined())
camp = world({})
far.distance = 70
expect(not camp.trade(o(1, 0, 90, { far })), "bags full, a vendor 70 yards off: not", joined())
-- 1c. A vendor 53 yards off we get no nearer to (dg4h above the Wailing
--     Caverns 00:00-00:07, Kalldan Felmoon on the hill): set aside after
--     forty seconds, the tick not held, and not walked to again.
camp = world({})
far.distance = 53
local held, last_held = 0, nil
for t = 1, 400 do if camp.trade(o(t, 0, 90, { far })) then held, last_held = held + 1, t end end
expect(held > 100 and held < 200 and last_held < 200, "a vendor we get no nearer to: forty seconds, then set aside", held .. " held, last " .. tostring(last_held))
-- 1d. One we do near is not set aside.
camp = world({})
held = 0
for t = 1, 300 do far.distance = math.max(5, 53 - t * 0.2) if camp.trade(o(t, 0, 90, { far })) then held = held + 1 end end
expect(held >= 240, "a vendor we near: walked to all the way", held)
-- 1d2. A fight between two looks (Degmir at Jazzrik in the Badlands, 2026-12-27 03:21:25
--      to 03:22:21): its time is not ours at the smith; and forty seconds of trying still are.
camp = world({})
far.distance = 24
camp.trade(o(1, 0, 90, { far }))
held, last_held = 0, nil
for t = 226, 700 do if camp.trade(o(t, 0, 90, { far })) then held, last_held = held + 1, t end end
expect(held > 100 and held < 200, "after a fight of a minute he is still walked to, then forty seconds of trying", held .. " held, last " .. tostring(last_held))
far.distance = 70
-- 1e. A kept record of another shape: no error.
camp = world({})
memory.trade_aside, memory.trading = "x", { tick = 1, best = "y" }
far.distance = 53
expect(pcall(camp.trade, o(2, 0, 90, { far })), "trade_aside of another shape: no error", "")
far.distance = 70
-- 2. A smith beside us: sold and mended, as before.
camp = world({ { entry = 26752 } })
for t = 1, 80 do camp.trade(o(t, 0, 50, { SMITH })) end
expect(joined():find("sell g1", 1, true) and joined():find("repair s1", 1, true), "a smith beside us: sold and mended", joined())
-- 3. Bags with room, gear worn, only a vendor: no trade there (a smith is wanted).
camp = world({})
local any = false
for t = 1, 12 do if camp.trade(o(t, 10, 50, { VENDOR })) then any = true end end
expect(not any and #calls == 0, "room in the bags, gear worn, only a vendor: not traded there", joined())
-- 3b. Gear at 80%, room in the bags, a smith beside us: mended (dgh
--     Orgrimmar 2026-12-24 17:36-17:39: Ragdan at 80%, never mended).
camp = world({ { entry = 26752 } })
for t = 1, 80 do camp.trade(o(t, 20, 80, { SMITH })) end
expect(joined():find("repair s1", 1, true), "gear at 80% by a smith: mended", joined())
-- then not again within ten minutes
calls = {}
for t = 81, 160 do camp.trade(o(t, 20, 80, { SMITH })) end
expect(#calls == 0, "and not again within ten minutes", joined())
-- 3c. Gear at 96%: not. A smith 40 yards off at 80%: no walk to it.
camp = world({ { entry = 26752 } })
for t = 1, 80 do camp.trade(o(t, 20, 96, { SMITH })) end
expect(#calls == 0, "gear at 96% by a smith: left", joined())
camp = world({ { entry = 26752 } })
local off = { guid = "s1", entry = 26752, hostile = false, dead = false, distance = 40, npc_flags = 4096 + 128 }
for t = 1, 80 do camp.trade(o(t, 20, 80, { off })) end
expect(#calls == 0, "gear at 80%, the smith 40 yards off: no walk to it", joined())
-- 4. A member outside, 26 yards from the smith, gear worn, no water and the
--    mage beside her: the smith first, not the water ask (dga Kharanos
--    12:17:35-12:18: placed there, only the leader traded).
local function scene(MAP, what)
  local asked, went = 0, {}
  for k in pairs(inc) do inc[k] = nil end
  wb = setmetatable({
    name = "Degmir", log = function() end,
    services = function(flag) return flag == 4096 and { { entry = 26752, x = -5572, y = -476, z = 400 } } or {} end,
    sellers = function() return {} end, spawns = function() return {} end, spellbook = function() return {} end, spell_count = function() return 0 end,
    trade_ask = function() asked = asked + 1 return true end,
    approach = function(g) went[#went + 1] = g return true end, move_to = function() return true end,
    vendor = function() end, item = function() return nil end,
  }, { __index = function() return none end })
  memory = { shop = false }
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance gnomer")
  memory.woke = "used"
  local SM = { guid = "s1", entry = 26752, name = "Smith", hostile = false, dead = false, is_player = false, x = -5572, y = -476, z = 400, distance = 26,
               npc_flags = 4096, unit_flags = 0, health = 100, max_health = 100, level = 30 }
  local MAGE = { guid = "0000000000000402", name = "Degzan", class = 8, is_player = true, hostile = false, dead = false, x = -5597, y = -485, z = 400,
                 distance = 2, unit_flags = 0, npc_flags = 0, level = 28, health = 900, max_health = 900 }
  local LEAD = { guid = "0000000000000401", name = "Degdan", class = 1, is_player = true, hostile = false, dead = false, x = -5597, y = -481, z = 400,
                 distance = 2, unit_flags = 0, npc_flags = 0, level = 28, health = 900, max_health = 900 }
  for tick = 1, 20 do
    memory.now = tick / 4
    on_message("degdan", "st travel 0 -5597 -481 400 none -5597 -481 400 none 0 0")
    decide({ tick = tick, time = tick / 4, guid = "0000000000000403", map = MAP, x = -5597, y = -483, z = 400, facing = 0, health = 900, max_health = 900,
             power = 900, max_power = 900, power_type = 0, base_mana = 500, level = 28, class = 5, money = 10000, free_slots = 0,
             items = { { guid = "g1", entry = 900, sell_price = 40, worn = false, count = 1 },
                       { guid = "w1", entry = 901, worn = true, slot = 4, durability = 40, max_durability = 100 } },
             units = { SM, MAGE, LEAD }, objects = {}, errands = {}, presses = {}, auras = {},
             party = { { name = "Degdan", guid = LEAD.guid, unit = 3, is_leader = true, in_view = true, online = true, distance = 2, x = LEAD.x, y = LEAD.y,
                         z = 400, health = 900, max_health = 900, power = 100, max_power = 100, power_type = 1, level = 28, dead = false },
                       { name = "Degzan", guid = MAGE.guid, unit = 2, in_view = true, online = true, distance = 2, x = MAGE.x, y = MAGE.y, z = 400,
                         health = 900, max_health = 900, power = 900, max_power = 900, power_type = 0, level = 28, dead = false } },
             in_combat = false, moving = false, move_remaining = 0, dead = false, ghost = false })
  end
  expect(went[1] == "s1" and asked == 0, what,
         table.concat(went, ",") .. " asked " .. asked .. " branch " .. tostring(memory.branch))
end
scene(0, "a member 26 yards from the smith, worn, no water, the mage beside her: to the smith first")
-- On another continent than the next dungeon's door (dgh Orgrimmar 15:03-15:07,
-- "instance gnomer": no member traded): the same.
scene(1, "in a town on another map than the dungeon's door: to the smith all the same")
if bad > 0 then error("failed: " .. bad) end
