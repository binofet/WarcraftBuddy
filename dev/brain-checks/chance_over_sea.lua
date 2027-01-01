-- A chance five with a way over the sea (chance.lua with crossing.lua): the
-- minutes to the door have no limit, a wait at the ship is no standstill, one
-- who left is not waited for, and nobody parts with the gear in the bags.
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local inc, said, told, left, store
local function plain(n)   -- as the client: beside the policy, then one up; `under` is the policy's folder
  if inc[n] == nil then
    local f = loadfile(BRAINS .. "/" .. UNDER .. "/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua")
    if not f then error("include: cannot read " .. n) end
    inc[n] = f() or true
  end
  return inc[n]
end
local function copy(t) if type(t) ~= "table" then return t end local o = {} for k, v in pairs(t) do o[k] = copy(v) end return o end
local function start(name, under)
  UNDER, inc, said, told, left = under, {}, {}, {}, 0
  include = plain
  decide, on_input, on_message, on_invite = nil, nil, nil, nil
  wb = setmetatable({ name = name, log = function(t) said[#said + 1] = t end, tell = function(n, t) told[#told + 1] = n .. " " .. t end,
    kept = function() return copy(store) end, keep = function(k) store = copy(k) end, leave_party = function() left = left + 1 end,
    spellbook = function() return {} end, spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end,
    spawns = function() return {} end, creature = function() return { type = 7, rank = 1 } end, combo_points = function() return 0 end,
    cooldown = function() return 0 end, mounted = function() return false end, sight = function() return true end,
    move_to = function() return true end, approach = function() return true end }, { __index = function() return none end })
  memory = {}
end
local function obs_at(sec, map, mates)
  local o = { tick = sec * 4, time = sec, guid = "0000000000000300", map = map, x = 0, y = 0, z = 0, facing = 0, health = 900, max_health = 900, power = 0,
    max_power = 1000, power_type = 1, base_mana = 300, level = 24, class = 1, money = 10000, free_slots = 20, items = {}, units = {}, party = {}, quests = {},
    errands = {}, presses = {}, auras = {}, objects = {}, in_combat = false, moving = false, move_remaining = 0, dead = false, ghost = false }
  for i, n in ipairs(mates or {}) do
    o.party[i] = { name = n, guid = "000000000000040" .. i, in_view = false, online = true, distance = 99, health = 900, max_health = 900, power = 900,
      max_power = 1000, power_type = 0, level = 24, dead = false }
  end
  return o
end
local function walked(sec, map, mates, x) local o = obs_at(sec, map, mates) o.x = x return o end
local function heard(text) for _, t in ipairs(said) do if string.find(t, text, 1, true) then return true end end return false end
local function word(text) for _, t in ipairs(told) do if string.find(t, text, 1, true) then return true end end return false end
local party = function() assert(loadfile(BRAINS .. "/dungeon/party.lua"))() end
local ALL = { "Healo", "Mago", "Lokko", "Roga" }
local DM = "party Tanko Healo Mago Lokko Roga dm"
local function sea(sec, map, mates, race) local o = obs_at(sec, map, mates or ALL) o.race = race or 2 return o end
local function go(name, key)
  store = {}
  start(name, "dungeon") party() on_input(key or DM)
end
-- chance.lua's own step, with the place of the party's row
local rows = assert(loadfile(BRAINS .. "/dungeon/instances.lua"))().instances
local function step(o, name, key)
  memory.now = o.time
  return include("chance").step(o, { "tanko", "healo", "mago", "lokko", "roga", single = true },
    { leading = name == "Tanko", here = rows[key or "dm"], tell_all = function(t) told[#told + 1] = "all " .. t end, foes = function() return {} end, fight = none })
end

-- the minutes to the door
go("Tanko")
step(sea(1000, 1), "Tanko")
memory.crossing = { key = "dm", word = "go", at = {} }
step(sea(1001, 1), "Tanko")
step(sea(1000 + 3960, 0), "Tanko")   -- 66 minutes, as Husdan's five
expect(not memory.chance.quit, "66 minutes to the door over the sea: still on", memory.chance.quit)
memory.crossing = nil
step(sea(1000 + 12000, 0), "Tanko")
expect(not memory.chance.quit, "over there on foot, longer than three hours: still on", memory.chance.quit)
step(sea(1000 + 12000, 36), "Tanko")
expect(heard("at the door over the sea after 200 minutes"), "how long it took is said at the door", said[#said])
memory.run = type(memory.run) == "table" and memory.run or {}
memory.run.pulls = 7
step(sea(1000 + 12000 + 8040, 36), "Tanko")
expect(not memory.chance.quit, "134 minutes inside after it, and fighting: still on", memory.chance.quit)
step(sea(1000 + 12000 + 10900, 36), "Tanko")
expect(string.find(tostring(memory.chance.quit), "nothing fought and nothing passed for 47 minutes", 1, true) ~= nil, "nothing fought since, 47 minutes: over", memory.chance.quit)
go("Tanko")
step(sea(1000, 1), "Tanko") step(sea(1000 + 2710, 1), "Tanko")
expect(memory.chance.quit == "not all at the door in 45 minutes", "never set out for the ship: 45 minutes, as before", memory.chance.quit)
go("Tanko")
step(sea(1000, 0, nil, 1), "Tanko") step(sea(1000 + 2710, 0, nil, 1), "Tanko")
expect(memory.chance.quit == "not all at the door in 45 minutes", "the Alliance by land: as before", memory.chance.quit)
go("Healo")
step(sea(1000, 1), "Healo")
memory.crossing = { key = "dm", word = "go", at = {} }
memory.heard = { tanko = { time = 1000 + 17990 } }
step(sea(1000 + 18000, 1), "Healo")
expect(not memory.chance.over, "a member on that way, the leader heard: on", memory.chance.over)
memory.heard = { tanko = { time = 1000 + 17990 } }
step(sea(1000 + 18700, 1), "Healo")
expect(memory.chance.over == "no word of the leader for ten minutes", "and not heard for ten minutes: over", memory.chance.over)

-- a wait at the ship
go("Tanko")
step(sea(1000, 0), "Tanko")
memory.crossing = { key = "dm", word = "on", at = {} }
memory.still_wait, memory.still, memory.chance.ask = { tick = 1, placed = true }, { placed = true }, { time = 1000, x = 0, y = 0, map = 0 }
step(sea(2000, 0), "Tanko")
expect(not memory.chance.quit, "a long wait for the fifth: no standstill", memory.chance.quit)
memory.crossing = nil
step(sea(2001, 0), "Tanko")
expect(not memory.chance.quit, "nor the moment the wait is over", memory.chance.quit)
memory.still = { placed = true }
step(sea(2002, 0), "Tanko")
expect(memory.chance.quit == "a standstill", "a standstill later on foot is one", memory.chance.quit)

-- one who left
go("Tanko")
step(sea(1000, 1), "Tanko")
memory.crossing = { key = "dm", word = "go", at = {} }
step(sea(1001, 1, { "Healo", "Mago", "Lokko" }), "Tanko")
expect(not memory.chance.quit, "one not in the party yet: on", memory.chance.quit)
step(sea(1002, 1), "Tanko") step(sea(1003, 1, {}), "Tanko")
expect(not memory.chance.quit, "no party shown at all: on", memory.chance.quit)
step(sea(1004, 1, { "Healo", "Mago", "Lokko" }), "Tanko")
expect(memory.chance.quit == "roga left the party on the way", "one who was in it and left: given up", memory.chance.quit)

-- one who never set out (Rinhil's five, 27 Dec: "waiting for pirmir", seventeen hours)
do
  local THREE = { "Healo", "Mago", "Lokko" }
  local function sail(at, map, mates, sec, since)
    go("Tanko")
    step(sea(1000, 1), "Tanko")   -- (all in one group here only to have the way over the sea begun)
    memory.chance.with = nil
    memory.crossing = { key = "dm", word = "go", at = at, since = (since or 1001) * 4 }
    step(sea(1001, 1, THREE), "Tanko") step(sea(sec or 1400, map, mates or THREE), "Tanko")
    return memory.chance.quit
  end
  local quit = sail({}, 0)
  expect(quit == "roga never set out with us", "over the sea, and one never heard and never in the group: given up", quit)
  expect(memory.chance.over and word("part roga_never_set_out"), "the others are told, and part", table.concat(told, " | "))
  expect(sail({}, 0, {}) ~= nil, "nobody ever came: given up", memory.chance.quit)
  expect(sail({ roga = { s = "coming", time = 1100 } }, 0) == nil, "heard once, silent since: waited for", memory.chance.quit)
  expect(sail({}, 1) == nil, "ourselves not over yet: on", memory.chance.quit)
  expect(sail({}, 0, nil, 1400, 1390) == nil, "ten seconds after a restart: not judged yet", memory.chance.quit)
  expect(sail({}, 0, ALL) == nil, "in the group and silent, off line it may be: waited for", memory.chance.quit)
end

-- beaten outside
do
  go("Tanko")
  step(sea(1000, 0), "Tanko")
  local function fall(sec, ghosts, me)
    local o = sea(sec, 0) o.dead = me ~= false
    for i, m in ipairs(o.party) do if i <= ghosts then m.health = 1 end end
    step(o, "Tanko")
  end
  fall(1100, 3) expect(not memory.chance.lost, "four of five down: no defeat", memory.chance.lost)
  fall(1101, 4) fall(1102, 4)
  expect(memory.chance.lost == 1, "all five down outside: one, once", memory.chance.lost)
  step(sea(1200, 0), "Tanko")
  memory.crossing = { key = "dm", word = "on", at = {} }
  fall(1300, 4) expect(memory.chance.lost == 1, "on the stretch where we mean to die: none", memory.chance.lost)
  memory.crossing = nil step(sea(1301, 0), "Tanko")
  fall(1400, 4) step(sea(1500, 0), "Tanko") expect(not memory.chance.quit, "two: on", memory.chance.quit)
  fall(1600, 4)
  expect(memory.chance.over == "three defeats on the way" and word("all part three_defeats_on_the_way"), "the third: parted at once, dead as we are", tostring(memory.chance.over))
  go("Healo")
  step(sea(1000, 0), "Healo")
  memory.chance.crowded = "players of the other side by our bodies"
  step(sea(1001, 0), "Healo")
  expect(word("giveup players_of_the_other_side_by_our_bodies"), "a member with players by its body: told to the leader", table.concat(told, " | "))
end

-- the run begun, and its leader killed outside by one far above us (Seldan's five on the way back to Gnomeregan, 28 Dec: out for 21 hours)
do
  local function killed(began, map, by, me)
    go(me or "Tanko")
    step(sea(1000, began and 36 or 0, nil, 1), me or "Tanko")
    memory.died = { tick = 1, map = map, by = by }
    local o = sea(1100, map, nil, 1) o.dead = true
    step(o, me or "Tanko")
    return memory.chance.quit
  end
  expect(killed(true, 0, true) == "killed outside by one far above us", "by one far above us on the way back: given up", memory.chance.quit)
  expect(not memory.chance.over, "not parted while dead", memory.chance.over)
  memory.died = nil
  step(sea(1130, 0, nil, 1), "Tanko")
  expect(memory.chance.over and word("all part killed_outside_by_one_far_above_us"), "up again: parted, the others told", table.concat(told, " | "))
  expect(not killed(true, 0, nil), "by one of our own level: on", memory.chance.quit)
  expect(not killed(true, 36, true), "inside: on", memory.chance.quit)
  expect(not killed(false, 0, true), "before the run began: on", memory.chance.quit)
  expect(not killed(true, 0, true, "Healo"), "a member: the leader's to say", memory.chance.quit)
end

-- the gear on again before we part: the whole policy, the piece in the bags
local function piece(worn) return { guid = "P1", entry = 1, name = "Vest", worn = worn, slot = 5, max_durability = 50, durability = 50, count = 1 } end
local function undressed(name)
  go(name)
  local worn, asked = false, 0
  wb.items = function() return { piece(worn) } end
  wb.equip = function(g) asked = asked + 1 if g == "P1" then worn = true end end
  decide(sea(1000, 0))
  memory.crossing = { key = "dm", word = "on", started = true, at = {}, since = 4000 }
  memory.enemy_ground = { to = { x = 900, y = 0, z = 0 }, map = 0, stage = "bare", bared = true, off = { { g = "P1", s = 5 } }, deaths = 1, won = {}, was = { P1 = 50 }, spent = 5 }
  store.enemy_ground, store.crossing = { x = 1 }, { key = "dm", word = "on" }
  return function() return worn end
end
for _, name in ipairs({ "Tanko", "Healo" }) do
  local worn = undressed(name)
  if name == "Tanko" then memory.chance.quit = "three wipes" else on_message("Tanko", "part three_wipes") end
  local early
  for t = 1, 40 do
    local o = sea(1000, 0) o.tick, o.time = 4000 + t, 1000 + t / 4
    if not memory.chance.over then decide(o) early = early or memory.chance.over and not worn() end
  end
  expect(worn() and not early and memory.chance.over == "three wipes", name .. ": dressed first, then parted", tostring(worn()) .. " " .. tostring(memory.chance.over))
  expect(memory.crossing == nil and store.crossing == nil and store.enemy_ground == nil, name .. ": nothing of the way is left for the next five", tostring(store.crossing) .. tostring(store.enemy_ground))
end
if bad > 0 then error(bad .. " wrong") end
