-- A chance five (dungeon/chance.lua): the party given by word, kept over a
-- restart, one run with an end, and another policy holding it.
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
local FIVE = "party Tanko Healo Mago Lokko Roga wc"
local party = function() assert(loadfile(BRAINS .. "/dungeon/party.lua"))() end

-- the word
store = { bars = 1 }
start("Tanko", "dungeon") party()
on_input(FIVE)
expect(heard("; we lead"), "the first name leads", said[#said])
expect(store.chance and store.chance.key == "wc" and store.bars == 1, "kept, the rest of the store untouched")
expect(not pcall(on_input, "party Tanko Healo Mago Lokko wc"), "four names are refused")
expect(not pcall(on_input, "party Tanko Healo Mago Lokko Ragtok wc"), "one with a party of its own is refused")
expect(not pcall(on_input, "party Tanko Healo Mago Lokko Roga gnomeregan"), "no such dungeon, refused")
expect(not pcall(on_input, "party Tanko Healo Mago Lokko Roga bfd"), "a door nobody can walk to is refused")
start("Ragdan", "dungeon") party()
expect(not pcall(on_input, FIVE), "our own seven keep their list")

-- an invitation the server holds from before the policy ran (Laxbel, 2026-12-26 07:52:51)
do
  local function declines(name, mates)
    store = nil
    start(name, "dungeon") party()
    local n = 0
    wb.decline_invite = function() n = n + 1 end
    on_input(FIVE)
    for t = 400, 480 do local o = obs_at(100, 1, mates) o.tick, o.time = t, t / 4 decide(o) end
    return n
  end
  local n = declines("Healo")
  expect(n >= 1 and n <= 3, "in no group: what the server may hold is declined, not every tick", n)
  n = declines("Healo", { "Tanko" })
  expect(n == 0, "in the group: nothing declined", n)
  n = declines("Tanko")
  expect(n == 0, "the leader: nothing declined", n)
end
store = { bars = 1 }
start("Tanko", "dungeon") party()
on_input(FIVE)

-- a restart: memory gone, the store there
start("Tanko", "dungeon") party()
expect(memory.instance == "wc" and memory.chance and memory.chance.names[1] == "tanko", "taken up from what is kept")

-- the end after the run
local ok, err = pcall(decide, obs_at(1000, 43, { "Healo" }))
expect(ok, "a tick inside runs", err)
expect(left == 0, "nobody parts at the start")
memory.run.done, memory.run.down = true, { [1] = true, [2] = true }
decide(obs_at(1001, 1, { "Healo" }))
expect(word("healo part done") and left == 1 and heard("the run is done, 2 bosses down"), "after the run they part", said[#said])
expect(word("healo downs 2"), "and the others are told how many fell")
expect(store.chance == nil and store.bars == 1, "nothing of it is kept")
decide(obs_at(1002, 1))
expect(left == 1, "parted once")

-- who heals: said once by the one who does, and the leader's last line has the class, the deaths and the time dead
do
  local keep = store
  store = nil
  for class, what in pairs({ [5] = "priest", [7] = "shaman", [11] = "druid", [2] = "paladin" }) do
    start("Healo", "dungeon") party() on_input(FIVE)
    for t = 0, 3 do local o = obs_at(1100 + t, 43, { "Tanko" }) o.class = class pcall(decide, o) end
    local n = 0
    for _, s in ipairs(said) do if s:find("heals this run, as a " .. what .. ", level 24", 1, true) then n = n + 1 end end
    expect(n == 1, "the healer says it once: a " .. what, n)
    expect((memory.healing == true) == (class ~= 5), "and only one who is no priest heals by the word", tostring(memory.healing))
  end
  start("Mago", "dungeon") party() on_input(FIVE)
  for t = 0, 3 do local o = obs_at(1100 + t, 43, { "Tanko" }) o.class = 7 pcall(decide, o) end
  expect(not heard("heals this run") and not memory.healing, "a shaman who is not the healer: neither")
  start("Tanko", "dungeon") party() on_input(FIVE)
  local function at(sec, map, dead)
    local o = obs_at(sec, map, { "Healo", "Mago" })
    o.party[2].dead = dead
    o.units[1] = { guid = o.party[1].guid, name = "Healo", class = 7, is_player = true, hostile = false, dead = false, health = 900, max_health = 900, distance = 9, bearing = 0,
      x = 9, y = 0, z = 0, level = 24, moving = false, power = 900, max_power = 1000, power_type = 0, unit_flags = 0 }
    decide(o)
  end
  at(1200, 43) at(1201, 43, true) at(1211, 43, true) at(1212, 43) at(1213, 43, true) at(1214, 43)
  memory.run.done, memory.run.down = true, { [1] = true }
  at(1215, 1)
  expect(heard("healed by healo, shaman of 24: wc, 1 bosses, 2 deaths, 12 s dead or a ghost"), "the leader's last line", said[#said])
  store = keep
end

-- given up: three wipes, then five minutes of walking out in vain
start("Tanko", "dungeon") party() on_input(FIVE)
decide(obs_at(2000, 43, { "Healo" }))
for t = 1, 20 do decide(walked(2000 + t, 43, { "Healo" }, t * 6)) end
memory.run.wipes = 3
decide(obs_at(2021, 43, { "Healo" }))
expect(heard("given up (three wipes), walking out") and left == 0, "three wipes: given up, walking out")
expect(memory.stop > 5 and memory.phase == "leave", "the route is at its end", tostring(memory.stop) .. " " .. tostring(memory.phase))
decide(obs_at(2322, 43, { "Healo" }))
expect(word("healo part three_wipes") and left == 1, "five minutes on they part where they stand")

-- walking out from far: as long as they come nearer the door, a quarter of an hour at most
do
  local function out(step, secs)
    start("Tanko", "dungeon") party() on_input(FIVE)
    decide(walked(2000, 43, { "Healo" }, 3000))
    memory.run.wipes = 3
    for t = 1, secs, 10 do decide(walked(2000 + t, 43, { "Healo" }, 3000 - t * step)) if left > 0 then return t end end
  end
  expect(out(1, 800) == nil, "nearer all the time: still walking after thirteen minutes", "parted")
  local t = out(0, 800)
  expect(t and t > 300 and t < 330, "no nearer: five minutes", tostring(t))
  t = out(1, 1200)
  expect(t and t > 900 and t < 930, "a quarter of an hour at most", tostring(t))
  start("Tanko", "dungeon") party() on_input(FIVE)
  decide(walked(2000, 43, { "Healo" }, 3000)) memory.run.wipes = 3
  decide(walked(2001, 43, { "Healo" }, 3000)) memory.chance.off, memory.chance.nearer = "x", {}
  local ok, err = pcall(decide, walked(2002, 43, { "Healo" }, 3000))
  expect(ok and left == 0, "memory of another shape: no error", tostring(err))
end

-- standing still for six minutes: no ask to be placed, given up
start("Tanko", "dungeon") party() on_input(FIVE)
for t = 0, 380 do decide(obs_at(2500 + t, 1)) end
expect((heard("over (wc), a standstill") or heard("over (wc), no way on from here")) and not heard("PLACE US"), "a standstill of six minutes ends it, nobody is asked", said[#said])

start("Tanko", "dungeon") party() on_input(FIVE)
decide(obs_at(2900, 43, { "Healo" }))
on_message("Stranger", "giveup x") decide(obs_at(2901, 43, { "Healo" }))
expect(not heard("given up"), "a stranger's word gives nothing up")
on_message("Mago", "giveup no_way") decide(obs_at(2902, 43, { "Healo" }))
expect(heard("given up (mago: no way), walking out"), "a member's does", said[#said])

-- inside without our healer in the group (Huldan's five, Zul'Farrak, 30 December 2026, after a restart)
do
  local function quit(mates, map, again)
    store = nil
    start("Tanko", "dungeon") party() on_input(FIVE)
    if again then start("Tanko", "dungeon") party() end   -- a restart: only what is kept
    decide(obs_at(2950, map or 43, mates)) decide(obs_at(2951, map or 43, mates))
    return memory.chance.quit
  end
  local gone = "our healer healo is not in our group any more"
  expect(quit({ "Mago", "Roga" }, 43, true) == gone and heard("walking out"), "after a restart, in a group of three without the healer: given up", quit({ "Mago", "Roga" }, 43, true))
  expect(quit({ "Mago", "Roga" }) == gone, "without a restart: the same", quit({ "Mago", "Roga" }))
  expect(quit({ "Mago", "Healo" }) == nil, "the healer in it: on", quit({ "Mago", "Healo" }))
  expect(quit({}, 43, true) == nil, "after a restart, the group not told yet: on", quit({}, 43, true))
  expect(quit({ "Mago", "Roga" }, 1) == nil, "still gathering outside: on", quit({ "Mago", "Roga" }, 1))
end

-- never all at the door
start("Tanko", "dungeon") party() on_input(FIVE)
for t = 3000, 5600, 20 do decide(walked(t, 1, nil, t % 40 * 3)) end
expect(heard("we try the walk") and not heard("PLACE US"), "a far door: the walk is tried, nobody is asked", said[#said])
expect(not heard("over ("), "under 45 minutes: still gathering")
decide(walked(5701, 1, nil, 9))
expect(heard("over (wc), not all at the door"), "45 minutes and not in: over", said[#said])

-- no hours of its own: on as long as they get on (three until 27 December 2026)
do
  local function last(step, wipes, out, fight)
    start("Tanko", "dungeon") party() on_input(FIVE)
    for t = 0, 25200, 60 do
      local o = walked(20000 + t, 43, { "Healo" }, t % 120 * 3)
      if out and t >= 11400 and t <= 11520 then o.map, o.ghost, o.dead, o.health = 1, out == "ghost", false, 1 end
      memory.fighting = fight and 20000 or nil
      decide(o)
      memory.run.wipes = wipes and t > 12000 and 3 or 0
      memory.still, memory.still_wait, memory.chance.ask = nil, nil, nil
      if step and t % step == 0 then memory.run.pulls = (memory.run.pulls or 0) + 1 end
      if memory.chance.quit then return t, memory.chance.quit end
    end
  end
  local t, why = last(nil)
  expect(t and t > 1177 and t <= 1320 and string.find(why, "nothing fought and nothing passed for %d+ minutes"),
         "nothing fought for longer than in any won run: given up", tostring(t) .. " " .. tostring(why))
  -- Out for supplies (Lexdan's five, the Stockade, 2026-12-26: 7,913 seconds, and it won).
  do
    start("Tanko", "dungeon") party() on_input(FIVE)
    local quit
    decide(walked(20000, 43, { "Healo" }, 0))
    for t = 60, 2400, 60 do
      local o = walked(20000 + t, 1, { "Healo" }, t % 120 * 3)
      decide(o)
      memory.still, memory.still_wait, memory.chance.ask = nil, nil, nil
      quit = quit or memory.chance.quit
    end
    decide(walked(22460, 43, { "Healo" }, 0))
    expect(memory.chance.began and not quit and not memory.chance.quit, "forty minutes outside for supplies and in again: on", tostring(quit or memory.chance.quit))
  end
  t = last(1140)
  expect(not t and heard("chance five: 6 hours so far"), "a fight every nineteen minutes: seven hours and still on, each hour said", tostring(t))
  for _, how in ipairs({ "ghost", "alive" }) do
    t = last(600, nil, how)
    expect(not t, "the leader outside past three hours, " .. how .. ": on all the same", tostring(t))
  end
  t, why = last(600, true)
  expect(t and t < 12240 and why == "three wipes", "three wipes: over at once", tostring(t) .. " " .. tostring(why))
  start("Tanko", "dungeon") party() on_input(FIVE)
  decide(walked(20000, 43, { "Healo" }, 0)) memory.chance.onward = { n = 3, time = 20000, said = true }
  local ok, err = pcall(decide, walked(20001, 43, { "Healo" }, 3))
  expect(ok and type(memory.chance.onward.sig) == "string" and not memory.chance.quit, "the memory of the version before: no error, its pause begins now", tostring(err))
  memory.chance.onward = "x"
  ok, err = pcall(decide, walked(20002, 43, { "Healo" }, 3))
  expect(ok, "memory of another shape: no error", tostring(err))
end

-- a member
start("Healo", "dungeon") party() on_input(FIVE)
decide(obs_at(4000, 1, { "Stranger" }))
expect(left == 1, "out of a group with a stranger first")
do
  local was = store
  start("Healo", "dungeon") party() on_input(FIVE)
  decide(obs_at(4000, 1))
  expect(left == 1, "just named and no group in sight: out of any the server still has us in", left)
  decide(obs_at(4001, 1))
  expect(left == 1, "once", left)
  start("Healo", "dungeon") party()   -- a restart in the run
  decide(obs_at(4002, 1))
  expect(memory.chance and left == 0, "after a restart, the frames still empty: in the party", left)
  start("Healo", "dungeon") party() on_input(FIVE)
  decide(obs_at(4000, 1, { "Tanko" }))
  expect(left == 0, "the tank's group already: stays", left)
  store = was
  start("Healo", "dungeon") party() on_input(FIVE) decide(obs_at(4000, 1, { "Stranger" }))
end
on_message("Mago", "part done") decide(obs_at(4001, 1))
expect(not heard("over ("), "only the leader's word parts us")
on_message("Mago", "downs 9")
on_message("Tanko", "downs 7")
on_message("Tanko", "part three_wipes") decide(obs_at(4002, 1))
expect(heard("over (wc), three wipes"), "the leader's word parts us", said[#said])
expect(heard("three wipes, 7 bosses down"), "with the bosses the leader counted, not our own none", said[#said])
start("Healo", "dungeon") party() on_input(FIVE)
decide(obs_at(4000, 1))
memory.chance.ask = {}
decide(obs_at(4001, 1)) decide(obs_at(4360, 1))
expect(not word("giveup"), "a member stuck under six minutes says nothing")
decide(obs_at(4362, 1)) decide(obs_at(4363, 1))
local n = 0
for _, t in ipairs(told) do if string.find(t, "tanko giveup no_way_on_from_here", 1, true) then n = n + 1 end end
expect(n == 1, "six minutes: told to the leader, once")
decide(obs_at(4601, 1))
expect(heard("no word of the leader"), "ten minutes without the leader: over", said[#said])

-- held by another policy
start("Tanko", "world") store = {}
local mine = { a = 1 }
memory = mine
decide, on_input, on_message, on_invite = function() end, function() end, function() end, function() end
local d, i, m, v, walk, close = decide, on_input, on_message, on_invite, wb.move_to, wb.approach
local chance = include("dungeon/chance")
local camp_was = nil
local function whole() return memory == mine and include == plain and decide == d and on_input == i and on_message == m and on_invite == v and
  wb.move_to == walk and wb.approach == close end
expect(not chance.on() and not chance.message("x", "y"), "off before it begins")
expect(select(1, chance.begin({ "tanko", "healo", "mago", "lokko" }, "wc")) == false and whole() and not chance.on(), "a bad five: false, the caller's things back")
local yes, why = chance.begin({ "tanko", "healo", "mago", "lokko", "roga" }, "wc")
expect(yes and chance.on(), "begun", why)
expect(whole(), "the caller's memory, functions and walking are back")
chance.tick(obs_at(1000, 43, { "Healo" }))
expect(whole() and not heard("chance five: "), "after a tick too", said[#said])
expect(mine.a == 1 and mine.run == nil and mine.dungeon_memory.run ~= nil, "the dungeon's memory is its own")
expect(chance.message("healo", "in wc") and whole(), "words go to the party")
do   -- an offer of loot comes to the holder's on_roll, between two ticks
  local votes, was = {}, { wb.roll, wb.item, wb.item_name }
  wb.roll = function(source, slot, vote) votes[#votes + 1] = slot .. ":" .. vote end
  wb.item_name = function() return "Buzzer Blade" end
  mine.rolls = { { source = "f1", slot = 3, item = 2169, mask = 7 } }
  for t = 1, 200 do if #votes == 0 then local o = obs_at(1000, 43, { "Healo" }) o.tick, o.time = 4000 + t, 1000 + t / 4 chance.tick(o) end end
  expect(#votes == 1 and string.find(votes[1], "^3:") and mine.rolls == nil, "an offer of loot is voted on in the run, once", #votes .. " " .. tostring(votes[1]))
  expect(whole(), "and the caller's things are back")
  wb.roll, wb.item, wb.item_name = was[1], was[2], was[3]
end
mine.dungeon_memory.run.done = true
chance.tick(obs_at(1060, 1, { "Healo" }))
expect(not chance.on() and chance.last().done and chance.last().key == "wc", "over: the caller has the tick again")
expect(chance.begin({ "healo", "tanko", "mago", "lokko", "roga" }, "dm") and chance.on() and mine.dungeon_memory.instance == "dm", "a second five after it")
-- a restart in the middle, held
start("Tanko", "world") mine = memory
chance = include("dungeon/chance")
expect(chance.on(), "on again after a restart")
chance.tick(obs_at(1000, 1))
expect(memory == mine and mine.dungeon_memory.instance == "dm" and not heard("chance five: "), "and goes on", said[#said])
-- what it has class.lua spare is gone with its turn: outside, a blow of ours asks nobody for its files
include("dungeon/chance")
local foe = obs_at(1001, 36, { "Healo" }) foe.in_combat = true
foe.units = { { guid = "f1", entry = 1, name = "Defias Miner", x = 3, y = 0, z = 0, distance = 3, health = 500, max_health = 500, level = 18, unit_flags = 0x80000, target_guid = foe.guid, reaction = "hostile", dead = false, is_player = false, bearing = 0, facing = 0, casting = false,
  hostile = true, attackable = true, target = foe.guid, auras = {} } }
local seen
local sparing = setmetatable({}, { __newindex = function(t, k, v) if k == "spared" and v then seen = true end rawset(t, k, v) end })
local cls = include("class") setmetatable(cls, getmetatable(sparing))
chance.tick(foe)
expect(seen, "in a fight of the run it is asked", said[#said])
expect(cls.spared == nil, "and outside it is not", tostring(cls.spared))
setmetatable(cls, nil)
-- the ways by ship are opened for the run's crossing alone: the holder's own word on them is back after each turn
do
  local ride, crossing = include("world/ride"), include("dungeon/crossing")
  local step, asked = crossing.step, false
  crossing.step = function() ride.side, ride.allow, asked = "alliance", true, true return false end
  local off = {}
  ride.side, ride.allow = nil, off
  chance.tick(obs_at(1005, 0))
  crossing.step = step
  expect(asked and ride.allow == off and ride.side == nil, "rides opened for the crossing are the holder's again", tostring(asked) .. " " .. tostring(ride.allow) .. " " .. tostring(ride.side))
end
-- a policy that faults for ever does not keep the character
wb.kept = function() return copy(store) end
mine.dungeon_memory.heard = 5
for t = 1, 25 do if chance.on() then chance.tick({ tick = t }) end end
expect(not chance.on() and memory == mine, "twenty faults in a row: over", said[#said])
-- who leads is the tank for the shops as well, in every run anew: its best arms are not sold (arms.lua)
store = { bars = 1 }
start("Tanko", "world")
chance = include("dungeon/chance")
expect(chance.begin({ "tanko", "healo", "mago", "lokko", "roga" }, "wc") == true and include("dungeon/camp").tank == true, "called by name, the leader is the tank for the shops",
       tostring(include("dungeon/camp").tank))
memory.dungeon_memory, store = nil, { bars = 1 }
expect(chance.begin({ "healo", "tanko", "mago", "lokko", "roga" }, "wc") == true and include("dungeon/camp").tank == false, "and in a later run under another it is not",
       tostring(include("dungeon/camp").tank))
if bad > 0 then error(bad .. " wrong") end
