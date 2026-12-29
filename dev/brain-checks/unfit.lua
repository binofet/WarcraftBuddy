-- Not fit to pull (dgh BFD 2026-12-24 08:48: Ragsyn with no arrows, gear
-- unmended, the party pulled on and wiped): out to mend and buy, once a
-- run; still unfit after that, no pull.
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
local function scene(ticks, heard_unfit, worn_dur, tried)
  base("Ragdan", { items = function()
    return { { entry = 2000, count = 1, worn = true, slot = 5, durability = worn_dur, max_durability = 60, guid = "40000000000000A1" } }
  end })
  on_input("instance sfk")
  memory.run = { n = 3, at = 0, last_fight = 0, pulls = 20, kills = 30, down = {} }
  memory.stop, memory.phase = 2, "walk"
  memory.on_map, memory.arrived = 33, 0
  if tried then memory.resupplied_unfit = 3 end
  for tick = 1, ticks do
    local o = obs_of(30000 + tick, "0000000000000156", 1, { map = 33, x = -181, y = 2233, z = 77, in_combat = false })
    for i, n in ipairs({ "Ragmir", "Ragtok", "Ragsyn", "Ragbol" }) do
      o.party[i] = { name = n, guid = string.format("%016X", 0x400 + i), unit = 100 + i, in_view = true, online = true, distance = 3,
                     x = -183, y = 2233, z = 77, health = 900, max_health = 900, power = 1500, max_power = 1500, power_type = 0,
                     level = 26, dead = false }
      memory.now = o.time
      on_message(n, string.format("hi 33 %s 0 0 0 1 0 0 - 0 5000", n == "Ragmir" and "healer" or "dps") .. (heard_unfit and (" " .. (n == "Ragsyn" and heard_unfit or "-")) or ""))
    end
    decide(o)
  end
end
-- 1. The hunter heard with no ammunition: out to mend and buy, said with who.
scene(8, "a", 60)
expect(has("out to mend and buy: ragsyn:a") and memory.resupply == true, "the hunter with no ammunition: out to mend and buy", table.concat(said, " | "))
-- 2. Our own worn piece broken: the same.
scene(8, "-", 0)
expect(has("out to mend and buy: ragdan:b"), "a worn piece of ours broken: out to mend and buy", table.concat(said, " | "))
-- 3. Out for it this run already (or the trip refused) and still short: on
--    with the run, said; never a wait (Joel: companions never stop; dgh
--    Gnomeregan 17:07, before Thermaplugg: "not pulling: ragsyn:a; waiting").
scene(8, "a", 60, true)
expect(has("going on short: ragsyn:a") and not has("not pulling") and not memory.resupply, "still short after the one trip: going on, said",
       table.concat(said, " | "))
-- 3b. Twenty minutes on: no second trip, no run ended, said again.
scene(4830, "a", 60, true)
local n_said = 0
for _, l in ipairs(said) do if string.find(l, "going on short", 1, true) then n_said = n_said + 1 end end
expect(n_said >= 2 and n_said <= 4 and not has("ending the run") and not has("to the shops once more") and not memory.resupply,
       "twenty minutes short: no second trip, the run not ended, said every eight minutes", n_said .. " | " .. table.concat(said, " | "))
-- 3c. The shopping given up outside on a supply trip (dga 09:08-09:10: in and
--     out of the door every 20 s): the trip ends with it.
do
  base("Ragdan", { items = function() return {} end, move_to = function() return true end })
  on_input("instance sfk")
  memory.run = { n = 3, at = 0, last_fight = 0, pulls = 20, kills = 30, down = {} }
  memory.stop, memory.phase, memory.resupply, memory.resupplied_unfit = 2, "walk", true, 3
  memory.shop = { x = 900, y = 900, z = 50, wait = 0 }
  for tick = 1, 1200 do
    local o = obs_of(60000 + tick, "0000000000000156", 1, { map = 0, x = -230, y = 1570, z = 77, in_combat = false, moving = false })
    for i, n in ipairs({ "Ragmir", "Ragtok", "Ragsyn", "Ragbol" }) do
      o.party[i] = { name = n, guid = string.format("%016X", 0x400 + i), unit = 100 + i, in_view = true, online = true, distance = 3,
                     x = -232, y = 1570, z = 77, health = 900, max_health = 900, power = 1500, max_power = 1500, power_type = 0, level = 26, dead = false }
    end
    decide(o)
    if memory.shop == false then break end
  end
  expect(memory.shop == false and memory.resupply == nil and has("giving up the shopping: the supply trip with it"),
         "the shopping given up on a supply trip: the trip ends with it", tostring(memory.shop) .. " " .. tostring(memory.resupply) .. " | " .. table.concat(said, " | "))
