-- The party's healer carries mana potions, bought on the way like water
-- (dga, 2026-12-23: Degmir dry three times, "no mana potion to drink").
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, kept, told, used, cast = {}, nil, {}, {}, {}
local none = function() end
local SPELLS = { [118] = "Polymorph", [12975] = "Last Stand", [2054] = "Heal" }
local function base(name, extra)
  said, kept, told, used, cast = {}, nil, {}, {}, {}
  local t = {
    name = name,
    log = function(s) said[#said + 1] = s end,
    keep = function(k) kept = k return true end, kept = function() return kept end,
    spellbook = function() return {} end, spell_count = function() return 0 end,
    services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end,
    creature = function() return { type = 7, rank = 1 } end,
    combo_points = function() return 0 end, cooldown = function() return 0 end, mounted = function() return false end,
    move_to = function() return true end, approach = function() return true end,
    tell = function(to, s) told[#told + 1] = to .. ": " .. s end,
    use_item = function(g) used[#used + 1] = g end,
    cast = function(id, g) cast[#cast + 1] = SPELLS[id] or id end,
    spell = function(id)
      return SPELLS[id] and { name = SPELLS[id], cost = 0, cost_percent = 0, power_type = 0, cooldown = 0, cast_time = 0, range = 30, range_min = 0,
                              range_friend = 0, effects = { 0, 0, 0 }, points = { 0, 0, 0 }, auras = { 0, 0, 0 }, targets = { 0, 0, 0 } } or nil
    end,
  }
  for k, v in pairs(extra or {}) do t[k] = v end
  wb = setmetatable(t, { __index = function() return none end })
  for k in pairs(inc) do inc[k] = nil end
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance stocks")
  memory.woke, memory.inside = "used", true
end
local function has(text) for _, s in ipairs(said) do if string.find(s, text, 1, true) then return s end end end
local function obs_of(tick, guid, class, extra)
  local o = { tick = tick, time = tick / 4, guid = guid, map = 34, x = 0, y = 0, z = 0, facing = 0,
              health = 900, max_health = 900, power = 300, max_power = 1000, power_type = class == 1 and 1 or 0, base_mana = 300,
              level = 25, class = class, money = 10000, free_slots = 20, items = {}, units = {}, party = {}, errands = {}, presses = {},
              auras = {}, objects = {}, in_combat = true, moving = false, move_remaining = 0, dead = false, ghost = false }
  for k, v in pairs(extra or {}) do o[k] = v end
  return o
end


local POTION = { [3827] = { class = 0, subclass = 1, use_spell = 2023, required_level = 22 } }
local function healer(money, items, sellers)
  base("Degmir", {
    item = function(e) return POTION[e] end,
    spell = function(id) return id == 2023 and { name = "Restore Mana", effects = { 30, 0, 0 }, points = { 280, 0, 0 }, auras = { 0, 0, 0 } } or nil end,
    sellers = function(item) return sellers and (sellers[item] or {}) or (item == 3827 and { { entry = 2812, x = 500, y = 0, z = 0 } } or {}) end,
    items = function() return items end,
  })
  local camp = include("camp")
  camp.potions = 5
  local o = obs_of(50000, "0000000000000401", 5, { money = money, power_type = 0 })
  return camp, o
end
local function kinds(camp, o) local s = "" for _, n in ipairs(camp.short(o)) do s = s .. n.kind end return s end

-- 1. The healer with none, a purse that bears it: short of potions.
local camp, o = healer(20000, {})
expect(string.find(kinds(camp, o), "p", 1, true), "the healer with no mana potion: short of them", kinds(camp, o))
-- 2. Three in the bags: still short (under five); five: not short.
camp, o = healer(20000, { { entry = 3827, count = 3, use_spell = 2023, required_level = 22, guid = "1" } })
expect(string.find(kinds(camp, o), "p", 1, true), "three in the bags: short of five", kinds(camp, o))
camp, o = healer(20000, { { entry = 3827, count = 5, use_spell = 2023, required_level = 22, guid = "1" } })
expect(not string.find(kinds(camp, o), "p", 1, true), "five in the bags: not short", kinds(camp, o))
-- 3. A thin purse: not short.
camp, o = healer(1000, {})
expect(not string.find(kinds(camp, o), "p", 1, true), "a thin purse: none bought", kinds(camp, o))
-- 3b. A thin purse: not in the wants, but in what she lacks, for the party's funding.
camp, o = healer(1000, {})
expect(string.find(camp.lacks(o), "p", 1, true), "a thin purse: the potions lacked all the same", camp.lacks(o))
-- 3c. Nobody sells a mana potion within 2000 yards: not short (no trip, no
--     gold for them; dgh Orgrimmar 15:17-15:22, four trips for Ragmir's "p").
camp, o = healer(20000, {}, { [3827] = { { entry = 2812, x = 5000, y = 0, z = 0 } } })
expect(not string.find(kinds(camp, o), "p", 1, true) and not string.find(camp.lacks(o), "p", 1, true), "no seller near: no potion wanted",
       kinds(camp, o) .. " " .. camp.lacks(o))
-- 4. Not the healer: none.
camp, o = healer(20000, {})
camp.potions = nil
expect(not string.find(kinds(camp, o), "p", 1, true), "not the healer: none", kinds(camp, o))
-- 5. Who sells them near the smith: the best the level allows.
camp, o = healer(20000, {}, { [3827] = { { entry = 2812, x = 100, y = 0, z = 0 } }, [3385] = { { entry = 1307, x = 50, y = 0, z = 0 } } })
local p, item = camp.shop_for_potions(o, { x = 0, y = 0, z = 0 }, 600)
expect(p and p.entry == 2812 and item == 3827, "the seller of the best potion for level 25 near the smith", tostring(item))
-- 6. Water leaves 50 silver for the potions: a run's worth held, the purse at
--    48 silver, no more bought (Degmir, 18:47: 90 nectar, 11962c to 562c).
local NECTAR = 1708
local bought
local function at_seller(money, held_water, want_potions)
  local items = {}
  if held_water > 0 then items[1] = { entry = NECTAR, count = held_water, use_spell = 1137, required_level = 25, guid = "9" } end
  base("Degmir", {
    item = function(e) return POTION[e] or (e == NECTAR and { class = 0, subclass = 5, use_spell = 1137, required_level = 25 }) or nil end,
    spell = function(id)
      if id == 2023 then return { name = "Restore Mana", effects = { 30, 0, 0 }, points = { 280, 0, 0 }, auras = { 0, 0, 0 } } end
      if id == 1137 then return { name = "Drink", effects = { 6, 0, 0 }, points = { 0, 0, 0 }, auras = { 85, 0, 0 } } end
    end,
    items = function() return items end,
    vendor_items = function() return { npc = "f130000000000777" } end,
    buy = function(e, n) bought = (bought or 0) + n end,
  })
  bought = 0
  local camp = include("camp")
  camp.potions = want_potions and 3 or nil
  camp.run_drinks = 40
  local o = obs_of(50000, "0000000000000401", 5, { money = money, power_type = 0, in_combat = false, items = items })
  o.units[1] = { guid = "f130000000000777", entry = 777, distance = 2, dead = false }
  memory.drawing = { tick = 49990, n = 0, place = { entry = 777, x = 0, y = 0, z = 0 }, item = NECTAR, need = nil }
  -- Mid-trip (the trip began short of water): the need as short() makes it.
  local n = held_water
  memory.drawing.need = { kind = "d", have = function() return n end, want = 80, keep = camp.purse_keep and camp.purse_keep(o), enough = 40 }
  camp.draw(o)
  return camp, o
end
camp, o = at_seller(4800, 45, true)
expect(bought == 0, "a run's worth held, 48 silver left, potions wanted: no more water", bought)
-- 7. Below a run's worth: water still bought, potions or not.
camp, o = at_seller(4800, 10, true)
expect(bought == 1, "below a run's worth: water bought", bought)
-- 8. No potions wanted (not the healer, nothing to train): up to twice a run, as before.
camp, o = at_seller(4800, 45, false)
expect(bought == 1, "no potions wanted: water up to twice a run, as before", bought)
-- Refused as not ready: held for that fight and no longer (Oulmir, 2026-12-27 06:30:04 to 07:12:48).
do
  local bag = { { entry = 3827, count = 4, use_spell = 2023, required_level = 22, guid = "POT" } }
  healer(20000, bag)
  local presses = {}
  wb.use_item = function(g)
    used[#used + 1] = g
    table.insert(presses, 1, { id = #used, spell = 2023, stage = "failed", reason = 67, age = 0 })
  end
  local function run(from, to, fights)
    for t = from, to do
      local foe = { guid = "FOE", target = "0000000000000401", hostile = true, health = 900, max_health = 900, unit_flags = 0x80000, x = 2, y = 0, z = 0, distance = 2,
                    bearing = 0, targeting_me = true, moving = false, dead = false, level = 25, entry = 99, name = "Beast" }
      local o = obs_of(t, "0000000000000401", 5, { power = 20, power_type = 0, items = bag, presses = presses, in_combat = fights, units = fights and { foe } or {} })
      memory.now = o.time
      decide(o)
    end
  end
  run(60000, 60120, true)
  expect(#used == 1 and has("not again this fight"), "refused as not ready: asked once in that fight", #used .. " " .. table.concat(said, " | "))
  run(60121, 60140, false)
  run(60141, 60260, true)
  expect(#used == 2, "the next fight: asked again", #used)
  -- Pressed on a fight's last tick: that fight's answer, read in the next, does not hold the next.
  run(60261, 60280, false)
  local t, n = 60281, #used
  while #used == n and t < 60400 do run(t, t, true) t = t + 1 end
  run(t, t + 3, false)
  run(t + 4, t + 60, true)
  expect(#used == n + 2, "refused on the last tick of a fight: the next fight asks for itself", #used - n)
  -- One drunk in the fight before: its minute runs from that fight's end, and it is asked for again when that is over
  -- (Finnus and Degmir on Zul'Farrak's stair, 30 December 2026).
  local ready, now_tick = 0, 0
  wb.use_item = function(g)
    local ok = now_tick >= ready
    used[#used + 1] = g
    table.insert(presses, 1, { id = 1000 + #used, spell = 2023, stage = ok and "launched" or "failed", reason = not ok and 67 or 0, age = 0 })
    if ok then ready = 1e9 end
  end
  local function go_on(from, to, fights)
    for t = from, to do
      now_tick = t
      if not fights and ready == 1e9 then ready = t + 240 end
      run(t, t, fights)
    end
  end
  memory.mana_pot, used, said = nil, {}, {}
  go_on(61000, 61100, true)
  expect(#used == 1 and has("mana potion drunk"), "drunk in the first wave", #used)
  go_on(61101, 61160, false)
  go_on(61161, 61500, true)
  expect(#used == 3 and has("minute runs, again in") and ready == 1e9 and not has("not again this fight"),
         "the second wave a quarter of a minute later: refused once, then drunk when its minute is over", #used .. " " .. table.concat(said, " | "))
  -- A healing potion drunk in the fight before counts the same: all potions share the minute.
  memory.mana_pot, used, said, ready = {}, {}, {}, 0
  memory.potion = { used = 0, refused = 0 }
  go_on(62000, 62001, false)
  now_tick, memory.potion.used, ready = 62002, 1, 1e9
  local full = obs_of
  obs_of = function(t, g, d, e) if t < 62060 then e.power = 900 end return full(t, g, d, e) end
  go_on(62002, 62040, true)
  go_on(62041, 62060, false)
  go_on(62061, 62400, true)
  obs_of = full
  expect(#used == 2 and has("minute runs, again in") and ready == 1e9, "after a healing potion too", #used .. " " .. table.concat(said, " | "))
  memory.mana_pot = 7
  expect(pcall(run, 60501, 60502, false), "memory.mana_pot of another shape: no error", "")
end
if bad > 0 then error("failed: " .. bad) end