end
-- 3d. Out for ammunition, the smith not standing there, no second round: the trip is over at the door (Vendan's five,
--     Scholomance, 29 Dec 2026: in and out every twenty seconds for two hours). Played from inside, through the door and back.
do
  local function trip(o)
    local door = assert(loadfile(BRAINS .. "/dungeon/instances.lua"))().instances.sfk.outside
    local inside, outs, map, x, y, z = 0, 0, 33, -229, 2109, 76
    local smith = { entry = 6028, x = door.meet.x + 25, y = door.meet.y, z = door.meet.z }
    base("Ragdan", { items = function() return { { entry = 2000, count = 1, worn = true, slot = 5, durability = o.broken and 0 or 60, max_durability = 60, guid = "40000000000000A1" } } end,
      services = function(flag) return flag == 4096 and map == 0 and { smith } or {} end,
      sellers = function(item) return o.sold and item == 3030 and { { entry = 1, x = smith.x + 5, y = smith.y, z = smith.z } } or {} end,
      move_to = function(a, b, c) x, y, z = a, b, c return true end, home = function() return 0, 9000, 9000, 0 end })
    on_input("instance sfk")
    memory.run = { n = 3, at = 0, last_fight = 0, pulls = 0, kills = 0, down = {} }
    memory.stop, memory.phase, memory.on_map, memory.arrived, memory.unsold = 1, "walk", 33, 0, o.unsold
    local was = 33
    for tick = 1, 400 do   -- (then the empty keep is "done", and out for that)
      local d = map == 33 and rawget(include("instances").instances.sfk, "exit") or door.door
      if d and (d.x - x) ^ 2 + (d.y - y) ^ 2 < 9 and tick - inside > 16 then
        inside, map = tick, map == 33 and 0 or 33
        if map == 0 then x, y, z, outs = door.meet.x, door.meet.y, door.meet.z, outs + 1 else x, y, z = -229, 2109, 76 end
      end
      local ob = obs_of(300000 + tick, "0000000000000156", 1, { map = map, x = x, y = y, z = z, in_combat = false })
      for i, n in ipairs({ "Ragmir", "Ragtok", "Ragsyn", "Ragbol" }) do
        ob.party[i] = { name = n, guid = string.format("%016X", 0x400 + i), unit = 100 + i, in_view = true, online = true, distance = 3, x = x - 2, y = y, z = z,
                        health = 900, max_health = 900, power = 100, max_power = 100, power_type = 1, level = 25, dead = false }
        memory.now = ob.time
        on_message(n, string.format("hi %d %s 0 0 0 1 0 0 - 0 5000 %s", map, n == "Ragmir" and "healer" or "dps", n == "Ragsyn" and "a" or "-"))
      end
      -- What the round of the first list left: made for this run, and the smith gone.
      if map == 0 and was == 33 then memory.start_shop, memory.shop_bad = 3, { { x = smith.x, y = smith.y, map = 0 } } end
      was = map
      decide(ob)
    end
    return outs, map
  end
  local outs, map = trip({})
  expect(outs == 1 and map == 33 and memory.resupply == nil, "out for ammunition, nothing to shop: out once, in, and on", outs .. " times out, map " .. map .. " | " .. table.concat(said, " | "))
  outs, map = trip({ unsold = "sfk" })
  expect(outs == 0 and has("going on short: ragsyn:a") and has("nobody by the door sells ammunition"), "nobody sells any there, and we know it: no trip", outs .. " | " .. table.concat(said, " | "))
  trip({ unsold = "sfk", broken = true })
  expect(has("out to mend and buy") ~= nil, "a broken piece beside it: out all the same", table.concat(said, " | "))
  trip({ unsold = "rfk" })
  expect(has("out to mend and buy") ~= nil, "known of another dungeon only: out", table.concat(said, " | "))
end
-- 3e. The first stall on the way to a smith: where, the goal and the path
--     said; that smith set aside and another sought (Thrall).
do
  base("Ragdan", { items = function() return {} end, move_to = function() return true end,
                   path = function() return { points = { { -230, 1570, 77 }, { -260, 1600, 80 } }, length = 42, partial = true } end })
  on_input("instance sfk")
  memory.run = { n = 3, at = 0, last_fight = 0, pulls = 20, kills = 30, down = {} }
  memory.stop, memory.phase, memory.resupply, memory.resupplied_unfit = 2, "walk", true, 3
  memory.shop = { x = 900, y = 900, z = 50, wait = 0, smith = { x = 900, y = 900, map = 0 } }
  memory.go_last = { x = 900, y = 900, tick = 1, why = "to the smith" }
  for tick = 1, 400 do
    local o = obs_of(70000 + tick, "0000000000000156", 1, { map = 0, x = -230, y = 1570, z = 77, in_combat = false, moving = false })
    for i, n in ipairs({ "Ragmir", "Ragtok", "Ragsyn", "Ragbol" }) do
      o.party[i] = { name = n, guid = string.format("%016X", 0x400 + i), unit = 100 + i, in_view = true, online = true, distance = 3,
                     x = -232, y = 1570, z = 77, health = 900, max_health = 900, power = 1500, max_power = 1500, power_type = 0, level = 26, dead = false }
    end
    decide(o)
    if has("set aside") then break end
  end
  expect(has("stall at -230.0 1570.0 77.0 map 0: goal ") and has("partial path, 2 points, 42 yards, ends -260.0 1600.0 80.0") and
         has("the smith at 900 900 set aside: another sought") and type(memory.shop_bad) == "table" and #memory.shop_bad == 1,
         "the first stall on the way to a smith: said where and how far the path goes; that smith set aside", table.concat(said, " | "))
end
-- 3f. No arrows sold by the smith: bought from whoever sells them in town
--     (dgh Orgrimmar 09:13, Ragsyn left with none; Thrall).
do
  local SELL = { [3030] = { { entry = 3313, x = 4000, y = 1000, z = 10 } } }
  base("Ragdan", { items = function() return {} end, move_to = function() return true end,
                   services = function() return { { entry = 6028, x = 3030, y = 1000, z = 10 } } end,
                   sellers = function(item) return SELL[item] or {} end })
  on_input("instance sfk")
  memory.run = { n = 3, at = 0, last_fight = 0, pulls = 20, kills = 30, down = {} }
  memory.stop, memory.phase, memory.resupply, memory.resupplied_unfit = 2, "walk", true, 3
  for tick = 1, 40 do
    local o = obs_of(80000 + tick, "0000000000000156", 1, { map = 0, x = 3000, y = 1000, z = 10, in_combat = false, moving = false, level = 27 })
    for i, n in ipairs({ "Ragmir", "Ragtok", "Ragsyn", "Ragbol" }) do
      o.party[i] = { name = n, guid = string.format("%016X", 0x400 + i), unit = 100 + i, in_view = true, online = true, distance = 3,
                     x = 3002, y = 1000, z = 10, health = 900, max_health = 900, power = 100, max_power = 100, power_type = 1, level = 27, dead = false }
      memory.now = o.time
      if tick % 8 == 1 then on_message(n, string.format("hi 0 dps 0 0 0 1 %d 0 %s 0 5000 %s", n == "Ragsyn" and 1 or 0, n == "Ragsyn" and "a" or "-", n == "Ragsyn" and "a" or "-")) end
    end
    decide(o)
    if type(memory.shop) == "table" then break end
  end
  local after = type(memory.shop) == "table" and memory.shop.after
  expect(after and after.x == 4000, "no arrows by the smith: the seller 1000 yards off in town is a stop", tostring(after and after.x) .. " | " .. table.concat(said, " | "))
end
-- 3g. A walk outside to the door, stalled high above it (dga 09:22-09:34,
--     above Gnomeregan's door): the stall line names the door as its goal.
do
  base("Ragdan", { items = function() return {} end, move_to = function() return true end,
                   path = function(x, y, z) return { points = { { x, y, z } }, length = 140, partial = false } end })
  on_input("instance sfk")
  memory.run = { n = 3, at = 0, last_fight = 0, pulls = 20, kills = 30, down = {} }
  memory.stop, memory.phase = 1, "walk"
  for tick = 1, 400 do
    local o = obs_of(90000 + tick, "0000000000000156", 1, { map = 0, x = -230, y = 1600, z = 217, in_combat = false, moving = false })
    for i, n in ipairs({ "Ragmir", "Ragtok", "Ragsyn", "Ragbol" }) do
      o.party[i] = { name = n, guid = string.format("%016X", 0x400 + i), unit = 100 + i, in_view = true, online = true, distance = 3,
                     x = -232, y = 1600, z = 217, health = 900, max_health = 900, power = 100, max_power = 100, power_type = 1, level = 27, dead = false }
    end
    decide(o)
    if has("stall at") then break end
  end
  expect(has("stall at") and not has("no goal known"), "a walk to the door stalled high above it: the stall line names its goal", table.concat(said, " | "))
end
-- 3h. Shopping given up by a door, then in a town far off: asked again
--     (dga 09:15, Ironforge left unmended). Near where it was given up, or
--     an old-shape memory with no place: not.
do
  local function town(quit, x)
    base("Ragdan", { items = function() return {} end, move_to = function() return true end,
                     services = function() return { { entry = 6028, x = x + 30, y = 1000, z = 10 } } end,
                     sellers = function() return {} end })
    on_input("instance sfk")
    memory.run = { n = 3, at = 0, last_fight = 0, pulls = 20, kills = 30, down = {} }
    memory.stop, memory.phase, memory.resupply = 2, "walk", true
    memory.shop, memory.shop_quit = false, quit
    for tick = 1, 40 do
      local o = obs_of(95000 + tick, "0000000000000156", 1, { map = 0, x = x, y = 1000, z = 10, in_combat = false, moving = false, level = 27 })
      for i, n in ipairs({ "Ragmir", "Ragtok", "Ragsyn", "Ragbol" }) do
        o.party[i] = { name = n, guid = string.format("%016X", 0x400 + i), unit = 100 + i, in_view = true, online = true, distance = 3,
                       x = x + 2, y = 1000, z = 10, health = 900, max_health = 900, power = 100, max_power = 100, power_type = 1, level = 27, dead = false }
        memory.now = o.time
        if tick % 8 == 1 then on_message(n, string.format("hi 0 dps 0 0 0 1 %d 0 %s 0 5000 -", n == "Ragsyn" and 1 or 0, n == "Ragsyn" and "a" or "-")) end
      end
      decide(o)
      if type(memory.shop) == "table" then break end
    end
    return type(memory.shop) == "table"
  end
  expect(town({ map = 0, x = 0, y = 1000 }, 3000), "shopping given up 3000 yards off: asked again in the town here", table.concat(said, " | "))
  expect(not town({ map = 0, x = 2900, y = 1000 }, 3000), "shopping given up 100 yards off: not asked again", table.concat(said, " | "))
  expect(not town(nil, 3000), "given up with no place kept (old shape): not asked again", table.concat(said, " | "))
end
-- 3i. Stratholme, out by the hearthstone alone (Vendan's five, 2026-12-26
--     01:10-01:12): no trip for ammunition; one for a broken piece; and a
--     trip under way ends inside once all are heard and fit.
do
  local function strat(unfit, mem, ticks, worn)
    base("Ragdan", { items = function() return worn or {} end })
    on_input("instance strat")
    memory.woke, memory.inside, memory.order_check = "used", true, nil
    memory.run = { n = 3, at = 0, last_fight = 0, pulls = 0, kills = 0, down = {} }
    memory.stop, memory.phase, memory.on_map, memory.arrived = 1, "walk", 329, 0
    for k, v in pairs(mem or {}) do memory[k] = v end
    for tick = 1, ticks or 8 do
      local o = obs_of(30000 + tick, "0000000000000156", 1, { map = 329, x = 3395, y = -3380, z = 142.7, in_combat = false, level = 60 })
      for i, n in ipairs({ "Ragmir", "Ragtok", "Ragsyn", "Ragbol" }) do
        o.party[i] = { name = n, guid = string.format("%016X", 0x400 + i), unit = 100 + i, in_view = true, online = true, distance = 3, x = 3393, y = -3380, z = 142.7,
                       health = 900, max_health = 900, power = 1500, max_power = 1500, power_type = 0, level = 60, dead = false }
        memory.now = o.time
        if unfit then on_message(n, string.format("hi 329 %s 0 0 0 1 0 0 - 0 5000 %s", n == "Ragmir" and "healer" or "dps", n == "Ragsyn" and unfit or "-")) end
      end
      decide(o)
    end
  end
  strat("a")
  expect(not memory.resupply and has("no trip for it, going on short") and has("short: ragsyn:a"), "no ammunition and out by the stone alone: no trip, said", table.concat(said, " | "))
  local WORN = { { entry = 2000, count = 1, worn = true, slot = 5, durability = 0, max_durability = 60, guid = "40000000000000A1" } }
  local later = { run = { n = 3, at = 0, last_fight = 0, pulls = 9, kills = 20, down = {} } }
  strat("b", later)
  expect(not memory.resupply and has("short: ragsyn:b"), "one damage dealer's piece broken there: on, short", table.concat(said, " | "))
  strat("-", later, nil, WORN)
  expect(memory.resupply and has("out to mend and buy: ragdan:b"), "the tank's broken, in mid run: out", table.concat(said, " | "))
  strat("-", nil, nil, WORN)
  expect(not memory.resupply and has("short: ragdan:b"), "the same at the run's start: no trip", table.concat(said, " | "))
  local trip = { resupply = true, resupplied_unfit = 3, resupply_why = "out to mend and buy: ragsyn:a (a: no ammunition, b: a worn piece broken)" }
  strat("-", trip)
  expect(not memory.resupply and has("all fit again"), "inside on a trip, all fit again: the trip is over", table.concat(said, " | "))
  strat(nil, trip)
  expect(memory.resupply == true, "the others not heard yet: nothing decided", tostring(memory.resupply))
  trip.run = later.run
  strat("-", trip, nil, WORN)
  expect(memory.resupply == true, "the tank's still broken: the trip stands", tostring(memory.resupply))
  strat("-", { resupply = true, resupply_why = 7 })
  expect(memory.resupply == true, "a reason of another shape: as before, no error", tostring(memory.resupply))
end
-- 3k. The same five at that door: short, they stay outside and say so, ten
--     minutes at most; made whole meanwhile, they go in (Thrall, 2026-12-26).
do
  local function door(ticks, short_till, key, mem)
    base("Ragdan", { items = function() return {} end })
    on_input("instance " .. (key or "strat"))
    memory.shop, memory.order_check = false, nil
    local out = include("instances").instances[key or "strat"].outside
    for k, v in pairs(mem or {}) do memory[k] = v end
    for tick = 1, ticks do
      local o = obs_of(tick, "0000000000000156", 1, { map = out.map, x = out.meet.x, y = out.meet.y, z = out.meet.z, in_combat = false, level = 60 })
      for i, n in ipairs({ "Ragmir", "Ragtok", "Ragsyn", "Ragbol" }) do
        o.party[i] = { name = n, guid = string.format("%016X", 0x400 + i), unit = 100 + i, in_view = true, online = true, distance = 3, x = o.x - 2, y = o.y, z = o.z,
                       health = 900, max_health = 900, power = 1500, max_power = 1500, power_type = 0, level = 60, dead = false }
        memory.heard[string.lower(n)] = { time = tick / 4, map = out.map, role = n == "Ragmir" and "healer" or "dps", close = true,
                                          unfit = n == "Ragsyn" and tick < short_till and "a" or nil }
      end
      memory.now = o.time
      decide(o)
      if has("in: entering") then return tick end
    end
  end
  local at = door(1200, 1e9)
  expect(not at and has("SHORT before Stratholme: ragsyn:a"), "at the door and short: said, not in", tostring(at) .. " " .. table.concat(said, " | "))
  at = door(3000, 1e9)
  expect(at and at >= 2400 and at < 2600 and has("still short after ten minutes"), "ten minutes of it at most, then in", tostring(at) .. " " .. table.concat(said, " | "))
  at = door(1200, 600)
  expect(at and at >= 600 and at < 700, "arrows brought meanwhile: in", tostring(at))
  at = door(300, 0)
  expect(at and at < 200 and not has("SHORT"), "nobody short: in at once", tostring(at))
  at = door(300, 1e9, "sfk")
  expect(at and at < 200, "a dungeon one can walk out of: as before", tostring(at) .. " " .. table.concat(said, " | "))
  at = door(300, 0, nil, { short_wait = 5 })
  expect(at and at < 200, "memory of another shape: no error", tostring(at))
end
-- 3j. What we lack is said when a dungeon is ordered.
do
  local WORN = { { entry = 2000, count = 1, worn = true, slot = 5, durability = 0, max_durability = 60, guid = "40000000000000A1" } }
  base("Ragdan", { items = function() return WORN end })
  on_input("instance strat")
  decide(obs_of(30001, "0000000000000156", 1, { map = 0, in_combat = false, items = WORN }))
  expect(has("not fit for") and has("a worn piece is broken"), "ordered with a broken piece worn: said at once", table.concat(said, " | "))
end
-- 4. All fit: neither.
scene(8, "-", 60)
expect(not has("out to mend") and not has("not pulling"), "all fit: on as before", table.concat(said, " | "))
-- 5. A peer of the old shape (twelve words, no fit word): fit.
scene(8, nil, 60)
expect(not has("out to mend"), "a hello with no fit word: taken as fit", table.concat(said, " | "))
if bad > 0 then error("failed: " .. bad) end
