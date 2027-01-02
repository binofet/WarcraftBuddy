-- raid/raid.lua against a stand-in for the harness: the leader invites and
-- makes a raid, goes in at its number, gives each enemy a tank and names one
-- to kill; the others hold until a tank has it; healers lift curses and mend
-- their tank; the dead wait to be raised and release only when all is lost.
local inc, bad = {}, 0
function include(n)   -- where the client looks from raid/, and nowhere else: beside, one up, two up
  if inc[n] == nil then
    local f
    for _, dir in ipairs({ "/raid/", "/", "/../" }) do f = f or loadfile(BRAINS .. dir .. n .. ".lua") end
    inc[n] = assert(f, n)()
  end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

local did, said, told, NAMES, book, auras, members
local function start(name, class, spells)
  did, said, told, NAMES, book, auras, members = {}, {}, {}, {}, {}, {}, {}
  memory = {}
  for k in pairs(inc) do inc[k] = nil end
  for i, s in ipairs(spells or {}) do NAMES[i] = s book[i] = { id = i, name = s, level = 1 } end
  NAMES[900] = "Lucifron's Curse"
  local function act(what) return function(...) did[#did + 1] = { what = what, ... } return true end end
  wb = setmetatable({ name = name, log = function(t) said[#said + 1] = t end,
    tell = function(n, t) told[n] = t return true end, group = function() return members end,
    spellbook = function() return book end, spell_count = function() return #book end,
    spell = function(id) return { name = NAMES[id], cost = 0, cost_percent = 0, power_type = 0, cast_time = 0, range = 40, range_min = 0, range_friend = 0, dispel = id == 900 and 2 or 0, auras = {}, effects = {}, targets = {} } end,
    auras = function(g) return auras[g] or {} end,
    invite = act("invite"), raid_convert = act("raid"), roster = function() return { raid = #members > 5 } end, move_to = act("move"), approach = act("approach"), cast = act("cast"), attack = act("attack"),
    release = act("release"), accept_resurrect = act("raised"), leave_party = act("leave"), accept_invite = act("accept"), decline_invite = act("decline"),
    resurrect_offer = function() return nil end, items = function() return {} end }, { __index = function() return function() end end })
  for _, name in ipairs({ "uses", "skills", "talents", "sellers", "services", "spawns" }) do wb[name] = function() return {} end end
  for _, name in ipairs({ "combo_points", "cooldown", "talent_points" }) do wb[name] = function() return 0 end end
  assert(loadfile(BRAINS .. "/raid/raid.lua"))()
  include("data").rosters.first.place, include("data").rosters.second.place = "zg", "zg"      -- where these scenes play, wherever the halves are bound now
  return class
end
local function done(what, first)
  for _, d in ipairs(did) do
    if d.what == what and (first == nil or d[1] == first or NAMES[d[1]] == first) then return d end
  end
end
local function look(tick, class, more)
  local o = { tick = tick, time = tick / 4, guid = "0000000000000001", map = 409, x = 1000, y = -900, z = -180, facing = 0, class = class, level = 60,
    health = 4000, max_health = 4000, power = 900, max_power = 1000, power_type = class == 1 and 1 or 0, base_mana = 1000, money = 0, free_slots = 9, items = {}, units = {},
    party = {}, errands = {}, presses = {}, auras = {}, bar = {}, objects = {}, in_combat = false, moving = false, move_remaining = 0, dead = false, ghost = false }
  for k, v in pairs(more or {}) do o[k] = v end
  return o
end
local function foe(n, target, max, entry)
  return { guid = "f13000000000000" .. n, entry = entry or 11669, name = "foe" .. n, hostile = true, dead = false, health = max, max_health = max, distance = 4, bearing = 0,
           x = 1003, y = -900, z = -180, unit_flags = 0x80000, power_type = 1, max_power = 0, power = 0, target = target, level = 61, class = 0, moving = false }
end
local data = nil

-- The leader outside: invites those it hears from, one at a time, and asks for a raid.
start("Maldan", 1, { "Defensive Stance", "Taunt", "Sunder Armor" })
data = include("data")
expect(#data.members == 40 and #data.healers == 8 and #data.tanks == 8, "forty members, eight tanks, eight healers", #data.members)
local M = data.instances.mc.outside.meet
data.instances.mc.arrive = { x = 1000, y = -900, z = -180 }   -- the scenes play there
local function hear(who, map, x, y, z, extra) on_message(who, string.format("rh %d %.0f %.0f %.0f %s %s", map, x, y, z, extra or "100 100 0 0", "00000000000000" .. who)) end
local outside = { map = 0, x = M.x, y = M.y, z = M.z }
for tick = 1, 60 do
  memory.now = tick / 4
  for _, n in ipairs({ "malmir", "vendan" }) do hear(n, 0, M.x, M.y, M.z) end
  decide(look(tick, 1, outside))
  if done("invite") and #members == 0 then members = { { guid = "02", name = "Malmir" } } end
end
expect(done("invite", "Malmir") and done("invite", "Vendan"), "invites each it hears from")
expect(done("raid") ~= nil, "makes the group a raid once there is a second")
expect(memory.phase == "gather", "waits outside with three", memory.phase)

-- With enough of them there and grouped, it goes in.
members = {}
for i, n in ipairs(data.members) do if n ~= "maldan" and i <= 36 then members[#members + 1] = { guid = "m" .. i, name = n } end end
for tick = 61, 70 do
  memory.now = tick / 4
  for _, m in ipairs(members) do hear(m.name, 0, M.x, M.y, M.z) end
  decide(look(tick, 1, outside))
end
expect(memory.phase == "enter", "goes in with thirty-six", memory.phase)

-- Inside, three enemies: the biggest is the leader's, the others go to two other tanks, the smallest dies first.
local function inside(tick, units, more)
  memory.now = tick / 4
  for _, m in ipairs(members) do hear(m.name, 409, 1000, -900, -180) end
  local o = look(tick, 1, more)
  o.units = units
  decide(o)
end
for tick = 71, 90 do inside(tick, {}) end
local ME = "0000000000000001"
local boss, a, b = foe(1, ME, 800000, 12118), foe(2, ME, 90000), foe(3, "m2", 60000)
for tick = 91, 100 do inside(tick, { boss, a, b }, { in_combat = true }) end
expect(memory.holds[boss.guid] == "maldan", "the boss is the first tank's", memory.holds[boss.guid])
local x, y = memory.holds[a.guid], memory.holds[b.guid]
expect(x ~= y and x ~= "maldan" and y ~= "maldan", "each other enemy has a tank of its own", tostring(x) .. " " .. tostring(y))
expect(memory.target == b.guid, "the smallest is killed first, the boss last", memory.target)
local orders = told.malmir
expect(orders and string.find(orders, "maldan=" .. boss.guid, 1, true), "and the others are told", orders)

-- Core hounds stand up again unless they fall together: worn down evenly.
memory.target = nil
local one, two = foe(4, ME, 90000, 11671), foe(5, "m2", 90000, 11671)
one.health = 60000
for tick = 101, 104 do inside(tick, { one, two }, { in_combat = true }) end
expect(memory.target == two.guid, "of a pack that rises again the healthiest is hit", memory.target)
two.health = 57000
for tick = 105, 106 do inside(tick, { one, two }, { in_combat = true }) end
expect(memory.target == two.guid, "until it is well below the next", memory.target)
two.health = 50000
for tick = 107, 108 do inside(tick, { one, two }, { in_combat = true }) end
expect(memory.target == one.guid, "then the next", memory.target)
-- Each death is told once, for the stream's footer, a second one of the same body not.
do
  two.dead, two.health = true, 0
  for tick = 109, 110 do inside(tick, { one, two }, { in_combat = true }) end
  two.dead, two.health = false, 60000
  for tick = 111, 112 do inside(tick, { one, two }, { in_combat = true }) end
  two.dead, two.health = true, 0
  for tick = 113, 114 do inside(tick, { one, two }, { in_combat = true }) end
  local n = 0
  for _, t in ipairs(said) do if string.find(t, "killed foe5", 1, true) then n = n + 1 end end
  expect(n == 1 and memory.run.kills == 1, "a death is told once", n)
end

-- Held: the old order is gone, and few inside do not go on.
do
  local all = members
  on_input("hold")
  members = { all[1], all[2], all[3], all[4] }
  memory.heard, did = {}, {}
  for tick = 109, 110 do inside(tick, {}) end
  expect(memory.phase == "door" and not memory.begun and not done("move"), "held, the leader waits for the raid", memory.phase)
  on_input("pull")
  members = all
end

-- A boss on the walk near the next pack: that pack is not pulled; with him gone it is.
do
  local hound, walker = foe(6, "0", 47000, 11671), foe(7, "0", 800000, 12118)
  hound.x, hound.distance, walker.x, walker.distance = 1040, 40, 1060, 60
  memory.phase, memory.begun, memory.on_hold, memory.stop, memory.anchor = "ready", true, nil, 1, nil
  for tick = 109, 110 do inside(tick, { hound, walker }) end
  expect(memory.phase == "ready", "a pack beside a walking boss waits", memory.phase)
  for tick = 111, 112 do inside(tick, { hound }) end
  expect(memory.phase == "pull", "and is pulled when the boss is gone", memory.phase)
  -- It walks its beat back to its own: not followed farther than it was pulled from.
  local from = memory.pull_from
  expect(from and from.guid == hound.guid and from.reach == 45, "where the pull began is kept", from and from.reach)
  hound.x, hound.distance = from.x + 70, 30
  inside(113, { hound }, { x = from.x + 40 })
  expect(memory.phase == "pull", "forty yards after it are still a pull", memory.phase)
  hound.x = from.x + 80
  inside(114, { hound }, { x = from.x + 50 })
  expect(memory.phase ~= "pull" and memory.skip and memory.skip[hound.guid], "fifty are not: it is let go", memory.phase)
  expect(memory.walked_off == hound.guid and memory.skip[hound.guid] <= 114 + 240, "and pulled again when it comes by, not left for ten minutes", memory.skip[hound.guid])
  memory.walked_off = nil
  memory.skip, memory.phase = nil, "ready"
  memory.pulling, memory.anchor = nil, nil
  for tick = 109, 110 do inside(tick, {}) end
end

-- Off open ground to wait: not away from one who lives and is more than forty yards off.
do
  memory.phase, memory.begun, memory.on_hold, memory.stop, memory.anchor = "ready", true, nil, 1, nil
  local place, far = { x = 1200, y = -900, z = -180 }, members[2].name
  local function retire(tick, x)
    memory.now, memory.retiring, memory.gone, memory.going, memory.wait_at, did = tick / 4, place, nil, nil, nil, {}
    for i, m in ipairs(members) do hear(m.name, 409, m.name == far and x or 1000, -900, -180, m.name == "malmir" and "100 20 0 0" or nil) end
    local o = look(tick, 1)
    o.units = {}
    decide(o)
    return done("move")
  end
  local went = retire(109, 924)
  expect(not went and memory.retiring, "one seventy-six yards behind: the leader does not go off without it", tostring(went))
  went = retire(110, 980)
  expect(went, "with all near it goes", tostring(went))
  memory.retiring, memory.phase = nil, "ready"
end

-- The leader falls: it still names what to hit, and says when it is over.
memory.phase, memory.target = "pull", nil
for tick = 109, 110 do inside(tick, { a }, { dead = true, health = 0 }) end
expect(memory.phase == "fight" and memory.target == a.guid, "a dead leader still names the target", tostring(memory.phase) .. " " .. tostring(memory.target))
for tick = 111, 112 do inside(tick, {}, { dead = true, health = 0 }) end
expect(memory.phase == "ready", "and says when the fight is over", memory.phase)

-- A person plays along: invited, what it holds is left to it, and taken off it when it is nearly dead.
did = {}
do
  local log, line = wb.log, nil
  wb.log = function(t) line = t end
  on_input("errors tibbel 41")
  wb.log = log
  expect(line == "ERRORS tibbel 41", "a raider's failing policy is written by the leader", line)
end
on_input("guest visitor")
wb.roster = function() return { raid = true, members = members } end
for tick = 113, 125 do inside(tick, { boss, a, b }, { in_combat = true }) end
local invited = false
for tick = 126, 200 do inside(tick, {}, {}) invited = invited or done("invite", "Visitor") ~= nil end
expect(invited, "the guest is invited")
local person = { guid = "p1", name = "Visitor", online = true, in_view = true, dead = false, health = 5000, max_health = 5000, distance = 5, x = 1000, y = -900, z = -180, class = 1 }
members[#members + 1] = person
a.target = "p1"
for tick = 201, 210 do inside(tick, { boss, a, b }, { in_combat = true }) end
expect(memory.holds[a.guid] == "guest" and memory.holds[boss.guid] == "maldan", "what the guest has is the guest's, never the boss", memory.holds[a.guid])
person.health = 1000
for tick = 211, 214 do inside(tick, { boss, a, b }, { in_combat = true }) end
expect(data.role[memory.holds[a.guid] or ""] == "tank", "and one of ours takes it when the guest is nearly dead", memory.holds[a.guid])
members[#members] = nil

-- Too few inside: nobody begins until told.
do
  local all, was = members, memory.begun
  members, memory.begun = { all[1], all[2], all[3], all[4] }, nil
  memory.heard, memory.fighting = {}, nil
  for tick = 215, 260 do inside(tick, {}) end
  expect(memory.phase == "door" and not memory.begun, "with five inside it waits for the others", memory.phase)
  -- Nearly all: a short wait for the last ones, then on without a word from anyone.
  members = {}
  for i = 1, #all - 1 do members[i] = all[i] end
  local group = wb.group
  wb.group = function() return all end
  all[#all].in_view = false
  local map = all[#all].map
  all[#all].map = 0
  memory.heard, memory.inside, memory.inside_at = {}, nil, nil
  for tick = 261, 300 do inside(tick, {}) end
  expect(not memory.begun, "one still outside: wait a little")
  for tick = 301, 340 do inside(tick, {}) end
  expect(not memory.begun, "and while buffs are still missing")
  include("raid/buffs").lacking = function() return 0 end
  for tick = 341, 345 do inside(tick, {}) end
  expect(memory.begun, "then begin without a word from anyone")
  all[#all].map, all[#all].in_view = map, true
  wb.group = group
  members, memory.begun = all, was
end

-- All healers dead and hardly anyone up: the raid is told to release.
-- The word goes out only once no enemy fights the last of us.
memory.route_known, memory.route_lost = { old = { x = 1, y = 1 } }, "old"
for tick = 346, 365 do
  memory.now = tick / 4
  if tick == 356 then expect(memory.phase ~= "lost" and (memory.run.wipes or 0) == 0, "no wipe is told while an enemy still fights the last of us", memory.phase) end
  for i, m in ipairs(members) do hear(m.name, 409, 1000, -900, -180, i > 2 and "0 0 1 0" or nil) end
  local o = look(tick, 1, { in_combat = true })
  if data.role[members[1].name] == "healer" then hear(members[1].name, 409, 1000, -900, -180, "0 0 1 0") end
  o.units = tick < 356 and { boss } or {}
  -- The fight over and a druid of our tanks up: not lost, he raises. He falls: lost.
  local one
  for i, m in ipairs(members) do if i > 2 and data.role[m.name] and data.role[m.name] ~= "healer" and not one then one = m end end
  local class = one and one.class
  if tick >= 356 and tick < 361 and one then
    one.class = 11
    hear(one.name, 409, 1000, -900, -180)
  end
  decide(o)
  if tick == 360 then expect(one and memory.phase ~= "lost" and (memory.run.wipes or 0) == 0, "the fight over and one up who can raise: not lost", memory.phase) end
  if one then one.class = class end
end
expect(memory.phase == "lost" and memory.run.wipes == 1, "no healer left and fewer than five up: lost, and nobody releases yet", memory.phase)
expect(memory.run.over and not memory.begun, "the next try is a run of its own")
expect(not memory.route_known and not memory.route_lost, "a wipe forgets the hunted one, whose id is new afterwards")
-- Nor when told to, while one who can raise lives here.
do
  local m = members[1]
  local class = m.class
  m.class = 5
  hear(m.name, 409, 1000, -900, -180)
  local ok, why = pcall(on_input, "release")
  expect(not ok and memory.phase == "lost" and string.find(tostring(why), m.name, 1, true), "a priest lives: told to release, it is refused, and who lives is named", tostring(why))
  hear(m.name, 409, 1000, -900, -180, "0 0 1 0")
  m.class = class
end
on_input("release")
expect(memory.phase == "wipe", "until told to", memory.phase)

-- A mage: told of an enemy no tank has yet, it waits; once a tank has it, it fights.
local function follower(name, class, spells) start(name, class, spells) members = { { guid = "m1", name = "Maldan" }, { guid = "m6", name = "Vendan" } } end
local function order(phase, target) on_message("maldan", string.format("rs %s 409 1000 -900 -180 %s 1000 -900 -180 1000 -900 -180 m1 maldan=%s", phase, target, target)) end
follower("Maltok", 8, { "Frostbolt", "Remove Curse" })
local fought = 0
include("combat").fight = function() fought = fought + 1 end
for tick = 1, 30 do
  memory.now = tick / 4
  order("fight", b.guid)
  local o = look(tick, 8, { in_combat = true })
  o.units = { foe(3, "m9", 60000) }
  members[3] = { guid = "m9", name = "Malbel" }
  decide(o)
end
expect(fought == 0, "a mage waits until a tank has the target", fought)
for tick = 31, 40 do memory.now = tick / 4 order("fight", b.guid) local o = look(tick, 8, { in_combat = true }) o.units = { foe(3, "m1", 60000) } decide(o) end
expect(fought > 0, "and fights once a tank has it", fought)
did = {}
auras.m6 = { { spell = 900, harmful = true, remaining = 60, stacks = 1 } }
local friend = { guid = "m6", is_player = true, hostile = false, dead = false, health = 4000, max_health = 4000, distance = 10, x = 1005, y = -900, z = -180, unit_flags = 0, class = 1 }
for tick = 41, 60 do memory.now = tick / 4 order("fight", b.guid) local o = look(tick, 8, { in_combat = true }) o.units = { foe(3, "m1", 60000), friend } decide(o) end
expect(done("cast", "Remove Curse") and done("cast", "Remove Curse")[2] == "m6", "it takes a curse off a tank")

-- A friend attacked where the leader sees nothing is helped.
follower("Maltok", 8, { "Frostbolt" })
members[3] = { guid = "m9", name = "Malbel" }
fought = 0
include("combat").fight = function() fought = fought + 1 end
for tick = 1, 12 do memory.now = tick / 4 order("ready", "none") local o = look(tick, 8, { in_combat = true }) o.units = { foe(3, "m9", 60000) } decide(o) end
expect(fought > 0, "a friend attacked out of the leader's sight is helped", fought)

follower("Malsyn", 9, { "Shadow Bolt", "Rain of Fire" })
do
  local rained = 0
  include("combat").fight = function() end
  wb.cast_at = function() rained = rained + 1 return true end
  local function try(entry)
    rained = 0
    for tick = 1, 12 do
      memory.now = tick / 4
      order("fight", "f130000000000001")
      local o = look(tick, 9, { in_combat = true })
      for i = 1, 7 do o.units[i] = foe(i, "m1", 9000, entry) end
      decide(o)
    end
    return rained
  end
  expect(try(11669) == 0, "no rain of fire on what fire cannot hurt", rained)
  memory.rained = nil
  expect(try(12118) > 0, "but on others", rained)
end

-- Many that burn all near them: a rogue keeps back; and a refused rain for
-- want of sight sends the mage closer. The raid's fire resistance is kept up.
follower("Hoxsyn", 4, { "Sinister Strike" })
include("combat").fight = function() fought = fought + 1 end
fought, did = 0, {}
local function many(tick, class, on, more)
  memory.now = tick / 4
  order("fight", "f130000000000001")
  local o = look(tick, class, { in_combat = true })
  for i = 1, 9 do o.units[i] = foe(i, on, 9000) o.units[i].distance = 20 end
  for k, v in pairs(more or {}) do o[k] = v end
  decide(o)
end
for tick = 1, 8 do many(tick, 4, "m1") end
expect(fought == 0, "a rogue keeps out of nine", fought)
follower("Maltok", 8, { "Frostbolt", "Blizzard" })
wb.cast_at = function() return true end
did = {}
many(20, 8, "m1", { presses = { { spell = 2, stage = "failed", reason = 47, age = 0.5 } } })
expect(done("approach") ~= nil, "no sight of the spot: the mage goes closer")
follower("Hoxmir", 2, { "Fire Resistance Aura", "Holy Light" })
did = {}
many(20, 2, "m1")
expect(done("cast", "Fire Resistance Aura") ~= nil, "the raid's fire resistance is put up")

-- A crowd on the tanks is rained on, where most of it stands; one enemy is not,
-- nor a crowd that is on the others.
local function rain(n, on)
  follower("Maltok", 8, { "Frostbolt", "Blizzard" })
  include("combat").fight = function() end
  local at
  wb.cast_at = function(id, x) at = NAMES[id] return true end
  for tick = 1, 12 do
    memory.now = tick / 4
    order("fight", "f130000000000001")
    local o = look(tick, 8, { in_combat = true })
    for i = 1, n do o.units[i] = foe(i, on, 9000) end
    decide(o)
  end
  return at
end
expect(rain(8, "m1") == "Blizzard", "a mage rains on a crowd the tanks hold", rain(8, "m1"))
expect(rain(2, "m1") == nil, "but not on two", rain(2, "m1"))
include("data").apart[11669] = true
do
  local was = follower
  follower = function(...) was(...) include("data").apart[11669] = true end
  expect(rain(8, "m1") == nil, "nor on those that burst as they die")
  follower = was
end
members[3] = { guid = "m9", name = "Malbel" }
expect(rain(8, "m9") == nil, "nor on what no tank holds", rain(8, "m9"))

-- A healer finds its tank by the roster when no unit slot is left for it, and
-- turns to the worst hurt when the tank is well.
-- With mana without end the first healers heal whoever has him, wounded or not, one after another.
do
  local first = {}
  for _, who in ipairs({ data.healers[1], data.healers[3] }) do
    follower((string.gsub(who, "^%l", string.upper)), 5, { "Greater Heal", "Renew", "Flash Heal" })
    members = { { guid = "m1", name = "Maldan" }, { guid = "m6", name = "Vendan" } }
    local spell = wb.spell
    wb.spell = function(id) return id == 23513 and { id = id, name = "Essence of the Red" } or spell(id) end
    auras["0000000000000001"] = { { spell = 23513, name = "Essence of the Red", harmful = false, remaining = 90, stacks = 1 } }
    local tank2 = { guid = "m6", is_player = true, hostile = false, dead = false, health = 4000, max_health = 4000, distance = 10, x = 1005, y = -900, z = -180, unit_flags = 0, class = 1 }
    for tick = 1, 30 do
      memory.now = tick / 4
      on_message("maldan", string.format("rs fight 409 1000 -900 -180 %s 1000 -900 -180 1000 -900 -180 m1 vendan=%s", b.guid, b.guid))
      did = {}
      decide(look(tick, 5, { in_combat = true, units = { foe(3, "m6", 60000), tank2 } }))
      local c = done("cast", "Greater Heal")
      if c and not first[who] then first[who] = tick expect(c[2] == "m6", who .. " heals the one who has him", c[2]) end
    end
    auras["0000000000000001"], wb.spell = nil, spell
  end
  local one, three = first[data.healers[1]], first[data.healers[3]]
  expect(one and three and three > one, "one after another, though the tank is whole", tostring(one) .. " " .. tostring(three))
end
follower("Malmir", 5, { "Greater Heal", "Renew", "Flash Heal" })
local hurt = { guid = "m1", name = "Maldan", online = true, in_view = true, dead = false, health = 2000, max_health = 5000, distance = 20, x = 1005, y = -900, z = -180, class = 1 }
local mage = { guid = "m7", name = "Maltok", online = true, in_view = true, dead = false, health = 1200, max_health = 4000, distance = 25, x = 1005, y = -905, z = -180, class = 8 }
members = { hurt, mage }
wb.roster = function() return { raid = true, members = members } end
did = {}
for tick = 1, 12 do memory.now = tick / 4 order("fight", b.guid) decide(look(tick, 5, { in_combat = true, units = { foe(3, "m1", 60000) } })) end
expect(done("cast", "Greater Heal") and done("cast", "Greater Heal")[2] == "m1", "a healer mends its tank by the roster")
hurt.health, did = 5000, {}
for tick = 41, 52 do memory.now = tick / 4 order("fight", b.guid) decide(look(tick, 5, { in_combat = true, units = { foe(3, "m1", 60000) } })) end
expect(done("cast", "Greater Heal") and done("cast", "Greater Heal")[2] == "m7", "and then whoever is worst off")

-- Fire: the gear is put on out of a fight, the potion drunk against many imps.
follower("Vendan", 1, { "Defensive Stance" })
do
  local worn, drunk = {}, 0
  wb.items = function() return { { entry = 16309, guid = "i1", count = 1, slot = 23, bag = 255 }, { entry = 13457, guid = "i2", count = 5, slot = 24, bag = 255 } } end
  wb.equip = function(g, slot) worn[g] = slot return true end
  wb.use_item = function(g) if g == "i2" then drunk = drunk + 1 end return true end
  for tick = 1, 30 do memory.now = tick / 4 order("ready", "none") decide(look(tick, 1)) end
  expect(worn.i1 == 1 and drunk == 0, "a tank puts on what keeps fire off", worn.i1)
  for tick = 31, 60 do
    memory.now = tick / 4
    order("fight", "f130000000000001")
    local o = look(tick, 1, { in_combat = true })
    for i = 1, 9 do o.units[i] = foe(i, "m1", 9000, 11669) end
    decide(o)
  end
  expect(drunk == 1, "and drinks once against nine imps", drunk)
end

-- Before Chromaggus the potion is drunk on the word, not before; in the fight a healer keeps to mana.
do
  local drunk = 0
  local items, use = wb.items, wb.use_item
  local him = "f1300036c4000090"
  local function raider(name, class, spells)
    follower(name, class, spells)
    drunk = 0
    memory.instance = "bwl"
    wb.items = function() return { { entry = 13457, guid = "i2", count = 5, slot = 24, bag = 255 } } end
    wb.use_item = function(g) if g == "i2" then drunk = drunk + 1 end return true end
  end
  for _, c in ipairs({ { "Maltok", 8, { "Frostbolt" } }, { "Malmir", 5, { "Greater Heal" } } }) do
    raider(c[1], c[2], c[3])
    local function word(phase, tick, over)
      memory.now = tick / 4
      on_message("maldan", string.format("rs %s 469 -7464 -1052 476 %s -7464 -1052 476 -7464 -1052 476 m1 maldan=%s", phase, phase == "ready" and "none" or him, him))
      over = over or {}
      over.map, over.x, over.y, over.z = 469, -7464, -1052, 476
      decide(look(tick, c[2], over))
    end
    for tick = 1, 30 do word("ready", tick) end
    expect(drunk == 0, c[1] .. ": none while they wait", drunk)
    for tick = 31, 50 do word("pull", tick) end
    expect(drunk == 1, c[1] .. ": one on the word", drunk)
    for tick = 600, 620 do word("fight", tick, { in_combat = true, units = { foe(12, "m1", 900000, 14020) } }) end
    expect(drunk == (c[2] == 5 and 1 or 2), c[1] .. ": and in the fight, two minutes on", drunk)
  end
  -- Frost Burn may come first or second: drunk early enough both are covered, and the priests shield who has no potion on.
  do
    start("Malmir", 5, {})
    local B = include("raid/breaths")
    local row = { breaths = true }
    expect(not B.early({ tick = 10 }, row), "no such breath known: fetched at once")
    memory.frost_breath, memory.staging = true, 100
    expect(B.early({ tick = 110 }, row) and not B.early({ tick = 268 }, row), "known: the potions are drunk, and he is fetched forty-two seconds on")
    expect(not B.early({ tick = 110 }, { hot = true }), "another boss is not waited with")
    local auras, spell, cooldown = wb.auras, wb.spell, wb.cooldown
    local on, hit = { m2 = "Frost Protection" }, nil
    wb.auras = function(g) return on[g] and { { spell = on[g] } } or {} end
    wb.spell = function(n) return { name = n } end
    wb.cooldown = function() return 0 end
    local folk = { { guid = "h1", name = "Garmir", class = 11, health = 3000, max_health = 4000 }, { guid = "m1", name = "Maltok", class = 8, health = 3000, max_health = 4000 },
      { guid = "m2", name = "Vensyn", class = 8, health = 3000, max_health = 4000 }, { guid = "w1", name = "Nortok", class = 1, health = 3000, max_health = 4000 } }
    local act = { boss = function() return row end, priests = { "malmir", "venmir" }, role = { garmir = "healer" }, me = "malmir", list = function() return folk end,
      known = function(n) return n end, press = function(_, _, g) hit = g return true end }
    local function at(tick, me) act.me, hit = me or "malmir", nil B.shield({ tick = tick, in_combat = true, guid = "me" }, { { guid = "him", entry = 14020, target = "t" } }, act) return hit end
    memory.frost_at = nil
    expect(not at(1000) and not at(1080), "long before his breath no shield")
    expect(at(1100) == "h1", "before it a healer first", tostring(hit))
    expect(at(1100, "venmir") == "me", "the second priest another", tostring(hit))
    on.h1, on.me = "Weakened Soul", "Power Word: Shield"
    expect(at(1104) == "m1", "then who has mana and no potion on", tostring(hit))
    on.m1 = "Weakened Soul"
    expect(not at(1108), "nobody twice, nobody with a potion on, no warrior", tostring(hit))
    on, memory.frost_at = {}, 1120
    expect(not at(1240) and at(1335) == "h1", "sixty seconds after one the next", tostring(hit))
    wb.auras, wb.spell, wb.cooldown = auras, spell, cooldown
  end
  -- The packs by Firemaw's corner have a place of their own to be fought at, whether he lives or not.
  do
    local D, ruins = include("data"), include("raid/ruins")
    for _, p in ipairs({ { -7551, -1041 }, { -7524, -1060 }, { -7515, -1057 } }) do
      local home
      for _, f in ipairs(ruins.open(D.instances.bwl, { z = 449 })) do if (p[1] - f.x) ^ 2 + (p[2] - f.y) ^ 2 < f.wide ^ 2 then home = f.anchor end end
      expect(home and (p[1] - home.x) ^ 2 + (p[2] - home.y) ^ 2 > 40 ^ 2, "the corner's pack is led to our place", p[1])
    end
    for _, f in ipairs(ruins.open(D.instances.bwl, { z = 477 })) do
      expect((-7470 - f.x) ^ 2 + (-1044 - f.y) ^ 2 > (f.wide + 40) ^ 2, "waiting in Chromaggus' room nobody is sent down there", f.x)
    end
  end
  -- Held and let go again in his room, "door" for three seconds: nobody sets out for the entrance.
  do
    raider("Malmir", 5, { "Greater Heal" })
    memory.stranded = 1
    did = {}
    for tick = 600, 612 do
      memory.now = tick / 4
      on_message("maldan", "rs door 469 -7469 -1046 476 none -7469 -1046 476 -7469 -1046 476 m1 none")
      decide(look(tick, 5, { map = 469, x = -7464, y = -1052, z = 476 }))
    end
    expect(not done("move"), "let go again in his room nobody sets out for the entrance", done("move") and done("move")[1])
  end
  -- His gate still shut the word names nobody: known by the place. Who has seen Frost Burn drinks against frost, and a healer
  -- keeps the potion of the fight for the next one.
  for _, c in ipairs({ { "Maltok", 8, { "Frostbolt" } }, { "Malmir", 5, { "Greater Heal" } } }) do
    for _, seen in ipairs({ false, true }) do
      raider(c[1], c[2], c[3])
      local got = {}
      wb.items = function() return { { entry = 13457, guid = "fire", count = 5, slot = 24, bag = 255 }, { entry = 13456, guid = "frost", count = 5, slot = 25, bag = 255 }, { entry = 13444, guid = "mana", count = 5, slot = 26, bag = 255 } } end
      wb.use_item = function(g) got[g] = (got[g] or 0) + 1 return true end
      if seen then on_input("breath frost") end
      local D = include("data")
      local s for _, v in ipairs(D.instances.bwl.stops) do if v.boss == 14020 then s = v end end
      local function word(phase, tick, over)
        memory.now = tick / 4
        on_message("maldan", string.format("rs %s 469 -7464 -1052 476 none %.0f %.0f 476 -7464 -1052 476 m1 none", phase, s.stand.x, s.stand.y))
        over = over or {}
        over.map, over.x, over.y, over.z = 469, -7464, -1052, 476
        decide(look(tick, c[2], over))
      end
      for tick = 1, 30 do word("ready", tick) end
      expect(not got.fire and not got.frost, c[1] .. ": none while they wait, the gate shut")
      for tick = 31, 50 do word("pull", tick) end
      local one = seen and "frost" or "fire"
      expect(got[one] == 1 and not got[seen and "fire" or "frost"], c[1] .. ": one on the word though no target has a name, " .. one, tostring(got.fire) .. " " .. tostring(got.frost))
      for tick = 600, 620 do word("fight", tick, { in_combat = true, power = tick < 603 and 6000 or 100, max_power = 6000, power_type = 0, units = { foe(12, "m1", 800000, 14020) } }) end
      if seen then expect(got.frost == 2 and not got.mana, c[1] .. ": the second frost potion before any for mana", tostring(got.frost) .. " " .. tostring(got.mana)) end
    end
  end
  wb.items, wb.use_item = items, use
end

-- A visitor's own character: does damage by the leader's word, its gear is let be.
follower("Visitor", 1, { "Mortal Strike" })
fought = 0
include("combat").fight = function() fought = fought + 1 end
for tick = 1, 12 do memory.now = tick / 4 order("fight", b.guid) decide(look(tick, 1, { in_combat = true, units = { foe(3, "m1", 60000) } })) end
expect(fought > 0 and memory.gear_kept, "a visitor fights beside us", fought)

-- A raise just begun is not walked out of to a leader far off, though it does not show as a cast yet.
do
  follower("Venmir", 5, { "Resurrection" })
  local raiser, allies = include("raid/raise"), include("raid/allies")
  local list = allies.list
  allies.list = function() return { { guid = "body", name = "Norsyn", dead = true, distance = 8, x = 1005, y = -900, z = -180 } } end
  did = {}
  expect(raiser.run(look(10, 5), 0) and done("cast", "Resurrection"), "a body near by is raised")
  did = {}
  expect(raiser.run(look(11, 5), 0) and not done("cast"), "a tick later we still raise, though no cast shows")
  expect(not raiser.run(look(20, 5), 0), "nothing begun of it by then: free for other things")
  -- One under the floor: refused three times by one who stands over it, it is told to our leader once.
  local body, told = { guid = "under", name = "Hoxbel", dead = true, distance = 2.75, x = 1000, y = -900, z = -182.75 }, 0
  allies.list = function() return { body } end
  local keep = raiser.told
  raiser.told = function(_, u) if u.name == "Hoxbel" then told = told + 1 end end
  memory.raised, memory.raising, memory.hidden, memory.raise_refused = nil, nil, nil, nil
  for tick = 100, 500 do
    did = {}
    raiser.run(look(tick, 5, { presses = tick % 20 == 0 and { { spell = 1, stage = "failed", reason = 47, age = 0.3 } } or {} }), 0)
  end
  expect(told == 1, "a body under the floor is told to our leader, once", told)
  body.dead = false
  raiser.run(look(501, 5), 0)
  body.dead, body.z, body.distance, did = true, -180, 1, {}
  raiser.run(look(600, 5), 0)
  expect(done("cast", "Resurrection"), "raised since, it is raised again when it falls elsewhere")
  raiser.told = keep
  allies.list = list
end
-- Out of sight behind a wall, near as it is: the healer steps up, to raise and to mend.
follower("Venmir", 5, { "Resurrection", "Greater Heal" })
do
  local body = { guid = "m1", name = "Maldan", online = true, in_view = true, dead = true, health = 0, max_health = 5000, distance = 14, x = 1005, y = -900, z = -180, class = 1 }
  members = { body }
  wb.roster = function() return { raid = true, members = members } end
  local function go_on(from, phase, presses, fighting)
    did = {}
    for tick = from, from + 3 do memory.now = tick / 4 order(phase, "none") decide(look(tick, 5, { presses = presses, in_combat = fighting, units = fighting and { foe(3, "m1", 60000) } or {} })) end
  end
  for tick = 1, 14 do memory.now = tick / 4 order("ready", "none") decide(look(tick, 5)) end
  expect(done("cast", "Resurrection") and not done("approach"), "a body near by is raised from where we stand")
  go_on(16, "ready", { { spell = 1, stage = "failed", reason = 47, age = 0.4 } })
  expect(done("approach", "m1") ~= nil, "one we cannot see is walked up to")
  body.dead, body.health = false, 1000
  go_on(40, "fight", {}, true)
  expect(done("cast", "Greater Heal") ~= nil, "a hurt tank is healed")
  go_on(44, "fight", { { spell = 2, stage = "failed", reason = 47, age = 0.4 } }, true)
  expect(done("approach", "m1") ~= nil, "and walked up to when out of sight")
end

-- The fight over and our leader sixty yards on: a healer mends one who is sinking beside it
-- before it goes after him, and one who is whole does not hold it.
follower("Venmir", 5, { "Greater Heal", "Flash Heal" })
do
  local sick = { guid = "m9", name = "Hoxbel", online = true, in_view = true, dead = false, health = 1500, max_health = 5000, distance = 12, x = 1072, y = -900, z = -180, class = 1 }
  members = { { guid = "m1", name = "Maldan", online = true, in_view = true, health = 5000, max_health = 5000, distance = 60, x = 1000, y = -900, z = -180, class = 1 }, sick }
  wb.roster = function() return { raid = true, members = members } end
  local function after(from)
    did = {}
    for tick = from, from + 3 do memory.now = tick / 4 order("walk", "none") decide(look(tick, 5, { x = 1060 })) end
  end
  sick.health = 5000
  for tick = 1, 14 do memory.now = tick / 4 order("walk", "none") decide(look(tick, 5)) end
  sick.health = 1500
  after(20)
  expect((done("cast", "Greater Heal") or done("cast", "Flash Heal")) and not done("move"), "one sinking after the fight is mended before the walk to our leader", table.concat(said, "|"))
  sick.health = 5000
  after(40)
  expect(done("move") ~= nil, "all whole: to our leader")
end
-- A Plague is carried: no stepping off the ground for it.
follower("Maltok", 8, { "Frostbolt" })
do
  local function sore(from, plague)
    did, said = {}, {}
    NAMES[22997] = "Plague"
    auras["0000000000000001"] = plague and { { spell = 22997, harmful = true, remaining = 30, stacks = 1 } } or nil
    for i = 0, 5 do local t = from + i memory.now = t / 4 order("walk", "none") decide(look(t, 8, { health = 4000 - 400 * i })) end
    return table.concat(said, "|")
  end
  for tick = 1, 14 do memory.now = tick / 4 order("walk", "none") decide(look(tick, 8)) end
  local text = sore(20, false)
  expect(string.find(text, "the ground burns here", 1, true) ~= nil, "hurt again and again with nobody at us: off that ground", text)
  -- Two layers of ground, and a way that is whole one side only: the upper one, and that side.
  local path, walkable = rawget(wb, "path"), rawget(wb, "walkable")
  local floor = function(x, y, z) if math.abs(z + 178) <= 1 then return x, y, -178 elseif math.abs(z + 181) <= 1 then return x, y, -181 end end
  wb.walkable = floor
  wb.path = function(x, y, z) return { points = {}, length = 10, partial = x < 1000 } end
  sore(100, false)
  local step = done("move")
  expect(step and step[1] > 1000 and step[3] == -178, "off it by a whole way and onto the upper ground", step and step[1] .. " " .. tostring(step[3]))
  wb.path = function() return { points = {}, length = 90, partial = false } end
  text = sore(140, false)
  expect(not string.find(text, "the ground burns here", 1, true), "no step where every way is long", text)
  wb.path, wb.walkable = path, walkable
  text = sore(200, true)
  expect(not string.find(text, "the ground burns here", 1, true), "but not for a Plague we carry", text)
  -- A burn laid on us goes where we go; the same of a place on the ground does not.
  local spell, before = wb.spell, auras["0000000000000001"]
  for i, effect in ipairs({ 6, 27 }) do
    wb.spell = function(id) local f = spell(id) if id == 23315 then f.auras, f.effects = { 3 }, { effect } end return f end
    local given = wb.auras
    wb.auras = function(g) return g == "0000000000000001" and { { spell = 23315, harmful = true, remaining = 30, stacks = 1 } } or given(g) end
    text = sore(200 + 60 * i, false)
    expect((string.find(text, "the ground burns here", 1, true) ~= nil) == (effect == 27), effect == 6 and "nor for what burns on our body" or "but for the ground that does", text)
    wb.auras = given
  end
  wb.spell, auras["0000000000000001"] = spell, before
end

-- What kills when it runs out is taken off before a hurt tank is healed; a
-- shaman answers a boss that frightens with its totem.
follower("Venmir", 5, { "Dispel Magic", "Greater Heal" })
do
  local hurt = { guid = "m1", name = "Maldan", online = true, in_view = true, dead = false, health = 3000, max_health = 5000, distance = 14, x = 1005, y = -900, z = -180, class = 1 }
  local doomed = { guid = "m7", name = "Maltok", online = true, in_view = true, dead = false, health = 3000, max_health = 3000, distance = 14, x = 1005, y = -900, z = -180, class = 8 }
  members = { hurt, doomed }
  wb.roster = function() return { raid = true, members = members } end
  local spell = wb.spell
  wb.spell = function(id) if id == 19702 then return { name = "Impending Doom", dispel = 1, auras = {}, effects = {}, targets = {} } end return spell(id) end
  auras.m7 = { { spell = 19702, harmful = true, remaining = 9, stacks = 1 } }
  did = {}
  for tick = 1, 3 do memory.now = tick / 4 order("fight", b.guid) decide(look(tick, 5, { in_combat = true, units = { foe(3, "m1", 60000) } })) end
  local d = done("cast")
  expect(d and NAMES[d[1]] == "Dispel Magic" and d[2] == "m7", "doom is taken off before the tank is topped up", d and NAMES[d[1]])
end
follower("Gartok", 7, { "Tremor Totem" })
did = {}
for tick = 1, 8 do memory.now = tick / 4 order("fight", "f130000000000001") decide(look(tick, 7, { in_combat = true, units = { foe(1, "m1", 900000, 11982) } })) end
expect(done("cast", "Tremor Totem") ~= nil, "a totem against fear for Magmadar")

-- Magmadar's rage is calmed by the hunters, one after another.
for who, when in pairs({ Malbel = 1, Hoxtok = 2 }) do
  follower(who, 3, { "Tranquilizing Shot" })
  local enemy, first = "f130000000000001", nil
  auras[enemy] = {}
  did = {}
  for tick = 1, 4 do memory.now = tick / 4 order("fight", enemy) decide(look(tick, 3, { in_combat = true, units = { foe(1, "m1", 900000, 11982) } })) end
  expect(not done("cast", "Tranquilizing Shot"), who .. " keeps the shot while he is calm")
  auras[enemy] = { { spell = 19451, harmful = false, remaining = 8, stacks = 1 } }
  for tick = 5, 24 do
    memory.now = tick / 4 order("fight", enemy)
    local raging = foe(1, "m1", 900000, 11982)
    raging.distance = 20      -- at range: within nine yards he steps back first
    decide(look(tick, 3, { in_combat = true, units = { raging } }))
    if not first and done("cast", "Tranquilizing Shot") then first = tick - 5 end
  end
  expect(first and (when == 1 and first == 0 or when == 2 and first > 0), who .. " shoots in turn when he rages", first)
  auras[enemy] = nil
end

-- Burning ground at Magmadar: whoever loses health with nobody at it walks out,
-- neighbours to different sides; the tank he is on stays.
do
  local ways = {}
  for who, class in pairs({ Maltok = 8, Malsyn = 8, Vendan = 1 }) do
    follower(who, class, { "Frostbolt" })
    include("combat").fight = function() end
    local enemy = "f130000000000001"
    local on = who == "Vendan" and "0000000000000001" or "m1"
    local function tick_at(tick, hp)
      memory.now = tick / 4 order("fight", enemy)
      local u = foe(1, on, 800000, 11982)
      u.x, u.y, u.distance = 1000, -876, 24
      decide(look(tick, class, { in_combat = true, health = hp, units = { u } }))
    end
    did = {}
    for tick = 1, 4 do tick_at(tick, 4000) end
    local early = done("move")
    did = {}
    tick_at(5, 3450)
    tick_at(6, 3450)
    if who ~= "Vendan" then expect(not done("move"), who .. " finishes the spell after one blow of heat") end
    tick_at(13, 2900)
    tick_at(14, 2900)
    ways[who] = done("move")
    if who ~= "Vendan" then expect(not early and ways[who], who .. " steps out of the fire") else expect(not ways[who], "the tank stays") end
  end
  -- Gehennas rains: out at the first drop, no second blow waited for.
  follower("Maltok", 8, { "Frostbolt" })
  include("combat").fight = function() end
  local spell = wb.spell
  wb.spell = function(id) return id == 19717 and { id = id, name = "Rain of Fire" } or spell(id) end
  did = {}
  for tick = 1, 6 do
    memory.now = tick / 4 order("fight", "f130000000000001")
    auras["0000000000000001"] = tick > 4 and { { spell = 19717, harmful = true, remaining = 2, stacks = 1 } } or {}
    local u = foe(1, "m1", 800000, 12259)
    u.x, u.y, u.distance = 1000, -876, 24
    decide(look(tick, 8, { in_combat = true, health = 4000, units = { u } }))
    if tick == 4 then expect(not done("move"), "no rain, no step") end
  end
  expect(done("move"), "out of Gehennas' rain at once")
  auras["0000000000000001"] = nil
  wb.spell = spell
  local a, b = ways.Maltok, ways.Malsyn
  expect(a and b and (a[1] - b[1]) ^ 2 + (a[2] - b[2]) ^ 2 > 15 ^ 2, "each to its own side")
end

-- A boss alone: his tank taunts and turns him, no other tank does; blows come
-- from behind him, spells from his sides and back, and all wait five seconds.
do
  local enemy = "f130000000000001"
  local function scene(who, class, spells, from, to, x, y, target)
    for tick = from, to do
      memory.now = tick / 4 order("fight", enemy)
      local u = foe(1, target or "m1", 800000, 11982)
      u.x, u.y = 1000, -876
      u.distance = math.sqrt((x - 1000) ^ 2 + (y + 876) ^ 2)
      members = { { guid = "m1", name = "Maldan", online = true, in_view = true, health = 4000, max_health = 4000, distance = 5, x = 1000, y = -872, z = -180 }, { guid = "m6", name = "Vendan", online = true, in_view = true, health = 4000, max_health = 4000, distance = 5, x = x, y = y, z = -180 }, { guid = "m7", name = "Malbel", online = true, in_view = true, health = 4000, max_health = 4000, distance = 9, x = 1003, y = -870, z = -180 } }
      wb.roster = function() return { raid = true, members = members } end
      decide(look(tick, class, { in_combat = true, x = x, y = y, units = { u } }))
    end
  end
  follower("Vendan", 1, { "Taunt", "Defensive Stance" })
  auras["0000000000000001"] = { { spell = 2, harmful = false, remaining = 0, stacks = 1 } }
  fought = 0
  include("combat").fight = function() fought = fought + 1 end
  scene("Vendan", 1, nil, 1, 15, 1000, -873)
  expect(not done("cast", "Taunt") and fought > 0, "a tank he is not given to does not taunt him")
  did = {}
  scene("Vendan", 1, nil, 16, 40, 1000, -873)
  local m = done("move")
  expect(m and m[2] < -876, "and goes behind him", m and m[2])
  did = {}
  scene("Vendan", 1, nil, 41, 60, 1000, -880, "m7")
  expect(done("cast", "Taunt") ~= nil, "the second takes him when he is at one who is no tank")
  for _, who in ipairs({ "Maltok", "Malsyn", "Garbel" }) do
    follower(who, 8, { "Frostbolt" })
    fought = 0
    include("combat").fight = function() fought = fought + 1 end
    scene(who, 8, nil, 1, 15, 1000, -850)
    expect(fought == 0, who .. " waits for the tank", fought)
    did = {}
    scene(who, 8, nil, 21, 40, 1000, -850)
    expect(fought > 0 and not done("move"), who .. " casts from where it stands", fought)
    did = {}
    scene(who, 8, nil, 41, 42, 1000, -830)
    expect(done("move") ~= nil, who .. " comes after him when left behind")
    scene(who, 8, nil, 60, 110, 1000, -900)
    expect(fought > 0, who .. " then fights", fought)
  end
end

-- Before a try: to the way in, not to the leader; buffs by class; a flask once.
follower("Venmir", 5, { "Prayer of Fortitude" })
do
  data = include("data")
  data.instances.mc.arrive = { x = 1040, y = -900, z = -180 }
  local pal = { guid = "m1", name = "Maldan", online = true, in_view = true, health = 4000, max_health = 4000, distance = 5, x = 1000, y = -872, z = -180, class = 1 }
  members = { pal }
  wb.roster = function() return { raid = true, members = members } end
  local drunk = {}
  wb.items = function() return { { entry = 13511, guid = "f1", count = 3, slot = 23, bag = 255 }, { entry = 13457, guid = "f2", count = 5, slot = 24, bag = 255 } } end
  wb.use_item = function(g) drunk[g] = (drunk[g] or 0) + 1 return true end
  local function door(tick, x)
    memory.now = tick / 4
    on_message("maldan", "rs door 409 1040 -900 -180 none 1040 -900 -180 1040 -900 -180 m1 none")
    decide(look(tick, 5, { x = x }))
  end
  for tick = 1, 60 do door(tick, 1000) end
  expect(drunk.f1 == 1 and drunk.f2 == 1, "one flask and one fire potion", (drunk.f1 or 0) .. " " .. (drunk.f2 or 0))
  expect(done("cast", "Prayer of Fortitude") ~= nil, "Fortitude for the raid")
  auras.m1 = { { spell = 1, harmful = false, remaining = 900, stacks = 1 } }
  auras["0000000000000001"] = auras.m1
  did = {}
  for tick = 61, 90 do door(tick, 1000) end
  expect(not done("cast", "Prayer of Fortitude"), "not twice")
  local m = done("move")
  expect(m and m[1] > 1020, "and on to the way in", m and m[1])
  did = {}
  for tick = 91, 120 do door(tick, 800) end
  expect(not done("move"), "from far off nobody walks alone")
end

-- The tank who has him: raging out of a fear, then back to where he was brought.
follower("Maldan", 1, { "Berserker Rage", "Defensive Stance", "Taunt" })
do
  local enemy, ME = "f130000000000001", "0000000000000001"
  local h = include("data")
  NAMES[901] = "Panic"
  memory.phase, memory.begun, memory.anchor, memory.behind = "fight", true, { x = 1000, y = -900, z = -180 }, { x = 1000, y = -914, z = -180 }
  memory.run = { n = 1, at = 0, down = {} }
  auras[ME] = { { spell = 2, harmful = false, remaining = 0, stacks = 1 }, { spell = 901, harmful = true, remaining = 5, stacks = 1 } }
  local function hit(tick)
    memory.now = tick / 4
    for _, n in ipairs({ "malmir", "venmir", "hoxmir", "tibmir", "sevmir" }) do hear(n, 409, 1000, -914, -180) end
    local u = foe(1, ME, 800000, 11982)
    u.x, u.y = 1030, -900
    decide(look(tick, 1, { in_combat = true, x = 1030, y = -900, units = { u } }))
  end
  did = {}
  for tick = 1, 3 do hit(tick) end
  expect(done("cast", "Berserker Rage") ~= nil and not done("move"), "Berserker Rage out of the fear")
  auras[ME] = { auras[ME][1] }
  did = {}
  for tick = 12, 16 do hit(tick) end
  local m = done("move")
  expect(m and m[1] == 1000, "then he is walked back to his spot", m and m[1])
end

-- Fifteen dead without a try: said once, and not as a wipe.
follower("Maldan", 1, {})
do
  local h = include("data")
  said = {}
  for tick = 1, 200 do
    memory.now = tick / 4
    for i = 2, 22 do on_message(h.members[i], string.format("rh 409 1000 -900 -180 %s %s", i < 20 and "0 0 1 0" or "100 100 0 0", "000000000000000" .. i)) end
    decide(look(tick, 1))
  end
  local n, wipes = 0, 0
  for _, t in ipairs(said) do
    if string.find(t, "regroup needed: 18 dead", 1, true) then n = n + 1 end
    if string.find(t, "wipe", 1, true) then wipes = wipes + 1 end
  end
  expect(n == 1 and wipes == 0, "a raid that lies dead before a try asks to be fetched", n .. " " .. wipes)
end

-- All dead with no try open: where our ghosts walk in by themselves they release; elsewhere help is waited for.
for _, back in ipairs({ true, false }) do
  follower("Maldan", 1, {})
  local h = include("data")
  local was = h.instances.mc.walk_back
  h.instances.mc.walk_back = back or nil
  local at
  for tick = 1, 200 do
    memory.now = tick / 4
    for i = 2, #h.members do on_message(h.members[i], string.format("rh 409 1000 -900 -180 0 0 1 0 %s", "000000000000000" .. i)) end
    decide(look(tick, 1, { dead = true, health = 0 }))
    if memory.phase == "wipe" then at = at or tick end
  end
  h.instances.mc.walk_back = was
  expect(back and at and at > 160 or not back and not at, "all dead, no try begun, " .. (back and "we walk in: released after forty seconds" or "help comes from outside: nobody releases"), at)
end

-- Gear worn to nothing: in a city a smith mends it; those inside stay inside
-- while the leader is away; nobody begins in rags.
follower("Maltok", 8, {})
do
  local left, mended = 0, nil
  wb.items = function() return { { entry = 1, guid = "g1", worn = true, slot = 4, durability = left, max_durability = 80, count = 1 } } end
  wb.services = function() return { { entry = 77 } } end
  wb.repair = function(g) mended = g left = 80 return true end
  local smith = foe(7, nil, 5000, 77)
  smith.hostile, smith.guid, smith.distance = false, "smith", 20
  for tick = 1, 60 do
    memory.now = tick / 4
    if tick == 30 then smith.distance = 3 end
    decide(look(tick, 8, { map = 0, x = -4988, y = -874, z = 497, units = { smith } }))
  end
  expect(done("approach", "smith") and mended == "smith" and not done("move"), "a raider brought to a city has its gear mended and stays", mended)
  did = {}
  for tick = 61, 80 do
    memory.now = tick / 4
    on_message("maldan", "rs door 0 1000 -900 -180 none 1000 -900 -180 1000 -900 -180 m1 none")
    decide(look(tick, 8, {}))
  end
  expect(not done("move"), "inside we stay while the leader is away")
end
follower("Maldan", 1, {})
do
  local h = include("data")
  h.instances.mc.arrive = { x = 1000, y = -900, z = -180 }
  include("raid/buffs").lacking = function() return 0 end
  members = {}
  for i = 2, 40 do members[i - 1] = { guid = "g" .. i, name = h.members[i] } end
  said = {}
  local function door(from, to, gear)
    for tick = from, to do
      memory.now = tick / 4
      for i = 2, 40 do on_message(h.members[i], "rh 409 1000 -900 -180 100 100 0 0 g" .. i .. " " .. gear) end
      decide(look(tick, 1))
    end
  end
  door(1, 100, 0)
  local asked = 0
  for _, x in ipairs(said) do if string.find(x, "repair needed: 39 below 20%", 1, true) then asked = asked + 1 end end
  expect(not memory.begun and asked == 1, "in rags nobody begins, and it is said once", asked)
  door(101, 140, 90)
  expect(memory.begun, "mended, they begin")
end

-- The route was done and has a stop more now: on to it.
follower("Maldan", 1, {})
do
  local h = include("data")
  memory.begun, memory.stop, memory.run = true, 3, { n = 1, at = 0, done = true, down = { [12118] = true, [11982] = true } }
  members = {}
  for i = 2, 40 do members[i - 1] = { guid = "g" .. i, name = h.members[i] } end
  for tick = 1, 40 do
    memory.now = tick / 4
    for i = 2, 40 do on_message(h.members[i], "rh 409 1000 -900 -180 100 100 0 0 g" .. i .. " 90") end
    decide(look(tick, 1))
  end
  local m = done("move")
  expect(memory.stop == 3 and m and not memory.run.done, "a longer route is walked on", tostring(m and m[1]))
end

-- Short of Garr the raid stands until nothing walks by, then goes in.
follower("Maldan", 1, {})
do
  local h = include("data")
  memory.begun, memory.stop, memory.run = true, 4, { n = 1, at = 0, down = { [11982] = true } }
  members = {}
  for i = 2, 40 do members[i - 1] = { guid = "g" .. i, name = h.members[i] } end
  local g = h.instances.mc.stops[4]
  said = {}
  local function stand_at(from, to)
    did = {}
    for tick = from, to do
      memory.now = tick / 4
      for i = 2, 40 do on_message(h.members[i], string.format("rh 409 %.0f %.0f -210 100 100 0 0 g%d 90", g.x + 80, g.y, i)) end
      decide(look(tick, 1, { x = g.x + 80, y = g.y, z = g.z }))
    end
    return done("move")
  end
  expect(not stand_at(1, 120) and not memory.cleared, "eighty yards from Garr the raid waits for what walks about")
  memory.clearing, said = nil, {}
  for tick = 121, 124 do
    memory.now = tick / 4
    for i = 2, 40 do on_message(h.members[i], string.format("rh 409 %.0f %.0f -210 100 100 0 0 g%d 90", g.x + 80, g.y, i)) end
    local garr, near_him, apart = foe(1, nil, 700000, 12057), foe(2, nil, 90000, 11673), foe(3, nil, 90000, 11659)
    garr.x, garr.y, garr.z, garr.distance = g.x, g.y, g.z, 80
    near_him.x, near_him.y, near_him.z, near_him.distance = g.x + 20, g.y, g.z, 60
    apart.x, apart.y, apart.z, apart.distance = g.x, g.y - 57, g.z, 98 * 0.8
    decide(look(tick, 1, { x = g.x + 80, y = g.y, z = g.z, units = { near_him, apart, garr } }))
  end
  expect(string.find(table.concat(said, "|"), "pulling foe3", 1, true), "what stands about his room is fetched, not what is beside him", table.concat(said, "|"))
  memory.phase, memory.clearing, memory.pulling, memory.target = "ready", nil, nil, nil
  stand_at(125, 126)
  expect(stand_at(127, 300) and memory.cleared == 12057, "then it goes in", table.concat(said, "|"))
  local lack = 0.1
  include("raid/buffs").lacking = function() return lack end
  local hound, him = foe(4, nil, 90000, 11673), foe(1, nil, 700000, 12057)
  said = {}
  for tick = 301, 310 do
    memory.now = tick / 4
    for i = 2, 40 do on_message(h.members[i], string.format("rh 409 %.0f %.0f -210 100 100 0 0 g%d 90", g.x + 44, g.y, i)) end
    him.x, him.y, him.z, him.distance = g.x, g.y, g.z, 44
    hound.x, hound.y, hound.z, hound.distance = g.x + 14, g.y, g.z, 30
    decide(look(tick, 1, { x = g.x + 44, y = g.y, z = g.z, units = { hound, him } }))
  end
  expect(not string.find(table.concat(said, "|"), "pulling", 1, true), "no boss without every buff")
  lack = 0
  memory.now = 311 / 4
  decide(look(311, 1, { x = g.x + 44, y = g.y, z = g.z, units = { hound, him } }))
  expect(string.find(table.concat(said, "|"), "pulling foe1", 1, true), "past the clearing he is the one pulled", table.concat(said, "|"))
  expect(string.find(table.concat(said, "|"), "1 within 40 of Garr: foe4", 1, true), "who stands beside him is named", table.concat(said, "|"))
  memory.phase = "ready"
  memory.run.over = true
  stand_at(312, 313)
  expect(memory.run.n == 2 and memory.run.down[11982] and not memory.cleared, "a new try knows who is dead")
  on_input("stop 4")
  memory.run.over = true
  stand_at(314, 317)
  expect(memory.stop == 4 and memory.run.down[12118] and memory.run.down[12259], "told to go to the fourth, later tries go there too", memory.stop)
end

-- A hunter puts on the better bow handed to it, not a wand, and only out of combat.
follower("Malbel", 3, {})
do
  local put, worn = {}, "g1"
  local kinds = { [2504] = { class = 2, subclass = 2, dps = 3.3 }, [11628] = { class = 2, subclass = 2, dps = 34 }, [5069] = { class = 2, subclass = 19, dps = 80 } }
  local item, items = wb.item, wb.items
  local ended
  wb.cancel = function(id) ended = id return true end
  wb.item = function(e) return kinds[e] or item(e) end
  wb.items = function()
    local t = {}
    for i, e in ipairs({ 2504, 11628, 5069 }) do
      t[i] = { entry = e, guid = "g" .. i, worn = worn == "g" .. i, slot = worn == "g" .. i and 17 or 30, bag = 255, count = 1, quality = 2,
               inventory_type = e == 5069 and 26 or 15, durability = 20, max_durability = 20, required_level = 1, sell_price = 500 }
    end
    return t
  end
  wb.equip = function(g, slot) put[#put + 1] = g worn = g return true end
  for tick = 1, 20 do memory.now = tick / 4 order("ready", "none") decide(look(tick, 3, { in_combat = true })) end
  expect(#put == 0, "no change of weapon in a fight", #put)
  for tick = 21, 60 do memory.now = tick / 4 order("ready", "none") decide(look(tick, 3, {})) end
  expect(ended == 75, "Auto Shot is ended first")
  expect(#put == 1 and put[1] == "g2", "the better bow goes on, once", table.concat(put, " "))
  wb.item, wb.items = item, items
end

-- Baron Geddon: the bomb is carried away from the rest, his Inferno left by all.
for who, class in pairs({ Maltok = 8, Vendan = 1, Malmir = 5 }) do
  local boss = "f130000000000001"
  local function go_from(n, x, y, aura, on, left)
    follower(who, class, { "Frostbolt" })
    include("combat").fight = function() end
    members = { { guid = "m1", name = "Maldan", online = true, in_view = true, health = 4000, max_health = 4000, distance = 5, x = 1000, y = -872, z = -180 },
                { guid = "m7", name = "Malbel", online = true, in_view = true, health = 4000, max_health = 4000, distance = 5, x = 1004, y = -870, z = -180 } }
    wb.roster = function() return { raid = true, members = members } end
    did = {}
    auras[on] = { { spell = aura, harmful = true, remaining = left or 6, stacks = 1 } }
    for tick = 1, n do
      memory.now = tick / 4 order("fight", boss)
      local u = foe(1, "m1", 800000, 12056)
      u.x, u.y, u.distance = 1000, -876, 6
      decide(look(tick, class, { in_combat = true, x = x, y = y, units = { u } }))
    end
    auras[on] = nil
    return done("move")
  end
  local a = go_from(4, 1001, -868, 20475, "0000000000000001")
  expect(a and (a[1] - 1002) ^ 2 + (a[2] + 871) ^ 2 > 28 ^ 2, who .. " carries the bomb away", a and a[1] .. " " .. a[2])
  expect(go_from(4, 1001, -868, 18173, "0000000000000001"), who .. " carries the burning one away at the end")
  expect(go_from(4, 1001, -868, 22997, "0000000000000001"), who .. " carries the Plague away")
  local stays = go_from(4, 1001, -868, 18173, "0000000000000001", 15)
  expect(not stays or (stays[1] - 1002) ^ 2 + (stays[2] + 871) ^ 2 < 28 ^ 2, who .. " fights on with it until then")
  -- An Anubisath Guardian nearly dead bursts: only his tank stays (24 Dec 15:25).
  local at = 0
  local function guardian(health, target, casting)
    at = at + 60
    auras, did, memory.clearing_off, memory.going = {}, {}, nil, nil
    for tick = at, at + 3 do
      memory.now = tick / 4 order("fight", boss)
      local u = foe(1, target, 61503, 15355)
      u.x, u.y, u.distance, u.health, u.casting_spell = 1000, -876, 6, health, casting
      decide(look(tick, class, { in_combat = true, x = 1001, y = -868, units = { u } }))
    end
    local m = done("move")
    return m and (m[1] - 1000) ^ 2 + (m[2] + 876) ^ 2 > 22 ^ 2
  end
  -- Several Wyrmguards stamp together: a blade leaves their reach and stays out; with one left it fights.
  local function guards(n, y)
    at = at + 60
    auras, did, memory.clearing_off, memory.going = {}, {}, nil, nil
    for tick = at, at + 3 do
      memory.now = tick / 4 order("fight", boss)
      local units = {}
      for i = 1, n do units[i] = foe(i, "m1", 200000, 12460) units[i].x, units[i].y, units[i].distance = 1000, -876, math.abs(y + 876) end
      decide(look(tick, class, { in_combat = true, x = 1000, y = y, units = units }))
    end
    return done("move"), done("fight")
  end
  local out, struck = guards(3, -870)
  local one_is_his = who == "Vendan"      -- the second tank has one of the three to hold
  expect(one_is_his or out and (out[1] - 1000) ^ 2 + (out[2] + 876) ^ 2 > 17 ^ 2, who .. " leaves the reach of three who stamp", out and out[1] .. " " .. out[2])
  out, struck = guards(3, -856)
  expect(one_is_his or not out and not struck, who .. " stays outside it, no blade goes in", tostring(out) .. " " .. tostring(struck))
  out = guards(1, -870)
  expect(not out or (out[1] - 1000) ^ 2 + (out[2] + 876) ^ 2 < 17 ^ 2, who .. " does not leave the last of them")
  expect(not guardian(5000, "m1"), who .. " fights a dying Guardian on until his mark shows")
  expect(guardian(5000, "m1", 25698), who .. " leaves him when he bursts")
  expect(not guardian(40000, "m1"), who .. " stays while he is well")
  -- Out of his burst, and his storm has all called in to him: not back in while he is dying.
  local function back_in(health)
    at = at + 60
    auras, did, memory.clearing_off, memory.going = {}, {}, nil, nil
    memory.close_on = { [boss] = true }
    local went = false
    for tick = at, at + 3 do
      memory.now = tick / 4 order("fight", boss)
      local u = foe(1, "m1", 61503, 15355)
      u.x, u.y, u.distance, u.health = 1000, -876, 32, health
      did = {}
      decide(look(tick, class, { in_combat = true, x = 1000, y = -844, units = { u } }))
      local m = done("move")
      if m and (m[1] - 1000) ^ 2 + (m[2] + 876) ^ 2 < 5 ^ 2 then went = true end
    end
    memory.close_on = nil
    return went
  end
  if who ~= "Vendan" then expect(back_in(40000), who .. " goes in to a storm's Guardian while he is well") end      -- a tank is at him already
  if who ~= "Vendan" then expect(back_in(5000), who .. " goes in to him as well while he is low and has no mark") end
  -- Marked, he is stunned and looks at nobody: he is left all the same.
  do
    at = at + 60
    auras, memory.clearing_off, memory.going = {}, nil, nil
    local left = false
    for tick = at, at + 8 do
      memory.now = tick / 4 order("fight", "none")
      auras[boss] = tick >= at + 3 and { { spell = 25698, harmful = true, remaining = 6, stacks = 1 } } or nil
      local u = foe(1, tick < at + 3 and "m1" or nil, 61503, 15355)
      u.x, u.y, u.distance, u.health = 1000, -876, 6, tick < at + 3 and 40000 or 3000
      did = {}
      decide(look(tick, class, { in_combat = true, x = 1001, y = -868, units = { u } }))
      local m = done("move")
      if m and tick > at + 3 and (m[1] - 1000) ^ 2 + (m[2] + 876) ^ 2 > 22 ^ 2 then left = true end
    end
    expect(left, who .. " leaves a marked Guardian who looks at nobody")
  end
  memory.clearing_off = nil
  local b = go_from(4, 1001, -868, 19695, boss)
  expect(b and (b[1] - 1000) ^ 2 + (b[2] + 876) ^ 2 > 24 ^ 2, who .. " leaves the Inferno", b and b[1] .. " " .. b[2])
  -- Looking at nobody, as he does in it: he is still at us, and it is left all the same.
  go_from(4, 1001, -868, 1, "nobody")
  did = {}
  for tick = 5, 12 do
    memory.now = tick / 4 order("ready", "none")
    local u = foe(1, nil, 800000, 12056)
    u.x, u.y, u.distance, u.health = 1000, -876, 6, 700000
    decide(look(tick, class, { in_combat = true, x = 1001, y = -868, units = { u } }))
  end
  b = done("move")
  expect(b and (b[1] - 1000) ^ 2 + (b[2] + 876) ^ 2 > 24 ^ 2, who .. " leaves it though he looks at nobody", b and b[1] .. " " .. b[2])
end

-- Shazzrah: spells from beyond his bursts, no blow while he is at one who is no tank, his magic taken off.
do
  local boss = "f130000000000001"
  local struck
  local function against(who, class, y, on, from, to)
    did, struck = {}, 0
    for tick = from, to do
      memory.now = tick / 4 order("fight", boss)
      local u = foe(1, on, 800000, 12264)
      u.x, u.y, u.distance = 1000, -876, math.abs(y + 876)
      decide(look(tick, class, { in_combat = true, x = 1000, y = y, units = { u } }))
    end
    return done("move")
  end
  local function new(who, class, spells)
    follower(who, class, spells)
    local spell = wb.spell
    wb.spell = function(id) local f = spell(id) if NAMES[id] == "Frostbolt" then f.range = 30 end return f end
    include("combat").fight = function() struck = struck + 1 end
    members = { { guid = "m1", name = "Maldan", online = true, in_view = true, health = 4000, max_health = 4000, distance = 25, x = 1000, y = -872, z = -180 },
                { guid = "m7", name = "Malbel", online = true, in_view = true, health = 4000, max_health = 4000, distance = 25, x = 1002, y = -870, z = -180 } }
    wb.roster = function() return { raid = true, members = members } end
  end
  new("Maltok", 8, { "Frostbolt" })
  local m = against("Maltok", 8, -856, "m1", 1, 6)
  expect(m and (m[1] - 1000) ^ 2 + (m[2] + 876) ^ 2 > 31 ^ 2, "a mage goes beyond his bursts", m and m[1] .. " " .. m[2])
  expect(not against("Maltok", 8, -843.2, "m1", 30, 60) and struck > 0, "and casts from there", struck)
  against("Maltok", 8, -843.2, "m7", 61, 70)
  expect(struck == 0, "no blow while he is at one who is no tank", struck)
  against("Maltok", 8, -843.2, "m7", 71, 100)
  expect(struck > 0, "for six seconds at most", struck)
  new("Malmir", 5, { "Dispel Magic" })
  auras[boss] = { { spell = 19714, harmful = false, remaining = 20, stacks = 1 } }
  against("Malmir", 5, -847, "m1", 1, 8)
  expect(done("cast", "Dispel Magic"), "a priest takes his magic off him")
  -- From the band a mage casts at once; refused for range it goes a yard in.
  new("Maltok", 8, { "Frostbolt" })
  local at
  include("combat").fight = function(o, u) struck = struck + 1 at = u.distance end
  expect(not against("Maltok", 8, -843.2, "m1", 1, 8) and struck > 0 and at < 26, "from 32.8 yards it casts and does not walk in", at)
  local was = look
  look = function(t, c, more) more.presses = { { spell = 1, stage = "failed", reason = 97, age = 0.2 } } return was(t, c, more) end
  local w = against("Maltok", 8, -843.2, "m1", 20, 21)
  look = was
  local far = w and math.sqrt((w[1] - 1000) ^ 2 + (w[2] + 876) ^ 2)
  expect(far and far > 31.4 and far < 32, "refused for range, a yard in", far)
  new("Tibtok", 3, { "Steady Shot" })
  local fact = wb.spell
  wb.spell = function(id) local f = fact(id) f.range = 35 return f end
  w = against("Tibtok", 3, -843.2, "m1", 1, 3)
  wb.spell = fact
  far = w and math.sqrt((w[1] - 1000) ^ 2 + (w[2] + 876) ^ 2)
  expect(far and far > 33.8 and far < 34.2, "a hunter stands at its own reach", far)
  new("Maltok", 8, { "Frostbolt" })
  w = against("Maltok", 8, -830, "m1", 60, 62)
  far = w and math.sqrt((w[1] - 1000) ^ 2 + (w[2] + 876) ^ 2)
  expect(far and far > 31 and far < 34, "from too far it comes into the band, no nearer", far)
  -- The one beside him is freed of the curse before the one beside the mage.
  new("Maltok", 8, { "Remove Curse", "Frostbolt" })
  auras = { m1 = { { spell = 900, harmful = true, stacks = 1 } } }
  members[2].x, members[2].y, members[2].distance = 1000, -836, 2
  against("Maltok", 8, -842, "m1", 1, 3)
  local c = done("cast", "Remove Curse")
  expect(c and c[2] == "m1", "the curse is taken off his tank, 30 yards away", c and tostring(c[2]) or "none")
  auras = { m7 = { { spell = 900, harmful = true, stacks = 1 } }, m1 = { { spell = 900, harmful = true, stacks = 1 } } }
  against("Maltok", 8, -842, "m1", 20, 20)
  c = done("cast", "Remove Curse")
  expect(c and c[2] == "m1", "and before the one beside the mage", c and tostring(c[2]) or "none")
  auras = {}
  auras[boss] = nil
  -- One of the other tanks keeps out; a blade goes out hurt and in again healed.
  new("Paxdan", 2, {})
  members[#members + 1] = { guid = "m6", name = "Vendan", online = true, in_view = true, health = 4000, max_health = 4000, distance = 5, x = 1002, y = -874, z = -180 }
  m = against("Paxdan", 2, -872, "m1", 1, 6)
  expect(m and (m[1] - 1000) ^ 2 + (m[2] + 876) ^ 2 > 31 ^ 2, "a tank too many keeps out of his bursts", m and m[1] .. " " .. m[2])
  -- At a tank and far from his place: led home, not fought where he landed.
  against("Paxdan", 2, -872, ME, 7, 12)
  local last
  for _, d in ipairs(did) do if d.what == "move" then last = d end end
  expect(last and math.abs(last[1] - 587.3) < 1 and math.abs(last[2] + 802) < 1, "the tank he is at leads him home", last and last[1] .. " " .. last[2])
  new("Malbel", 1, {})
  local hp = 4000
  local was = look
  look = function(t, c, more) more.health = hp more.max_health = 4000 return was(t, c, more) end
  expect(not against("Malbel", 1, -872, "m1", 1, 6) and struck > 0, "a blade in health strikes him", struck)
  hp = 2000
  expect(against("Malbel", 1, -872, "m1", 7, 12) and struck == 0, "hurt, it goes out", struck)
  hp = 3000
  against("Malbel", 1, -842, "m1", 40, 46)
  expect(struck == 0, "and stays out until healed", struck)
  hp = 3900
  against("Malbel", 1, -842, "m1", 47, 52)
  expect(struck > 0, "then in again", struck)
  look = was
  auras[boss] = nil
end

-- Broken copies of what is worn whole are thrown away, and nothing else.
for _, who in ipairs({ "Malmir", "Stranger" }) do
  follower(who, 5, {})
  local gone, inside = {}, false
  local held = {
    { guid = "worn", entry = 1, worn = true, slot = 4, durability = 60, max_durability = 60 },
    { guid = "broken", entry = 1, durability = 0, max_durability = 60 },
    { guid = "used", entry = 1, durability = 5, max_durability = 60 },
    { guid = "both", entry = 2, worn = true, slot = 6, durability = 0, max_durability = 60 },
    { guid = "both2", entry = 2, durability = 0, max_durability = 60 },
    { guid = "other", entry = 3, durability = 0, max_durability = 60 },
    { guid = "ring", entry = 4, worn = true, slot = 10, durability = 0, max_durability = 0 },
    { guid = "ring2", entry = 4, durability = 0, max_durability = 0 } }
  wb.items = function() return held end
  wb.destroy = function(guid) gone[guid] = true return true end
  local function pass(from, fighting)
    for tick = from, from + 23 do
      memory.now = tick / 4
      order("ready", "0")
      decide(look(tick, 5, { in_combat = fighting, items = held }))
    end
    local list = {}
    for guid in pairs(gone) do list[#list + 1] = guid end
    table.sort(list)
    return table.concat(list, " ")
  end
  expect(pass(1, true) == "", who .. " throws nothing away in a fight", pass(1, true))
  local list = pass(40, false)
  expect(list == (who == "Malmir" and "broken" or ""), who == "Malmir" and "only the broken copy goes" or "nothing of a guest's goes", list)
end

-- Shazzrah: after the quiet a last round on the side his blinks go to, then in.
follower("Maldan", 1, {})
do
  local h = include("data")
  memory.begun, memory.stop, memory.run = true, 6, { n = 1, at = 0, down = { [12056] = true } }
  members = {}
  for i = 2, 40 do members[i - 1] = { guid = "g" .. i, name = h.members[i] } end
  local g = h.instances.mc.stops[6]
  said = {}
  local function at(x, y, from, to, foes)
    did = {}
    for tick = from, to do
      memory.now = tick / 4
      for i = 2, 40 do on_message(h.members[i], string.format("rh 409 %.0f %.0f -208 100 100 0 0 g%d 90", x, y, i)) end
      decide(look(tick, 1, { x = x, y = y, z = g.z, units = foes and foes() }))
    end
    local last
    for _, d in ipairs(did) do if d.what == "move" then last = d end end
    return last
  end
  expect(g.sweep and not at(g.x + 80, g.y, 1, 120), "first the raid stands off Shazzrah", tostring(g.sweep))
  local m = at(g.x + 80, g.y, 121, 260)
  expect(m and m[1] == g.sweep.x and not memory.cleared, "then to the last round, not in to him", m and m[1])
  said = {}
  at(g.sweep.x, g.sweep.y, 261, 264, function()
    local far = foe(7, nil, 90000, 11667)
    far.x, far.y, far.z, far.distance = 679, -820, g.z, 25
    return { far }
  end)
  expect(string.find(table.concat(said, "|"), "pulling foe7", 1, true), "the pack east of him is fetched", table.concat(said, "|"))
  -- With others near it, it is fought back along our trail, not out there (24 Dec 15:32).
  local function pull_at(from, to, one, two, dx)
    memory.phase, memory.pulling, memory.target, memory.anchor, memory.behind = "ready", nil, nil, nil, nil
    memory.trail = { map = 409 }
    for i = 1, 20 do memory.trail[i] = { x = g.sweep.x + (20 - i) * 5, y = g.sweep.y, z = g.z } end
    said = {}
    at(g.sweep.x, g.sweep.y, from, to, function()
      local a, b = foe(7, nil, 90000, one), foe(8, nil, 90000, two)
      a.x, a.y, a.z, a.distance = g.sweep.x - 25, g.sweep.y, g.z, 25
      b.x, b.y, b.z, b.distance = a.x - dx, a.y, g.z, 25 + dx
      return { a, b }
    end)
    return table.concat(said, "|")
  end
  memory.clearing.quiet = 264
  local text = pull_at(265, 268, 11667, 11667, 30)
  expect(string.find(text, "fought 25 yards back", 1, true) and memory.anchor and memory.anchor.x >= g.sweep.x + 20, "a pack with another near is fought back", text)
  text = pull_at(269, 272, 11667, 11667, 60)
  expect(string.find(text, "pulling foe7", 1, true) and not string.find(text, "yards back", 1, true), "a pack by itself where we stand", text)
  text = pull_at(273, 276, 15355, 15355, 50)
  expect(string.find(text, "waited for until he is alone", 1, true) and not string.find(text, "pulling", 1, true), "a Guardian with another near is waited for", text)
  local as_was = {}
  for k, v in pairs(memory) do as_was[k] = v end
  memory.alone_wait = nil
  text = pull_at(273, 276, 15355, 15355, 9)
  expect(string.find(text, "waited for until he is alone", 1, true) and not string.find(text, "pulling", 1, true), "two of them side by side are not one pack to be pulled", text)
  memory.alone_wait = nil
  text = pull_at(273, 276, 15355, 15355, 88)
  expect(string.find(text, "waited for until he is alone", 1, true) and not string.find(text, "pulling", 1, true), "so is one with another ninety yards off, for they walk", text)
  for k in pairs(memory) do if as_was[k] == nil then memory[k] = nil end end
  for k, v in pairs(as_was) do memory[k] = v end
  local spell = wb.spell
  wb.spell = function(id) return id == 2834 and { id = id, name = "Periodic Thunderclap" } or spell(id) end
  auras["foe7"] = { { spell = 2834, remaining = 0, stacks = 1 } }
  local f7 = foe(7, nil, 90000, 15355) auras[f7.guid] = auras["foe7"]
  text = pull_at(277, 280, 15355, 11667, 70)
  expect(string.find(text, "fought 80 yards back, the others 27 behind", 1, true), "alone he is fought far back, the others out of his Thunderclap", text)
  -- On open ground that others walk, it is fought at the one fixed place off it.
  local mc = include("data").instances.mc
  mc.open = { { x = g.sweep.x - 25, y = g.sweep.y, wide = 40, anchor = { x = g.sweep.x + 80, y = g.sweep.y, z = g.z } } }
  auras["foe7"] = nil
  text = pull_at(277, 280, 11667, 11667, 70)
  expect(string.find(text, "stands on open ground", 1, true) and memory.anchor and memory.anchor.x == g.sweep.x + 80, "on open ground: fought at our fixed place off it", text)
  mc.open = nil
  auras["foe7"], auras[f7.guid], wb.spell, memory.trail = nil, nil, spell, nil
  memory.phase, memory.clearing.quiet, memory.pulling, memory.target, memory.anchor, memory.behind = "ready", 264, nil, nil, nil, nil
  at(g.sweep.x, g.sweep.y, 281, 346)
  expect(memory.cleared == 12264, "and then in to him", table.concat(said, "|"))
end

-- One of the forty who began with an empty memory learns from the leader's order who is dead.
follower("Malmir", 5, {})
do
  local b = include("data").instances.mc.stops[1].boss
  on_message("maldan", "rs walk 409 1000 -900 -180 none 1000 -900 -180 1000 -900 -180 m1 none none 0 " .. b)
  expect(memory.run and memory.run.down and memory.run.down[b], "the leader's order names the dead bosses", b)
  on_message("maldan", "rs walk 409 1000 -900 -180 none 1000 -900 -180 1000 -900 -180 m1 none none 0")
  expect(memory.run.down[b], "an order without them, from before a load, changes nothing")
end

-- A boss crowded out of the nearest twenty-four is no boss gone: the leader goes to him and does not turn back.
follower("Maldan", 1, {})
do
  local h = include("data")
  include("raid/buffs").lacking = function() return 0 end
  local mc = h.instances.mc
  local at, s
  for i, v in ipairs(mc.stops) do if not s and v.boss > 0 and not v.stand and not v.passer and not v.roams and not v.talk and not v.strike then at, s = i, v end end
  members = {}
  for i = 2, 40 do members[i - 1] = { guid = "g" .. i, name = h.members[i] } end
  local foes = rawget(wb, "foes")
  local function scene(from, to, x, away)
    did = {}
    memory.begun, memory.on_map, memory.arrived, memory.gear_stop = true, 409, -100, at
    for tick = from, to do
      memory.now = tick / 4
      for i = 2, 40 do on_message(h.members[i], string.format("rh 409 %.0f %.0f %.0f 100 100 0 0 g%d 90", x, s.y, s.z, i)) end
      wb.foes = function() return away and { { entry = s.boss, guid = "him", x = s.x + 105, y = s.y, z = s.z, distance = s.x + 105 - x, health = 9, max_health = 9 } } or {} end
      decide(look(tick, 1, { x = x, y = s.y, z = s.z }))
    end
    local m
    for _, d in ipairs(did) do if d.what == "move" then m = d end end
    return m
  end
  memory.stop, memory.run = at, { n = 1, at = 0, down = {} }
  local m = scene(20, 24, s.x, true)
  expect(memory.stop == at and m and m[1] > s.x + 50, "he stands 105 yards off, not among the nearest: to him", tostring(memory.stop) .. " " .. tostring(m and m[1]))
  m = scene(25, 28, s.x + 20, true)
  expect(memory.stop == at and m and m[1] > s.x + 50, "and on to him from twenty yards away, not back", m and m[1])
  scene(29, 40, s.x, false)
  expect(memory.stop == at + 1, "nowhere to be seen: going on, as before", memory.stop)
  wb.foes = foes
end

-- A place out of the others' sight: the leader goes all the way there, and the others go up to nobody (27 Dec 22:01).
for _, who in ipairs({ "Maldan", "Vendan", "Malmir" }) do
  local leads = who == "Maldan"
  follower(who, leads and 1 or who == "Vendan" and 1 or 5, {})
  local h = include("data")
  local mc, sight = h.instances.mc, rawget(wb, "sight")
  mc.open = { { x = 1050, y = -900, wide = 30, hidden = true, anchor = { x = 1000, y = -900, z = -180 } } }
  wb.sight = function(_, _, _, x) return x < 1010 end
  members = {}
  for _, name in ipairs(h.members) do if name ~= string.lower(who) then members[#members + 1] = { guid = "g" .. name, name = name } end end
  local function scene(from, to, x, phase)
    did = {}
    memory.on_map, memory.arrived = 409, -100      -- here for a while: the first twelve ticks on a map are waited out
    for tick = from, to do
      memory.now = tick / 4
      for _, m in ipairs(members) do on_message(m.name, string.format("rh 409 1000 -900 -180 100 100 0 0 %s 90", m.guid)) end
      if leads then memory.anchor, memory.behind = memory.anchor or mc.open[1].anchor, memory.behind or { x = 980, y = -900, z = -180 }
      else on_message("maldan", string.format("rs %s 409 1050 -900 -180 foe1 1000 -900 -180 980 -900 -180 m1 maldan=foe1", phase)) end
      local u = foe(1, leads and "0000000000000001" or "gmaldan", 50000, 11666)
      u.x, u.y, u.z, u.distance = 1050, -900, -180, math.abs(1050 - x)
      decide(look(tick, leads and 1 or who == "Vendan" and 1 or 5, { x = x, y = -900, z = -180, units = (leads or phase == "fight") and { u } or {} }))
    end
    local far
    for _, d in ipairs(did) do if d.what == "move" then far = d end end
    return far
  end
  if leads then
    memory.begun, memory.stop, memory.run = true, 1, { n = 1, at = 0 }
    memory.phase, memory.since, memory.fighting = "pull", 1, 1
    local m = scene(150, 152, 1030, "pull")
    expect(memory.phase == "pull" and m and m[1] == 1000, "the leader goes all the way to the place out of sight, past fifteen seconds", tostring(memory.phase) .. " " .. tostring(m and m[1]))
    scene(153, 156, 1000, "pull")
    expect(memory.phase == "pull", "and waits there while none has come into sight of it", memory.phase)
  else
    local m = scene(1, 12, 985, "pull")
    expect(not m or m[1] <= 1005, who .. " stays below while the leader fetches", m and m[1])      -- to him, at 1050, before
    m = scene(13, 24, 985, "fight")
    expect((not m or m[1] <= 1005) and not done("attack") and not done("approach"), who .. " goes up to nobody in the fight", m and m[1] or "attacks")
  end
  mc.open, wb.sight = nil, sight
end

-- Fetched slowly, the time is long over when they wake: he comes back all the same, as long as he gets on (1 Jan 2027 23:06).
do
  follower("Maldan", 1, {})
  local h = include("data")
  members = {}
  for _, name in ipairs(h.members) do if name ~= "maldan" then members[#members + 1] = { guid = "g" .. name, name = name } end end
  memory.begun, memory.stop, memory.run = true, 1, { n = 1, at = 0 }
  memory.phase, memory.since, memory.fighting, memory.pulling = "pull", 1, nil, "foe1"
  memory.anchor, memory.behind = { x = 1000, y = -900, z = -180 }, { x = 980, y = -900, z = -180 }
  memory.on_map, memory.arrived = 409, -100
  local function way(from, to, x, step)
    did = {}
    for tick = from, to do
      memory.now = tick / 4
      for _, m in ipairs(members) do on_message(m.name, string.format("rh 409 1000 -900 -180 100 100 0 0 %s 90", m.guid)) end
      x = x - step
      local units = {}
      for i = 1, 3 do
        local u = foe(i, "0000000000000001", 15260, 11666)
        u.x, u.y, u.z, u.distance = x + 4, -900, -180, 4
        units[i] = u
      end
      decide(look(tick, 1, { x = x, y = -900, z = -180, in_combat = true, units = units }))
    end
    return x
  end
  local x = way(150, 170, 1038, 0.5)
  local m = done("move")
  expect(memory.phase == "pull" and m, "woken long after the pull was called, he comes back with them", tostring(memory.phase))
  way(171, 290, x, 0)
  expect(memory.phase == "fight", "and no longer than he gets on", tostring(memory.phase))
  -- Shot awake (data.shot_at) and come up with him while the healers reach him: fought there. And who rains fire dies first.
  memory.phase, memory.since, memory.drawn, memory.fighting, memory.target, memory.pulling = "pull", 300, nil, nil, nil, "foe1"
  memory.anchor, memory.behind = { x = 1000, y = -900, z = -180 }, { x = 990, y = -900, z = -180 }
  did = {}
  for tick = 301, 304 do
    memory.now = tick / 4
    for _, m in ipairs(members) do on_message(m.name, string.format("rh 409 1000 -900 -180 100 100 0 0 %s 90", m.guid)) end
    local units = {}
    for i, entry in ipairs({ 13996, 12457, 12459 }) do
      local u = foe(i, "0000000000000001", 15260 * i, entry)
      u.x, u.y, u.z, u.distance = 1014, -900, -180, 4
      units[i] = u
    end
    decide(look(tick, 1, { x = 1010, y = -900, z = -180, in_combat = true, units = units }))
  end
  expect(memory.phase == "fight" and memory.anchor.x == 1010, "come up with him in the healers' reach: fought there", tostring(memory.phase) .. " " .. tostring(memory.anchor and memory.anchor.x))
  expect(memory.target == foe(3).guid, "the Warlock who rains fire dies first", tostring(memory.target))
end

-- Geddon walks about: told where, no trash while he is near, taken when he comes by.
for _, scene in ipairs({ { 65, false }, { 40, true } }) do
  follower("Maldan", 1, {})
  local h = include("data")
  include("raid/buffs").lacking = function() return 0 end
  memory.begun, memory.stop, memory.run = true, 5, { n = 1, at = 0 }
  expect(h.instances.mc.stops[5].name == "Baron Geddon", "Geddon comes before Shazzrah")
  members = {}
  for i = 2, 40 do members[i - 1] = { guid = "g" .. i, name = h.members[i] } end
  said = {}
  for tick = 1, 40 do
    memory.now = tick / 4
    for i = 2, 40 do on_message(h.members[i], "rh 409 1000 -900 -180 100 100 0 0 g" .. i .. " 90") end
    local trash, him = foe(1, nil, 50000, 11666), foe(2, nil, 800000, 12056)
    trash.x, trash.y, trash.distance = 1000, -870, 30
    him.x, him.y, him.distance = 1000 + scene[1], -900, scene[1]
    decide(look(tick, 1, { units = { trash, him } }))
  end
  local all = table.concat(said, "|")
  expect(string.find(all, "Baron Geddon at " .. 1000 + scene[1], 1, true), "where he is is told")
  if scene[2] then expect(string.find(all, "pulling foe2", 1, true), "in reach he is taken", all)
  else expect(not string.find(all, "pulling", 1, true), "no trash while he is near", all) end
end

-- A priest's healing is broken by a mage in reach, whoever is being fought.
for _, case in ipairs({ { 901, true }, { 902, false }, { 906, true, true } }) do
  follower("Maltok", 8, { "Counterspell", "Frostbolt" })
  NAMES[901], NAMES[902], NAMES[906] = "Dark Mending", "Shadow Bolt", "Drain Life"
  if case[3] then wb.channeling = function(g) return g == "f130000000000002" and case[1] or nil end end      -- channelled: no cast to see
  include("combat").fight = function() end
  for tick = 1, 8 do
    memory.now = tick / 4
    order("fight", "f130000000000001")
    local one, two = foe(1, "m1", 60000, 11662), foe(2, "m6", 60000, 11662)
    one.distance, two.distance, two.casting_spell = 20, 25, not case[3] and case[1] or 0
    decide(look(tick, 8, { in_combat = true, units = { one, two } }))
  end
  local c = done("cast", "Counterspell")
  expect((c and c[2] == "f130000000000002" or false) == case[2], case[2] and "a priest's healing is broken" or "another cast is not", c and tostring(c[2]))
end

-- Golemagg before his Core Ragers, which grow whole again while he lives.
follower("Maldan", 1, {})
do
  memory.begun, memory.stop, memory.run = true, 8, { n = 1, at = 0 }
  local h = include("data")
  members = {}
  for i = 2, 40 do members[i - 1] = { guid = "g" .. i, name = h.members[i] } end
  for tick = 1, 30 do
    memory.now = tick / 4
    for i = 2, 40 do on_message(h.members[i], "rh 409 1000 -900 -180 100 100 0 0 g" .. i .. " 90") end
    local a, b, c = foe(1, "g2", 60000, 11672), foe(2, "g3", 60000, 11672), foe(3, ME, 800000, 11988)
    decide(look(tick, 1, { in_combat = true, units = { a, b, c } }))
  end
  expect(memory.target == "f130000000000003", "Golemagg first, his Core Ragers let be", tostring(memory.target))
end

-- Majordomo's: the healers first; a caster stops at the reflection, blades at the other shield.
do
  local function at(who, class, shield, entry)
    follower(who, class, {})
    NAMES[904], NAMES[905] = "Magic Reflection", "Damage Shield"
    local u = foe(2, "m1", 60000, entry or 11663)
    u.health = 30000
    if shield then auras = { [u.guid] = { { spell = shield, stacks = 1 } } } end
    local struck = 0
    include("combat").fight = function() struck = struck + 1 end
    for tick = 1, 40 do
      memory.now = tick / 4
      order("fight", u.guid)
      decide(look(tick, class, { in_combat = true, units = { u, foe(3, "m6", 90000, 11664) } }))
    end
    return struck
  end
  expect(at("Maltok", 8) > 0, "a mage casts at one without a shield")
  expect(at("Maltok", 8, 904) == 0, "and not into the reflection")
  expect(at("Maltok", 8, 905) > 0, "the other shield is nothing to it")
  expect(at("Malbel", 1, 905) == 0 and at("Malbel", 1, 904) > 0, "a blade stops at the damage shield only")
  expect(at("Tibtok", 3, 905) == 0 and at("Tibtok", 3, 904) > 0, "and a hunter at that one too")
  expect(at("Malbel", 1, nil, 12018) == 0, "nobody strikes Majordomo")
end
follower("Maldan", 1, {})
do
  local h = include("data")
  memory.begun, memory.stop, memory.run = true, 9, { n = 1, at = 0 }
  members = {}
  for i = 2, 40 do members[i - 1] = { guid = "g" .. i, name = h.members[i] } end
  said = {}
  local function pass(from, to, dead)
    for tick = from, to do
      memory.now = tick / 4
      for i = 2, 40 do on_message(h.members[i], "rh 409 1000 -900 -180 100 100 0 0 g" .. i .. " 90") end
      local units = { foe(9, ME, 300000, 12018) }
      for i = 1, 8 do units[#units + 1] = foe(i, ME, 60000 + i, i <= 4 and 11664 or 11663) units[#units].dead = dead end
      decide(look(tick, 1, { in_combat = not dead, units = units }))
    end
  end
  pass(1, 30, false)
  expect(memory.target and string.find("5678", string.sub(memory.target, -1), 1, true), "his healers are killed first", tostring(memory.target))
  pass(31, 32, true)
  expect(string.find(table.concat(said, "|"), "boss down Majordomo", 1, true), "with his eight dead he is beaten", table.concat(said, "|"))
end

-- Ragnaros is called by speaking to Majordomo, once all are buffed.
follower("Maldan", 1, {})
do
  local h = include("data")
  memory.begun, memory.stop, memory.run = true, 10, { n = 1, at = 0, down = { [12018] = true } }
  members = {}
  for i = 2, 40 do members[i - 1] = { guid = "g" .. i, name = h.members[i] } end
  include("raid/buffs").lacking = function() return 0 end
  local g, hello, chose = h.instances.mc.stops[10], 0, 0
  local open, d = false, nil
  wb.quest_hello = function() hello = hello + 1 open = true return true end
  wb.dialog = function() return open and { npc = "major", options = { { index = 1, text = "Yes" } } } or chose > 0 and { npc = "major", closed = true, options = {} } or nil end
  wb.gossip_select = function() chose = chose + 1 open = chose < 3 return true end      -- three menus, one after another
  for tick = 1, 120 do
    memory.now = tick / 4
    for i = 2, 40 do on_message(h.members[i], string.format("rh 409 %.0f %.0f %.0f 100 100 0 0 g%d 90", g.x, g.y, g.z, i)) end
    local major = foe(9, nil, 300000, 12018)
    major.guid, major.hostile, major.distance = "major", false, 3
    decide(look(tick, 1, { x = g.x, y = g.y, z = g.z, units = { major } }))
  end
  expect(hello == 1 and chose == 3 and memory.call and memory.call.chosen and memory.stop == 10, "Majordomo is spoken to once and Ragnaros waited for", hello .. " " .. chose .. " " .. tostring(memory.stop))
end

-- The client still holds his menu of last week, under the same guid: nothing is chosen
-- before our own hello has been answered, nor from a menu already answered.
follower("Maldan", 1, {})
do
  local h = include("data")
  memory.begun, memory.stop, memory.run = true, 10, { n = 1, at = 0, down = { [12018] = true } }
  members = {}
  for i = 2, 40 do members[i - 1] = { guid = "g" .. i, name = h.members[i] } end
  include("raid/buffs").lacking = function() return 0 end
  local g, hello, vain, picks, sent, due = h.instances.mc.stops[10], 0, 0, {}, nil, nil
  local menu = { npc = "major", options = { { index = 9, text = "last week" } } }
  local now, id, nth = 0, 100, 0
  local function ask(kind) id = id + 1 sent, due = { id = id, kind = kind, stage = "sent", guid = "major", age = 0 }, now + 20 return true, id end
  wb.quest_hello = function() hello = hello + 1 return ask("quest_hello") end
  wb.dialog = function() return menu end
  wb.gossip_select = function(_, i) if sent and sent.stage ~= "done" then vain = vain + 1 end picks[#picks + 1] = i return ask("gossip_select") end
  for tick = 1, 200 do
    now, memory.now = tick, tick / 4
    if sent and sent.stage == "sent" and tick >= due then
      sent.stage, nth = "done", nth + 1
      menu = nth <= 2 and { npc = "major", options = { { index = nth, text = "Yes" } } } or { npc = "major", closed = true, options = {} }
    end
    for i = 2, 40 do on_message(h.members[i], string.format("rh 409 %.0f %.0f %.0f 100 100 0 0 g%d 90", g.x, g.y, g.z, i)) end
    local major = foe(9, nil, 300000, 12018)
    major.guid, major.hostile, major.distance = "major", false, 3
    decide(look(tick, 1, { x = g.x, y = g.y, z = g.z, units = { major }, errands = { sent } }))
  end
  expect(vain == 0 and table.concat(picks, " ") == "1 2" and memory.call and memory.call.chosen, "an old menu is no answer: only what he says to our own hello is chosen from",
         vain .. " in vain, picked " .. table.concat(picks, " ") .. ", hellos " .. hello)
end

-- Ragnaros: his tank goes to the ground nearest him and strikes from there; a mage stays out.
do
  local g = include("data").instances.mc.stops[10]
  local function at(who, class, x, y, holder)
    follower(who, class, {})
    local struck, dist = 0, nil
    include("combat").fight = function(o, u) struck = struck + 1 dist = u.distance end
    include("tank").raid = function(o, u) struck = struck + 1 dist = u.distance return true end
    local last
    for tick = 1, 40 do
      memory.now = tick / 4
      local b = foe(3, "m1", 1000000, 11502)
      b.x, b.y, b.z = 838.3, -831.5, -232.2
      b.distance = math.sqrt((x - b.x) ^ 2 + (y - b.y) ^ 2)
      on_message("maldan", string.format("rs fight 409 840 -822 -230 %s 840 -822 -230 845 -796 -230 m1 %s=%s", b.guid, holder, b.guid))
      decide(look(tick, class, { in_combat = true, x = x, y = y, z = -230, units = { b } }))
    end
    for _, d in ipairs(did) do if d.what == "move" then last = d end end
    return struck, last, dist
  end
  local n, m = at("Vendan", 1, 838, -864, "vendan")
  expect(m and m[1] == g.stand.x and m[2] == g.stand.y, "his tank goes up to him", m and m[1])
  local d
  n, m, d = at("Vendan", 1, g.stand.x, g.stand.y, "vendan")
  expect(n > 0 and not m and d <= 3, "and strikes from there, not walking on", tostring(n) .. " " .. tostring(d))
  local was = look
  look = function(t, c, more) more.presses = { { spell = 1, stage = "failed", reason = 97, age = 0.2 } } return was(t, c, more) end
  n, m = at("Vendan", 1, g.stand.x, g.stand.y, "vendan")
  look = was
  expect(m and (m[1] == g.rim[1][2].x and m[2] == g.rim[1][2].y or m[1] == g.rim[1][3].x), "refused for range, on along the rim", m and m[1])
  -- Before he can be struck the second tank is on its way up already.
  follower("Vendan", 1, {})
  for tick = 1, 30 do
    memory.now = tick / 4
    local b = foe(3, nil, 1000000, 11502)
    b.x, b.y, b.z, b.distance, b.hostile = 838.3, -831.5, -232.2, 33, false
    on_message("maldan", "rs pull 409 838.3 -864.5 -229 " .. b.guid .. " 838.3 -864.5 -229 838.3 -864.5 -229 m1 none")
    decide(look(tick, 1, { x = 838, y = -864, z = -229, units = { b } }))
  end
  m = done("move")
  expect(m and m[1] == g.rim[2][1].x, "the second tank goes to its side before he wakes", m and m[1])
  n, m = at("Maltok", 8, 840, -815, "vendan")
  expect(m and math.sqrt((m[1] - 838.3) ^ 2 + (m[2] + 831.5) ^ 2) > 30 and m[2] < -831.5 + 1, "a mage goes out of his wrath, to where there is ground", m and m[1] .. " " .. m[2])
  n, m = at("Malmir", 5, 840, -815, "vendan")
  expect(m and math.sqrt((m[1] - 847) ^ 2 + (m[2] + 833.8) ^ 2) < 41 and math.sqrt((m[1] - 831.9) ^ 2 + (m[2] + 837.9) ^ 2) < 41, "a healer reaches both his tanks", m and m[1] .. " " .. m[2])
end

-- A leader whose client cannot choose asks another; one who can does it and says so.
do
  local h = include("data")
  follower("Maldan", 1, {})
  h = include("data")
  memory.begun, memory.stop, memory.run = true, 10, { n = 1, at = 0, down = { [12018] = true } }
  members = {}
  for i = 2, 40 do members[i - 1] = { guid = "g" .. i, name = h.members[i] } end
  include("raid/buffs").lacking = function() return 0 end
  local g = h.instances.mc.stops[10]
  rawset(wb, "gossip_select", false)
  local asked = {}
  local plain = wb.tell
  wb.tell = function(n, t) if string.sub(t, 1, 2) == "rt" then asked[#asked + 1] = n if #asked < 3 then on_message(n, "rn") end end return plain(n, t) end
  for tick = 1, 60 do
    memory.now = tick / 4
    for i = 2, 40 do on_message(h.members[i], string.format("rh 409 %.0f %.0f %.0f 100 100 0 0 g%d 90", g.x, g.y, g.z, i)) end
    local major = foe(9, nil, 300000, 12018)
    major.guid, major.hostile, major.distance = "major", false, 3
    decide(look(tick, 1, { x = g.x, y = g.y, z = g.z, units = { major } }))
  end
  expect(#asked == 3 and not memory.call.chosen, "one after another is asked until one can", table.concat(asked, " "))
  on_message(asked[3], "rd 12018")
  expect(memory.call.chosen, "and its word is taken")
  follower("Malsyn", 9, {})
  local chose, open = 0, false
  wb.quest_hello = function() open = true return true end
  wb.dialog = function() return open and { npc = "major", options = { { index = 1, text = "Yes" } } } or chose > 0 and { npc = "major", closed = true, options = {} } or nil end
  wb.gossip_select = function() chose = chose + 1 open = false return true end
  for tick = 1, 60 do
    memory.now = tick / 4
    if tick == 20 then on_message("maldan", "rt 12018") end
    order("ready", "0")
    local major = foe(9, nil, 300000, 12018)
    major.guid, major.hostile, major.distance = "major", false, 3
    decide(look(tick, 9, { units = { major } }))
  end
  expect(chose == 1 and told.maldan and string.find(told.maldan, "rd 12018") or chose == 1, "the one asked says it once", chose .. " " .. tostring(told.maldan))
end

-- The hall before Broodlord: the hurt are waited for where it begins, and no longer once the raid is on its way.
-- Ebonroc walks a round too, and no march leads to him: from the hall below the leader goes to its place, waits for
-- all to be in theirs, and fetches him at his turn. (30 Dec 20:29:17: its rules failed as soon as he was next.)
do
  start("Maldan", 1, {})
  local D = include("data")
  local buffs = include("raid/buffs")
  local lacking, approach, fetched = buffs.lacking, wb.approach, false
  buffs.lacking = function() return 0 end
  local b, at
  for i, s in ipairs(D.instances.bwl.stops) do if s.boss == 14601 then b, at = s, i end end
  members = {}
  for i = 2, 40 do members[i - 1] = { guid = "g" .. i, name = D.members[i] } end
  rawset(wb, "approach", function(guid) fetched = fetched or guid == "ebonroc" return true end)
  local place = { x = -7446, y = -912 }
  local function wait(from, n, d, away)
    for tick = from, from + n do
      memory.now = tick / 4
      if tick == 20 then memory.instance, memory.begun, memory.stop, memory.unbuffed, memory.run = "bwl", true, at, true, { n = 1, at = 0, down = {} } end
      for i = 2, 40 do on_message(D.members[i], string.format("rh 469 %.0f %.0f 465 100 100 0 0 g%d 90", b.aside.x, b.aside.y, i)) end
      local him = foe(9, nil, 400000, 14601)
      him.guid, him.x, him.y, him.z = "ebonroc", b.stand.x - d * 0.75, b.stand.y - d * 0.66, 466
      if memory.staging then place = b.before end
      him.distance = math.sqrt((him.x - place.x) ^ 2 + (him.y - place.y) ^ 2)
      memory.passer = { d = d, tick = tick, away = away }
      decide(look(tick, 1, { map = 469, x = place.x, y = place.y, z = 465.5, units = d < 90 and { him } or {} }))
    end
  end
  local ok, why = pcall(wait, 1, 700, 120)
  expect(ok, "Ebonroc next: the leader's rules hold", why)
  expect(memory.phase == "pull" and memory.staging and not fetched, "he is waited for in our places", tostring(memory.phase))
  expect(memory.anchor and memory.anchor.x == b.stand.x and memory.behind and memory.behind.x == b.wait.x, "the tank's corner and the others' place are his own")
  if ok then wait(702, 7, 60, true) end
  expect(memory.staging and not fetched, "going away he is not fetched")
  if ok then wait(710, 8, 43) end
  expect(fetched and not memory.staging and memory.phase == "pull", "at his turn he is fetched", tostring(memory.phase) .. " " .. tostring(memory.pulling))
  rawset(wb, "approach", approach)
  buffs.lacking = lacking
  members = {}
end
-- Ebonroc's mark: the next tank takes him; and his tank keeps the side from which he looks away from us.
do
  start("Vendan", 1, {})
  local swap, allies = include("raid/swap"), include("allies")
  local list, find, walkable = allies.list, allies.find, rawget(wb, "walkable")
  local folk = { { guid = "m", name = "Maldan", x = 0, y = 5 }, { guid = "h", name = "Hoxdan", x = 1, y = 5 }, { guid = "a", name = "Maltok", x = 0, y = -30 }, { guid = "b", name = "Venbel", x = 4, y = -30 } }
  allies.list = function() return folk end
  allies.find = function(_, guid) for _, m in ipairs(folk) do if m.guid == guid then return m end end end
  local marked, pressed = { m = true }, {}
  local ids = { maldan = "m", vendan = "me", hoxdan = "h" }
  local act = { me = "vendan", tanks = { "maldan", "vendan", "hoxdan" }, living = function(n) return ids[n] end, aura = function(g) return marked[g] end,
    known = function(n) return n == "Taunt" end, press = function(_, n, g) pressed[#pressed + 1] = n .. g return true end, tank = function(n) return ids[n] ~= nil end }
  local boss = { guid = "e", x = 0, y = 0, target = "m" }
  local at = { guid = "me", tick = 10, x = 0, y = 4, z = 0 }
  memory.swap = nil
  swap.taunt(at, boss, act)
  expect(pressed[1] == "Taunte", "his tank marked: the next takes him", tostring(pressed[1]))
  at.tick = 11 swap.taunt(at, boss, act)
  at.tick = 15 swap.taunt(at, boss, act)
  expect(#pressed == 1, "once; a second later it is the third tank's turn", #pressed)
  marked, memory.swap, pressed = {}, nil, {}
  swap.taunt(at, boss, act)
  expect(#pressed == 0, "no mark, no taunt")
  rawset(wb, "walkable", nil)
  expect(swap.side({ guid = "me", tick = 1, x = 0, y = 5, z = 0 }, boss, act) == true, "he looks away from us: it stays")
  local to, was, will = swap.side({ guid = "me", tick = 1, x = 0, y = -5, z = 0 }, boss, act)
  expect(type(to) == "table" and was == 2 and will == 0, "we are before him: to another side", tostring(was) .. " " .. tostring(will))
  expect((to.x ^ 2 + (to.y + 5) ^ 2) < 2.5 ^ 2, "by a small step round him", to.x .. " " .. to.y)
  -- Two before him to the east, the many in the west, a wall in the north and south: it stays, whatever is beyond them.
  folk = { { guid = "a", name = "Maltok", x = 20, y = 0 }, { guid = "b", name = "Venbel", x = 22, y = 0 } }
  for i = 1, 9 do folk[#folk + 1] = { guid = "w" .. i, name = "Malsyn", x = -30, y = i - 5 } end
  rawset(wb, "walkable", function(x, y, z) if math.abs(y) < 4.5 then return x, y, z end end)
  expect(swap.side({ guid = "me", tick = 1, x = 2, y = 0, z = 0 }, boss, act) == true, "for two it does not walk past him before all the others")
  rawset(wb, "walkable", function(x, y, z) if y > -3 then return x, y, z end end)
  to = swap.side({ guid = "me", tick = 1, x = 2, y = 0, z = 0 }, boss, act)
  expect(type(to) == "table" and to.x > 0 and to.y > 0, "the free way round, its first step", type(to) == "table" and to.x .. " " .. to.y or tostring(to))
  allies.list, allies.find = list, find
  rawset(wb, "walkable", walkable)
  memory.swap = nil
end
-- A tank who waits its turn at Flamegor, on our side of him: round him, so that nobody is before him if he turns to it.
do
  follower("Vendan", 1, { "Taunt" })
  local allies, foes = include("allies"), rawget(wb, "foes")
  local list, find = allies.list, allies.find
  local folk = { { guid = "m1", name = "Maldan", x = -7389, y = -936.5, z = 465 } }
  for i = 1, 9 do folk[#folk + 1] = { guid = "w" .. i, name = "Maltok", x = -7428, y = -940 + i, z = 465 } end
  allies.list = function() return folk end
  allies.find = function(_, guid) for _, m in ipairs(folk) do if m.guid == guid then return m end end end
  local him = foe("f", "m1", 999300, 11981)
  him.guid, him.name, him.x, him.y, him.z, him.in_combat = "f", "Flamegor", -7393, -939, 465, true
  rawset(wb, "foes", function() return { him } end)
  local function scene(from, to, x, y)
    did = {}
    for tick = from, to do
      memory.now, memory.instance = tick / 4, "bwl"
      on_message("maldan", "rs fight 469 -7391 -943 465 f -7391 -943 465.5 -7424 -936 465.5 m1 f=maldan none 0")
      him.distance = math.sqrt((x - him.x) ^ 2 + (y - him.y) ^ 2)
      decide(look(tick, 1, { map = 469, x = x, y = y, z = 465, in_combat = true, units = { him } }))
    end
    return done("move")
  end
  local m = scene(1, 40, -7398, -940)
  local off = m and math.abs(math.deg(math.atan2(m[2] - him.y, m[1] - him.x) - math.atan2(-940 - him.y, -7398 - him.x))) % 360
  expect(m and math.sqrt((m[1] - him.x) ^ 2 + (m[2] - him.y) ^ 2) < 7 and math.min(off, 360 - off) > 15, "one who waits on the raid's side goes round him", m and m[1] .. " " .. m[2])
  m = scene(41, 60, -7392, -944)
  expect(not m, "at his flank, with nobody beyond it, it stays", m and m[1] .. " " .. m[2])
  allies.list, allies.find = list, find
  rawset(wb, "foes", foes)
end
-- Three who stamp by Ebonroc's corner: each tank at its own place, all others behind, out of every stamp.
do
  local guards = include("raid/guards")
  local b
  for _, s in ipairs(include("data").instances.bwl.stops) do if s.boss == 14601 then b = s end end
  local g = b.guards
  local far = function(p, q) return math.sqrt((p.x - q.x) ^ 2 + (p.y - q.y) ^ 2) end
  local reach = include("data").stamps[g.entry]
  expect(far(g.at[1], g.at[2]) > reach and far(g.at[1], g.at[3]) > reach and far(g.at[2], g.at[3]) > reach, "no stamp reaches two tanks")
  local near_one, far_one = 999, 0
  for _, p in ipairs(g.at) do near_one, far_one = math.min(near_one, far(p, g.back)), math.max(far_one, far(p, g.back)) end
  expect(near_one > reach + 7 and far_one < 38, "the raid is out of all three, its healers in reach of each tank", near_one .. " " .. far_one)
  memory.guard_spots = nil
  local foes = { { guid = "a", entry = g.entry }, { guid = "b", entry = g.entry }, { guid = "c", entry = g.entry } }
  local tanks = { "maldan", "vendan", "hoxdan", "gardan" }
  expect(guards.spot(g, foes, { a = "hoxdan", b = "maldan", c = "gardan" }, tanks, "b") == g.at[1], "his place by the tank who has him")
  expect(guards.spot(g, foes, {}, tanks, "a") == g.at[3] and guards.spot(g, foes, {}, tanks, "c") == g.at[2], "a fourth tank takes the place left over")
  expect(guards.spot(g, foes, { b = "gardan" }, tanks, "b") == g.at[1], "another tank who takes him over goes to the same place")
  for who, want in pairs({ Vendan = g.at[2], Hoxdan = g.at[3], Gardan = g.back, Maltok = g.back, Malmir = g.back, Ventok = g.back }) do
    follower(who, ({ Maltok = 8, Malmir = 5, Ventok = 4 })[who] or 1, {})
    did = {}
    for tick = 1, 40 do      -- three seconds after coming in nobody does anything
      memory.now = tick / 4
      memory.instance = "bwl"
      on_message("maldan", string.format("rs pull 469 -7416 -938 465 none %.1f %.1f 465 %.1f %.1f 465 m1", g.at[1].x, g.at[1].y, g.back.x, g.back.y))
      decide(look(tick, ({ Maltok = 8, Malmir = 5, Ventok = 4 })[who] or 1, { map = 469, x = -7446, y = -915, z = 465 }))
    end
    local m = done("move")
    if m then expect(far({ x = m[1], y = m[2] }, want) < 8, who .. " waits at the right place while the three are fetched", m[1] .. " " .. m[2])
    else expect(false, who .. " waits at the right place while the three are fetched", "no move") end
  end
  do
    local function living(dead) return function(n) return n ~= dead and "g_" .. n or nil end end
    local list = { { guid = "a", entry = g.entry, target = "g_hoxdan" }, { guid = "b", entry = g.entry, target = "g_maldan" }, { guid = "c", entry = g.entry, target = "g_maldan" } }
    local of = guards.deal(g.entry, list, { a = "maldan", b = "vendan", c = "hoxdan" }, tanks, living())
    expect(of.a == "hoxdan" and of.b == "maldan" and of.c == "vendan", "his at whom he looks; the one left over the next tank's", of.a .. " " .. of.b .. " " .. of.c)
    list[2].target, list[3].target = "a hunter", "g_vendan"
    of = guards.deal(g.entry, list, { b = "maldan" }, tanks, living("maldan"))
    expect(of.b == "gardan" and of.c == "vendan", "his tank dead, the next who lives takes him", tostring(of.b))
  end
  -- One of them at a demon of ours is a foe all the same, and no pet is sent among them.
  do
    follower("Vendan", 1, { "Taunt" })
    local foes, pressed = rawget(wb, "foes"), nil
    local press = include("camp").press
    include("camp").press = function(o, n, at) if n == "Taunt" then pressed = at end return true end
    local list = {}
    for i = 1, 3 do list[i] = { guid = "g" .. i, entry = g.entry, name = "Guard", x = -7440 + i, y = -930, z = 465, health = 200000, max_health = 216515, hostile = true, in_combat = true, target = i == 1 and "m1" or "demon" } end
    rawset(wb, "foes", function() return list end)
    for tick = 1, 40 do
      memory.now, memory.instance = tick / 4, "bwl"
      on_message("maldan", string.format("rs pull 469 -7430 -925 465 g1 %.1f %.1f 465 %.1f %.1f 465 m1 maldan=g1,vendan=g2,hoxdan=g3 none 0", g.at[1].x, g.at[1].y, g.back.x, g.back.y))
      decide(look(tick, 1, { map = 469, x = g.at[2].x, y = g.at[2].y, z = 465, in_combat = tick > 14 }))
    end
    expect(pressed == "g2", "a guard at a demon is taunted by the tank it was given to", tostring(pressed) .. " " .. tostring(memory.orders and memory.orders.holds and memory.orders.holds.g2))
    expect(memory.pet_stays == 40, "and no pet goes among them", tostring(memory.pet_stays))
    include("camp").press = press
    rawset(wb, "foes", foes)
    memory.guard_spots = nil
  end
  -- Each takes its own from its own place before it is there, and stands behind its wall once it is.
  do
    memory.guard_spots, memory.guard_wall = nil, nil
    local pressed, went = {}, nil
    local act = { me = "vendan", living = function(n) return n == "vendan" and "me" or n end, known = function(n) return n == "Taunt" or n == "Shield Wall" or n == "Renew" end, press = function(_, n, at) pressed[#pressed + 1] = n .. (at or "") return true end,
      near = function(o, p, y) return far(o, p) < y end, go = function(_, p) went = p end, stand = function() went = "stand" end, aura = function() return nil end }
    local list = { { guid = "a", entry = g.entry, target = "m1", distance = 35 }, { guid = "b", entry = g.entry, target = "m1", distance = 25 } }
    local at = { guid = "me", tick = 10, class = 5, x = g.at[2].x, y = g.at[2].y }
    expect(guards.tank(g, at, list, { a = "maldan", b = "vendan" }, tanks, act) and pressed[1] == "Tauntb" and went == "stand", "its own is taunted from its place", tostring(pressed[1]))
    pressed, list[2].distance = {}, 35
    guards.tank(g, at, list, { a = "maldan", b = "vendan" }, tanks, act)
    expect(#pressed == 0, "no taunt past its reach")
    list[2].target, list[2].distance = "me", 6
    expect(not guards.tank(g, at, list, { a = "maldan", b = "vendan" }, tanks, act) and pressed[1] == "Shield Wall", "mine is here: behind the wall", tostring(pressed[1]))
    pressed = {}
    guards.tank(g, at, list, { a = "maldan", b = "vendan" }, tanks, act)
    expect(#pressed == 0, "once")
    expect(guards.renew(g, at, { guid = "m1", distance = 28 }, act) and pressed[1] == "Renewm1", "a healer's renewing on the tank before they come")
    memory.guard_wall = nil
  end
  memory.guard_spots = nil
end
-- Flamegor stands still at the hall's upper end: all wait in the hall, and the leader alone goes up and wakes him.
do
  start("Maldan", 1, {})
  local D = include("data")
  local buffs = include("raid/buffs")
  local lacking, approach, foes, fetched = buffs.lacking, wb.approach, rawget(wb, "foes"), false
  buffs.lacking = function() return 0 end
  local b, at
  for i, s in ipairs(D.instances.bwl.stops) do if s.boss == 11981 then b, at = s, i end end
  expect(b and D.instances.bwl.stops[at - 1].boss == 14601 and b.lies, "Flamegor is the stop after Ebonroc", at)
  members = {}
  for i = 2, 40 do members[i - 1] = { guid = "g" .. i, name = D.members[i] } end
  rawset(wb, "approach", function(guid) fetched = fetched or guid == "flamegor" return true end)
  local place, gone = { x = -7436, y = -924 }, false
  rawset(wb, "foes", function() return { { guid = "flamegor", entry = 11981, name = "Flamegor", x = b.lies.x, y = b.lies.y, z = b.lies.z, health = 400000, max_health = 400000, hostile = true,
    distance = math.sqrt((b.lies.x - place.x) ^ 2 + (b.lies.y - place.y) ^ 2) } } end)
  did = {}
  local ok, why = pcall(function()
    for tick = 1, 500 do
      memory.now = tick / 4
      if tick == 20 then memory.instance, memory.begun, memory.stop, memory.unbuffed, memory.run = "bwl", true, at, true, { n = 1, at = 0, down = {} } end
      for i = 2, 40 do on_message(D.members[i], string.format("rh 469 %.0f %.0f 465 100 100 0 0 g%d 90", b.aside.x, b.aside.y, i)) end
      if memory.staging then place = b.before elseif not fetched then
        for _, d in ipairs(did) do if d.what == "move" and type(d[2]) == "number" and d[2] < -990 then gone = true end end
      end
      decide(look(tick, 1, { map = 469, x = place.x, y = place.y, z = 465.5 }))
      if fetched then break end
    end
  end)
  expect(ok, "Flamegor next: the leader's rules hold", why)
  expect(not gone and memory.phase == "pull" and memory.anchor and memory.anchor.x == b.stand.x, "all in place in the hall first, nobody led up to him", tostring(memory.phase))
  expect(fetched and not memory.staging, "then he is gone to where he lies", tostring(memory.pulling) .. " " .. tostring(memory.staging))
  rawset(wb, "approach", approach) rawset(wb, "foes", foes)
  buffs.lacking = lacking
  members = {}
end
-- Three who stamp before Chromaggus' door: all at the hall's back first, then one is woken, and nobody goes to him before.
do
  start("Maldan", 1, {})
  local D = include("data")
  local buffs, guards = include("raid/buffs"), include("raid/guards")
  local lacking, approach, foes = buffs.lacking, wb.approach, rawget(wb, "foes")
  buffs.lacking = function() return 0 end
  local b, at
  for i, s in ipairs(D.instances.bwl.stops) do if s.boss == 14020 then b, at = s, i end end
  local g = b.guards
  local function far(p, q) return math.sqrt((p.x - q.x) ^ 2 + (p.y - q.y) ^ 2) end
  local reach = D.stamps[g.entry]
  for i = 1, 3 do
    for j = i + 1, 3 do expect(far(g.at[i], g.at[j]) > reach, "no stamp reaches two tanks in the upper hall", i .. " " .. j) end
    expect(far(g.at[i], g.back) > reach + 7 and far(g.at[i], g.back) < 38, "nor the raid, and heals reach", i)
  end
  expect(guards.of(D.instances.bwl.stops, g.at[1]) == g, "their places are known by the first one's")
  members = {}
  for i = 2, 40 do members[i - 1] = { guid = "g" .. i, name = D.members[i] } end
  local place, late, too_near = { x = -7409, y = -970 }, nil, 999
  local list = { { -7450.6, -1035.8 }, { -7443.5, -1045.1 }, { -7437.0, -1053.6 } }
  rawset(wb, "approach", function() return true end)
  rawset(wb, "foes", function() local all = {} for i, p in ipairs(list) do local u = { guid = "w" .. i, entry = 12460, name = "Guard", x = p[1], y = p[2], z = 477, health = 216515, max_health = 216515, hostile = true } u.distance = far(u, place) all[i] = u end return all end)
  local ok, why = pcall(function()
    for tick = 1, 500 do
      memory.now = tick / 4
      if tick == 20 then memory.instance, memory.begun, memory.stop, memory.unbuffed, memory.run = "bwl", true, at, true, { n = 1, at = 0, down = {} } end
      local there = tick > 200 and g.back or { x = -7409, y = -960 }
      for i = 2, 40 do on_message(D.members[i], string.format("rh 469 %.0f %.0f 477 100 100 0 0 g%d 90", there.x, there.y, i)) end
      did = {}
      decide(look(tick, 1, { map = 469, x = place.x, y = place.y, z = 477 }))
      if memory.phase == "pull" then late = tick break end
      local m = done("move")
      if m and type(m[1]) == "number" then local d = far({ x = m[1], y = m[2] }, place) if d > 0 then local s = math.min(1, 1.75 / d) place = { x = place.x + (m[1] - place.x) * s, y = place.y + (m[2] - place.y) * s } end end
      for _, p in ipairs(list) do too_near = math.min(too_near, far({ x = p[1], y = p[2] }, place)) end
    end
  end)
  expect(ok, "before the door: the leader's rules hold", why)
  expect(late and late > 200 and memory.anchor == g.at[1] and memory.behind == g.back, "one is woken once all are here, the first tank's place for anchor", tostring(late) .. " " .. tostring(memory.phase))
  expect(too_near > 45, "nobody was near them before", too_near)
  rawset(wb, "approach", approach) rawset(wb, "foes", foes)
  buffs.lacking = lacking
  members = {}
end
-- Ebonroc's guards are woken with a shot too, and keep the places that are theirs: nobody is called forward to them.
do
  start("Maldan", 1, {})
  local D = include("data")
  local buffs = include("raid/buffs")
  local lacking, foes, approach = buffs.lacking, rawget(wb, "foes"), rawget(wb, "approach")
  buffs.lacking = function() return 0 end
  local b, at
  for i, s in ipairs(D.instances.bwl.stops) do if s.boss == 14601 then b, at = s, i end end
  members = {}
  for i = 2, 40 do members[i - 1] = { guid = "g" .. i, name = D.members[i] } end
  rawset(wb, "approach", function() return true end)
  rawset(wb, "foes", function()
    local all = {}
    for i, p in ipairs({ { -7400, -961 }, { -7404, -966 }, { -7396, -957 } }) do
      all[i] = { guid = "w" .. i, entry = b.guards.entry, name = "Guard", x = p[1], y = p[2], z = 466, health = 216515, max_health = 216515, hostile = true, distance = math.sqrt((p[1] - b.aside.x) ^ 2 + (p[2] - b.aside.y) ^ 2) }
    end
    return all
  end)
  local fetched
  local ok, why = pcall(function()
    for tick = 1, 400 do
      memory.now = tick / 4
      if tick == 20 then memory.instance, memory.begun, memory.stop, memory.unbuffed, memory.run = "bwl", true, at, true, { n = 1, at = 0, down = {} } end
      for i = 2, 40 do on_message(D.members[i], string.format("rh 469 %.0f %.0f 465 100 100 0 0 g%d 90", b.guards.back.x, b.guards.back.y, i)) end
      memory.passer = { d = 80, tick = tick, away = true }
      decide(look(tick, 1, { map = 469, x = b.aside.x, y = b.aside.y, z = 465.5, units = {} }))
      if type(memory.pulling) == "string" and string.match(memory.pulling, "^w%d") then fetched = tick break end
    end
  end)
  expect(ok, "Ebonroc's guards: the leader's rules hold", why)
  expect(fetched and memory.behind == b.guards.back and memory.anchor == b.aside, "his guards are fetched to their tanks' places, the raid stays far back",
    tostring(fetched) .. " " .. tostring(memory.phase) .. " " .. tostring(memory.behind and memory.behind.x))
  rawset(wb, "approach", approach) rawset(wb, "foes", foes)
  buffs.lacking = lacking
  members = {}
end
-- Innervate: to the priest with least left, each druid another; a bear leaves its form for it, not while it is struck.
do
  start("Garmir", 11, { "Innervate" })
  local inn, allies = include("raid/innervate"), include("raid/allies")
  local list, folk = allies.list, {
    { guid = "p1", class = 5, power = 3000, max_power = 6000 }, { guid = "p2", class = 5, power = 900, max_power = 6000 },
    { guid = "p3", class = 5, power = 1200, max_power = 6000 }, { guid = "m1", class = 8, power = 10, max_power = 6000 }, { guid = "d1", class = 11, power = 1, max_power = 2 } }
  allies.list = function() return folk end
  local to, shaped, inform, given = nil, 0, false, {}
  local act = { ready = function() return true end, press = function(_, _, g) to = g return true end, aura = function(g) return given[g] end,
    shape = function() if inform then inform, shaped = false, shaped + 1 return true end return false end }
  local function druid(guid) return { guid = guid, class = 11, in_combat = true, tick = 1 } end
  expect(inn.run(druid("d0"), act) and to == "p2", "the first druid: the emptiest priest", tostring(to))
  expect(inn.run(druid("d2"), act) and to == "p3", "the second druid: the next", tostring(to))
  to, folk[3].power = nil, 5000
  expect(not inn.run(druid("d2"), act) and not to, "one priest in need: the second druid keeps hers", tostring(to))
  folk[3].power, given.p2, to = 1200, true, nil
  expect(inn.run(druid("d2"), act) and to == "p3", "the first has given: the second gives to the next", tostring(to))
  given.p3, to = true, nil
  expect(not inn.run(druid("d0"), act) and not to, "the half full one and the mage: none", tostring(to))
  given, inform, memory.innervated = {}, true, nil
  act.held = true
  expect(not inn.run(druid("d0"), act) and shaped == 0, "a bear who is struck stays a bear")
  act.held = nil
  expect(inn.run(druid("d0"), act) and shaped == 1 and not to, "out of the form first", tostring(to))
  expect(inn.run(druid("d0"), act) and to == "p2", "then the spell", tostring(to))
  allies.list = list
end
-- Chromaggus' one weak school: whoever has a spell of it casts that, another casts what it has.
do
  start("Maltok", 8, { "Frostbolt", "Fireball", "Arcane Missiles" })
  local school, ruins = include("raid/school"), include("raid/ruins")
  local row for _, s in ipairs(include("raid/data").instances.bwl.stops) do if s.boss == 14020 then row = s end end
  local auras, spell = wb.auras, wb.spell
  local on
  rawset(wb, "auras", function() return { { spell = 1 }, on and { spell = on } } end)
  wb.spell = function(id) return { id = id, school = id == "Frostbolt" and 16 or id == "Fireball" and 4 or 64 } end
  local fits = ruins.schools.fits
  ruins.schools.fits = function(id, s) return ({ Frostbolt = "frost", Fireball = "fire", ["Arcane Missiles"] = "arcane" })[id] == s end
  local cast, said
  local act = { known = function(n) return (n == "Frostbolt" or n == "Fireball" or n == "Arcane Missiles") and n or nil end, press = function(_, n) cast = n return true end, say = function(t) said = t end }
  local function with(aura) on, cast = aura, nil return school.run({ class = 8, tick = 1, guid = "me" }, { guid = "him", distance = 12 }, row, act) end
  expect(with(22277) and cast == "Fireball", "fire", tostring(cast))
  expect(with(22278) and cast == "Frostbolt", "frost", tostring(cast))
  expect(with(22281) and cast == "Arcane Missiles", "arcane", tostring(cast))
  do      -- what is channelled runs to its end, unless his school has changed
    local channeling, by_id = rawget(wb, "channeling"), wb.spell
    wb.spell = function(id) local f = by_id(id) f.name = id return f end
    rawset(wb, "channeling", function() return "Arcane Missiles" end)
    expect(with(22281) and not cast, "the missiles are on their way: nothing else is pressed", tostring(cast))
    expect(with(22277) and cast == "Fireball", "his school has changed: the next spell", tostring(cast))
    rawset(wb, "channeling", channeling)
    wb.spell = by_id
  end
  expect(not with(22280) and not cast and said, "nature: a mage has none, its own way", tostring(cast))
  expect(not with(nil) and not cast, "no such aura seen: its own way", tostring(cast))
  act.known = function(n) return (n == "Frostbolt" or n == "Shoot") and n or nil end
  act.ready = function() return false end
  on, cast = 22280, nil
  expect(school.run({ class = 8, tick = 8, guid = "me", power = 100, max_power = 900 }, { guid = "him", distance = 12 }, row, act) and cast == "Shoot", "not its school and little mana: the wand", tostring(cast))
  do      -- the first warlock's curse is the one that helps us all
    local allies, by_id = include("raid/allies"), wb.spell
    local list = allies.list
    local folk = { { guid = "a", class = 9, health = 1 }, { guid = "z", class = 9, health = 3000 }, { guid = "b", class = 8, health = 3000 } }
    allies.list = function() return folk end
    wb.spell = function(id) return { id = id, name = id } end
    act.known = function(n) return n end
    local w = { class = 9, tick = 50, guid = "m" }
    on, cast = nil, nil
    expect(school.curse(w, { guid = "him", distance = 12 }, act) and cast == "Curse of the Elements" and memory.keeps_curse == 50, "the first living warlock lays the Elements", tostring(cast))
    on, cast, w.tick = "Curse of the Elements", nil, 51
    expect(not school.curse(w, { guid = "him", distance = 12 }, act) and not cast and memory.keeps_curse == 51, "it lies on him: kept, not laid again", tostring(cast))
    folk[1].health, on, cast, w.tick = 3000, nil, nil, 52
    expect(not school.curse(w, { guid = "him", distance = 12 }, act) and not cast and memory.keeps_curse ~= 52, "one before us lives: Agony for us", tostring(cast))
    allies.list, wb.spell, memory.keeps_curse = list, by_id, nil
  end
  do      -- a shaman mends three at once, but in his nature times he strikes
    local allies = include("raid/allies")
    local list, folk = allies.list, {}
    for i = 1, 3 do folk[i] = { guid = "s" .. i, x = i, y = 0, health = 1000, max_health = 3000 } end
    allies.list = function() return folk end
    act.known = function(n) return n end
    local s = { class = 7, tick = 1, guid = "me", power = 900, max_power = 900 }
    on, cast = 22277, nil
    expect(school.run(s, { guid = "him", distance = 12 }, row, act) and cast == "Chain Heal", "three hurt: a heal that leaps", tostring(cast))
    folk[3].health, cast = 3000, nil
    school.run(s, { guid = "him", distance = 12 }, row, act)
    expect(cast ~= "Chain Heal", "two hurt: not", tostring(cast))
    folk[3].health, on, cast, memory.school_at = 1000, 22280, nil, nil
    school.run(s, { guid = "him", distance = 12 }, row, act)
    expect(cast ~= "Chain Heal", "nature: he strikes", tostring(cast))
    allies.list = list
  end
  ruins.schools.fits, wb.spell = fits, spell
  rawset(wb, "auras", auras)
end
-- Most of us hurt at once: a prayer for the group that has the most of it, each priest another; one hurt alone: no prayer.
do
  start("Venmir", 5, { "Prayer of Healing", "Greater Heal" })
  local pour, allies = include("raid/pour"), include("raid/allies")
  local list, find, roster = allies.list, allies.find, rawget(wb, "roster")
  local folk, r = {}, { raid = true, subgroup = 1, members = {} }
  for i = 1, 14 do
    folk[i] = { guid = "p" .. i, name = "x", class = i == 1 and 5 or 8, x = i, y = 0, health = 4000, max_health = 4000 }
    r.members[i] = { guid = "p" .. i, subgroup = math.floor(i / 5) + 1 }
  end
  allies.list = function() return folk end
  allies.find = function(_, guid) for _, m in ipairs(folk) do if m.guid == guid then return m end end end
  rawset(wb, "roster", function() return r end)
  local pressed
  local function act(name) return { priests = { "malmir", "venmir" }, me = name, guid = function(n) return n == "malmir" and "p1" or nil end, known = function() return true end, press = function(_, n, g) pressed = n .. " " .. g return true end } end
  local me = { guid = "me", class = 5, tick = 1, x = 0, y = 0, health = 4000, max_health = 4000 }
  local function group_of(text) local g = text and tonumber(string.match(text, "p(%d+)$")) return g and math.floor(g / 5) + 1 end
  expect(not pour.run(me, act("venmir")) and not pressed, "nobody hurt: no prayer")
  folk[7].health = 500
  expect(not pour.run(me, act("venmir")) and not pressed, "one alone is hurt: not a prayer for five", tostring(pressed))
  for i = 5, 14 do folk[i].health = i < 10 and 1000 or 2900 end
  expect(pour.run(me, act("malmir")) and group_of(pressed) == 2, "the first priest: the group hurt most", tostring(pressed))
  expect(pour.run(me, act("venmir")) and group_of(pressed) == 3, "the second: the next", tostring(pressed))
  -- A tick of fire on everybody is not worth a prayer yet, unless a blow on all is due.
  pressed = nil
  for i = 1, 14 do folk[i].health = 3670 end
  expect(not pour.run(me, act("malmir")) and not pressed, "330 missing on each: no prayer yet", tostring(pressed))
  local full = act("malmir")
  full.brim = true
  expect(pour.run(me, full) and pressed, "a blow on all is due: everybody full for it", tostring(pressed))
  pressed = nil
  for i = 5, 9 do folk[i].health = 2900 end
  expect(pour.run(me, act("malmir")) and group_of(pressed) == 2, "a whole prayer fits: pressed", tostring(pressed))
  pressed = nil
  expect(not pour.run(me, act("venmir")) and not pressed, "and not by two on the same five", tostring(pressed))
  local B = include("raid/breaths")
  memory.breath_from, memory.breath_due = 100, 340
  expect(not B.brim({ tick = 290 }) and B.brim({ tick = 310 }) and not B.brim({ tick = 345 }), "due within ten seconds")
  do
    local auras, spell = wb.auras, wb.spell
    wb.auras = function() return { { spell = 17544 } } end
    wb.spell = function() return { name = "Frost Protection" } end
    expect(not B.brim({ tick = 310, guid = "me" }), "the potion stands between: nobody is filled up for it")
    wb.auras, wb.spell = auras, spell
    memory.frost_breath = true
    local function at(entry) return B.calm({ units = { { entry = entry, in_combat = true, target = "t" } } }, function(e) return e == 14020 and { breaths = true } or nil end) end
    expect(at(14020) and not at(11983), "his tank is mended from four fifths on, another's as ever")
    memory.frost_breath = nil
  end
  memory.breath_from, memory.breath_due = nil, nil
  allies.list, allies.find = list, find
  rawset(wb, "roster", roster)
end
-- Chromaggus: all at the corner first, then the leader alone to the lever, and to him where he lies if he does not come.
do
  start("Maldan", 1, {})
  local D = include("data")
  local buffs = include("raid/buffs")
  local lacking, approach, foes, use = buffs.lacking, wb.approach, rawget(wb, "foes"), rawget(wb, "use_object")
  buffs.lacking = function() return 0 end
  local b, at
  for i, s in ipairs(D.instances.bwl.stops) do if s.boss == 14020 then b, at = s, i end end
  expect(b and D.instances.bwl.stops[at - 1].boss == 11981, "Chromaggus is the stop after Flamegor", at)
  members = {}
  for i = 2, 40 do members[i - 1] = { guid = "g" .. i, name = D.members[i] } end
  local place, pulled, early, after = { x = b.x, y = b.y }, nil, false, nil
  local function far(p) return math.sqrt((p.x - place.x) ^ 2 + (p.y - place.y) ^ 2) end
  rawset(wb, "approach", function(guid) if guid == "chrom" then after = after or pulled and "to him" or "too soon" end return true end)
  local objects, opens, inside = rawget(wb, "objects"), true, false
  rawset(wb, "objects", function() return { { guid = "lever", entry = 179148, name = "Lever", distance = far(b.lever), x = b.lever.x, y = b.lever.y, z = 476.6, type = 0, ready = true },
    { guid = "gate", entry = 179116, name = "Portcullis", distance = 30, x = -7506, y = -1043, z = 480, type = 0, ready = not (pulled and opens) } } end)
  rawset(wb, "use_object", function(guid) if guid == "lever" then early = early or memory.staging pulled = pulled or memory.now_tick or true end return true end)
  rawset(wb, "foes", function() return { { guid = "chrom", entry = 14020, name = "Chromaggus", x = b.lies.x, y = b.lies.y, z = b.lies.z, health = 400000, max_health = 400000, hostile = true, distance = far(b.lies) } } end)
  local ok, why = pcall(function()
    for tick = 1, 700 do
      memory.now = tick / 4
      if tick == 20 then memory.instance, memory.begun, memory.stop, memory.unbuffed, memory.run = "bwl", true, at, true, { n = 1, at = 0, down = {} } end
      for i = 2, 40 do on_message(D.members[i], string.format("rh 469 %.0f %.0f 476 100 100 0 0 g%d 90", b.wait.x, b.wait.y, i)) end
      did = {}
      decide(look(tick, 1, { map = 469, x = place.x, y = place.y, z = 476.7 }))
      local m = done("move")
      if m and type(m[1]) == "number" then
        local d = far({ x = m[1], y = m[2] })
        if d > 0 then local s = math.min(1, 1.75 / d) place = { x = place.x + (m[1] - place.x) * s, y = place.y + (m[2] - place.y) * s } end
      end
      if after then break end
    end
  end)
  expect(ok, "Chromaggus next: the leader's rules hold", why)
  expect(pulled and not early, "the lever once all are in their places", tostring(pulled) .. " " .. tostring(early) .. " " .. tostring(memory.phase) .. string.format(" at %.0f %.0f", place.x, place.y))
  expect(after == "to him", "he does not come of himself: gone to", tostring(after))
  local pen = include("raid/pen")
  do      -- the gate that stays shut is a wall
    local gone
    local act = { go = function() gone = true end, stand = function() end, near = function() return true end, say = function() end }
    opens, pulled, memory.lever, memory.since_pen = false, nil, nil, 1
    local o = { tick = 1, x = b.lever.x, y = b.lever.y }
    expect(pen.pull(o, b, act) and pulled, "the lever")
    o.tick = 400
    expect(pen.pull(o, b, act) and not gone, "his gate shut all the same: nobody goes to him")
    opens = true
    expect(not pen.pull(o, b, act), "open: to him")
    memory.lever = nil
  end
  rawset(wb, "approach", approach) rawset(wb, "foes", foes) rawset(wb, "use_object", use) rawset(wb, "objects", objects)
  buffs.lacking = lacking
  members = {}

  local me = { guid = "me", tick = 1, x = b.wait.x, y = b.wait.y }
  local auras, item, used = wb.auras, rawget(wb, "use_item"), nil
  rawset(wb, "auras", function() return { { spell = 23170, harmful = true } } end)
  rawset(wb, "use_item", function(guid) used = guid return true end)
  me.in_combat = true
  local bag = { holdings = function() return { { guid = "sand", entry = 19183 } } end }
  expect(pen.sand(me, bag) and used == "sand", "the bronze affliction: the sand")
  used = nil
  expect(not pen.sand(me, bag) and not used, "one at a time")
  rawset(wb, "auras", auras) rawset(wb, "use_item", item)
  memory.sanded = nil
end
-- Nefarian: spoken to on his throne, his waves met beside it, a gap between two is no end of the fight, and he himself is
-- taken out before the throne while who has no cloak is behind it.
do
  start("Maldan", 1, {})
  local D = include("data")
  local buffs = include("raid/buffs")
  local lacking = buffs.lacking
  buffs.lacking = function() return 0 end
  local b, at
  for i, s in ipairs(D.instances.bwl.stops) do if s.boss == 11583 then b, at = s, i end end
  members = {}
  for i = 2, 40 do members[i - 1] = { guid = "g" .. i, name = D.members[i] } end
  local place, chosen, asked, gap, met, his, struck = { x = b.x, y = b.y }, false, false, nil, nil, nil, false
  local function gone(p) return math.sqrt((p.x - place.x) ^ 2 + (p.y - place.y) ^ 2) end
  local vic = { guid = "vic", entry = 10162, name = "Lord Victor Nefarius", x = -7588, y = -1261, z = 482, health = 9000, max_health = 9000, hostile = false, dead = false, distance = 9, level = 63, unit_flags = 0 }
  local red = foe(7, "0000000000000001", 9000, 14264)
  red.in_combat = true
  local nef = foe(8, "0000000000000001", 2000000, 11583)
  nef.name, nef.in_combat = "Nefarian", true
  rawset(wb, "approach", function(guid) if guid == "vic" then place = { x = -7585, y = -1259 } end return true end)
  rawset(wb, "quest_hello", function(guid) asked = asked or guid == "vic" return true, 1 end)
  rawset(wb, "dialog", function() return asked and { npc = "vic", closed = chosen, options = { { index = 0, text = "Please do." } } } or nil end)
  rawset(wb, "gossip_select", function() chosen = true return true, 2 end)
  rawset(wb, "foes", function() return {} end)
  include("answered").to = function() return asked and "yes" or "none" end
  local fight = include("combat").fight
  include("combat").fight = function(_, u) struck = struck or u and u.guid == "vic" return true end
  local ok, why = pcall(function()
    for tick = 1, 1100 do
      memory.now = tick / 4
      if tick == 20 then memory.instance, memory.begun, memory.stop, memory.unbuffed, memory.run = "bwl", true, at, true, { n = 1, at = 0, down = {} } end
      for i = 2, 40 do on_message(D.members[i], string.format("rh 469 %.0f %.0f 480 100 100 0 0 g%d 90", b.waves.wait.x, b.waves.wait.y, i)) end
      did = {}
      vic.hostile, vic.in_combat, vic.target, vic.distance = chosen, chosen, chosen and "g2" or nil, gone(vic)
      vic.unit_flags = chosen and 0x80000 or 0
      local units = { vic }
      if tick > 400 and tick < 500 or tick > 560 and tick < 800 then red.x, red.y, red.z, red.distance = place.x + 3, place.y, 480, 3 units[2] = red end
      if tick > 700 then nef.x, nef.y, nef.z, nef.distance = place.x + 6, place.y, 478, 6 units[#units + 1] = nef end
      decide(look(tick, 1, { map = 469, x = place.x, y = place.y, z = 480, units = units, in_combat = #units > 1 }))
      if tick == 380 then met = memory.anchor == b.waves.stand and memory.behind == b.waves.wait and gone(b.waves.stand) < 4 end
      if tick == 540 then gap = memory.phase end
      if tick == 760 then his = memory.anchor == b.stand and memory.behind == b.wait end
      local m = done("move")
      if m and type(m[1]) == "number" then
        local d = gone({ x = m[1], y = m[2] })
        if d > 0 then local s = math.min(1, 1.75 / d) place = { x = place.x + (m[1] - place.x) * s, y = place.y + (m[2] - place.y) * s } end
      end
    end
  end)
  expect(ok, "Nefarian: the leader's rules hold", why)
  expect(chosen, "he is spoken to")
  expect(met, "his waves are met beside the throne", tostring(memory.phase) .. string.format(" at %.0f %.0f", place.x, place.y))
  expect(gap == "fight", "between two waves the fight goes on", tostring(gap))
  expect(his, "he comes: out before the throne", tostring(memory.anchor and memory.anchor.x))
  expect(not struck, "nobody strikes at him on the throne")
  include("combat").fight = fight

  -- A mage of ours without a cloak: behind the throne when he comes.
  start("Maltok", 8, { "Frostbolt" })
  members = { { guid = "m1", name = "Maldan" } }
  memory.instance = "bwl"
  local to
  for tick = 1, 40 do
    memory.now = tick / 4
    did = {}
    on_message("maldan", string.format("rs fight 469 %.1f %.1f 480 %s %.1f %.1f 480 %.1f %.1f 481 m1 maldan=%s none 0", b.stand.x, b.stand.y, nef.guid, b.stand.x, b.stand.y, b.wait.x, b.wait.y, nef.guid))
    nef.x, nef.y, nef.z, nef.target, nef.distance = -7540, -1230, 478, "m1", 50
    decide(look(tick, 8, { map = 469, x = b.waves.wait.x, y = b.waves.wait.y, z = 481, units = { nef }, in_combat = true }))
    local m = done("move")
    if m and type(m[1]) == "number" then to = m end
  end
  expect(to and to[1] == b.aside.x and to[2] == b.aside.y, "a mage without a cloak goes behind the throne", to and (to[1] .. " " .. to[2]))
  -- One of his waves still at the door it came from, at one of ours: a tank waits for it at our place.
  start("Hoxdan", 1, { "Defensive Stance", "Taunt", "Sunder Armor" })
  members = { { guid = "m1", name = "Maldan" }, { guid = "m2", name = "Maltok" } }
  memory.instance, to = "bwl", nil
  local w = b.waves
  local drake = { guid = "dr1", entry = 14263, name = "Bronze Drakonid", hostile = true, dead = false, health = 9000, max_health = 9000, x = -7530, y = -1145, z = 476, distance = 90, target = "m2", in_combat = true, unit_flags = 0x80000, level = 60, moving = false }
  for tick = 1, 40 do
    memory.now = tick / 4
    did = {}
    on_message("maldan", string.format("rs fight 469 %.1f %.1f 480 dr1 %.1f %.1f 480 %.1f %.1f 481 m1 - none 0", w.stand.x, w.stand.y, w.stand.x, w.stand.y, w.wait.x, w.wait.y))
    decide(look(tick, 1, { map = 469, x = w.stand.x + 12, y = w.stand.y + 12, z = 479, units = { drake }, in_combat = true }))
    local m = done("move")
    if m and type(m[1]) == "number" then to = m end
    expect(not done("approach"), "a tank does not go up to the door at tick " .. tick)
  end
  expect(to and math.abs(to[1] - w.stand.x) < 8 and math.abs(to[2] - w.stand.y) < 8, "it comes back to our place", to and (to[1] .. " " .. to[2]))
  -- He has turned to a tank on our side of him, the leader alive: that one leads him round and does not wait for a taunt.
  start("Hoxdan", 1, { "Defensive Stance", "Taunt", "Sunder Armor" })
  members = { { guid = "m1", name = "Maldan" }, { guid = "m2", name = "Maltok" } }
  memory.instance, to = "bwl", nil
  memory.his_landing = { guid = nef.guid, since = 0, over = true }      -- the flame is out
  local maldan = { guid = "m1", name = "Maldan", is_player = true, hostile = false, dead = false, health = 5000, max_health = 6000, distance = 24, x = -7547, y = -1237, z = 477, unit_flags = 0, class = 1 }
  for tick = 1, 60 do
    memory.now = tick / 4
    did = {}
    on_message("maldan", string.format("rs fight 469 %.1f %.1f 477 %s %.1f %.1f 477 %.1f %.1f 479 m1 maldan=%s none 0", b.stand.x, b.stand.y, nef.guid, b.stand.x, b.stand.y, b.wait.x, b.wait.y, nef.guid))
    nef.x, nef.y, nef.z, nef.target, nef.distance = -7557, -1246, 477, "0000000000000001", 9
    decide(look(tick, 1, { map = 469, x = -7566, y = -1246, z = 477, units = { nef, maldan }, in_combat = true }))
    local m = done("move")
    if m and type(m[1]) == "number" then to = m end
  end
  expect(to and math.abs(to[1] - b.stand.x) < 1 and math.abs(to[2] - b.stand.y) < 1, "a second tank he looks at takes him out before the throne", to and (to[1] .. " " .. to[2]))
  -- An Infernal and a totem of his calls stand among us: the tank he looks at stays with him.
  local infernal = { guid = "inf", entry = 14668, name = "Corrupted Infernal", hostile = true, dead = false, health = 5000, max_health = 5000, x = -7580, y = -1252, z = 479, distance = 16, target = "m2", in_combat = true, unit_flags = 0x80000, level = 60 }
  local totem = { guid = "tot", entry = 14662, name = "Corrupted Fire Nova Totem V", hostile = true, dead = false, health = 5, max_health = 5, x = -7578, y = -1250, z = 479, distance = 14, in_combat = true, unit_flags = 0x80000, level = 60 }
  for tick = 61, 90 do
    memory.now = tick / 4
    did = {}
    on_message("maldan", string.format("rs fight 469 %.1f %.1f 477 %s %.1f %.1f 477 %.1f %.1f 479 m1 maldan=%s none 0", b.stand.x, b.stand.y, nef.guid, b.stand.x, b.stand.y, b.wait.x, b.wait.y, nef.guid))
    decide(look(tick, 1, { map = 469, x = -7552, y = -1236, z = 477, units = { nef, infernal, totem, maldan }, in_combat = true }))
    for _, act in ipairs(did) do
      expect(act[1] ~= "inf" and act[1] ~= "tot" and act[2] ~= "inf" and act[2] ~= "tot", "he does not leave him for " .. tostring(act.what) .. " at tick " .. tick)
    end
  end
  -- 23 yards from our place, one of ours called before him: round him, and not back to our place each other second.
  -- And he at one who is no tank: his next tank stays with him and does not go back to our place.
  for _, scene in ipairs({ "called", "astray" }) do
    start("Hoxdan", 1, { "Defensive Stance", "Taunt", "Sunder Armor" })
    members = { { guid = "m1", name = "Maldan" }, { guid = "m2", name = "Maltok" } }
    memory.instance = "bwl"
    memory.his_landing = { guid = nef.guid, since = 0, over = true }
    local mage = { guid = "m2", name = "Maltok", is_player = true, hostile = false, dead = false, health = 3000, max_health = 3000, distance = 9, x = -7546.8, y = -1246.5, z = 477, unit_flags = 0, class = 8 }
    local back, round = 0, 0
    for tick = 1, 60 do
      memory.now = tick / 4
      did = {}
      local holder = scene == "called" and "maldan" or "hoxdan"
      on_message("maldan", string.format("rs fight 469 %.1f %.1f 477 %s %.1f %.1f 477 %.1f %.1f 479 m1 %s=%s none 0", b.stand.x, b.stand.y, nef.guid, b.stand.x, b.stand.y, b.wait.x, b.wait.y, holder, nef.guid))
      nef.x, nef.y, nef.z, nef.target, nef.distance = -7547, -1251, 477, scene == "called" and "0000000000000001" or "m2", 5
      decide(look(tick, 1, { map = 469, x = -7543.9, y = -1243.5, z = 477, units = { nef, maldan, mage }, in_combat = true }))
      for _, act in ipairs(did) do
        if act.what == "move" and type(act[1]) == "number" then
          if math.abs(act[1] - b.stand.x) < 1 and math.abs(act[2] - b.stand.y) < 1 then back = back + 1 else round = round + 1 end
        end
      end
    end
    expect(back == 0, scene .. ": the tank does not go back to our place", back)
    if scene == "called" then expect(round > 0, "it goes round him, away from the one before him", round) end
  end
  -- And on the leader's word alone, he not seen yet and one of his waves at a tank.
  start("Maltok", 8, { "Frostbolt" })
  members = { { guid = "m1", name = "Maldan" } }
  memory.instance, to = "bwl", nil
  for tick = 1, 40 do
    memory.now = tick / 4
    did = {}
    on_message("maldan", string.format("rs fight 469 %.1f %.1f 480 %s %.1f %.1f 480 %.1f %.1f %.1f m1 maldan=%s none 0", b.waves.stand.x, b.waves.stand.y, red.guid, b.waves.stand.x, b.waves.stand.y, b.aside.x, b.aside.y, b.aside.z, red.guid))
    red.x, red.y, red.z, red.target, red.distance = -7565, -1212, 478, "m1", 6
    decide(look(tick, 8, { map = 469, x = -7560, y = -1208, z = 477, units = { red }, in_combat = true }))
    local m = done("move")
    if m and type(m[1]) == "number" then to = m end
  end
  expect(to and to[1] == b.aside.x and to[2] == b.aside.y, "on the leader's word a mage leaves the last of the waves to the tanks", to and (to[1] .. " " .. to[2]))
  buffs.lacking = lacking
end
-- Firemaw walks a round: all in their places first, however long it takes, and fetched when it brings him near.
do
  start("Maldan", 1, {})
  local D = include("data")
  local buffs = include("raid/buffs")
  local lacking = buffs.lacking
  buffs.lacking = function() return 0 end
  local b, at
  for i, s in ipairs(D.instances.bwl.stops) do if s.boss == 11983 then b, at = s, i end end
  members = {}
  for i = 2, 40 do members[i - 1] = { guid = "g" .. i, name = D.members[i] } end
  local fetched, approach = false, wb.approach
  rawset(wb, "approach", function(guid) fetched = fetched or guid == "firemaw" return true end)
  local function wait(from, n, d, x, apart)
    for tick = from, from + n do
      memory.now = tick / 4
      if tick == 20 then memory.instance, memory.begun, memory.stop, memory.unbuffed, memory.run = "bwl", true, at, true, { n = 1, at = 0, down = {} } end
      local astray = apart and 3 or 0
      for i = 2, 40 do
        local name, px, py = D.members[i], x or b.aside.x, b.aside.y
        if astray > 0 and D.role[name] == "damage" then px, astray = b.aside.x - 60, astray - 1 end
        on_message(name, string.format("rh 469 %.0f %.0f 449 100 100 0 0 g%d 90", px, py, i))
      end
      local him = foe(9, nil, 400000, 11983)
      him.guid, him.distance, him.x, him.y, him.z = "firemaw", d - 28, b.stand.x + d, b.stand.y, 449
      memory.passer = { d = d, tick = tick }
      local at = memory.staging and b.before or { x = -7582, y = -1048 }      -- at his door first, then in its place
      decide(look(tick, 1, { map = 469, x = at.x, y = at.y, z = 449.3, units = d < 120 and { him } or {} }))
    end
  end
  -- On his way in the others are out of his breath's reach (45 yards and a step) or well off his heading; once he
  -- stands, on their way to their place and there, eighty degrees off it. `wb route` and `wb sight`, 27 Dec.
  local function off(x, y, tx, ty, w)
    local d = math.abs(math.deg(math.atan2(ty - y, tx - x) - math.atan2(w.y - y, w.x - x))) % 360
    return d > 180 and 360 - d or d
  end
  local way, least = { { -7474, -993 }, { -7534, -1036 }, { -7570, -1028 }, { b.stand.x, b.stand.y } }, 180
  for i = 1, 3 do
    local p, q = way[i], way[i + 1]
    for k = 0, 20 do
      local x, y = p[1] + (q[1] - p[1]) * k / 20, p[2] + (q[2] - p[2]) * k / 20
      if (x - b.stand.x) ^ 2 + (y - b.stand.y) ^ 2 > 5 ^ 2 and (x - b.aside.x) ^ 2 + (y - b.aside.y) ^ 2 < 47 ^ 2 then least = math.min(least, off(x, y, q[1], q[2], b.aside)) end
    end
  end
  expect(least > 60, "nobody of ours before him on his way in", least)
  least = 180
  for k = 0, 10 do      -- he eight yards short of the tank on that way, who has the wall behind it
    local w = { x = b.aside.x + (b.wait.x - b.aside.x) * k / 10, y = b.aside.y + (b.wait.y - b.aside.y) * k / 10 }
    least = math.min(least, off(-7564.6, -1029.2, b.stand.x, b.stand.y, w))
  end
  expect(least > 80, "nor as he stands there and all step in", least)
  wait(1, 700, 150)
  expect(memory.phase == "pull" and memory.staging and not fetched, "a hundred seconds and more he is waited for", tostring(memory.phase))
  wait(702, 6, 45, b.aside.x - 60)
  expect(not fetched and memory.staging, "near, but the raid is not in place: not yet")
  -- A pack by the tank's place: not he, but it, and only as he walks away; all wait where they wait.
  do
    local foes, stood = rawget(wb, "foes"), b.before
    rawset(wb, "foes", function() return { { guid = "goblin", entry = 13996, name = "Technician", x = -7551, y = -1014, z = 449, distance = 74, health = 9, max_health = 9, hostile = true } } end)
    b.before = b.aside      -- where our leader is, for this scene
    wait(709, 8, 45)
    expect(memory.staging and not fetched, "one lives by our place: he is not fetched")
    for tick = 718, 719 do
      memory.now = tick / 4
      memory.passer = { d = 60, tick = tick, away = true }
      decide(look(tick, 1, { map = 469, x = b.aside.x, y = b.aside.y, z = 449.3, units = {} }))
    end
    do
      local a, w = memory.anchor or {}, memory.behind or {}
      local gap = math.sqrt(((a.x or 0) - b.aside.x) ^ 2 + ((a.y or 0) - b.aside.y) ^ 2)
      expect(memory.pulling == "goblin" and not memory.staging and w.x == b.aside.x and w.y == b.aside.y and gap > 12 and gap < 16, "as he walks away that one is fetched, to a little before where all wait", tostring(memory.pulling) .. " " .. gap)
    end
    -- The first pack dead, the other by his turn lives: it as well, before him.
    memory.pulling, memory.pulled_boss, memory.staging, memory.anchor, memory.behind, memory.pull_from = "firemaw", "firemaw", 719, b.stand, b.wait, nil
    rawset(wb, "foes", function() return {
      { guid = "goblin", entry = 13996, name = "Technician", x = -7551, y = -1014, z = 449, distance = 74, health = 0, max_health = 9, dead = true, hostile = true },
      { guid = "second", entry = 12459, name = "Warlock", x = -7515, y = -1057, z = 449, distance = 87, health = 9, max_health = 9, hostile = true } } end)
    memory.now, memory.passer = 180, { d = 60, tick = 720, away = true }
    decide(look(720, 1, { map = 469, x = b.aside.x, y = b.aside.y, z = 449.3, units = {} }))
    expect(memory.pulling == "second", "the pack by his turn is fetched before him too", tostring(memory.pulling))
    b.before = stood
    rawset(wb, "foes", foes)
    memory.pulling, memory.pulled_boss, memory.anchor, memory.behind, memory.staging, memory.since, memory.pull_from = "firemaw", "firemaw", b.stand, b.wait, 719, 719, nil
  end
  wait(721, 7, 45, nil, true)      -- both packs dead: now he
  expect(memory.phase == "pull" and memory.pulling == "firemaw" and not memory.staging, "all in place, and he at his turn: fetched", tostring(memory.phase))
  -- In the crowd, not among those shown: he is still met where he is, not run from to the stop.
  do
    local foes = rawget(wb, "foes")
    rawset(wb, "foes", function(range) return range < 64 and {} or { { guid = "firemaw", entry = 11983, x = b.stand.x + 88, y = b.stand.y, z = 449, distance = 64, health = 400000, max_health = 400000, hostile = true } } end)
    fetched, did = false, {}
    memory.pulling, memory.pulled_boss = "door", "door"      -- pulled from his door, not yet seen
    for tick = 729, 733 do
      memory.now = tick / 4
      memory.passer = { d = 88, tick = tick }
      decide(look(tick, 1, { map = 469, x = b.before.x, y = b.before.y, z = 449.3, units = {} }))
    end
    expect(fetched and memory.phase == "pull", "come by unseen among so many, he is met where he is", tostring(memory.phase))
    rawset(wb, "foes", foes)
  end
  -- He has turned and goes: not run after into the pack beyond, but waited for again; and going, he is not fetched.
  local function goes(from, n, d)
    did = {}
    for tick = from, from + n do
      memory.now = tick / 4
      local him = foe(9, nil, 400000, 11983)
      him.guid, him.distance, him.x, him.y, him.z = "firemaw", d - 28, b.stand.x + d, b.stand.y, 449
      memory.passer = { d = d, tick = tick, away = true }
      decide(look(tick, 1, { map = 469, x = b.before.x + 15, y = b.before.y, z = 449.3, units = { him } }))
    end
  end
  fetched = false
  goes(734, 6, 90)
  expect(memory.staging and memory.phase == "pull" and not fetched, "turned and going, he is not followed", tostring(memory.phase))
  -- In sight of a shot he is shot at, not walked up to; awake, our leader runs to the corner and stands there;
  -- and the others are called in beside him only when he is there.
  do
    local shot = false
    local camp = include("raid/camp")
    local old = camp.press
    camp.press = function(o, name, guid) if name == "Shoot" or name == "Throw" then shot = shot or guid == "firemaw" return true end return old(o, name, guid) end
    memory.staging, memory.pulling, memory.pulled_boss, memory.waking = nil, "firemaw", "firemaw", nil
    memory.anchor, memory.behind = b.stand, b.wait
    fetched = false
    local function near_him(from, n, lx, ly, bx, by, target)
      for tick = from, from + n do
        memory.now = tick / 4
        local him = foe(9, target, 400000, 11983)
        him.guid, him.x, him.y, him.z = "firemaw", bx, by, 449
        him.distance = math.sqrt((bx - lx) ^ 2 + (by - ly) ^ 2)
        memory.passer = { d = 40, tick = tick }
        told = {}
        decide(look(tick, 1, { map = 469, x = lx, y = ly, z = 449.3, in_combat = target ~= nil, units = { him } }))
      end
    end
    near_him(742, 8, -7560, -1028, -7534, -1036)
    expect(shot and not fetched, "from a shot's reach he is woken with a shot", tostring(shot))
    local function where_to() for _, l in pairs(told) do local x = string.match(l, "^rs %S+ %S+ %S+ %S+ %S+ %S+ %S+ %S+ %S+ (%S+)") if x then return tonumber(x) end end end
    near_him(752, 4, -7560, -1028, -7540, -1034, "0000000000000001")
    expect(where_to() == b.aside.x and memory.phase == "pull", "awake and on his way: the others stay where they wait", tostring(where_to()))
    near_him(757, 3, b.stand.x, b.stand.y, b.stand.x + 5, b.stand.y - 1, "0000000000000001")
    expect(where_to() == b.wait.x, "at our place: all step in beside him", tostring(where_to()))
    -- Shot at in vain he is not walked after: the next round.
    do
      local kept = {}
      for k, v in pairs(memory) do kept[k] = v end
      memory.staging, memory.pulling, memory.pulled_boss, memory.waking, memory.phase, memory.fighting = nil, "firemaw", "firemaw", nil, "pull", nil
      memory.since, memory.anchor, memory.behind, memory.pull_seen = 762, b.stand, b.wait, 762
      fetched = false
      for tick = 762, 790 do
        memory.now = tick / 4
        for i = 2, 40 do on_message(D.members[i], string.format("rh 469 %.0f %.0f 449 100 100 0 0 g%d 90", b.aside.x, b.aside.y, i)) end
        if not memory.staging then near_him(tick, 0, -7560, -1028, -7534, -1036) end
      end
      expect(memory.staging and not fetched and memory.phase == "pull", "not woken by a shot, he is waited for again and not walked after", tostring(memory.staging) .. " " .. tostring(fetched))
      for k in pairs(memory) do memory[k] = nil end
      for k, v in pairs(kept) do memory[k] = v end
    end
    -- Waited for anew in the midst of a fight with whelps, which had let all step in: to where they are counted again.
    do
      local kept = { memory.staging, memory.fighting, memory.stepped, memory.phase, memory.anchor, memory.behind }
      memory.staging, memory.fighting, memory.stepped, memory.phase, memory.anchor, memory.behind = 760, memory.fighting or 750, true, "pull", b.stand, b.wait
      local at = memory.behind_now({ tick = 761, x = b.aside.x, y = b.aside.y, z = 449, units = {} })
      expect(at and at.x == b.aside.x, "waited for again in a whelp fight: the others to where they wait", tostring(at and at.x))
      memory.staging, memory.fighting, memory.stepped, memory.phase, memory.anchor, memory.behind = kept[1], kept[2], kept[3], kept[4], kept[5], kept[6]
    end
    camp.press = old
  end
  rawset(wb, "approach", approach)
  buffs.lacking = lacking
end

do
  start("Maldan", 1, {})
  local D = include("data")
  include("raid/buffs").lacking = function() return 0 end
  local b, at
  for i, s in ipairs(D.instances.bwl.stops) do if s.boss == 12017 then b, at = s, i end end
  members = {}
  for i = 2, 40 do members[i - 1] = { guid = "g" .. i, name = D.members[i] } end
  local function hall(from, x, y, hp)
    did = {}
    for tick = from, from + 20 do
      memory.now = tick / 4
      if tick == 20 then memory.instance, memory.begun, memory.stop, memory.run = "bwl", true, at, { n = 1, at = 0, down = {} } end
      for i = 2, 40 do on_message(D.members[i], string.format("rh 469 %.0f %.0f 440 %d 100 0 0 g%d 90", x, y, i < 9 and hp or 100, i)) end
      local whelp = foe(9, nil, 2400, 14022)
      whelp.guid, whelp.distance, whelp.x, whelp.y, whelp.z = "whelp", 30, x + 30, y, 440
      decide(look(tick, 1, { map = 469, x = x, y = y, z = 440, units = { whelp } }))
    end
    return done("move")
  end
  hall(1, -7653, -1000, 100)
  memory.stop = at - 1
  hall(22, -7653, -1000, 100)
  expect(memory.stop == at, "begun anew in the hall, nobody goes back to the ramp", memory.stop)
  memory.phase, memory.pulling, memory.anchor, memory.behind, memory.marching = "ready", nil, nil, nil, nil
  memory.phase, memory.pulling, memory.anchor, memory.behind = "ready", nil, nil, nil
  expect(not hall(40, b.march.x, b.march.y, 40), "where the hall begins the hurt are waited for")
  memory.phase, memory.pulling, memory.anchor, memory.behind = "ready", nil, nil, nil
  local m = hall(80, -7653, -1000, 40)
  expect(m and m[1] == b.x and memory.phase == "walk", "in the hall the raid walks on, past the whelps", tostring(memory.phase))
  -- A Hatcher at us while we walk: we stop for it.
  do
    local stops, stop = 0, wb.stop
    rawset(wb, "stop", function() stops = stops + 1 return true end)
    local was = memory.going
    for tick = 102, 104 do
      memory.now = tick / 4
      local hatcher = foe(4, "0000000000000001", 90000, 12468)
      hatcher.x, hatcher.y, hatcher.z = -7650, -1000, 440
      decide(look(tick, 1, { map = 469, x = -7653, y = -1000, z = 440, moving = true, in_combat = true, units = { hatcher } }))
    end
    rawset(wb, "stop", stop)
    expect(was and stops > 0 and not memory.going, "a Hatcher at us: the walk is called off", tostring(was) .. " " .. stops)
    memory.phase, memory.pulling, memory.anchor, memory.behind, memory.fighting = "ready", nil, nil, nil, nil
  end
  local list_of = include("raid/allies").list
  local crowd_at
  include("raid/allies").list = function()
    local l = {}
    for i = 2, 40 do l[#l + 1] = { guid = "g" .. i, name = D.members[i], x = -7653 + (i < crowd_at and 40 or 0), y = -1000, z = 440, distance = 5, health = 100, max_health = 100 } end
    return l
  end
  -- And with whelps at us: on the way all the same, unless too many are left behind.
  local function through(from, behind)
    did, crowd_at = {}, behind
    for tick = from, from + 40 do
      memory.now = tick / 4
      for i = 2, 40 do on_message(D.members[i], string.format("rh 469 %.0f -1000 440 100 100 0 0 g%d 90", -7653 + (i < behind and 40 or 0), i)) end
      local whelp = foe(4, "0000000000000001", 2400, 14022)
      whelp.guid, whelp.x, whelp.y, whelp.z = "whelp", -7650, -1000, 440
      decide(look(tick, 1, { map = 469, in_combat = true, x = -7653, y = -1000, z = 440, units = { whelp } }))
    end
    return done("move")
  end
  m = through(104, 0)
  expect(m and m[1] == b.x and memory.fighting, "the leader walks on through the whelps", m and m[1])
  expect(not through(160, 20), "but not away from half the raid")
  -- Slowed, and rogues up: a while for them, and then on.
  crowd_at = 0
  local spread = include("raid/allies").list
  include("raid/allies").list = function() local l = spread() l[1].class = 4 return l end
  local spell = wb.spell
  wb.spell = function(id) local t = spell(id) if id == 22247 then t.name = "Suppression Aura" end return t end
  auras["0000000000000001"] = { { spell = 22247, name = "Suppression Aura", harmful = true, stacks = 1 } }
  local function slowed(from, to)
    did, crowd_at = {}, 0
    for tick = from, to do
      memory.now = tick / 4
      for i = 2, 40 do on_message(D.members[i], string.format("rh 469 -7653 -1000 440 100 100 0 0 g%d 90", i)) end
      local whelp = foe(4, "0000000000000001", 2400, 14022)
      whelp.guid, whelp.x, whelp.y, whelp.z = "whelp", -7650, -1000, 440
      decide(look(tick, 1, { map = 469, in_combat = true, x = -7653, y = -1000, z = 440, units = { whelp } }))
    end
    return done("move")
  end
  expect(not slowed(201, 235), "slowed, the leader waits for the rogues")
  expect(slowed(236, 279), "a while, and then on")
  auras["0000000000000001"], wb.spell = nil, spell
  include("raid/allies").list = spread
  -- At Broodlord: no whelp is fetched; he is, once all stand west of him, and is held at the wall.
  memory.phase, memory.fighting, memory.anchor, memory.behind, memory.pulling, memory.staging = "ready", nil, nil, nil, nil, nil
  include("raid/allies").list = list_of
  local fetched = {}
  local approach = wb.approach
  rawset(wb, "approach", function(guid) fetched[guid] = true return true end)
  local function at_him(from, n, x, y, biting)
    for tick = from, from + n do
      memory.now = tick / 4
      for i = 2, 40 do on_message(D.members[i], string.format("rh 469 %.0f %.0f 449 100 100 0 0 g%d 90", x, y, i)) end
      local whelp, him = foe(4, biting, 2400, 14022), foe(9, nil, 400000, 12017)
      whelp.guid, whelp.distance, whelp.x, whelp.y, whelp.z = "whelp", 10, -7600, -1055, 449
      him.guid, him.distance, him.x, him.y, him.z = "broodlord", 34, b.x, b.y, b.z
      memory.passer = { d = 100, tick = tick, away = true }      -- Firemaw has just been by
      decide(look(tick, 1, { map = 469, x = b.before.x, y = b.before.y, z = 449.3, units = { whelp, him } }))
    end
  end
  -- Six healers dead in the hall behind: he is not fetched, we go back for them, and stand by them.
  do
    local moved
    for tick = 281, 289 do
      memory.now = tick / 4
      for i = 2, 40 do
        local lies = D.role[D.members[i]] == "healer" and i < 32
        on_message(D.members[i], string.format("rh 469 %.0f %.0f 449 100 100 %d 0 g%d 90", lies and -7660 or b.wait.x, lies and -1000 or b.wait.y, lies and 1 or 0, i))
      end
      local him = foe(9, nil, 400000, 12017)
      him.guid, him.distance, him.x, him.y, him.z = "broodlord", 34, b.x, b.y, b.z
      did = {}
      memory.passer = { d = 100, tick = tick, away = true }
      decide(look(tick, 1, { map = 469, x = b.before.x, y = b.before.y, z = 449.3, units = { him } }))
      moved = moved or memory.backfor
    end
    expect(memory.phase ~= "pull" and moved and moved.x == -7660, "healers dead in the hall: back for them, no pull", memory.phase .. " " .. tostring(moved and moved.x))
    memory.backfor, memory.run.backs, memory.mourn, memory.doors, memory.phase, memory.anchor, memory.wait_at = nil, nil, nil, nil, "ready", nil, nil
  end
  -- No tank of this scene carries a buff: he waits for them, and logs each tank's line.
  local logged, log = {}, wb.log
  wb.log = function(t) logged[#logged + 1] = t return log(t) end
  at_him(286, 2, -7616, -1078)
  wb.log = log
  expect(memory.phase ~= "pull" and string.find(table.concat(logged, "|"), "TANK waiting", 1, true), "a tank without Fortitude, Kings or the Mark: no pull at Broodlord", memory.phase .. " " .. table.concat(logged, "|"))
  memory.unbuffed, memory.tank_wait = true, nil
  at_him(290, 40, -7616, -1078)
  expect(not fetched.whelp and not fetched.broodlord, "neither a whelp nor he is fetched while the raid is not in place")
  expect(memory.anchor and memory.anchor.x == b.stand.x and memory.behind.x == b.wait.x, "his tank has a place, the raid its own", memory.phase)
  at_him(331, 40, b.wait.x, b.wait.y)
  expect(fetched.broodlord and not fetched.whelp, "all in place: he is fetched", memory.phase)
  -- A whelp at one of us does not call it off: they never cease.
  fetched = {}
  at_him(372, 6, b.wait.x, b.wait.y, "g7")
  expect(memory.phase == "pull" and fetched.broodlord, "nor does a whelp call it off", memory.phase)
  -- Nor that he is not shown to us for a moment, among so many.
  memory.now = 379 / 4
  local only = foe(4, "g7", 2400, 14022)
  only.guid, only.x, only.y, only.z = "whelp", -7600, -1055, 449
  decide(look(379, 1, { map = 469, x = b.before.x, y = b.before.y, z = 449.3, units = { only } }))
  expect(memory.phase == "pull", "nor that he is out of sight for a moment", memory.phase)
  -- Awake: first his tank strikes him for seven seconds, then it leads him to the corner.
  local function met(from, n)
    did = {}
    for tick = from, from + n do
      memory.now = tick / 4
      for i = 2, 40 do on_message(D.members[i], string.format("rh 469 %.0f %.0f 449 100 100 0 0 g%d 90", b.wait.x, b.wait.y, i)) end
      local him = foe(5, "0000000000000001", 400000, 12017)
      him.guid, him.x, him.y, him.z = "broodlord", b.x - 10, b.y, b.z
      decide(look(tick, 1, { map = 469, in_combat = true, x = b.x - 15, y = b.y, z = 449.3, units = { him } }))
    end
    return done("move")
  end
  local first = met(380, 23)
  expect(not (first and first[1] == b.stand.x) and memory.phase == "pull", "met, he is struck first", memory.phase)
  local led = met(404, 10)
  expect(led and led[1] == b.stand.x, "then held at his place", led and led[1])
  -- And stays there: he is not led home again, as one who blinks is.
  did = {}
  for tick = 415, 425 do
    memory.now = tick / 4
    for i = 2, 40 do on_message(D.members[i], string.format("rh 469 %.0f %.0f 449 100 100 0 0 g%d 90", b.wait.x, b.wait.y, i)) end
    local him = foe(4, "0000000000000001", 400000, 12017)
    him.guid, him.x, him.y, him.z = "broodlord", b.stand.x + 4, b.stand.y - 2, b.z
    decide(look(tick, 1, { map = 469, in_combat = true, x = b.stand.x, y = b.stand.y, z = 449.5, units = { him } }))
  end
  local away = done("move")
  expect(memory.phase == "fight" and not (away and away[1] == b.x), "there he is held", away and away[1])
  rawset(wb, "approach", approach)
  -- A few steps back from his door his tank is still at it; a whelp is brought to the raid.
  memory.phase, memory.fighting, memory.anchor, memory.behind, memory.pulling, memory.staging = "ready", nil, nil, nil, nil, nil
  local function aside(from, x, y, biting)
    did = {}
    for tick = from, from + 3 do
      memory.now = tick / 4
      local whelp = foe(4, biting, 2400, 14022)
      whelp.guid, whelp.x, whelp.y, whelp.z = "whelp", x + 3, y, 449
      decide(look(tick, 1, { map = 469, x = x, y = y, z = 449.3, units = { whelp } }))
    end
    return done("move")
  end
  memory.no_take = 425
  aside(426, b.wait.x, b.wait.y)
  local since = memory.at_him
  aside(430, -7625, -1058)
  expect(since and memory.at_him == since, "sixty yards from him the minute is not begun anew", tostring(since) .. " " .. tostring(memory.at_him))
  local back = aside(434, -7625, -1058, "0000000000000001")
  expect(back and back[1] == b.wait.x, "a whelp is brought to where the raid waits", back and back[1])
  -- A Hatcher joins on the way: the walk is called off.
  do
    local stops, stop = 0, wb.stop
    rawset(wb, "stop", function() stops = stops + 1 return true end)
    memory.now = 438 / 4
    local h = foe(6, "0000000000000001", 90000, 12468)
    h.guid, h.x, h.y, h.z = "hatcher", -7621, -1068, 449
    decide(look(438, 1, { map = 469, x = -7625, y = -1066, z = 449.3, moving = true, in_combat = true, units = { h } }))
    rawset(wb, "stop", stop)
    expect(stops > 0 and not memory.home_to and not memory.going, "a Hatcher on the way there: the walk is called off", stops)
    -- The raid whole, a whelp at us and he not shown to us: he is taken all the same.
    memory.no_take, memory.at_him = nil, 200
    for i = 2, 40 do on_message(D.members[i], string.format("rh 469 %.0f %.0f 449 100 100 0 0 g%d 90", b.wait.x, b.wait.y, i)) end
    local w = foe(4, "0000000000000001", 2400, 14022)
    w.guid, w.x, w.y, w.z = "whelp", -7628, -1066, 449
    local at = { map = 469, x = b.wait.x, y = b.wait.y, z = 449.3, in_combat = true, units = { w } }
    -- But not while Firemaw is on his way past: as he goes.
    local foes, off = wb.foes, 80
    rawset(wb, "foes", function() return { { guid = "fire", entry = 11983, x = b.stand.x + off, y = b.stand.y, z = 449, health = 400000, max_health = 400000, hostile = true, distance = off } } end)
    for tick = 431, 434 do off = off - 6 memory.now = tick / 4 decide(look(tick, 1, at)) end
    local waits = memory.phase
    for tick = 435, 438 do off = off + 6 memory.now = tick / 4 end
    expect(waits ~= "pull", "not while another boss comes by", waits)
    off, memory.no_take, memory.at_him = 86, nil, 200
    -- Nor with the healers at half their mana, three minutes at most.
    for i = 2, 40 do on_message(D.members[i], string.format("rh 469 %.0f %.0f 449 100 50 0 0 g%d 90", b.wait.x, b.wait.y, i)) end
    decide(look(439, 1, at))
    expect(memory.phase ~= "pull", "not at half the healers' mana", memory.phase)
    memory.no_take, memory.at_him = nil, 439 - 721
    decide(look(439, 1, at))
    expect(memory.phase == "pull", "three minutes waited, he is taken all the same", memory.phase)
    for i = 2, 40 do on_message(D.members[i], string.format("rh 469 %.0f %.0f 449 100 100 0 0 g%d 90", b.wait.x, b.wait.y, i)) end
    memory.phase, memory.pulling, memory.pulled_boss, memory.no_take, memory.at_him = "ready", nil, nil, nil, 200
    did = {}
    decide(look(439, 1, at))
    local begun = memory.phase
    rawset(wb, "foes", foes)
    for tick = 440, 452 do memory.now = tick / 4 decide(look(tick, 1, at)) end
    local to = done("move")
    expect(begun == "pull" and memory.phase == "pull" and to and to[1] == b.before.x, "at his door he is taken, whelps or none", begun .. " " .. tostring(to and to[1]))
  end
  -- The spare tanks wait with the raid: about him stand eight more.
  follower("Paxdan", 2, { "Hand of Reckoning" })
  memory.instance = "bwl"
  members = { { guid = "g1", name = "Maldan" }, { guid = "0000000000000001", name = "Paxdan" } }
  did = {}
  for tick = 1, 60 do
    memory.now = tick / 4
    on_message("maldan", string.format("rs fight 469 %.0f %.0f 449 broodlord %.0f %.0f 449 %.0f %.0f 449 g1 maldan=broodlord", b.stand.x, b.stand.y, b.stand.x, b.stand.y, b.wait.x, b.wait.y))
    local him = foe(30, "g1", 400000, 12017)
    him.guid, him.x, him.y, him.z = "broodlord", b.stand.x + 4, b.stand.y + 2, 449
    decide(look(tick, 2, { map = 469, in_combat = true, x = -7596, y = -1064, z = 449, units = { him } }))
  end
  local spot = done("move")
  expect(spot and math.abs(spot[1] - b.wait.x) < 9 and math.abs(spot[2] - b.wait.y) < 9, "a spare tank waits with the raid", spot and spot[1])
  -- The leader dead: the next tank leads on.
  follower("Vendan", 1, {})
  memory.instance = "bwl"
  members = { { guid = "g1", name = "Maldan" }, { guid = "0000000000000001", name = "Vendan" } }
  include("raid/allies").list = function() return {} end
  did = {}
  for tick = 1, 40 do
    memory.now = tick / 4
    on_message("maldan", "rs fight 469 -7653 -1000 440 whelp -7653 -1000 440 -7653 -1000 440 g1 none none 1")
    local whelp = foe(4, "0000000000000001", 2400, 14022)
    whelp.guid, whelp.x, whelp.y, whelp.z = "whelp", -7650, -1000, 440
    decide(look(tick, 1, { map = 469, in_combat = true, x = -7653, y = -1000, z = 440, units = { whelp } }))
  end
  include("raid/allies").list = list_of
  m = done("move")
  expect(m and m[1] == b.x, "the leader dead, the next tank leads on", m and m[1])
end

-- The hall lies thirty yards over the way in: raised below, nobody goes back up
-- to the whelps or to the dead there; what comes down is fought.
do
  local floor = include("raid/raise").other_floor
  local me_at = { x = -7640, y = -1080, z = 408.7 }
  expect(floor(me_at, { x = -7630, y = -1060, z = 440 }), "right overhead is another floor")
  expect(not floor(me_at, { x = -7600, y = -1080, z = 422 }), "forty yards up a ramp is not")
  start("Maldan", 1, {})
  local D = include("data")
  members = {}
  for i = 2, 40 do members[i - 1] = { guid = "g" .. i, name = D.members[i] } end
  local approach, up = wb.approach, 0
  rawset(wb, "approach", function(guid) if guid == "whelp" then up = up + 1 end return true end)
  local function below(from, z)
    did = {}
    for tick = from, from + 20 do
      memory.now = tick / 4
      if tick == from then memory.instance, memory.on_hold, memory.begun, memory.fighting = "bwl", true, nil, nil end
      for i = 2, 40 do on_message(D.members[i], string.format("rh 469 -7640 -1080 409 100 100 0 0 g%d 90", i)) end
      local whelp = foe(math.max(5, z - 408), "g5", 2400, 14022)
      whelp.guid, whelp.x, whelp.y, whelp.z = "whelp", -7636, -1078, z
      decide(look(tick, 1, { map = 469, in_combat = true, x = -7640, y = -1080, z = 408.7, units = { whelp } }))
    end
  end
  below(1, 440)
  expect(up == 0 and not memory.fighting, "a whelp overhead is not gone after", up)
  below(40, 409)
  expect(memory.fighting, "one that came down is fought")
  rawset(wb, "approach", approach)
  -- Set down at the top of the ramp, they gather there and not at the way in.
  follower("Vendan", 1, {})
  memory.instance = "bwl"
  did = {}
  for tick = 1, 40 do
    memory.now = tick / 4
    on_message("maldan", "rs door 469 -7578 -920 429 none -7578 -920 429 -7578 -920 429 m1 none")
    decide(look(tick, 1, { map = 469, x = -7550, y = -900, z = 428 }))
  end
  local m = done("move")
  expect(m and math.abs(m[1] + 7540) < 12 and math.abs(m[2] + 953) < 12, "set down on the ramp, they gather behind it", m and m[1])
  -- And stay there when their leader answers one that came: what stands in the hall is left alone.
  local went = 0
  local approach = wb.approach
  rawset(wb, "approach", function(guid) if guid == "whelp" then went = went + 1 end return true end)
  for tick = 41, 60 do
    memory.now = tick / 4
    on_message("maldan", "rs fight 469 -7578 -920 429 whelp -7578 -920 429 -7578 -920 429 m1 none")
    local whelp = foe(4, "g3", 2400, 14022)
    whelp.guid, whelp.x, whelp.y, whelp.z, whelp.distance = "whelp", -7622, -938, 437, 45
    decide(look(tick, 1, { map = 469, in_combat = true, x = -7580, y = -921, z = 430, units = { whelp } }))
  end
  expect(went == 0 and not done("attack"), "gathering, none goes up at a whelp in the hall", went)
  -- The same when it has been said that we begin, but we still drink there.
  memory.gathering = nil
  for tick = 61, 90 do
    memory.now = tick / 4
    on_message("maldan", "rs " .. (tick < 70 and "ready" or "fight") .. " 469 -7578 -920 429 whelp -7578 -920 429 -7578 -920 429 m1 none")
    local whelp = foe(4, "g3", 2400, 14022)
    whelp.guid, whelp.x, whelp.y, whelp.z, whelp.distance = "whelp", -7622, -938, 437, 45
    decide(look(tick, 1, { map = 469, in_combat = true, x = -7580, y = -921, z = 430, units = { whelp } }))
  end
  expect(went == 0 and not done("attack"), "still drinking there, none goes up either", went)
  -- But halfway up, their leader waiting for a body: what comes at them there is fought.
  for tick = 91, 130 do
    memory.now = tick / 4
    on_message("maldan", "rs " .. (tick < 100 and "ready" or "fight") .. " 469 -7612 -897 433 whelp -7612 -897 433 -7612 -897 433 m1 none")
    local whelp = foe(4, "0000000000000001", 2400, 14022)
    whelp.guid, whelp.x, whelp.y, whelp.z, whelp.distance = "whelp", -7625, -905, 436, 16
    decide(look(tick, 1, { map = 469, in_combat = true, x = -7612, y = -897, z = 433, units = { whelp } }))
  end
  expect(went > 0 or done("attack"), "forty yards on, what comes is fought", went)
  rawset(wb, "approach", approach)
end

-- A Hatcher among the whelps: a hunter leaves the crowd to the mages and shoots at it.
do
  local function rains(class, who, spell, hatcher)
    follower(who, class, { spell })
    memory.instance = "bwl"
    members = { { guid = "g1", name = "Maldan" }, { guid = "0000000000000001", name = who } }
    local at
    local was = wb.cast_at
    wb.cast_at = function() at = true return true end
    for tick = 1, 12 do
      memory.now = tick / 4
      on_message("maldan", "rs fight 469 -7653 -1000 440 hatcher -7653 -1000 440 -7653 -1000 440 g1 none")
      local units = {}
      for i = 1, 8 do
        local u = foe(i + 5, "g1", 2400, i == 1 and hatcher and (hatcher == true and 12468 or hatcher) or 14022)
        u.guid, u.x, u.y, u.z = i == 1 and "hatcher" or "whelp" .. i, -7650 + i, -1000, 440
        units[i] = u
      end
      decide(look(tick, class, { map = 469, in_combat = true, x = -7645, y = -1005, z = 440, units = units }))
    end
    wb.cast_at = was
    return at
  end
  expect(rains(3, "Malsyn", "Volley", false), "a hunter rains on whelps")
  expect(not rains(3, "Malsyn", "Volley", true), "but not with a Hatcher among them")
  expect(not rains(3, "Malsyn", "Volley", 12017), "nor with Broodlord among them")
  expect(rains(8, "Garsyn", "Blizzard", 12017), "a mage does, with Broodlord there")

  -- The rogue goes in to him through any number of whelps.
  follower("Malbel", 4, { "Sinister Strike" })
  memory.instance = "bwl"
  members = { { guid = "g1", name = "Maldan" }, { guid = "0000000000000001", name = "Malbel" } }
  local struck
  did = {}
  for tick = 1, 60 do
    memory.now = tick / 4
    on_message("maldan", "rs fight 469 -7582 -1041 449 hatcher -7582 -1041 449 -7580 -1068 449 g1 none")
    local units = {}
    for i = 1, 11 do
      local u = foe(i + 12, "g1", 2400, i == 1 and 12017 or 14022)
      u.guid, u.x, u.y, u.z = i == 1 and "hatcher" or "whelp" .. i, -7582 + i, -1046, 449
      units[i] = u
    end
    decide(look(tick, 4, { map = 469, in_combat = true, x = -7580, y = -1064, z = 449, units = units }))
  end
  for _, d in ipairs(did) do for i = 1, 3 do if d[i] == "hatcher" then struck = d.what end end end
  expect(struck, "a rogue goes in to him though whelps are many", tostring(struck))
end

-- He stands beyond the twenty-four we are shown: he is shot at all the same.
do
  local function shot(with)
    follower("Malsyn", 3, { "Steady Shot", "Arcane Shot" })
    memory.instance = "bwl"
    members = { { guid = "g1", name = "Maldan" }, { guid = "0000000000000001", name = "Malsyn" } }
    did = {}
    rawset(wb, "foes", with and function()
      return { { guid = "broodlord", target = "g1", entry = 12017, health = 300000, max_health = 400000, casting_spell = 0,
                 x = -7602, y = -1045, z = 449, distance = 33, is_player = false, dead = false, in_combat = true, hostile = true } }
    end or nil)
    local named
    for tick = 1, 120 do
      memory.now = tick / 4
      on_message("maldan", "rs fight 469 -7606 -1047 449 broodlord -7606 -1047 449 -7632 -1066 449 g1 maldan=broodlord")
      decide(look(tick, 3, { map = 469, in_combat = true, x = -7629, y = -1064, z = 449, units = {} }))
    end
    rawset(wb, "foes", nil)
    for _, d in ipairs(did) do for i = 1, 3 do if d[i] == "broodlord" then named = d.what end end end
    return named
  end
  expect(not shot(false), "not shown to us, nothing is done")
  expect(shot(true), "an enemy beyond the twenty-four is fought", tostring(shot(true)))
end

-- He turned to one of us who is no tank: to a tank, not away; a hunter plays dead. And the warlocks
-- take turns between him and the whelps from the second minute, until the very end.
do
  local function scene(who, class, spells, him_on, from, till, health)
    follower(who, class, spells)
    memory.instance = "bwl"
    members = { { guid = "g1", name = "Maldan" }, { guid = "0000000000000001", name = who } }
    for tick = 1, till do
      if tick == from then did = {} end
      memory.now = tick / 4
      on_message("maldan", "rs fight 469 -7582 -1041 449 him -7582 -1041 449 -7580 -1068 449 g1 none")
      local him, whelp = foe(20, him_on, 900000, 12017), foe(21, "g1", 2400, 14022)
      him.guid, him.x, him.y, him.z, him.health = "him", -7584, -1045, 449, 900000 * health
      whelp.guid, whelp.x, whelp.y, whelp.z = "whelp", -7580, -1078, 449
      decide(look(tick, class, { map = 469, in_combat = true, x = -7580, y = -1066, z = 449, units = { him, whelp, { guid = "g1", name = "Maldan", class = 1, x = -7582, y = -1041, z = 449, distance = 25, health = 100, max_health = 100, is_player = true, hostile = false } } }))
    end
    local hits = {}
    for _, d in ipairs(did) do for i = 1, 3 do if d[i] then hits[NAMES[d[i]] or d[i]] = d.what end end end
    return hits
  end
  expect(scene("Malsyn", 3, { "Arcane Shot", "Feign Death" }, "0000000000000001", 60, 90, 0.5)["Feign Death"], "a hunter he turns to plays dead")
  scene("Malsyn", 3, { "Arcane Shot" }, "0000000000000001", 60, 90, 0.5)
  local m = done("move")
  expect(m and math.abs(m[2] + 1041) < 6, "without that he goes to the tank", m and m[2])
  local h = scene("Maltok", 9, { "Shadow Bolt" }, "g1", 200, 260, 0.5)
  expect(h.him, "a warlock strikes him at first")
  h = scene("Maltok", 9, { "Shadow Bolt" }, "g1", 330, 660, 0.5)
  expect(h.whelp and h.him, "then the whelps and him by turns", tostring(h.whelp) .. " " .. tostring(h.him))
  expect(scene("Malsyn", 3, { "Arcane Shot", "Feign Death" }, "g1", 250, 420, 0.5)["Feign Death"], "a hunter plays dead before he turns, too")
  expect(not scene("Malsyn", 3, { "Arcane Shot", "Feign Death" }, "g1", 60, 200, 0.5)["Feign Death"], "but not in the first minute")
  h = scene("Maltok", 9, { "Shadow Bolt" }, "g1", 480, 520, 0.05)
  expect(h.him, "and him again at the end")
end

-- While Broodlord sleeps a tank after a whelp goes no nearer than 33 yards; once he fights it may.
do
  local function by(asleep, x, was)
    follower("Sevdan", 1, { "Devastate" })
    memory.instance, memory.kept_off = "bwl", was
    members = { { guid = "g1", name = "Maldan" }, { guid = "0000000000000001", name = "Sevdan" } }
    did = {}
    for tick = 1, 12 do
      memory.now = tick / 4
      on_message("maldan", "rs door 469 -7590 -1076 449 none -7590 -1076 449 -7590 -1076 449 g1 none")
      local him, whelp = foe(28, not asleep and "g1" or nil, 900000, 12017), foe(5, "0000000000000001", 2400, 14022)
      him.guid, him.x, him.y, him.z, him.in_combat = "him", -7574, -1034, 449, not asleep
      whelp.guid, whelp.x, whelp.y, whelp.z = "whelp", x + 4, -1048, 449
      decide(look(tick, 1, { map = 469, in_combat = true, x = x, y = -1048, z = 449, units = { him, whelp } }))
    end
    return memory.kept_off
  end
  expect(by(true, -7600), "a tank near him while he sleeps goes back")
  -- What Ossirian's rule left there, a name, stops nothing.
  local ran, got = pcall(by, true, -7600, "f130003beb000317")
  expect(ran and type(got) == "number", "nor does a name kept there from another boss stop it", got)
  ran, got = pcall(by, true, -7615, "f130003beb000317")
  expect(ran, "farther off neither", got)
  expect(not by(true, -7615), "farther off it fights where it is")
  expect(not by(false, -7600), "and once he fights nobody is kept off")
end

-- Raised with the fight still counting, and nobody near: the hurt are mended all the same.
do
  follower("Malmir", 5, { "Flash Heal", "Greater Heal" })
  memory.instance = "bwl"
  members = { { guid = "g1", name = "Maldan" }, { guid = "0000000000000001", name = "Malmir" } }
  for tick = 1, 60 do
    memory.now = tick / 4
    on_message("maldan", "rs door 469 -7564 -953 428 none -7564 -953 428 -7564 -953 428 g1 none")
    decide(look(tick, 5, { map = 469, in_combat = true, x = -7564, y = -955, z = 428, units = { { guid = "g1", name = "Maldan", class = 1,
      x = -7569, y = -960, z = 428, distance = 8, health = 2700, max_health = 5969, is_player = true, hostile = false } } }))
  end
  local c = done("cast")
  expect(c and c[2] == "g1", "the hurt are mended though we count as fighting", c and c[2])
end

-- At Broodlord those who shoot stand 27 yards off, and one refused sight goes to the side where our place is.
do
  local function up(x, y, presses)
    follower("Maltok", 9, { "Shadow Bolt" })
    memory.instance = "bwl"
    members = { { guid = "g1", name = "Maldan" }, { guid = "0000000000000001", name = "Maltok" } }
    for tick = 1, 60 do
      if tick == 40 then did = {} end
      memory.now = tick / 4
      on_message("maldan", "rs fight 469 -7606 -1062 449 him -7606 -1062 449 -7604 -1089 449 g1 none")
      local him = foe(20, "g1", 900000, 12017)
      him.guid, him.x, him.y, him.z, him.distance = "him", -7606, -1062, 449, math.sqrt((x + 7606) ^ 2 + (y + 1062) ^ 2)
      decide(look(tick, 9, { map = 469, in_combat = true, x = x, y = y, z = 449, units = { him }, presses = presses }))
    end
    return done("move"), done("cast")
  end
  local function off(m) return m and math.sqrt((m[1] + 7606) ^ 2 + (m[2] + 1062) ^ 2) or 0 end
  local e = up(-7579, -1062, {})
  expect(e and e[1] < -7596 and e[2] < -1071 and off(e) > 25 and off(e) < 29, "from the east, where Firemaw turns, it goes round to our side", e and e[1])
  local m = up(-7606, -1096, {})
  expect(off(m) > 25 and off(m) < 28.5, "from 34 yards a warlock comes in to 27", off(m))
  local n, c = up(-7606, -1089, {})
  expect(not n and c, "and there it stays and shoots", n and n[1])
  m = up(-7580, -1069, { { stage = "failed", reason = 47, age = 0.2, spell = 1 } })
  expect(m and m[2] < -1083 and off(m) > 25 and off(m) < 28.5, "refused sight it goes round to our place", m and m[2])
end

-- The seventh tank keeps the whelps off the casters, 27 yards from him; and goes up when three before it are dead.
do
  local function at(dead)
    follower("Nordan", 1, { "Defensive Stance", "Devastate", "Taunt" })
    memory.instance = "bwl"
    members = { { guid = "0000000000000001", name = "Nordan" }, { guid = "healer", name = "Malmir" } }
    local men = {}
    for i, n in ipairs({ "Maldan", "Vendan", "Hoxdan", "Gardan", "Tibdan", "Sevdan" }) do
      members[#members + 1] = { guid = "t" .. i, name = n }
      men[i] = { guid = "t" .. i, name = n, class = 1, x = -7606, y = -1062, z = 449, distance = 20, health = 100, max_health = 100, is_player = true, hostile = false, dead = i > 6 - dead }
    end
    for tick = 1, 60 do
      if tick == 30 then did = {} end
      memory.now = tick / 4
      on_message("maldan", "rs fight 469 -7606 -1062 449 him -7606 -1062 449 -7604 -1089 449 t1 maldan=him")
      local him, whelp = foe(20, "t1", 900000, 12017), foe(9, "healer", 2400, 14022)
      him.guid, him.x, him.y, him.z = "him", -7608, -1066, 449
      whelp.guid, whelp.x, whelp.y, whelp.z = "whelp", -7604, -1093, 449
      local units = { him, whelp }
      for _, m in ipairs(men) do units[#units + 1] = m end
      decide(look(tick, 1, { map = 469, in_combat = true, x = -7604, y = -1084, z = 449, units = units }))
    end
    local hits = {}
    for _, d in ipairs(did) do for i = 1, 3 do if d[i] == "him" or d[i] == "whelp" then hits[d[i] ] = true end end end
    return hits
  end
  local h = at(0)
  expect(h.whelp and not h.him, "a spare tank guards the casters", tostring(h.whelp) .. " " .. tostring(h.him))
  expect(at(3).him, "and goes up to him when others have died")
end

-- Whoever has him is shielded, and from 25 seconds after a Mortal Strike Pain Suppression is on that tank.
do
  local function ward(blow, from, till)
    follower("Malmir", 5, { "Pain Suppression", "Power Word: Shield", "Flash Heal" })
    memory.instance = "bwl"
    members = { { guid = "g1", name = "Maldan" }, { guid = "0000000000000001", name = "Malmir" } }
    local spell = wb.spell
    wb.spell = function(id) return id == 24573 and { id = id, name = "Mortal Strike" } or spell(id) end
    local first
    for tick = 1, till do
      if tick == from then did = {} end
      auras.g1 = blow and tick >= blow and tick < blow + 20 and { { spell = 24573, stacks = 1 } } or nil
      memory.now = tick / 4
      on_message("maldan", "rs fight 469 -7606 -1062 449 him -7606 -1062 449 -7604 -1089 449 g1 none")
      local him = foe(20, "g1", 900000, 12017)
      him.guid, him.x, him.y, him.z = "him", -7608, -1066, 449
      decide(look(tick, 5, { map = 469, in_combat = true, x = -7604, y = -1087, z = 449, units = { him, { guid = "g1", name = "Maldan", class = 1, x = -7606, y = -1062, z = 449, distance = 25, health = 100, max_health = 100, is_player = true, hostile = false } } }))
      if not first and done("cast", "Pain Suppression") then first = tick end
    end
    return first, done("cast", "Power Word: Shield")
  end
  local first, shield = ward(60, 80, 220)
  expect(shield and shield[2] == "g1", "the tank who has him is shielded")
  expect(first and first >= 170 and first <= 190, "Pain Suppression 25 seconds after his Mortal Strike", first)
end

-- A tank with a Hatcher at it does not leave it for a loose whelp far ahead, though both are its.
do
  follower("Vendan", 1, { "Defensive Stance", "Devastate", "Taunt" })
  memory.instance = "bwl"
  members = { { guid = "g1", name = "Maldan" }, { guid = "0000000000000001", name = "Vendan" } }
  local went
  did = {}
  for tick = 1, 12 do
    memory.now = tick / 4
    on_message("maldan", "rs fight 469 -7653 -1000 440 hatcher -7653 -1000 440 -7653 -1000 440 g1 vendan=whelp,vendan=hatcher")
    local h, w = foe(4, "0000000000000001", 90000, 12468), foe(30, "g1", 2400, 14022)
    h.guid, h.x, h.y, h.z = "hatcher", -7650, -1000, 440
    w.guid, w.x, w.y, w.z = "whelp", -7672, -1021, 440
    decide(look(tick, 1, { map = 469, in_combat = true, x = -7653, y = -1003, z = 440, units = { h, w } }))
  end
  for _, d in ipairs(did) do if d[1] == "hatcher" or d[1] == "whelp" then went = d[1] end end
  expect(went == "hatcher", "a tank stays with the Hatcher", went)
end

-- Broodlord is dead and one is to be fetched: a rogue keeps the devices about our place off until the fight, and then fights.
-- And who is slowed by one does not creep about in a rain of fire, but strikes.
do
  follower("Hoxsyn", 4, { "Sinister Strike", "Disarm Trap", "Stealth" })
  memory.instance = "bwl"
  local spell = wb.spell
  wb.spell = function(id) return id == 1784 and { id = id, name = "Stealth", auras = {} } or id == 19717 and { id = id, name = "Rain of Fire", auras = {} } or id == 22247 and { id = id, name = "Suppression Aura", auras = {} } or spell(id) end
  auras["0000000000000001"] = { { spell = 1784, name = "Stealth", stacks = 1 } }
  local function at(from, to, far, fights)
    did = {}
    for tick = from, to do
      memory.now = tick / 4
      on_message("maldan", string.format("rs %s 469 -7566 -1033 449 foe1 -7590 -1060 449 -7601 -1070 449 m1 none", fights and "fight" or "pull"))
      memory.run = { n = 1, at = 0, down = { [12017] = true } }
      local u = foe(1, "m1", 88000, 12459)
      u.x, u.y, u.z, u.distance, u.auras = -7598, -1069, 449, 3, {}
      decide(look(tick, 4, { map = 469, in_combat = fights, x = -7600, y = -1068, z = 449, units = fights and { u } or {},
        objects = { { guid = "far", entry = 179784, ready = true, distance = 9, x = -7601 - far, y = -1070, z = 449 } } }))
    end
  end
  at(1, 20, 9)
  expect(done("cast", "Disarm Trap") and done("cast", "Disarm Trap")[2] == "far", "one to be fetched: the device by our place is switched off, with Broodlord dead too")
  at(21, 40, 60)
  expect(not done("cast", "Disarm Trap") and not done("approach"), "but none sixty yards from our place")
  auras["0000000000000001"] = { { spell = 19717, name = "Rain of Fire", harmful = true, stacks = 1 } }
  at(41, 50, 9, true)
  expect(memory.off_fire, "in a rain of fire he steps out")
  auras["0000000000000001"] = { { spell = 19717, name = "Rain of Fire", harmful = true, stacks = 1 }, { spell = 22247, name = "Suppression Aura", harmful = true, stacks = 1 } }
  at(51, 60, 9, true)
  expect(not memory.off_fire and (done("attack") or done("cast", "Sinister Strike")) and not done("cast", "Disarm Trap"), "slowed by a device he stays and strikes", tostring(memory.off_fire))
  auras["0000000000000001"], wb.spell, memory.run = nil, spell, nil
end

-- Firemaw: his tank stands exactly at the wall, and the fire potion is drunk in the fight, not while he is waited for.
do
  follower("Vensyn", 8, { "Frostbolt" })
  memory.instance = "bwl"
  local items, used = wb.items, nil
  local use = wb.use_item
  wb.items = function() return { { entry = 13457, guid = "fire", count = 4, slot = 24, bag = 255 } } end
  wb.use_item = function(g) used = used or g end
  local lord = "f130002ecf000083"
  local function others_down()
    local down = {}
    for _, s in ipairs(include("data").instances.bwl.stops) do down[s.boss] = s.boss ~= 11983 or nil end
    memory.run = { n = 1, at = 0, down = down }
  end
  local function at(from, to, phase)
    used = nil
    for tick = from, to do
      memory.now = tick / 4
      on_message("maldan", string.format("rs %s 469 -7571 -1025 449 %s -7571 -1025 449 -7574 -1052 449 m1 maldan=%s", phase, lord, lord))
      others_down()
      local u = foe(9, "m1", 999000, 11983)
      u.guid, u.x, u.y, u.z, u.distance, u.auras, u.health = lord, -7574, -1040, 449, 12, {}, 900000
      decide(look(tick, 8, { map = 469, in_combat = phase == "fight", x = -7574, y = -1052, z = 449, units = phase == "fight" and { u } or {} }))
    end
    return used
  end
  expect(not at(1, 30, "pull"), "Firemaw is waited for: the fire potion stays in the bag")
  expect(at(31, 90, "fight") == "fire", "in the fight it is drunk")
  wb.items, wb.use_item = items, use
  follower("Vendan", 1, {})
  memory.instance = "bwl"
  local b
  for _, s in ipairs(include("data").instances.bwl.stops) do if s.boss == 11983 then b = s end end
  for tick = 100, 140 do
    if tick == 125 then did = {} end
    memory.now = tick / 4
    on_message("maldan", string.format("rs fight 469 -7580 -1035 449 %s -7571 -1025 449.3 -7574 -1052 449 m1 vendan=%s", lord, lord))
    others_down()
    local u = foe(9, "0000000000000001", 999000, 11983)
    u.guid, u.x, u.y, u.z, u.distance, u.auras = lord, -7566, -1029, 449, 4.5, {}
    decide(look(tick, 1, { map = 469, in_combat = true, x = -7572, y = -1027, z = 449.3, units = { u } }))
  end
  local m = done("move")
  expect(m and m[1] == b.stand.x and m[2] == b.stand.y, "two yards beside the wall his tank goes to the place itself", m and m[1])
  -- There, as near as the floor goes, he strikes and walks no more.
  did = {}
  for tick = 141, 170 do
    if tick == 150 then did = {} end
    memory.now = tick / 4
    on_message("maldan", string.format("rs fight 469 -7580 -1035 449 %s -7571 -1025 449.3 -7574 -1052 449 m1 vendan=%s", lord, lord))
    others_down()
    local u = foe(9, "0000000000000001", 999000, 11983)
    u.guid, u.x, u.y, u.z, u.distance, u.auras = lord, -7572, -1029, 449, 3, {}
    decide(look(tick, 1, { map = 469, in_combat = true, x = -7571.7, y = -1026.1, z = 449.2, units = { u } }))
  end
  expect(not done("move"), "as near as the floor goes he stays and strikes", done("move") and done("move")[1])
end

-- A pack woken from behind a corner is waited for at our place, and nobody goes out to those of it who hang back.
for _, who in ipairs({ "Gardan", "Vensyn" }) do
  local class = who == "Gardan" and 1 or 8
  follower(who, class, class == 8 and { "Frostbolt" } or {})
  memory.instance = "bwl"
  local function at(from, to, phase, x, holds)
    did = {}
    for tick = from, to do
      memory.now = tick / 4
      on_message("maldan", string.format("rs %s 469 -7566 -1033 449 %s -7589 -1063 449 -7601 -1070 449 m1 %s=%s", phase, foe(1).guid, string.lower(who), foe(1).guid))
      local u = foe(1, "m1", 88000, 12459)
      u.x, u.y, u.z, u.auras = x, x == -7540 and -1043 or -1062, 449, {}
      u.distance = math.sqrt((u.x + 7600) ^ 2 + (u.y + 1068) ^ 2)
      u.health = 60000
      decide(look(tick, class, { map = 469, in_combat = true, x = -7600, y = -1068, z = 449, units = { u } }))
    end
    local east = false      -- toward the corner
    for _, d in ipairs(did) do east = east or d.what == "approach" or d.what == "attack" or d.what == "move" and d[1] > -7580 end
    return east
  end
  expect(not at(1, 12, "pull", -7540), who .. " waits at our place while the pack is fetched")
  expect(not at(13, 24, "fight", -7540) and not done("cast", "Frostbolt"), who .. " does not go to one who hangs back by the corner")
  at(25, 40, "fight", -7588)
  expect(done("approach") or done("attack") or done("move") or done("cast", "Frostbolt"), who .. " strikes him once he has come")
end

-- He is fought among the devices: a hidden rogue keeps one off by the raid and strikes nobody.
do
  follower("Hoxsyn", 4, { "Sinister Strike", "Disarm Trap", "Stealth" })
  memory.instance = "bwl"
  local spell = wb.spell
  wb.spell = function(id) return id == 1784 and { id = id, name = "Stealth" } or spell(id) end
  auras["0000000000000001"] = { { spell = 1784, name = "Stealth", stacks = 1 } }
  local function by(tick, x, y, ready)
    memory.now = tick / 4
    -- Our leader met him 31 yards short of the place, and gives out where he stands.
    on_message("maldan", "rs fight 469 -7583 -1044 449 lord -7583 -1044 449 -7583 -1044 449 m1 none")
    local u = foe(9, "m1", 900000, 12017)
    u.guid, u.x, u.y, u.z, u.distance = "lord", -7610, -1066, 449, 15
    decide(look(tick, 4, { map = 469, in_combat = true, x = x, y = y, z = 449, units = { u },
      objects = { { guid = "dev", entry = 179784, ready = ready, distance = 3, x = -7620, y = -1076, z = 449 },
                  { guid = "feet", entry = 179784, ready = true, distance = 9, x = -7610, y = -1061, z = 449 } } }))
  end
  did = {}
  for tick = 1, 24 do by(tick, -7614, -1097, true) end
  local m = done("move")
  expect(m and math.abs(m[1] + 7624) < 1 and math.abs(m[2] + 1087) < 1, "a rogue goes to his place by the raid", m and m[1])
  expect(not done("attack") and not done("cast", "Sinister Strike"), "and strikes nobody")
  did = {}
  for tick = 25, 34 do by(tick, -7624, -1087, true) end
  expect(done("cast", "Disarm Trap") and done("cast", "Disarm Trap")[2] == "dev", "and switches it off in the fight")
  did = {}
  for tick = 35, 44 do by(tick, -7624, -1087, false) end
  expect(not done("cast", "Disarm Trap") and not done("attack"), "off, he waits by it hidden")
  did = {}
  for tick = 45, 54 do by(tick, -7624, -1087, true) end
  expect(done("cast", "Disarm Trap"), "and when it comes back it is switched off again")
  auras["0000000000000001"], wb.spell = nil, spell
end

-- A device in the hall: the rogue goes to it and switches it off, though whelps are about.
do
  follower("Hoxsyn", 4, { "Sinister Strike", "Disarm Trap", "Stealth" })
  memory.instance = "bwl"
  local function by(tick, yards)
    memory.now = tick / 4
    on_message("maldan", "rs fight 469 -7653 -1000 440 whelp -7653 -1000 440 -7653 -1000 440 m1 none")
    local whelp = foe(9, "m1", 2400, 14022)
    whelp.guid, whelp.x, whelp.y, whelp.z = "whelp", -7650, -1000, 440
    decide(look(tick, 4, { map = 469, in_combat = true, x = -7653, y = -1000, z = 440, units = { whelp },
      objects = { { guid = "dev", entry = 179784, ready = true, distance = yards, x = -7653, y = -1000 + yards, z = 440 } } }))
  end
  local spell = wb.spell
  wb.spell = function(id) return id == 1784 and { id = id, name = "Stealth" } or spell(id) end
  auras["0000000000000001"] = { { spell = 1784, name = "Stealth", stacks = 1 } }
  local gone = 0
  local approach = wb.approach
  rawset(wb, "approach", function(guid) if guid == "dev" then gone = gone + 1 end return true end)
  for tick = 1, 8 do by(tick, 25) end
  expect(gone > 0, "a rogue goes to the device", gone)
  did, gone = {}, 0
  for tick = 9, 16 do by(tick, 15) end
  expect(done("cast", "Disarm Trap") and done("cast", "Disarm Trap")[2] == "dev", "and switches it off from fifteen yards")
  expect(gone == 0, "without walking up to it", gone)
  -- Not seen from there: beside it.
  local look_was = look
  look = function(t, c, more) more.presses = { { spell = 1, stage = "failed", reason = 47, age = 0.2 } } return look_was(t, c, more) end
  gone = 0
  for tick = 17, 20 do by(tick, 15) end
  look = look_was
  expect(gone > 0, "not seen from there, he walks up to it", gone)
  rawset(wb, "approach", approach)
  auras["0000000000000001"], wb.spell = nil, spell
  -- And is hidden before the hall begins.
  did = {}
  for tick = 17, 24 do
    memory.now = tick / 4
    on_message("maldan", "rs walk 469 -7578 -920 428.6 none -7578 -920 428.6 -7578 -920 428.6 m1 none")
    decide(look(tick, 4, { map = 469, x = -7580, y = -922, z = 428.6 }))
  end
  expect(done("cast", "Stealth"), "hidden before the hall begins")
  -- Hidden, but he does not go in alone while the raid still gathers.
  local spell, approach, gone = wb.spell, wb.approach, 0
  wb.spell = function(id) return id == 1784 and { id = id, name = "Stealth" } or spell(id) end
  auras["0000000000000001"] = { { spell = 1784, name = "Stealth", stacks = 1 } }
  rawset(wb, "approach", function(guid) if guid == "dev" then gone = gone + 1 end return true end)
  for _, phase in ipairs({ "door", "walk" }) do
    gone = 0
    for tick = 25, 32 do
      memory.now = tick / 4
      on_message("maldan", "rs " .. phase .. " 469 -7578 -920 428.6 none -7578 -920 428.6 -7578 -920 428.6 m1 none")
      decide(look(tick, 4, { map = 469, x = -7580, y = -922, z = 428.6, objects = { { guid = "dev", entry = 179784, ready = true, distance = 40, x = -7612, y = -940, z = 440 } } }))
    end
    expect((gone > 0) == (phase == "walk"), "to the first device when the raid sets out, not before", phase .. " " .. gone)
  end
  -- The one beside Broodlord is let be while he sleeps, and switched off once he fights
  -- (by those who keep none of the three by the raid).
  local lord
  for _, st in ipairs(include("data").instances.bwl.stops) do if st.boss == 12017 then lord = st end end
  local quiet = lord.quiet
  lord.quiet = nil
  for _, awake in ipairs({ false, true }) do
    gone = 0
    for tick = 33, 40 do
      memory.now = tick / 4
      on_message("maldan", "rs fight 469 -7590 -1052 449 whelp -7590 -1052 449 -7590 -1052 449 m1 none")
      local u = foe(9, "m1", awake and 900000 or 2400, awake and 12017 or 14022)
      u.guid, u.x, u.y, u.z = "whelp", -7584, -1048, 449
      decide(look(tick, 4, { map = 469, in_combat = true, x = -7592, y = -1050, z = 449, units = { u }, objects = { { guid = "dev", entry = 179784, ready = true, distance = 20, x = -7595, y = -1030, z = 449 } } }))
    end
    expect((gone > 0) == awake, "the device beside him only once he fights", tostring(awake) .. " " .. gone)
  end
  lord.quiet = quiet
  auras["0000000000000001"], wb.spell = nil, spell
  rawset(wb, "approach", approach)
end

-- A Hatcher among whelps: he dies first, and nobody stays in it.
do
  local function scene(name, class, spells, burning, x)
    follower(name, class, spells)
    memory.instance = "bwl"
    local spell = wb.spell
    wb.spell = function(id) local t = spell(id) t.range_min, t.range_friend = 0, 0 if id == 22275 then t.name = "Flamestrike" elseif id == 77777 then t.name = "Dark Mending" end return t end
    if burning then auras["0000000000000001"] = { { spell = 22275, name = "Flamestrike", harmful = true, stacks = 1 } } end
    did = {}
    for tick = 1, 40 do
      memory.now = tick / 4
      on_message("maldan", "rs fight 469 -7653 -1000 440 hatcher -7653 -1000 440 -7653 -1000 440 m1 none")
      local h, w = foe(9, "m1", 60000, 12468), foe(8, "0000000000000001", 4500, 14022)
      h.guid, h.x, h.y, h.z, h.distance, h.casting_spell = "hatcher", -7650, -1000, 440, 4, 77777
      w.guid, w.x, w.y, w.z = "whelp", -7651, -1001, 440
      decide(look(tick, class, { map = 469, in_combat = true, x = x or -7653, y = -1000, z = 440, units = { h, w } }))
    end
    auras["0000000000000001"], wb.spell = nil, spell
  end
  scene("Hoxsyn", 4, { "Sinister Strike", "Kick" })
  expect(done("cast", "Kick") and done("cast", "Kick")[2] == "hatcher", "a cast that must not end is broken")
  -- In turns: with others in reach not everybody at once.
  local A, now = include("raid/allies"), {}
  local list = A.list
  for _, before in ipairs({ 0, 1, 2 }) do
    follower("Hoxsyn", 4, { "Sinister Strike", "Kick" })
    memory.instance = "bwl"
    local spell = wb.spell
    wb.spell = function(id) local t = spell(id) t.range_min, t.range_friend = 0, 0 if id == 22275 then t.name = "Flamestrike" elseif id == 77777 then t.name = "Dark Mending" end return t end
    include("raid/allies").list = function()
      local l = {}
      for i = 1, 2 do l[i] = { guid = (i <= before and "0000000000000000" or "z") .. i, name = "x" .. i, class = 4, x = -7650, y = -1000, z = 440, distance = 3, health = 100, max_health = 100 } end
      return l
    end
    local first
    for tick = 1, 40 do
      memory.now, did = tick / 4, {}
      on_message("maldan", "rs fight 469 -7653 -1000 440 hatcher -7653 -1000 440 -7653 -1000 440 m1 none")
      local h = foe(9, "m1", 60000, 12468)
      h.guid, h.x, h.y, h.z, h.distance, h.casting_spell = "hatcher", -7650, -1000, 440, 4, tick > 20 and 77777 or 0
      decide(look(tick, 4, { map = 469, in_combat = true, x = -7653, y = -1000, z = 440, units = { h } }))
      if done("cast", "Kick") and not first then first = tick end
    end
    now[#now + 1] = first or -1
    wb.spell = spell
  end
  include("raid/allies").list = list
  expect(now[1] > 0 and now[2] > 0 and now[3] > 0 and now[1] ~= now[2] and now[2] ~= now[3], "one after another", table.concat(now, " "))
  scene("Ventok", 8, { "Frostbolt" }, true, -7630)
  expect(done("move"), "out of the fire, though a whelp is at us and no boss is here")
  start("Maldan", 1, {})
  local D = include("data")
  members = {}
  for i = 2, 40 do members[i - 1] = { guid = "g" .. i, name = D.members[i] } end
  for tick = 1, 40 do
    memory.now = tick / 4
    if tick == 20 then memory.instance, memory.begun = "bwl", true end
    for i = 2, 40 do on_message(D.members[i], string.format("rh 469 -7653 -1000 440 100 100 0 0 g%d 90", i)) end
    local h, w = foe(9, "0000000000000001", 60000, 12468), foe(8, "0000000000000001", 4500, 14022)
    h.guid, h.x, h.y, h.z = "hatcher", -7650, -1000, 440
    w.guid, w.x, w.y, w.z = "whelp", -7651, -1001, 440
    decide(look(tick, 1, { map = 469, in_combat = true, x = -7653, y = -1000, z = 440, units = { w, h } }))
  end
  expect(memory.target == "hatcher", "the Hatcher dies before the whelps", memory.target)
end

-- Vaelastrasz: spoken to he stands there a minute more, no enemy yet, and his
-- menu is gone. That is his answer: the tank goes beyond him, the rest behind.
do
  local h = include("data").instances.bwl
  local v
  for _, s in ipairs(h.stops) do if s.boss == 13020 then v = s end end
  expect(v and not v.still, "his tank gets his five seconds and the raid its place behind him")
  -- He faces his tank from the side he comes from; the raid is off his flank.
  local tx, ty = v.stand.x + 7484, v.stand.y + 1016
  local wx, wy = v.wait.x - v.stand.x - 4, v.wait.y - v.stand.y
  local turn = math.acos((tx * wx + ty * wy) / math.sqrt((tx ^ 2 + ty ^ 2) * (wx ^ 2 + wy ^ 2)))
  expect(turn > 1.2, "the raid stands well out of his breath", turn)
  expect(math.sqrt(wx ^ 2 + wy ^ 2) > 20 and math.sqrt(wx ^ 2 + wy ^ 2) < 33, "off his cleave, in reach of heals", math.sqrt(wx ^ 2 + wy ^ 2))
  expect((v.wait.x + 7484) ^ 2 + (v.wait.y + 1016) ^ 2 > 32 ^ 2, "and too far from his place to wake him")
  expect((v.from.x + 7484) ^ 2 + (v.from.y + 1016) ^ 2 > 35 ^ 2, "as his tank is until all are ready")

  start("Maldan", 1, {})
  local D = include("data")
  include("raid/buffs").lacking = function() return 0 end
  members = {}
  for i = 2, 40 do members[i - 1] = { guid = "g" .. i, name = D.members[i] } end
  local chose, open = 0, false
  wb.quest_hello = function() open = chose < 2 return true end
  wb.dialog = function() return open and { npc = "vael", options = { { index = 1, text = "Yes" } } } or nil end      -- then silence
  wb.gossip_select = function() chose = chose + 1 open = chose < 2 return true end
  local x, stops = v.x, nil
  for i, s in ipairs(D.instances.bwl.stops) do if s.boss == 13020 then stops = i end end
  for tick = 1, 240 do
    memory.now = tick / 4
    if tick == 20 then memory.begun, memory.stop, memory.run = true, stops, { n = 1, at = 0, down = {} } end
    for i = 2, 40 do on_message(D.members[i], string.format("rh 469 %.0f %.0f %.0f 100 100 0 0 g%d 90", v.x, v.y, v.z, i)) end
    local him = foe(9, nil, 999300, 13020)
    him.guid, him.hostile, him.max_health, him.distance = "vael", false, 3331000, 3
    did = {}
    decide(look(tick, 1, { map = 469, x = x, y = v.y, z = v.z, units = { him } }))
  end
  expect(chose == 2 and memory.call and memory.call.chosen, "spoken to, and his silence taken for the answer", chose)
  expect(memory.stop == stops and memory.phase == "pull", "nobody goes on without him", tostring(memory.stop) .. " " .. tostring(memory.phase))
  expect(memory.anchor and memory.anchor.x == v.stand.x and memory.behind.x == v.wait.x, "the tank has his place, the raid its own")
  -- What was pulled before him, alive yet and far off, calls nothing off while he speaks: every look a pull.
  do
    local pulls = 0
    memory.pulling, memory.pull_from = "seether", { guid = "seether", x = v.x - 200, y = v.y, reach = 45 }
    for tick = 241, 248 do
      memory.now = tick / 4
      for i = 2, 40 do on_message(D.members[i], string.format("rh 469 %.0f %.0f %.0f 100 100 0 0 g%d 90", v.x, v.y, v.z, i)) end
      local him, old = foe(9, nil, 999300, 13020), foe(4, nil, 90000, 12464)
      him.guid, him.hostile, him.max_health, him.distance = "vael", false, 3331000, 3
      old.guid, old.x, old.y, old.z, old.distance = "seether", v.x - 60, v.y, v.z, 60
      decide(look(tick, 1, { map = 469, x = x, y = v.y, z = v.z, units = { him, old } }))
      if memory.phase == "pull" and memory.behind and memory.behind.x == v.wait.x then pulls = pulls + 1 end
    end
    expect(pulls == 8, "one pulled before and alive does not call it off while he speaks", pulls)
  end
  -- After a wipe he lies in wait as an enemy: an ordinary pull, to the same places.
  memory.call, memory.anchor, memory.behind, memory.phase = nil, nil, nil, "ready"
  for tick = 241, 300 do
    memory.now = tick / 4
    for i = 2, 40 do on_message(D.members[i], string.format("rh 469 %.0f %.0f %.0f 100 100 0 0 g%d 90", v.x - 10, v.y, v.z, i)) end
    local him = foe(9, nil, 999300, 13020)
    him.guid, him.hostile, him.max_health, him.distance, him.x, him.y, him.z = "vael", true, 3331000, 24, -7484, v.y, v.z
    decide(look(tick, 1, { map = 469, x = v.x - 10, y = v.y, z = v.z, units = { him } }))
    if memory.phase == "pull" then break end
  end
  expect(memory.phase == "pull" and memory.anchor and memory.anchor.x == v.stand.x and memory.behind.x == v.wait.x, "after a wipe he is pulled to the same places", tostring(memory.phase))
  -- Nobody fetches him before the others are in their places.
  local went = 0
  local approach = wb.approach
  rawset(wb, "approach", function() went = went + 1 return true end)
  local function lie(tick, px, py)
    memory.now = tick / 4
    for i = 2, 40 do on_message(D.members[i], string.format("rh 469 %.0f %.0f %.0f 100 100 0 0 g%d 90", px, py, v.z, i)) end
    local him = foe(9, nil, 999300, 13020)
    him.guid, him.hostile, him.max_health, him.distance, him.x, him.y, him.z = "vael", true, 3331000, 44, -7484, -1016, v.z
    decide(look(tick, 1, { map = 469, x = v.from.x, y = v.from.y, z = v.z, units = { him } }))
  end
  for tick = 301, 330 do lie(tick, v.from.x, v.from.y) end
  expect(went == 0 and memory.phase == "pull", "nobody fetches him while the others are not in place", went)
  for tick = 331, 336 do lie(tick, v.wait.x, v.wait.y) end
  expect(went > 0, "all in place: he is fetched", went)
  rawset(wb, "approach", approach)
  -- Met half way: struck at once, and held there.
  local T, C, blows = include("tank"), include("combat"), 0
  local raid_was, fight_was = T.raid, C.fight
  T.raid = function() blows = blows + 1 return true end
  for tick = 337, 340 do
    memory.now = tick / 4
    local him = foe(9, "0000000000000001", 999300, 13020)
    him.guid, him.max_health, him.distance, him.x, him.y, him.z = "vael", 3331000, 4, -7500, -1015, v.z
    did = {}
    decide(look(tick, 1, { map = 469, in_combat = true, x = -7504, y = -1015, z = v.z, units = { him } }))
  end
  expect(blows > 0 and memory.phase == "fight" and memory.anchor and memory.anchor.x == -7504, "his tank strikes at once and holds him where they met", tostring(memory.phase) .. " " .. blows)
  T.raid, C.fight = raid_was, fight_was

  -- Another tank keeps off until the first has had him there for eight seconds.
  follower("Vendan", 1, {})
  T, C = include("tank"), include("combat")
  raid_was, fight_was, blows = T.raid, C.fight, 0
  T.raid = function() blows = blows + 1 return true end
  C.fight = function() blows = blows + 1 end
  local function scene(tick, phase, bx, by, px, py)
    px, py = px or v.wait.x, py or v.wait.y
    memory.now = tick / 4
    on_message("maldan", string.format("rs %s 469 %.1f %.1f %.1f vael %.1f %.1f %.1f %.1f %.1f %.1f m1 maldan=vael", phase, v.stand.x, v.stand.y, v.z, v.stand.x, v.stand.y, v.z, v.wait.x, v.wait.y, v.z))
    local him = foe(9, "m1", 999300, 13020)
    him.guid, him.max_health, him.x, him.y, him.z = "vael", 3331000, bx, by, v.z
    him.distance = math.sqrt((bx - px) ^ 2 + (by - py) ^ 2)
    decide(look(tick, 1, { map = 469, in_combat = true, x = px, y = py, z = v.z, units = { him } }))
  end
  for tick = 1, 20 do scene(tick, "pull", -7484, -1014) end
  for tick = 21, 40 do scene(tick, "fight", -7470, -1014) end
  for tick = 41, 65 do scene(tick, "fight", v.stand.x + 4, v.stand.y) end
  expect(blows == 0, "another tank keeps its hands off while he is fetched", blows)
  did = {}
  for tick = 66, 100 do scene(tick, "fight", v.stand.x + 4, v.stand.y) end
  local over = done("move")
  expect(over and (over[1] == v.flank.x and over[2] == v.flank.y or over[1] == v.flank2.x and over[2] == v.flank2.y), "then goes to the flank away from the raid", over and over[1])
  for tick = 101, 110 do scene(tick, "fight", v.stand.x + 4, v.stand.y, over and over[1], over and over[2]) end
  expect(blows > 0, "and joins once he is held", blows)
  -- And stays: sent round his back from there, and called to the post again, the next tanks walked the whole fight.
  do
    local away
    local al = include("raid/allies")      -- his tank is seen, so it is known which way he looks
    local list, find = al.list, al.find
    local first = { guid = "m1", name = "Maldan", x = -7495, y = v.stand.y, z = v.z }
    al.list = function() return { first } end
    al.find = function(_, guid) return guid == "m1" and first or nil end
    for tick = 1001, 1120 do
      did = {}
      memory.now = tick / 4
      scene(tick, "fight", -7484, -1016, over and over[1], over and over[2])
      local m = done("move")
      if m and (m[1] - over[1]) ^ 2 + (m[2] - over[2]) ^ 2 > 6 ^ 2 then away = away or string.format("%.0f %.0f", m[1], m[2]) end
    end
    al.list, al.find = list, find
    expect(not away, "the next tank stays at its post on his flank", away)
  end
  local function gap(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end
  -- He turned to this one when the first fell: it goes to the first one's place, so that he looks away from us again.
  local function turned(tick, who, x, y, burning)
    local class = burning or 1
    if burning == 5 then burning = nil end
    memory.now = tick / 4
    on_message("maldan", string.format("rs fight 469 %.1f %.1f %.1f vael %.1f %.1f %.1f %.1f %.1f %.1f m1 vendan=vael", v.stand.x, v.stand.y, v.z, v.stand.x, v.stand.y, v.z, v.wait.x, v.wait.y, v.z))
    auras["0000000000000001"] = burning and { { spell = 18173, harmful = true, remaining = 18, stacks = 1 } } or nil
    local him = foe(9, who, 999300, 13020)
    him.guid, him.max_health, him.x, him.y, him.z, him.reach = "vael", 3331000, -7490, -1015, v.z, 13
    him.distance = math.sqrt((-7490 - x) ^ 2 + (-1015 - y) ^ 2)
    decide(look(tick, class, { map = 469, in_combat = true, x = x, y = y, z = v.z, units = { him } }))
  end
  did = {}
  for tick = 111, 116 do turned(tick, "0000000000000001", -7480, -1015) end
  local m = done("move")
  expect(m and math.abs(m[1] - v.stand.x) < 2 and math.abs(m[2] - v.stand.y) < 2, "the next tank goes to the first one's place", m and m[1])
  -- Chosen on the far flank it goes to the first one's place too, or his tail points at the raid.
  did = {}
  for tick = 117, 122 do turned(tick, "0000000000000001", over and over[1] or 0, over and over[2] or 0) end
  m = done("move")
  expect(m and math.abs(m[1] - v.stand.x) < 2 and math.abs(m[2] - v.stand.y) < 2, "chosen on the flank, to the first one's place", m and m[1])
  expect((v.flank.y - v.stand.y) * (v.wait.y - v.stand.y) < 0, "which is the other side from the raid")
  expect(gap(v.flank, v.flank2) > 12, "two posts, a Cleave apart", gap(v.flank, v.flank2))
  T.raid, C.fight = raid_was, fight_was
  -- The client still names him from the try before: attacked anew all the same.
  did = {}
  for tick = 129, 140 do
    local look_was = look
    look = function(a, b, c) c.attacking, c.attack_target = false, "vael" return look_was(a, b, c) end
    turned(tick, "0000000000000001", over and over[1] or 0, over and over[2] or 0)
    look = look_was
  end
  expect(done("attack"), "attacks again though the client names him as attacked")
  follower("Maltok", 8, { "Frostbolt" })
  did = {}
  for tick = 1, 16 do turned(tick, "m1", v.wait.x, v.wait.y, 8) end
  m = done("move")
  expect(m and m[1] == v.burn.x and m[2] == v.burn.y, "whoever burns goes to the burning place at once", m and m[1])
  -- No healing while his tank wins him, unless that one is half dead.
  follower("Malmir", 5, { "Greater Heal", "Flash Heal" })
  local all_was, hp = include("raid/allies").list, 3000
  include("raid/allies").list = function() return { { guid = "m1", name = "Maldan", x = v.stand.x, y = v.stand.y, z = v.z, health = hp, max_health = 4000, distance = 30, class = 1 } } end
  did = {}
  for tick = 1, 20 do turned(tick, "m1", v.wait.x, v.wait.y, 5) end
  expect(not done("cast"), "no healing in the first seconds")
  hp = 1500
  for tick = 21, 24 do turned(tick, "m1", v.wait.x, v.wait.y, 5) end
  expect(done("cast"), "but his tank is not left to die")
  include("raid/allies").list = all_was
  -- The aura does not reach us, but our greatest health wanes.
  follower("Maltok", 8, { "Frostbolt" })
  did = {}
  local look_was = look
  for tick = 1, 12 do
    look = function(a, b, c) c.max_health, c.health = tick < 6 and 4000 or 3000, 2900 return look_was(a, b, c) end
    turned(tick, "m1", v.wait.x, v.wait.y)
    if tick == 5 then expect(not done("move"), "whole: it stays") end
  end
  look = look_was
  m = done("move")
  expect(m and m[1] == v.burn.x and m[2] == v.burn.y, "burning is told by the greatest health as well", m and m[1])
  -- Somebody burns there already: the second place.
  follower("Maltok", 8, { "Frostbolt" })
  did = {}
  local list_was = include("raid/allies").list
  include("raid/allies").list = function() return { { guid = "m7", name = "Paxsyn", x = v.burn.x, y = v.burn.y, z = v.z, health = 100, max_health = 4000, distance = 30 } } end
  for tick = 1, 6 do turned(tick, "m1", v.wait.x, v.wait.y, 8) end
  include("raid/allies").list = list_was
  m = done("move")
  expect(m and m[1] == v.burn2.x and m[2] == v.burn2.y, "the second place when somebody burns at the first", m and m[1])
  expect(gap(v.burn, v.burn2) > 24 and gap(v.burn2, v.flank) > 24, "the second is off the others as well")
  follower("Maltok", 8, { "Frostbolt" })
  C = include("combat")
  local cast = 0
  C.fight = function() cast = cast + 1 end
  did = {}
  for tick = 17, 60 do turned(tick, "m1", v.burn.x, v.burn.y, 8) end
  expect(cast > 0, "and fights on from there", cast)
  auras["0000000000000001"] = nil
  C.fight = fight_was
  expect(gap(v.burn, v.wait) > 24 and gap(v.burn, v.stand) < 36, "off the raid, in reach of the tank", gap(v.burn, v.wait))
end

-- Raised and set down at the entrance while the leader still lies by the boss: we stay.
do
  follower("Maltok", 8, {})
  local function word(tick, phase, down)
    memory.now = tick / 4
    on_message("maldan", string.format("rs %s 469 -7475 -1019 408 none -7475 -1019 408 -7475 -1019 408 m1 none none %d", phase, down))
    decide(look(tick, 8, { map = 469, x = -7664, y = -1100, z = 400, units = {} }))
  end
  for tick = 1, 40 do word(tick, "ready", 0) end
  expect(done("move"), "to a living leader we go")
  did = {}
  for _, phase in ipairs({ "ready", "lost", "fight" }) do for tick = 41, 80 do word(tick, phase, 1) end end
  expect(not done("move"), "never to a dead one far off")
end

-- Nobody gathers at the way out: three walked through it into the Spire.
for _, place in pairs(include("data").instances) do
  if place.out then expect((place.arrive.x - place.out.x) ^ 2 + (place.arrive.y - place.out.y) ^ 2 > 25 ^ 2, "we gather well off the way out of " .. place.name) end
end

-- Razorgore's egg room. A hand takes the orb when told, walks him from egg to
-- egg and breaks all thirty; the server ends it as the last one goes.
do
  local told, him = {}, nil
  local h = include("data")
  local eggs = h.instances.bwl.stops[1].orb.eggs
  local tell, puppet = wb.tell, rawget(wb, "puppet")
  follower("Maltok", 8, {})
  rawset(wb, "tell", function(to, text) told[#told + 1] = text end)
  local whole, used, cast_at, casts, early = {}, 0, nil, 0, 0
  for i in ipairs(eggs) do whole[i] = true end
  rawset(wb, "use_object", function() used = used + 1 him = { x = -7571, y = -1090, z = 413.6 } return true end)
  rawset(wb, "puppet", function() if him then return "f1", him.x, him.y, him.z, him.to ~= nil end end)
  rawset(wb, "puppet_move", function(x, y, z) him.to = { x, y, z } return true end)
  rawset(wb, "puppet_stop", function() him.to = nil return true end)
  rawset(wb, "pet_cast", function(id)
    if id == 19873 then casts = casts + 1 if cast_at and memory.now_tick - cast_at < 28 then early = early + 1 end cast_at = memory.now_tick end
    return true
  end)
  local function left() local n = 0 for _ in pairs(whole) do n = n + 1 end return n end
  local broken, failed = {}, {}
  local ended
  for tick = 1, 3000 do
    memory.now = tick / 4
    if tick % 8 == 1 then
      local d = {}
      for i in ipairs(eggs) do d[i] = broken[i] and "1" or "0" end
      on_message("maldan", "ro on maltok " .. table.concat(d))
    end
    local things = { { guid = "o1", entry = 177808, type = 10, x = -7615, y = -1027, z = 413.9, distance = 2 } }
    for i in pairs(whole) do
      local d = math.sqrt((eggs[i][1] + 7613) ^ 2 + (eggs[i][2] + 1026) ^ 2)
      if d < 80 then things[#things + 1] = { guid = "e" .. i, entry = 177807, type = 0, ready = true, x = eggs[i][1], y = eggs[i][2], z = eggs[i][3], distance = d } end
    end
    table.sort(things, function(a, b) return a.distance < b.distance end)
    while #things > 16 do table.remove(things) end
    decide(look(tick, 8, { map = 469, x = -7613, y = -1026, z = 413.9, objects = things }))
    if him and him.to then                                 -- two yards a tick
      local dx, dy = him.to[1] - him.x, him.to[2] - him.y
      local d = math.sqrt(dx * dx + dy * dy)
      if d <= 2 then him.x, him.y, him.z, him.to = him.to[1], him.to[2], him.to[3], nil
      else him.x, him.y, him.z = him.x + dx / d * 2, him.y + dy / d * 2, him.to[3] end
    end
    if him and cast_at and tick - cast_at == 12 then       -- the nearest egg within ten yards goes
      local near_one, how
      for i in pairs(whole) do
        local d = math.sqrt((eggs[i][1] - him.x) ^ 2 + (eggs[i][2] - him.y) ^ 2)
        if d < 10 and (not how or d < how) then near_one, how = i, d end
      end
      -- Two of his casts come to nothing: one at an egg nobody sees from the orb, one at a near one.
      if (near_one == 3 or near_one == 30) and not failed[near_one] then failed[near_one] = true near_one = nil end
      if near_one then whole[near_one] = nil end
      if left() == 0 then him = nil end
    end
    if left() == 0 and not him then ended = ended or tick if tick > ended + 8 then break end end
  end
  local tolds = {}
  for _, t in ipairs(told) do local n = string.match(t, "^rg egg (%d+)") if n then tolds[n] = true end end
  local n = 0 for _ in pairs(tolds) do n = n + 1 end
  expect(used == 1, "the orb is taken once", used)
  expect(left() == 0, "every egg is broken", left() .. " left")
  expect(ended and ended / 4 < 420, "in seven minutes at most, two casts lost", ended and ended / 4)
  expect(early == 0, "no press before he can again", early)
  expect(n == 30, "and the leader is told of each", n)
  local last for _, t in ipairs(told) do if string.sub(t, 1, 2) == "rg" then last = t end end
  expect(string.sub(last or "", 1, 7) == "rg lost", "and that it is over", last)

  -- Not our turn: nothing of it. And he is nobody's enemy while an egg is whole.
  him, used = nil, 0
  follower("Vensyn", 8, {})
  local function raze(tick, word)
    memory.now = tick / 4
    on_message("maldan", word)
    on_message("maldan", "rs ready 469 -7613 -1026 413 none -7613 -1026 413 -7613 -1026 413 lead none none")
    did = {}
    decide(look(tick, 8, { map = 469, x = -7613, y = -1026, z = 413.9,
      units = { { guid = "raz", entry = 12435, name = "Razorgore the Untamed", hostile = true, health = 100, max_health = 100, level = 63,
                  x = -7600, y = -1040, z = 408, distance = 20, target = "me", unit_flags = 0, auras = {} } } }))
    local hit = false
    for _, d in ipairs(did) do if d.what == "cast" or d.what == "attack" then hit = true end end
    return hit
  end
  for tick = 13, 40 do expect(not raze(tick, "ro on maltok " .. string.rep("0", 30)), "he is let be while eggs are whole") end
  expect(used == 0, "nobody but the hand takes the orb", used)

  -- The tank named for him has him while no hand does; with one, he is let be.
  him, used = nil, 0
  follower("Vendan", 1, { "Taunt" })
  local tanked = 0
  local T, C = include("tank"), include("combat")
  local raid_was, fight_was = T.raid, C.fight
  T.raid = function(_, u) if u.entry == 12435 then tanked = tanked + 1 end return true end
  C.fight = function(_, u) if u and u.entry == 12435 then tanked = tanked + 1 end end
  raze(13, "ro on maltok " .. string.rep("0", 30) .. " vendan 0")
  for tick = 14, 40 do raze(tick, "ro on maltok " .. string.rep("0", 30) .. " vendan 0") end
  expect(tanked > 0, "the tank named for him has him between two turns", tanked)
  tanked = 0
  for tick = 41, 60 do raze(tick, "ro on maltok " .. string.rep("0", 30) .. " vendan 1") end
  expect(tanked == 0, "and lets go while a hand has him", tanked)
  for tick = 61, 80 do raze(tick, "ro on maltok " .. string.rep("0", 30) .. " hoxdan 0") end
  expect(tanked == 0, "nobody else touches him", tanked)
  -- The eggs gone, he is fought though the client shows him as nobody's enemy.
  local fought = 0
  C.fight = function(_, u) if u and u.entry == 12435 then fought = fought + 1 end end
  T.raid = function(_, u) if u.entry == 12435 then fought = fought + 1 end return true end
  for tick = 81, 90 do
    memory.now = tick / 4
    on_message("maldan", "ro over")
    on_message("maldan", "rs fight 469 -7613 -1026 413 raz -7613 -1026 413 -7613 -1026 413 lead raz=vendan none")
    decide(look(tick, 1, { map = 469, x = -7613, y = -1026, z = 413.9,
      units = { { guid = "raz", entry = 12435, name = "Razorgore the Untamed", hostile = false, health = 90, max_health = 100, level = 63,
                  x = -7610, y = -1028, z = 413, distance = 4, unit_flags = 0, auras = {} } } }))
  end
  expect(fought > 0, "the eggs gone, he is fought whatever he looks like", fought)
  T.raid, C.fight = raid_was, fight_was

  -- The leader: two take turns, a dead one is passed over, the last egg opens the fight.
  local O = include("raid/orb")
  local room = { hands = { "maltok", "vensyn", "garsyn" }, keepers = { "vendan", "hoxdan" }, eggs = { { 0, 0, 0 }, { 9, 0, 0 } } }
  local up, words = { vendan = true, hoxdan = true, maltok = true, vensyn = true, garsyn = true }, {}
  memory = {}
  local function run(from, to) for tick = from, to do O.lead({ tick = tick }, room, function(n) return up[n] end, function(t) words[#words + 1] = t end, function() end) end end
  local function rg(peer, text, tick) local w = {} for x in string.gmatch(text, "%S+") do w[#w + 1] = x end O.heard_by_leader(peer, w, room, tick, function() end) end
  O.begin({ tick = 1 }, function() end)
  O.lead({ tick = 1 }, room, function(n) return up[n] end, function(t) words[#words + 1] = t end, function() end, true)
  expect(not memory.orb.hand and memory.orb.keeper == "vendan", "with guards at the orb nobody goes to it, and a tank has him")
  run(2, 4)
  expect(memory.orb.hand == "maltok", "the first hand first", memory.orb.hand)
  rg("maltok", "rg took", 5) rg("maltok", "rg egg 1", 40) rg("maltok", "rg lost", 365)
  run(366, 368)
  expect(memory.orb.hand == "vensyn" and words[#words] == "ro on vensyn 10 vendan 0", "then the second, who hears what is broken", words[#words])
  rg("vensyn", "rg took", 370) up.vensyn = false
  run(371, 373)
  expect(memory.orb.hand == "garsyn", "a dead one's turn goes on; the first is still tired", memory.orb.hand)
  rg("garsyn", "rg took", 375) rg("garsyn", "rg egg 2", 400) rg("garsyn", "rg lost 361", 736)
  expect(not memory.orb.over, "all told broken but he ran his ninety seconds: one is whole")
  run(737, 739)
  rg(memory.orb.hand, "rg took", 740) rg(memory.orb.hand, "rg lost 60", 800)
  expect(memory.orb.over and not O.on(), "no egg left: he is fought")
  -- Dead already: no eggs, nobody there, and the orb refuses three hands.
  room.at = { x = 0, y = 0, z = 0 }
  local egg, him = { guid = "e", entry = 177807, x = 0, y = 0, z = 0, ready = true }, { guid = "raz", entry = 12435, dead = false }
  local function vain(misses, broken, units, objects, x)
    memory.orb = { misses = misses, broken = broken }
    return O.vain({ x = x or 0, y = 0, units = units, objects = objects }, room, 12435)
  end
  expect(vain(3, {}, {}, {}), "three hands refused, no egg and nobody there: he is dead already")
  expect(not vain(2, {}, {}, {}), "not after two")
  expect(not vain(3, {}, { him }, {}), "not while he is there")
  expect(not vain(3, {}, {}, { egg }), "not while an egg is there")
  expect(not vain(3, {}, {}, {}, 50), "not from afar")
  rawset(wb, "tell", tell) rawset(wb, "puppet", puppet)
  for _, k in ipairs({ "puppet_move", "puppet_stop", "pet_cast", "use_object" }) do rawset(wb, k, nil) end
end

-- Loot: need only on what our class can use and what beats what we wear, judged
-- by the stats for our job; the numbers are those of 23 Dec 2026.
do
  local combat = include("combat")
  local ALL = 4294967295
  local ITEM = {
    [16915] = { class = 4, subclass = 1, inventory_type = 7, quality = 4, item_level = 76, required_level = 60, classes = 128, stats = { [5] = 27, [6] = 5, [7] = 16 }, worn_spells = { 14798, 18384 } },
    [24083] = { class = 4, subclass = 1, inventory_type = 7, quality = 3, item_level = 85, required_level = 60, classes = ALL, stats = { [5] = 25, [6] = 12, [7] = 16 }, worn_spells = { 17371 } },
    [17107] = { class = 4, subclass = 1, inventory_type = 16, quality = 4, item_level = 73, required_level = 60, classes = ALL, armor = 124, stats = { [7] = 22, [4] = 9 }, resist = { 0, 5, 0, 0, 5, 5 } },
    [12905] = { class = 4, subclass = 1, inventory_type = 16, quality = 3, item_level = 61, required_level = 56, classes = ALL, armor = 43, stats = {}, resist = { 0, 20, 0, 0, 0, 0 } },
    [21470] = { class = 4, subclass = 1, inventory_type = 16, quality = 3, item_level = 74, required_level = 60, classes = 32767, armor = 52, stats = { [5] = 11, [6] = 10, [7] = 10 }, worn_spells = { 9408 } },
    [18646] = { class = 4, subclass = 0, inventory_type = 12, quality = 4, item_level = 71, required_level = 60, classes = 16, stats = {}, worn_spells = { 23101 } },
    [19138] = { class = 4, subclass = 0, inventory_type = 11, quality = 4, item_level = 78, required_level = 60, classes = ALL, stats = { [5] = 23, [6] = 10, [7] = 13 } },
    [17063] = { class = 4, subclass = 0, inventory_type = 11, quality = 4, item_level = 78, required_level = 60, classes = ALL, stats = { [3] = 12, [7] = 10 } },
    [2246] = { class = 4, subclass = 0, inventory_type = 11, quality = 4, item_level = 58, required_level = 53, classes = ALL, stats = { [7] = 17, [4] = 10, [3] = 7 } },
    [16733] = { class = 4, subclass = 0, inventory_type = 11, quality = 2, item_level = 50, required_level = 45, classes = ALL, stats = {} },
  }
  local SPELL = { [14798] = { auras = { 13, 135, 0 }, points = { 30, 30, 0 } }, [18384] = { auras = { 189, 0, 0 }, points = { 14, 0, 0 } },
                  [17371] = { auras = { 135, 13, 0 }, points = { 44, 15, 0 } }, [9408] = { auras = { 135, 13, 0 }, points = { 22, 8, 0 } } }
  local item, spell, roll, equip = wb.item, wb.spell, wb.roll, wb.equip
  local votes, worn_at = {}, nil
  rawset(wb, "item", function(e) return ITEM[e] end)
  rawset(wb, "spell", function(id) return SPELL[id] end)
  rawset(wb, "roll", function(_, _, v) votes[#votes + 1] = v end)
  rawset(wb, "equip", function(_, slot) worn_at = slot or "any" end)
  local function vote(class, job, entry, worn)
    memory, votes = { job = job }, {}
    local items = {}
    for slot, e in pairs(worn or {}) do
      items[#items + 1] = { guid = "w" .. slot, entry = e, worn = true, slot = slot, bag = 255, quality = ITEM[e].quality, inventory_type = ITEM[e].inventory_type }
    end
    combat.offered("x", 0, entry, 7)
    combat.rolls({ tick = 1, class = class, level = 60, items = items })
    return votes[1]
  end
  expect(vote(8, "caster", 16915, { [6] = 24083 }) == "need", "a mage needs the mage's trousers, though of a lower item level")
  expect(vote(5, "healer", 16915, { [6] = 24083 }) == "greed", "a priest does not")
  expect(vote(5, "healer", 18646) == "need", "a priest needs the priest's trinket")
  expect(vote(1, "tank", 18646) == "greed", "nobody else needs it, whatever their empty place")
  expect(vote(1, "tank", 17107, { [14] = 12905 }) == "need", "a tank needs the tank's cloak")
  expect(vote(9, "caster", 17107, { [14] = 21470 }) == "greed", "a warlock does not")
  expect(vote(4, "melee", 19138) == "greed", "a rogue does not need a ring of intellect for an empty finger")
  expect(vote(5, "healer", 19138) == "need", "a healer does")
  expect(vote(4, "melee", 17063, { [10] = 2246, [11] = 2246 }) == "greed", "a ring no better than the two worn: no")
  expect(vote(11, nil, 19138) == "need", "no job known: an empty place, as before")
  -- A token or a book for some classes: need by those, a pass by the rest while one of those is there.
  do
    ITEM[3], ITEM[4] = { class = 12, inventory_type = 0, quality = 3, classes = 1219 }, { class = 12, inventory_type = 0, quality = 4, classes = 32767 }
    local function token(class, entry, other)
      memory, votes = {}, {}
      combat.offered("x", 0, entry, 7)
      include("raid/gift").rolls({ tick = 1, class = class, level = 60, items = {} }, { { class = other } })
      return votes[1]
    end
    expect(token(1, 3, 5) == "need", "a warrior needs the ring for five classes", votes[1])
    expect(token(5, 3, 1) == "pass", "a priest passes with a warrior there", votes[1])
    expect(token(5, 3, 9) == nil and #memory.rolls == 1, "with nobody there who can, it is left to greed", votes[1])
    expect(token(9, 4, 1) == nil and #memory.rolls == 1, "what every class may use is left to the other rule", votes[1])
    ITEM[5] = { class = 4, inventory_type = 3, quality = 4, classes = 256 }      -- a warlock's set piece
    expect(token(3, 5, 9) == "pass", "a hunter leaves a warlock's shoulders to the warlock", votes[1])
    expect(token(9, 5, 9) == nil and #memory.rolls == 1, "the warlock asks himself whether he needs them", votes[1])
    expect(token(3, 5, 1) == nil and #memory.rolls == 1, "no warlock there: greed, as before", votes[1])
  end
  -- Won and in the bags: on at once, a ring in the place of the worse one.
  memory = { job = "healer", gear_kept = true }
  ITEM[1] = { class = 4, subclass = 0, inventory_type = 11, quality = 3, item_level = 60, classes = ALL, stats = { [5] = 20 } }
  ITEM[2] = { class = 4, subclass = 0, inventory_type = 11, quality = 3, item_level = 60, classes = ALL, stats = { [5] = 5 } }
  local bag = { tick = 7, class = 5, level = 60, items = {
    { guid = "a", entry = 1, worn = true, slot = 10, bag = 255, quality = 3, inventory_type = 11 },
    { guid = "b", entry = 2, worn = true, slot = 11, bag = 255, quality = 3, inventory_type = 11 },
    { guid = "c", entry = 19138, worn = false, slot = 1, bag = 19, quality = 4, inventory_type = 11 } } }
  local all = wb.items
  rawset(wb, "items", function() return bag.items end)
  expect(combat.gear_up(bag, 4) and worn_at == 11, "a won ring goes on in the place of the worse one", worn_at)
  worn_at, bag.items[3].quality = nil, 3
  memory.tried = nil
  expect(not combat.gear_up(bag, 4) and not worn_at, "only what a boss dropped, where the policy dresses us")
  rawset(wb, "items", all)
  rawset(wb, "item", item) rawset(wb, "spell", spell) rawset(wb, "roll", roll) rawset(wb, "equip", equip)
end

-- The coals of Majordomo's room: no route of anybody's goes over them.
do
  local set
  follower("Maltok", 8, {})
  rawset(wb, "avoid", function(list) set = list return #list end)
  decide(look(1, 8, {}))
  expect(set and #set == 1 and set[1][1] == 736.7 and set[1][3] >= 15, "the coals are shut to every route", set and #set)
  local h = include("data")
  local g = h.instances.mc.stops[11]
  expect((g.x - 736.7) ^ 2 + (g.y + 1176.6) ^ 2 > 28 ^ 2, "and the raid waits well off them")
  wb.avoid = nil
end

-- And the leader sets off only by a way that keeps off them; nobody stands on them.
do
  local function walks(points)
    follower("Maldan", 1, {})
    local h = include("data")
    memory.begun, memory.stop, memory.run = true, 11, { n = 1, at = 0, down = {} }
    members = {}
    for i = 2, 40 do members[i - 1] = { guid = "g" .. i, name = h.members[i] } end
    include("raid/buffs").lacking = function() return 0 end
    rawset(wb, "path", function() return { points = points, length = 100, partial = false } end)
    for tick = 1, 60 do
      memory.now = tick / 4
      for i = 2, 40 do on_message(h.members[i], string.format("rh 409 700 -1100 -119 100 100 0 0 g%d 90", i)) end
      decide(look(tick, 1, { x = 700, y = -1100, z = -119 }))
    end
    rawset(wb, "path", nil)
    return done("move")
  end
  expect(not walks({ { 710, -1150, -119 }, { 764, -1191, -119 } }), "no step towards a way over the coals")
  expect(walks({ { 737, -1150, -119 }, { 765, -1165, -119 }, { 764, -1191, -119 } }), "off by one round them")
  follower("Maltok", 8, {})
  for tick = 1, 30 do
    memory.now = tick / 4
    on_message("maldan", "rs walk 409 737 -1157 -119 0 737 -1157 -119 737 -1157 -119 maldan none")
    decide(look(tick, 8, { x = 690, y = -1140, z = -119 }))
  end
  for _, d in ipairs(did) do
    if d.what == "move" then expect((d[1] - 736.7) ^ 2 + (d[2] + 1176.6) ^ 2 >= 17 ^ 2, "no follower's place is on them", d[1] .. " " .. d[2]) end
  end
end

-- The chest: walked up to, opened once when it gives, twice when it does not.
do
  local function opened(gives, old)
    follower("Maldan", 1, {})
    memory.chest = old
    local h = include("data")
    local g = h.instances.mc.stops[11]
    memory.begun, memory.stop, memory.run = true, 11, { n = 1, at = 0, down = {} }
    members = {}
    for i = 2, 40 do members[i - 1] = { guid = "g" .. i, name = h.members[i] } end
    include("raid/buffs").lacking = function() return 0 end
    local uses, loot = 0, nil
    wb.use_object = function() uses = uses + 1 if gives then loot = { stage = "done", age = 0 } end return true end
    for tick = 1, 200 do
      memory.now = tick / 4
      for i = 2, 40 do on_message(h.members[i], string.format("rh 409 %.0f %.0f %.0f 100 100 0 0 g%d 90", g.x, g.y, g.z, i)) end
      decide(look(tick, 1, { x = g.x + 3, y = g.y, z = g.z, loot = loot, objects = { { guid = "box", entry = 179703, type = 3, x = g.x, y = g.y, z = g.z, distance = 3, ready = true } } }))
    end
    return uses, memory.stop
  end
  local n, at = opened(true)
  expect(n == 1 and at == 12, "a chest that gives is opened once, and on", n .. " " .. at)
  n, at = opened(false)
  expect(n == 2 and at == 12, "one that does not, twice and no more", n .. " " .. at)
  n, at = opened(true, { at = 0, tries = 1, over = true })
  expect(n == 1 and at == 12, "one opened on another day does not count for this one", n .. " " .. at)
end

-- "would sell" is answered in a town as well, and at rest.
for _, rest in ipairs({ false, true }) do
  follower("Malsyn", 9, {})
  if rest then on_input("rest") end
  wb.items = function() return {} end
  on_input("would sell")
  for tick = 1, 60 do memory.now = tick / 4 decide(look(tick, 9, { map = 1, x = -6818, y = 734, z = 41 })) end
  expect(string.find(table.concat(said, "|"), "WOULD done: 0", 1, true), "asked in a town, at rest " .. tostring(rest) .. ": it answers", string.sub(table.concat(said, "|"), -200))
end

-- Beside those whose fire bursts on all about them: low, out of the reach of all, back when whole.
do
  local function scene(name, class, target, steps)
    follower(name, class, {})
    wb.walkable = function(x, y, z) return x, y, z end
    local struck, seen = 0, {}
    include("combat").fight = function() struck = struck + 1 end
    local tick = 0
    for _, step in ipairs(steps) do
      did, struck = {}, 0
      for _ = 1, 8 do
        tick = tick + 1
        memory.now = tick / 4
        order("fight", "e1")
        local o = look(tick, class, { in_combat = true, health = step[1] * 40, x = step[2] or 1000 })
        o.units = {}
        for i, y in ipairs({ -900, -906 }) do
          local e = foe(i, target or "m1", 60000, 11664)
          e.guid, e.y = "e" .. i, y
          e.distance = math.sqrt((o.x - e.x) ^ 2 + (o.y - e.y) ^ 2)
          o.units[i] = e
        end
        decide(o)
      end
      local m = done("move")
      seen[#seen + 1] = { to = m, struck = struck,
        clear = m and (m[1] - 1003) ^ 2 + (m[2] + 900) ^ 2 > 169 and (m[1] - 1003) ^ 2 + (m[2] + 906) ^ 2 > 169 }
    end
    return seen
  end
  local r = scene("Ventok", 4, nil, { { 70 }, { 40 }, { 60, 980 }, { 90, 980 } })
  expect(not r[1].clear and r[1].struck > 0, "at 70% a rogue strikes on", r[1].struck)
  expect(r[2].clear and r[2].struck == 0, "at 40% out of the reach of both", tostring(r[2].to and r[2].to[1]) .. " " .. r[2].struck)
  expect(r[3].struck == 0, "out there it waits until whole", r[3].struck)
  expect(r[4].struck > 0, "whole again it strikes", r[4].struck)
  r = scene("Vendan", 1, nil, { { 40 } })
  expect(not r[1].clear, "a tank stays")
  r = scene("Ventok", 4, "0000000000000001", { { 40 } })
  expect(not r[1].clear, "who has one at him stays: it would come along")
end

-- A shield in the bags goes on a tank, and not on a warrior who is here to strike.
do
  local function put_on(name, class)
    follower(name, class or 1, {})
    local on = {}
    wb.equip = function(guid) on[#on + 1] = guid return true end
    local things = { { guid = "axe", entry = 1, slot = 15, bag = 255, worn = true, inventory_type = 17, quality = 3, required_level = 50, count = 1 },
      { guid = "sword", entry = 2, slot = 3, bag = 19, inventory_type = 13, quality = 1, required_level = 50, count = 1 },
      { guid = "shield", entry = 3, slot = 4, bag = 19, inventory_type = 14, quality = 1, required_level = 30, count = 1 } }
    wb.items = function() return things end
    for tick = 1, 60 do memory.now = tick / 4 order("ready", "none") decide(look(tick, 1, { items = things })) end
    return table.concat(on, " ")
  end
  local t, d = put_on("Vendan"), put_on("Hoxbel")
  expect(put_on("Norsyn", 7) == "", "nor is a shaman made to")
  expect(string.find(t, "sword", 1, true), "a tank takes sword and shield", t)
  expect(d == "", "a warrior who strikes keeps the two-hander", d)
end

-- Every one who stands off from Ragnaros has a clump, and one only.
do
  local h = include("data")
  local g, seen, n = h.instances.mc.stops[10], {}, 0
  local close = { ventok = 1, tibsyn = 1, sevbel = 1, hoxsyn = 1, nortok = 1, hoxbel = 1, paxbel = 1 }
  for _, c in ipairs(g.arc.clumps) do for _, name in ipairs(c) do n = n + 1 seen[name] = (seen[name] or 0) + 1 end end
  local wrong = {}
  for _, name in ipairs(h.members) do
    if (seen[name] or 0) ~= ((h.role[name] == "tank" or close[name]) and 0 or 1) then wrong[#wrong + 1] = name end
  end
  expect(n == 25 and #wrong == 0, "25 in five clumps, each once", n .. " " .. table.concat(wrong, " "))
end

-- Ragnaros up already from a try before: south of him first, then the tanks.
do
  follower("Maldan", 1, {})
  local h = include("data")
  memory.begun, memory.stop, memory.run = true, 10, { n = 1, at = 0, down = { [12018] = true } }
  members = {}
  for i = 2, 40 do members[i - 1] = { guid = "g" .. i, name = h.members[i] } end
  include("raid/buffs").lacking = function() return 0 end
  local g = h.instances.mc.stops[10]
  local function stands(x, y, from, to)
    for tick = from, to do
      memory.now = tick / 4
      for i = 2, 40 do on_message(h.members[i], string.format("rh 409 %.0f %.0f -229 100 100 0 0 g%d 90", x, y, i)) end
      local b = foe(3, nil, 1000000, 11502)
      b.x, b.y, b.z, b.hostile = 838.3, -831.5, -232.2, true
      b.distance = math.sqrt((x - b.x) ^ 2 + (y - b.y) ^ 2)
      decide(look(tick, 1, { x = x, y = y, z = -229, units = { b } }))
    end
    local last
    for _, d in ipairs(did) do if d.what == "move" then last = d end end
    return last
  end
  local m = stands(870, -800, 1, 60)
  expect(m and m[1] == g.wait.x and m[2] == g.wait.y and memory.phase == "walk", "round to the south before he is pulled", tostring(m and m[1]) .. " " .. tostring(memory.phase))
  m = stands(g.wait.x, g.wait.y, 61, 120)
  expect(memory.phase == "pull" and m and m[1] == g.stand.x, "and from there the tank goes up", tostring(m and m[1]) .. " " .. tostring(memory.phase))
end

-- With blades at Golemagg: in, out when his splash hurts, out for the quake.
do
  local function at(hp, n, his, dist)
    follower("Malbel", 1, {})
    NAMES[903] = "Magma Splash"
    if n > 0 then auras = { [ME] = { { spell = 903, harmful = true, stacks = n } } } end
    local struck = 0
    include("combat").fight = function() struck = struck + 1 end
    for tick = 1, 40 do
      memory.now = tick / 4
      local b = foe(3, "m1", 800000, 11988)
      b.health, b.x, b.y, b.distance = 800000 * his, 1000, -900, dist
      on_message("maldan", "rs fight 409 1000 -900 -180 " .. b.guid .. " 1000 -900 -180 980 -900 -180 m1 maldan=" .. b.guid)
      decide(look(tick, 1, { in_combat = true, x = 1000 + dist, y = -900, health = 4000 * hp, max_health = 4000, units = { b } }))
    end
    return struck, done("move")
  end
  local n = at(0.9, 3, 0.8, 4)
  expect(n > 0, "a blade in health strikes Golemagg", n)
  local k, m = at(0.5, 3, 0.8, 4)
  expect(k == 0 and m, "hurt by his splash it steps out", k)
  k, m = at(0.9, 0, 0.1, 4)
  expect(k == 0 and m and math.abs(m[1] - 1023) < 1, "in his last tenth it is out of the quake", m and m[1])
end

-- A Core Rager's tank takes it aside; his master's tank is relieved at five.
follower("Vendan", 1, {})
do
  local a = foe(1, ME, 80000, 11672)
  local b = foe(3, "m1", 800000, 11988)
  a.distance, b.distance = 3, 20
  for tick = 1, 6 do
    memory.now = tick / 4
    on_message("maldan", "rs fight 409 1000 -900 -180 " .. b.guid .. " 1000 -900 -180 980 -900 -180 m1 vendan=" .. a.guid .. ",maldan=" .. b.guid)
    decide(look(tick, 1, { in_combat = true, x = 1000, y = -900, units = { a, b } }))
  end
  local m
  for _, d in ipairs(did) do if d.what == "move" then m = d end end
  local gone = m and math.sqrt((m[1] - 1000) ^ 2 + (m[2] + 900) ^ 2)
  expect(gone and math.abs(gone - 40) < 1, "a Core Rager is taken aside", gone)
end
follower("Maldan", 1, {})
do
  local h = include("data")
  memory.begun, memory.stop, memory.run = true, 8, { n = 1, at = 0 }
  members = {}
  for i = 2, 40 do members[i - 1] = { guid = "g" .. i, name = h.members[i], online = true, in_view = true, health = 4000, max_health = 4000, distance = 10, x = 1000, y = -890, z = -180 } end
  wb.roster = function() return { raid = true, members = members } end
  NAMES[903] = "Magma Splash"
  local function pass(from, to, n)
    auras = { [ME] = { { spell = 903, harmful = true, stacks = n } } }
    for tick = from, to do
      memory.now = tick / 4
      for i = 2, 40 do on_message(h.members[i], "rh 409 1000 -900 -180 100 100 0 0 g" .. i .. " 90") end
      local boss = foe(3, ME, 800000, 11988)
      decide(look(tick, 1, { in_combat = true, units = { boss } }))
    end
    return memory.holds and memory.holds["f130000000000003"]
  end
  local first = pass(1, 30, 4)
  expect(first == "maldan" or first == "Maldan", "with four on it the first tank keeps him", tostring(first))
  local then_ = pass(31, 34, 5)
  expect(then_ and then_ ~= first, "with five another takes him", tostring(then_))
  auras = {}
end

-- A Firesworn near its end: the warrior steps back, the mage finishes it.
for who, class in pairs({ Malbel = 1, Maltok = 8 }) do
  for _, part in ipairs({ 0.5, 0.08 }) do
    follower(who, class, { "Frostbolt" })
    local struck = 0
    include("combat").fight = function() struck = struck + 1 end
    for tick = 1, 12 do
      memory.now = tick / 4 order("fight", "f130000000000001")
      local u, v = foe(1, "m1", 40000, 12099), foe(2, "m1", 800000, 12057)
      u.health = 40000 * part
      decide(look(tick, class, { in_combat = true, units = { u, v } }))
    end
    if class == 1 and part < 0.1 then expect(struck == 0, "a blade leaves what is about to burst", struck)
    else expect(struck > 0, who .. " strikes it at " .. part, struck) end
  end
end

-- A boss in the very pack to be pulled is not waited for (Gehennas, 12:41).
for _, own in ipairs({ true, false }) do
  follower("Maldan", 1, {})
  local h = include("data")
  include("raid/buffs").lacking = function() return 0 end
  memory.begun, memory.stop, memory.run = true, 3, { n = 1, at = 0 }
  members = {}
  for i = 2, 40 do members[i - 1] = { guid = "g" .. i, name = h.members[i] } end
  said = {}
  for tick = 1, 60 do
    memory.now = tick / 4
    for i = 2, 40 do on_message(h.members[i], "rh 409 1000 -900 -180 100 100 0 0 g" .. i .. " 90") end
    local guard, boss = foe(1, nil, 50000, 11661), foe(2, nil, 800000, 12259)
    guard.x, guard.y, guard.distance = 1000, -858, 42
    boss.x, boss.y, boss.distance = 1000, own and -852 or -835, own and 48 or 65
    decide(look(tick, 1, { units = { guard, boss } }))
  end
  local waits, pulls = false, false
  for _, x in ipairs(said) do
    if string.find(x, "the next pack waits", 1, true) then waits = true end
    if string.find(x, "pulling", 1, true) then pulls = true end
  end
  if own then expect(pulls and not waits, "a boss with his guards is pulled with them", tostring(waits) .. " " .. table.concat(said, "|"))
  else expect(waits and not pulls, "a boss near the next pack is waited for", tostring(waits) .. " " .. table.concat(said, "|")) end
end

-- The bridge refuses once: out of the door and in again.
follower("Malmir", 11, {})
do
  local far
  for tick = 1, 60 do
    memory.now = tick / 4 order("ready", "none")
    did = {}
    decide(look(tick, 11, { map = 230, x = 1098, y = -466.5, z = -104.5 }))
    local m = done("move")
    if m and m[1] > 1110 then far = tick end
  end
  expect(far, "whoever stands in the door steps out to go in again")
  far = nil
  for tick = 100, 160 do
    memory.now = tick / 4 order("ready", "none")
    did = {}
    decide(look(tick, 11, { map = 0, x = -7510.7, y = -1036.3, z = 181 }))
    local m = done("move")
    if m and m[1] < -7530 then far = tick end
  end
  expect(far, "and so at the outer door")
end

-- Another tank may lead, for a test with one five.
follower("Paxdan", 1)
on_input("leader paxdan")
for tick = 1, 24 do memory.now = tick / 4 decide(look(tick, 1, { map = 0, x = M.x, y = M.y, z = M.z })) end
expect(memory.phase == "gather" and told.paxmir ~= nil, "told to, another tank leads", memory.phase)

-- The dead lie still; they release only at a wipe.
follower("Malbel", 3)
for tick = 1, 100 do memory.now = tick / 4 order("fight", b.guid) decide(look(tick, 3, { dead = true, health = 0 })) end
expect(not done("release"), "the dead wait while the raid stands")
for tick = 101, 120 do memory.now = tick / 4 order("wipe", "none") decide(look(tick, 3, { dead = true, health = 0 })) end
expect(done("release"), "and release when all is lost")
follower("Malbel", 3)
on_invite("Stranger")
expect(done("decline") and not done("accept"), "a stranger's invitation is not taken")

-- Two raids out of one: each knows its own people and its own leader.
follower("Tibmir", 5)
do
  data = include("data")
  local held = data.members
  on_input("raid second")
  expect(data.leader == "tibdan" and #data.members == 20 and #data.tanks == 4 and #data.healers == 4, "a half has twenty, four tanks, four healers", #data.members)
  expect(held == data.members and #data.priests == 2 and #data.paladins == 2, "the lists stay the same tables", #data.priests)
  on_invite("Maldan")
  expect(done("decline") and not done("accept"), "the other raid's leader is not followed")
  on_invite("Tibdan")
  expect(done("accept"), "its own is")
  members = { { guid = "m1", name = "Maldan" }, { guid = "m2", name = "Tibdan" } }
  did = {}
  for tick = 1, 24 do memory.now = tick / 4 decide(look(tick, 5, { map = 0, x = -11916.3, y = -1208.4, z = 92.3 })) end
  expect(done("leave"), "a group with the other raid's people in it is left")
  did = {}
  for tick = 25, 64 do memory.now = tick / 4 decide(look(tick, 5, { map = 469, x = -7540, y = -953, z = 428.2 })) end
  expect(not done("leave"), "but not in another raid's place, where it would put us out")
  for tick = 65, 88 do memory.now = tick / 4 decide(look(tick, 5, { map = 309, x = -11916, y = -1230, z = 92.5 })) end
  expect(done("leave"), "in our own place it is")
  members = { { guid = "m2", name = "Tibdan" }, { guid = "m3", name = "Hoxmir" } }
  did = {}
  for tick = 89, 128 do memory.now = tick / 4 decide(look(tick, 5, { map = 0, x = -11916.3, y = -1208.4, z = 92.3 })) end
  expect(not done("leave"), "our own group is kept")
  local ok = pcall(on_input, "raid first")
  expect(not ok and data.leader == "tibdan" and memory.raid == "second", "nobody is put in a raid that does not have it", data.leader)
  expect(not pcall(on_input, "raid none"), "nor in one that is none")
  local kept = memory
  for k in pairs(inc) do inc[k] = nil end
  memory = kept
  assert(loadfile(BRAINS .. "/raid/raid.lua"))()
  expect(include("data").leader == "tibdan", "and after a load it is in the same one")
  on_input("raid forty")
  expect(include("data").leader == "maldan" and #include("data").members == 40, "and back again")
end
-- The leader by the door, in the old raid still: it leaves, and does not go in or invite.
start("Maldan", 1)
do
  on_input("raid first")
  data = include("data")
  members = {}
  for i, n in ipairs({ "vendan", "malmir", "tibdan" }) do members[i] = { guid = "m" .. i, name = n } end
  for i = 6, 20 do members[#members + 1] = { guid = "n" .. i, name = data.members[i] } end
  local z = data.instances.zg.outside.meet
  did = {}
  for tick = 1, 40 do
    memory.now = tick / 4
    for _, n in ipairs(data.members) do if n ~= "maldan" then on_message(n, string.format("rh 0 %.0f %.0f %.0f 100 100 0 0 g%s 90", z.x, z.y, z.z, n)) end end
    decide(look(tick, 1, { map = 0, x = z.x, y = z.y, z = z.z }))
  end
  expect(done("leave") and not done("invite") and not done("move") and memory.phase ~= "enter", "by the door the leader first leaves the old raid", memory.phase)
end
-- A new login in the middle of a half's raid: it stays in the group and knows its leader.
for _, mixed in ipairs({ false, true }) do
  start("Hoxdan", 1)
  data = include("data")
  members = { { guid = "g0", name = "Visitor" } }
  for i, n in ipairs({ "Tibdan", "Tibmir", "Tibtok", "Tibsyn", "Tibbel", "Sevdan", "Sevmir", "Sevtok", "Nordan", "Normir", "Hoxmir" }) do members[i + 1] = { guid = "g" .. i, name = n } end
  if mixed then members[#members + 1] = { guid = "g99", name = "Maldan" } end
  did = {}
  for tick = 1, 60 do memory.now = tick / 4 decide(look(tick, 1, { map = 309, x = -12040, y = -1730, z = 51 })) end
  if mixed then expect(memory.raid == nil and data.leader == "maldan", "with both halves in it, it is the forty", data.leader)
  else expect(memory.raid == "second" and data.leader == "tibdan" and not done("leave"), "a new login knows its half and stays", data.leader) end
end
-- A word about water reaches the one who gives it.
follower("Maltok", 8, { "Frostbolt" })
do
  local heard
  include("water").heard = function(peer, text) if string.find(text, "^water ") then heard = peer return true end end
  on_message("Tibtok", "water ask 60 40")
  expect(heard == "tibtok", "a mage hears that one of ours is thirsty", heard)
  heard = nil on_message("Stranger", "water ask 60 40")
  expect(heard == nil, "and not a stranger", heard)
end
-- Only the one who leads the group can invite: our leader asks that one.
for _, case in ipairs({ "g1", "me" }) do
  start("Tibdan", 1)
  on_input("raid second")
  members = { { guid = "g1", name = "Hoxmir" } }
  for i, n in ipairs({ "Sevdan", "Nordan", "Tibmir", "Tibtok" }) do members[i + 1] = { guid = "h" .. i, name = n } end
  local was, tell, asked = wb.roster, wb.tell, nil
  wb.tell = function(n, t) if string.sub(t, 1, 3) == "ri " then asked = n .. " " .. t end return true end
  did = {}
  for tick = 1, 40 do
    memory.now = tick / 4
    on_message("hoxdan", "rh 0 -11916 -1219 92 100 100 0 0 g9 100")
    local o = look(tick, 1, { map = 309, x = -11916, y = -1240, z = 92.5 })
    wb.roster = function() return { raid = true, in_group = true, leader = case == "me" and o.guid or case } end
    decide(o)
  end
  if case == "me" then expect(done("invite"), "the leader of the group invites", asked)
  else expect(asked == "hoxmir ri hoxdan" and not done("invite"), "one who does not lead the group asks the one who does", asked) end
  wb.roster, wb.tell = was, tell
end
follower("Hoxmir", 2)
on_input("raid second")
did = {} on_message("tibdan", "ri hoxdan")
expect(done("invite"), "asked by our leader it invites")
did = {} on_message("malmir", "ri hoxdan")
expect(not done("invite"), "and by nobody else")
follower("Hoxdan", 1)
on_input("raid second")
did = {} on_invite("Hoxmir")
expect(done("accept"), "an invitation of any of our own is taken")
did = {} on_invite("Malmir")
expect(done("decline"), "one of the other half is not")
start("Hoxdan", 1)
do
  on_input("raid second")
  on_input("leader hoxdan")
  data = include("data")
  expect(data.leader == "hoxdan" and data.tanks[2] == "tibdan" and #data.tanks == 4, "another tank of the half leads it", data.leader)
end

-- What stands in the data is whole.
do
  data = include("data")
  local seen, twice = {}, nil
  for _, key in ipairs({ "first", "second" }) do
    data.take(key)
    for _, n in ipairs(data.members) do twice = twice or seen[n] and n seen[n] = true end
  end
  local n = 0 for _ in pairs(seen) do n = n + 1 end
  expect(not twice and n == 40, "nobody is in both halves, and all are in one", twice or n)
  for key, place in pairs(data.instances) do
    local whole = place.name and place.map and place.arrive and place.exit and place.outside and place.outside.door and place.outside.meet
    for _, s in ipairs(place.stops) do whole = whole and s.boss and s.name and s.x and s.y and s.z end
    expect(whole, key .. ": every stop has its boss, name and place")
    if place.outside.map >= 0 then
      local d, m = place.outside.door, place.outside.meet
      expect((d.x - m.x) ^ 2 + (d.y - m.y) ^ 2 > 20 ^ 2, key .. ": gathered clear of the way in")
    end
  end
end

-- No begin while many lack a buff, however long it takes; the word lets it go.
start("Maldan", 1, { "Defensive Stance" })
do
  data = include("data")
  data.instances.mc.arrive = { x = 1000, y = -900, z = -180 }
  members = {}
  for i, n in ipairs(data.members) do if n ~= "maldan" then members[#members + 1] = { guid = "m" .. i, name = n } end end
  local lack = 1
  local buffs = include("raid/buffs")
  buffs.lacking = function() return lack end
  buffs.missing = function() return "Kings 40" end
  -- Its giver stands here alive: named every five minutes, and waited for.
  buffs.stuck = function() return { { buff = "Kings", givers = { "paxdan" }, to = { "maldan", "vendan" } } } end
  for tick = 1, 1200 do inside(tick, {}) end
  expect(not memory.begun, "five minutes without Kings and it has not begun")
  local told_it = 0
  for _, t in ipairs(said) do if string.find(t, "100%% lack a buff: Kings 40") then told_it = told_it + 1 end end
  expect(told_it >= 4 and told_it <= 6, "and says so once a minute", told_it)
  on_input("pull")
  for tick = 1201, 1300 do inside(tick, {}) end
  expect(not memory.begun, "pull does not pass over it")
  lack = 0.1
  for tick = 1301, 1303 do inside(tick, {}) end
  expect(memory.begun, "one in ten is let be")
  on_input("hold")
  lack = 1
  on_input("pull") on_input("unbuffed")
  for tick = 1304, 1330 do inside(tick, {}) end
  expect(memory.begun, "told so, it goes without")
  on_input("hold")
  expect(not memory.unbuffed, "and that holds for one time")
end

-- Zul'Gurub: Arlokk comes when the gong is struck, with all there and buffed.
start("Maldan", 1, { "Defensive Stance" })
do
  on_input("raid first")
  data = include("data")
  local lack = 1
  local buffs = include("raid/buffs")
  buffs.lacking, buffs.missing = function() return lack end, function() return "Kings 20" end
  members = {}
  for i, n in ipairs(data.members) do if n ~= "maldan" then members[#members + 1] = { guid = "m" .. i, name = n } end end
  local at, stop
  for i, s in ipairs(data.instances.zg.stops) do if s.strike then at, stop = i, s end end
  on_input("stop " .. at)
  on_input("unbuffed") on_input("pull")
  local used, picked, away, menu, here_she = 0, nil, 5, nil, nil
  wb.use_object = function(g) if g == "gong" then used = used + 1 end return true end
  wb.dialog = function() return menu end
  wb.gossip_select = function(g, n) picked = n return true end
  local function by_gong(from, to)
    for tick = from, to do
      memory.now = tick / 4
      for _, m in ipairs(members) do on_message(m.name, string.format("rh 309 %.0f %.0f %.0f 100 100 0 0 g%s 90", stop.x + away, stop.y, stop.z, m.name)) end
      decide(look(tick, 1, { map = 309, x = stop.x + 2, y = stop.y, z = stop.z, units = here_she and { here_she } or {},
        objects = { { guid = "gong", entry = 180526, type = 2, name = "Gong of Bethekk", x = stop.x, y = stop.y, z = stop.z, distance = 2 } } }))
    end
  end
  away = 200
  by_gong(1, 30)
  expect(memory.begun, "it has begun")
  on_input("stop " .. at)
  memory.unbuffed, away = nil, 5
  by_gong(31, 60)
  expect(used == 0, "the gong is not struck while buffs are missing", used)
  lack, away = 0, 30
  by_gong(61, 90)
  expect(used == 0, "nor while the others are thirty yards off", used)
  away = 5
  by_gong(91, 110)
  expect(used == 1, "with all there it is struck, once", used)
  menu = { npc = "gong", options = { { index = 3, text = "Strike it" } } }
  by_gong(111, 114)
  expect(picked == 3, "a menu it opens is answered", picked)
  menu = nil
  by_gong(115, 700)
  expect(used == 3, "nobody comes: three times, and no more", used)
  expect(string.find(table.concat(said, "|"), "struck three times, nobody came", 1, true), "and it is said")
  -- She stands there, come this moment and not yet to be fought: nobody goes on.
  on_input("stop " .. at)
  here_she = foe(7, nil, 300000, stop.boss)
  here_she.hostile = false
  by_gong(701, 760)
  expect(memory.stop == at, "she has come: not passed by", memory.stop)
  local walked, move = 0, wb.move_to
  wb.move_to = function(...) walked = walked + 1 return move(...) end
  here_she.distance = 47
  for tick = 761, 780 do
    memory.now = tick / 4
    for _, m in ipairs(members) do on_message(m.name, string.format("rh 309 %.0f %.0f %.0f 100 100 0 0 g%s 90", stop.x + 50, stop.y, stop.z, m.name)) end
    decide(look(tick, 1, { map = 309, x = stop.x + 47, y = stop.y, z = stop.z, units = { here_she } }))
  end
  wb.move_to = move
  expect(walked > 0, "seen from farther off she is walked up to", walked)
  here_she = nil
  by_gong(781, 1400)
  expect(memory.stop > at, "with nobody there it goes on", memory.stop)
end

-- Mandokir watches one of us: that one does nothing, unless he is on it.
follower("Malbel", 3, { "Auto Shot" })
do
  data = include("data")
  include("data").instances.mc.map = 409
  on_input("raid first")
  local hit, blows = 0, 0
  include("combat").fight = function() hit = hit + 1 end
  wb.stop_attack = function() blows = blows + 1 return true end
  local him = foe(1, "m1", 300000, 11382)
  local function scene(from, to)
    for tick = from, to do
      memory.now = tick / 4
      on_message("maldan", string.format("rs fight 309 1000 -900 -180 %s 1000 -900 -180 1000 -900 -180 m1 maldan=%s", him.guid, him.guid))
      decide(look(tick, 3, { map = 309, in_combat = true, attacking = true, units = { him } }))
    end
  end
  scene(1, 40)
  local before = hit
  auras["0000000000000001"] = { { spell = 24314, harmful = true, remaining = 6, stacks = 1 } }
  scene(41, 60)
  expect(before > 0 and hit == before and blows > 0, "watched, it stops", before .. " " .. hit .. " " .. blows)
  local off
  wb.cancel = function(id) off = id return true end
  decide(look(61, 1, { in_combat = true, casting_spell = 77, units = { him } }))
  expect(off == 77, "and the cast under way is called off", off)
  him.target = "0000000000000001"
  scene(61, 80)
  expect(memory.watched == nil, "whom he strikes defends itself")
  auras["0000000000000001"], him.target = nil, "m1"
  local again = hit
  scene(81, 120)
  expect(hit > again, "and it goes on when he looks away", hit)
end

-- Hakkar's poison is not taken off, another is.
follower("Garmir", 11, { "Abolish Poison" })
do
  local d = include("dispel")
  NAMES[24321], NAMES[901] = "Poisonous Blood", "Venom"
  local spell = wb.spell
  wb.spell = function(id) if id == 24321 or id == 901 then return { name = NAMES[id], dispel = 4 } end return spell(id) end
  auras["0000000000000001"] = { { spell = 24321, harmful = true, remaining = 60, stacks = 1 } }
  expect(not d.run(look(1, 11), 0), "Poisonous Blood stays")
  auras["0000000000000001"] = { { spell = 901, harmful = true, remaining = 60, stacks = 1 } }
  expect(d.run(look(2, 11), 0), "another poison does not")
end

-- Venoxis: those who heal and shoot stand off while his cobras live, and his
-- poison is walked out of, by whoever he is at and by the blades.
do
  local cx, cy, z = -11990, -1691, 32
  local function scene(name, class, dist, target, units, from, to)
    did = {}
    for tick = from, to do
      memory.now = tick / 4
      on_message("maldan", string.format("rs fight 309 %d %d %d f130000000000001 %d %d %d %d %d %d m1 maldan=f130000000000001", cx, cy, z, cx, cy, z, cx + 20, cy, z))
      local him = foe(1, target, 213000, 14507)
      him.x, him.y, him.z, him.distance = cx, cy, z, dist
      local list = { him }
      if units then local c = foe(2, "m1", 40000, 11373) c.x, c.y, c.z, c.distance = cx + 1, cy, z, dist list[2] = c end
      decide(look(tick, class, { map = 309, x = cx + dist, y = cy, z = z, in_combat = true, units = list }))
    end
    return done("move")
  end
  local function off(m) return m and math.sqrt((m[1] - cx) ^ 2 + (m[2] - cy) ^ 2) end
  follower("Malmir", 5, { "Flash Heal" })
  on_input("raid first")
  local m = scene("Malmir", 5, 14, "m1", true, 1, 40)
  expect(m and off(m) >= 24, "a healer goes out to 24 yards, cobras or not", off(m))
  follower("Ventok", 4, { "Sinister Strike" })
  on_input("raid first")
  NAMES[902] = "Poison Cloud"
  auras["0000000000000001"] = { { spell = 902, harmful = true, remaining = 9, stacks = 1 } }
  m = scene("Ventok", 4, 3, "m1", false, 1, 8)
  expect(m and off(m) >= 10, "a rogue steps out of the poison", off(m))
  follower("Vendan", 1, { "Defensive Stance", "Taunt" })
  on_input("raid first")
  NAMES[902] = "Poison Cloud"
  auras["0000000000000001"] = { { spell = 902, harmful = true, remaining = 9, stacks = 1 } }
  m = scene("Vendan", 1, 2, "0000000000000001", false, 1, 8)
  expect(m and off(m) >= 13 and m[1] < cx, "whoever he is at takes him out of it, towards his own place", off(m))
  auras["0000000000000001"] = nil
  for tick = 60, 70 do scene("Vendan", 1, 2, "0000000000000001", false, tick, tick) end
  expect(memory.cloud == nil, "and that is over with the poison")
end
-- "boss home": told by the dead leader once he is whole, out of the fight and still.
start("Maldan", 1, { "Defensive Stance" })
on_input("raid first")
do
  local him = foe(1, nil, 213000, 14507)
  him.name = "High Priest Venoxis"
  local function scene(from, to, fight, health, step)
    for tick = from, to do
      memory.now = tick / 4
      him.in_combat, him.health, him.x = fight, health, him.x + (step or 0)
      decide(look(tick, 1, { map = 309, dead = true, health = 0, units = { him } }))
    end
    local n = 0
    for _, l in ipairs(said) do if string.find(l, "boss home: High Priest Venoxis", 1, true) then n = n + 1 end end
    return n
  end
  expect(scene(1, 20, false, 213000) == 0, "no word of a boss nobody fought")
  expect(scene(21, 40, true, 80000) == 0, "none while he fights")
  expect(scene(41, 60, false, 80000) == 0, "none while he is hurt")
  expect(scene(61, 80, false, 213000, 2) == 0, "none while he walks")
  expect(scene(81, 100, false, 213000) == 1, "home: told", scene(101, 101, false, 213000))
  expect(scene(102, 200, false, 213000) == 1, "and once")
end
-- Never seen in the fight (a load, a hold): he stands there whole, and it is said all the same, once.
start("Maldan", 1, { "Defensive Stance" })
on_input("raid first")
do
  local him = foe(1, nil, 300000, 14834)
  him.name, him.in_combat = "Hakkar", false
  local function told()
    local n = 0
    for _, l in ipairs(said) do if string.find(l, "boss home: Hakkar", 1, true) then n = n + 1 end end
    return n
  end
  for tick = 1, 40 do memory.now = tick / 4 decide(look(tick, 1, { map = 309, units = { him } })) end
  expect(told() == 0, "alive, nothing is said of a boss at home", told())
  for tick = 41, 120 do memory.now = tick / 4 decide(look(tick, 1, { map = 309, dead = true, health = 0, units = { him } })) end
  expect(told() == 1, "dead, he is told to be home, once", told())
end
-- A door that lets nobody in, and an invitation turned down: both are said, and why.
do
  local function heard(what) local n = 0 for _, l in ipairs(said) do if string.find(l, what, 1, true) then n = n + 1 end end return n end
  start("Maldan", 1, { "Defensive Stance" })
  local out = data.instances.mc.outside.meet
  memory.phase, memory.since = "enter", 1
  for tick = 2, 250 do memory.now = tick / 4 decide(look(tick, 1, { map = 0, x = out.x, y = out.y, z = out.z })) end
  expect(heard("still outside") == 2, "still outside: said every thirty seconds", heard("still outside"))
  follower("Garmir", 11, { "Healing Touch" })
  on_input("rest")
  on_invite("Maldan")
  expect(heard("declined: told to rest") == 1 and done("decline"), "resting: declined, and said")
  on_input("go")
  did = {}
  on_invite("Maldan")
  expect(done("accept") and not done("decline"), "awake: accepted")
  on_invite("Stranger")
  expect(heard("declined: our leader is maldan") == 1, "a stranger: declined, and said")
end

-- A soulstone (raid/stone.lua): ordered while a boss is ahead, laid by a warlock, used after a lost fight.
do
  follower("Maldan", 1, { "Defensive Stance" })
  local h = include("data")
  h.instances.mc.arrive = { x = 1000, y = -900, z = -180 }
  include("raid/buffs").lacking = function() return 0 end
  include("class").lay_stone = function() return true end
  members = {}
  local list = {}
  for i = 2, 40 do
    members[i - 1] = { guid = "g" .. i, name = h.members[i] }
    list[i - 1] = { guid = "g" .. i, name = h.members[i], class = h.members[i] == "malsyn" and 9 or 1, in_view = true, distance = 5, health = 1, max_health = 1, x = 1000, y = -900, z = -180 }
  end
  wb.roster = function() return { raid = true, members = list } end
  local rq = {}
  wb.tell = function(n, t) if string.find(t, "^rq ") then rq[n] = t end return true end
  local function scene(from, to)
    rq = {}
    for tick = from, to do
      memory.now, memory.now_tick = tick / 4, tick
      memory.phase, memory.since, memory.begun, memory.stop, memory.run = "ready", 1, true, 1, { n = 1, at = 0, down = {} }
      for i = 2, 40 do on_message(h.members[i], string.format("rh 409 1000 -900 -180 100 100 0 0 g%d 100 999", i)) end
      decide(look(tick, 1, {}))
    end
  end
  scene(20, 28)
  expect(next(rq) == nil, "a client that cannot use one: no soulstone is asked for")
  wb.self_raise, wb.raise_self = function() return nil end, function() did[#did + 1] = { what = "up" } return true end
  scene(29, 40)
  expect(rq.malsyn and string.find(rq.malsyn, " malmir 306$"), "with a boss ahead the warlock is told to lay one on the first priest", rq.malsyn)

  follower("Malsyn", 9, { "Shadow Bolt" })
  wb.self_raise, wb.raise_self = function() return nil end, function() return true end
  wb.roster = function() return { raid = true, members = list } end
  local laid
  include("class").lay_stone = function(_, g) laid = g return true end
  for tick = 1, 20 do
    memory.now, memory.now_tick = tick / 4, tick
    order("ready", "0")
    on_message("maldan", "rq g7 malmir")
    decide(look(tick, 9, {}))
  end
  expect(laid == "g7", "the warlock lays it", tostring(laid))

  follower("Malmir", 5, { "Heal" })
  local stone = 20765
  wb.self_raise, wb.raise_self = function() return stone end, function() did[#did + 1] = { what = "up" } return true end
  local function lie(from, to, phase, units)
    did = {}
    for tick = from, to do memory.now, memory.now_tick = tick / 4, tick order(phase, "0") decide(look(tick, 5, { dead = true, health = 0, units = units or {} })) end
  end
  lie(20, 40, "fight")
  expect(not done("up") and not done("release"), "dead in the fight: it lies still")
  local far, close = foe(1, "m1", 800000, 12118), foe(1, "m1", 800000, 12118)
  far.distance, close.distance = 60, 30
  lie(41, 60, "lost", { close })
  expect(not done("up"), "not beside an enemy")
  lie(61, 62, "lost", { far })
  expect(done("up") and not done("release"), "the fight lost and nobody near: up by its stone")
  lie(63, 90, "wipe")
  expect(done("release"), "tried and still down, it releases when told to")
  follower("Malmir", 5, { "Heal" })
  wb.self_raise = function() return nil end
  lie(20, 40, "wipe")
  expect(done("release") and not done("up"), "without a stone as before")
end

-- A boss near the next pack who only stands there is not waited for three
-- minutes; one who walks about is.
for _, kind in ipairs({ "stands", "walks", "roams" }) do
  follower("Maldan", 1, {})
  local h = include("data")
  include("raid/buffs").lacking = function() return 0 end
  memory.begun, memory.stop, memory.run = true, 3, { n = 1, at = 0 }
  members = {}
  for i = 2, 40 do members[i - 1] = { guid = "g" .. i, name = h.members[i] } end
  said = {}
  local at
  for _, s in ipairs(h.instances.mc.stops) do if s.boss == 12259 and kind == "roams" then s.roams = true end end
  for tick = 1, 400 do
    memory.now = tick / 4
    for i = 2, 40 do on_message(h.members[i], "rh 409 1000 -900 -180 100 100 0 0 g" .. i .. " 90") end
    local guard, boss = foe(1, nil, 50000, 11661), foe(2, nil, 800000, 12259)
    guard.x, guard.y, guard.distance = 1000, -858, 42
    boss.x, boss.y, boss.distance = 1000 + (kind == "walks" and tick * 0.05 or 0), -835, 65
    decide(look(tick, 1, { units = { guard, boss } }))
    for _, x in ipairs(said) do if not at and string.find(x, "pulling", 1, true) then at = tick end end
  end
  if kind == "stands" then expect(at and at >= 80 and at < 140, "he only stands there: twenty seconds, then the next pack", at)
  else expect(not at, "he " .. kind .. ": waited for", at) end
end

-- "hold" far inside: the leader stays where he is, and nobody is sent to the door.
do
  start("Maldan", 1, { "Defensive Stance" })
  local h = include("data")
  members = {}
  for i = 2, 40 do members[i - 1] = { guid = "g" .. i, name = h.members[i] } end
  memory.begun, memory.run = true, { n = 1, at = 0 }
  on_input("hold")
  local door, moved = false, 0
  for tick = 1, 60 do
    memory.now = tick / 4
    for i = 2, 40 do on_message(h.members[i], "rh 409 1000 -500 -180 100 100 0 0 g" .. i .. " 90") end
    did = {}
    decide(look(tick, 1, { x = 1000, y = -500, z = -180 }))
    if done("move") then moved = moved + 1 end
    door = door or memory.phase == "door"
  end
  expect(not door and moved == 0, "hold far inside: stays there", tostring(memory.phase) .. " " .. moved)
  local fought
  for tick = 61, 90 do
    memory.now = tick / 4
    for i = 2, 40 do on_message(h.members[i], "rh 409 1000 -500 -180 100 100 0 0 g" .. i .. " 90") end
    local o = look(tick, 1, { x = 1000, y = -500, z = -180, in_combat = true })
    o.units = { foe(3, o.guid, 60000) }
    decide(o)
    door, fought = door or memory.phase == "door", fought or memory.phase == "fight"
  end
  expect(not door and fought, "a passing pack is fought there, nobody sent to the door", memory.phase)
  start("Maldan", 1, { "Defensive Stance" })
  h = include("data")
  members = {}
  for i = 2, 40 do members[i - 1] = { guid = "g" .. i, name = h.members[i] } end
  memory.begun, memory.run = true, { n = 1, at = 0 }
  on_input("hold")
  said = {}
  for tick = 1, 130 do
    memory.now = tick / 4
    for i = 2, 39 do on_message(h.members[i], "rh 409 " .. (i == 5 and 1150 or 1000) .. " -500 -180 100 100 " .. (i == 7 and 1 or 0) .. " 0 g" .. i .. " 90") end
    decide(look(tick, 1, { x = 1000, y = -500, z = -180 }))
  end
  local line
  for _, t in ipairs(said) do line = string.match(t, "ON HOLD, astray: (.*)") or line end
  expect(line and string.find(line, h.members[5] .. " 150 yards off", 1, true) and string.find(line, h.members[7] .. " dead at", 1, true) and string.find(line, h.members[40] .. " not heard from", 1, true)
         and not string.find(line, h.members[6], 1, true), "on hold the leader names the dead, the far and the silent", line)
end

-- Venoxis: a shooter in range and out of his reach stays and shoots.
do
  local function go_from(dist)
    follower("Malbel", 3, { "Steady Shot" })
    on_input("raid first")
    local moved = 0
    for tick = 1, 30 do
      memory.now = tick / 4
      on_message("maldan", "rs fight 309 -11990 -1691 32 f130000000000001 -11990 -1691 32 -11960 -1691 32 m1 maldan=f130000000000001")
      local him = foe(1, "m1", 213000, 14507)
      him.x, him.y, him.z, him.distance = -11990, -1691, 32, dist
      did = {}
      decide(look(tick, 3, { map = 309, x = -11990 + dist, y = -1691, z = 32, in_combat = true, units = { him } }))
      if done("move") then moved = moved + 1 end
    end
    return moved
  end
  expect(go_from(30) == 0, "a hunter at thirty yards stays")
  expect(go_from(15) > 0, "at fifteen goes out")
end

-- What each did with a boss's time is said once, when he is gone.
do
  follower("Maltok", 8, { "Frostbolt" })
  on_input("raid first")
  for tick = 1, 160 do
    memory.now = tick / 4
    on_message("maldan", "rs fight 309 -11990 -1691 32 f130000000000001 -11990 -1691 32 -11964 -1691 32 m1 maldan=f130000000000001")
    local him = foe(1, "m1", 213000, 14507)
    him.name, him.x, him.y, him.z, him.distance = "High Priest Venoxis", -11990, -1691, 32, 30
    decide(look(tick, 8, { map = 309, x = -11960, y = -1691, z = 32, in_combat = true, moving = tick <= 20, casting_spell = tick > 60 and 1 or nil, units = tick <= 80 and { him } or {} }))
  end
  local lines = {}
  for _, l in ipairs(said) do if string.find(l, "^HOURS") then lines[#lines + 1] = l end end
  expect(#lines == 1 and lines[1] == "HOURS High Priest Venoxis seconds=20 walking=25% casting=25%", "a boss's time is told once", table.concat(lines, "|"))
end

-- One who hangs over the leader is taunted from one side, and from the next when
-- not seen from there; one on the same floor is walked to.
for _, kind in ipairs({ "up", "blind", "level" }) do
  start("Maldan", 1, { "Defensive Stance", "Taunt" })
  local h = include("data")
  members = {}
  for i = 2, 40 do members[i - 1] = { guid = "g" .. i, name = h.members[i] } end
  include("raid/buffs").lacking = function() return 0 end
  memory.begun, memory.run = true, { n = 1, at = 0 }
  memory.phase, memory.since = "pull", 1
  local x, y, spots, off, last = 1000, -900, {}, 0, nil
  for tick = 2, 100 do
    memory.now = tick / 4
    for i = 2, 40 do on_message(h.members[i], "rh 409 1000 -900 -180 100 100 0 0 g" .. i .. " 90") end
    local her = foe(1, nil, 333000, h.instances.mc.stops[1].boss)
    her.x, her.y, her.z = kind == "level" and 1012 or 1001, -900, kind == "level" and -180 or -168
    her.distance = math.sqrt((her.x - x) ^ 2 + (her.y - y) ^ 2 + (her.z + 180) ^ 2)
    memory.pulling = her.guid
    memory.anchor, memory.behind = memory.anchor or { x = 1000, y = -900, z = -180 }, memory.behind or { x = 990, y = -900, z = -180 }
    did = {}
    decide(look(tick, 1, { x = x, y = y, units = { her }, presses = kind == "blind" and last and tick - last < 6 and { { spell = 2, stage = "failed", reason = 47, age = (tick - last) / 4 } } or {} }))
    if done("cast", "Taunt") then spots[#spots + 1] = { x, y } off, last = math.sqrt((x - her.x) ^ 2 + (y - her.y) ^ 2), tick end
    local m = done("move")
    if m then x, y = m[1], m[2] end
    if done("approach") then spots.walked = true end
  end
  if kind == "level" then expect(spots.walked and #spots == 0, "on our floor: walked to", #spots)
  else
    expect(#spots > 0 and off > 14 and off < 22 and not spots.walked, "she hangs over us: taunted from one side", #spots .. " " .. off)
    if kind == "blind" then
      local a, b = spots[1], spots[2]
      expect(b and (a[1] - b[1]) ^ 2 + (a[2] - b[2]) ^ 2 > 100, "not seen: from another side", #spots)
    end
  end
end

-- One who is led a long way: once he is awake his tank runs to our place, and calls nobody down.
for _, awake in ipairs({ false, true, "close", "foe" }) do
  -- Nine yards from us when he wakes, our place a hundred off; the last time as he is in play, a foe
  -- who looks at us, with us in a fight.
  local close = awake == "close" or awake == "foe"
  start("Maldan", 1, { "Defensive Stance", "Taunt", "Shield Wall" })
  local h = include("data")
  local st = h.instances.mc.stops[1]
  local was = { st.escort, st.stand }
  st.escort, st.stand = true, { x = 900, y = -900, z = -180 }
  members = {}
  for i = 2, 40 do members[i - 1] = { guid = "g" .. i, name = h.members[i] } end
  include("raid/buffs").lacking = function() return 0 end
  memory.begun, memory.run = true, { n = 1, at = 0 }
  memory.phase, memory.since = "pull", 1
  local ran, taunts, walls = nil, 0, 0
  for tick = 2, 40 do
    memory.now = tick / 4
    for i = 2, 40 do on_message(h.members[i], "rh 409 1000 -900 -180 100 100 0 0 g" .. i .. " 90") end
    local he = foe(1, nil, 333000, st.boss)
    he.x, he.y, he.z, he.distance = 1018, -900, -168, 21
    if close then he.x, he.z, he.distance = 1009, -180, 9 end
    if awake then he.target = awake == "foe" and "0000000000000001" or "f1" end
    if awake == "foe" then he.in_combat, he.on_group = true, true end
    memory.pulling = he.guid
    memory.anchor, memory.behind = memory.anchor or { x = 1000, y = -900, z = -180 }, memory.behind or { x = 990, y = -900, z = -180 }
    did = {}
    decide(look(tick, 1, { x = 1000, y = -900, units = { he }, in_combat = awake == "foe" }))
    local m = done("move")
    if m and m[1] < 990 and tick <= 30 then ran = m[1] end
    if done("cast", "Taunt") then taunts = taunts + 1 end
    if done("cast", "Shield Wall") then walls = walls + 1 end
    -- The last ten ticks: our place is fifty yards off.
    if tick == 30 and awake then expect(walls == (close and 1 or 0), close and "at arm's length the wall goes up at once" or "none yet", walls) st.stand = { x = 950, y = -900, z = -180 } end
  end
  if awake then expect(walls == 1, "near our place, with him behind us, the wall is up once", walls) walls = 0 st.stand = { x = 900, y = -900, z = -180 } end
  st.escort, st.stand = was[1], was[2]
  if awake == "foe" then   -- where he is led to is the crystals' part, not asked here
  elseif awake then expect(ran == 900 and taunts == 0, "awake, he is run from to our place", tostring(ran) .. " " .. taunts)
  else expect(not ran and taunts > 0, "asleep, he is woken first", tostring(ran) .. " " .. taunts) end
end

-- One no taunt holds, met before our place: the wall is up in the first two seconds, not after thirteen.
do
  start("Maldan", 1, { "Defensive Stance", "Shield Wall", "Last Stand" })
  local h = include("data")
  local st = h.instances.mc.stops[1]
  local was = { st.before, st.stand, st.careful, st.wait }
  st.before, st.stand, st.careful, st.wait = { x = 1000, y = -900, z = -180 }, { x = 1000, y = -900, z = -180 }, true, { x = 990, y = -930, z = -180 }
  members = {}
  for i = 2, 40 do members[i - 1] = { guid = "g" .. i, name = h.members[i] } end
  include("raid/buffs").lacking = function() return 0 end
  memory.begun, memory.run, memory.phase, memory.since = true, { n = 1, at = 0 }, "pull", 1
  local wall, stand
  for tick = 2, 80 do
    memory.now = tick / 4
    for i = 2, 40 do on_message(h.members[i], "rh 409 1000 -900 -180 100 100 0 0 g" .. i .. " 90") end
    local he = foe(1, "0000000000000001", 333000, st.boss)
    he.x, he.y, he.z, he.distance, he.in_combat, he.on_group = 1024, -900, -180, 4, true, true
    memory.pulling = he.guid
    memory.anchor, memory.behind = memory.anchor or { x = 1000, y = -900, z = -180 }, memory.behind or { x = 990, y = -900, z = -180 }
    did = {}
    decide(look(tick, 1, { x = 1020, y = -900, units = { he }, in_combat = true }))
    if done("cast", "Shield Wall") then wall = wall or tick end
    if done("cast", "Last Stand") then stand = stand or tick end
  end
  expect(wall and wall <= 10, "a careful boss met: the wall within two seconds", wall)
  expect(stand and stand >= 52 and stand <= 64, "and the last stand before his great blow", stand)
  st.before, st.stand, st.careful, st.wait = was[1], was[2], was[3], was[4]
end

-- One whose breath is a tank's death: the wall goes up as he draws it, not on taking him over; one thing a breath.
-- The second time as with every tank but the leader: at which stop we are is not known.
for _, at in ipairs({ 1, 2 }) do
  start("Maldan", 1, { "Defensive Stance", "Shield Wall", "Last Stand" })
  local h = include("data")
  local st = h.instances.mc.stops[at]
  local was = { st.before, st.stand, st.careful, st.wait, st.breath }
  st.before, st.stand, st.careful, st.wait, st.breath = { x = 1000, y = -900, z = -180 }, { x = 1000, y = -900, z = -180 }, true, { x = 990, y = -930, z = -180 }, 22539
  members = {}
  for i = 2, 40 do members[i - 1] = { guid = "g" .. i, name = h.members[i] } end
  include("raid/buffs").lacking = function() return 0 end
  memory.begun, memory.run, memory.phase, memory.since = true, { n = 1, at = 0 }, "fight", 1
  local pressed = {}
  for tick = 300, 420 do
    memory.now = tick / 4
    for i = 2, 40 do on_message(h.members[i], "rh 409 1000 -900 -180 100 100 0 0 g" .. i .. " 90") end
    local he = foe(1, "0000000000000001", 333000, st.boss)
    he.x, he.y, he.z, he.distance, he.in_combat, he.on_group = 1004, -900, -180, 4, true, true
    he.casting_spell = (tick >= 330 and tick < 338 or tick >= 400 and tick < 408) and 22539 or nil
    memory.stop = 1
    memory.met, memory.met_seen, memory.pulling = 1, tick - 1, he.guid
    memory.anchor, memory.behind = memory.anchor or { x = 1000, y = -900, z = -180 }, memory.behind or { x = 990, y = -930, z = -180 }
    did = {}
    decide(look(tick, 1, { x = 1000, y = -900, units = { he }, in_combat = true }))
    for _, n in ipairs({ "Shield Wall", "Last Stand" }) do if done("cast", n) then pressed[#pressed + 1] = tick end end
  end
  local ok = #pressed > 0
  for _, t in ipairs(pressed) do ok = ok and (t >= 330 and t < 338 or t >= 400 and t < 408) end
  expect(ok and pressed[1] < 338, "his breath drawn, the wall is raised, and not before (" .. at .. ")", table.concat(pressed, " "))
  expect(pressed[2] and pressed[2] >= 400 and #pressed == 2, "one thing for each breath (" .. at .. ")", table.concat(pressed, " "))
  st.before, st.stand, st.careful, st.wait, st.breath = was[1], was[2], was[3], was[4], was[5]
end

-- Small ones ended the pull and our leader walks into him: he is brought to his place all the same.
do
  start("Maldan", 1, { "Defensive Stance", "Shield Wall" })
  local h = include("data")
  local st = h.instances.mc.stops[1]
  local was, march = { st.before, st.stand, st.careful, st.wait }, st.march
  st.march = { x = 0, y = 0, z = -180, near = 1 }
  st.before, st.stand, st.careful, st.wait = { x = 1000, y = -900, z = -180 }, { x = 1000, y = -900, z = -180 }, true, { x = 990, y = -930, z = -180 }
  members = {}
  for i = 2, 40 do members[i - 1] = { guid = "g" .. i, name = h.members[i] } end
  include("raid/buffs").lacking = function() return 0 end
  memory.begun, memory.run, memory.phase, memory.since = true, { n = 1, at = 0 }, "walk", 1
  memory.stop, memory.home_to, memory.at_him = 1, true, 1
  for tick = 2, 6 do
    memory.now = tick / 4
    for i = 2, 40 do on_message(h.members[i], "rh 409 1000 -900 -180 100 100 0 0 g" .. i .. " 90") end
    local he = foe(1, "0000000000000001", 333000, st.boss)
    he.x, he.y, he.z, he.distance, he.in_combat, he.on_group = 1034, -900, -180, 4, true, true
    decide(look(tick, 1, { x = 1031, y = -900, units = { he }, in_combat = true }))
  end
  expect(memory.anchor and memory.anchor.x == 1000 and memory.behind and memory.behind.y == -930, "met short of his place, the place is still his", memory.anchor and memory.anchor.x)
  st.before, st.stand, st.careful, st.wait = was[1], was[2], was[3], was[4]
  st.march = march
end

-- A careful one is fetched: the first healer waits thirty-five yards from him, in reach of the meeting.
do
  follower("Malmir", 5, { "Greater Heal", "Renew" })
  local st = include("data").instances.mc.stops[1]
  local was = { st.before, st.careful, st.wait }
  st.before, st.careful, st.wait = { x = st.x, y = st.y - 50, z = st.z }, true, { x = st.x, y = st.y - 75, z = st.z }
  did = {}
  local he = foe(1, nil, 333000, st.boss)
  he.x, he.y, he.z, he.distance = st.x, st.y, st.z, 75
  local whelp = foe(2, "m1", 3000, 14022)
  whelp.distance = 40
  for tick = 1, 30 do
    memory.now = tick / 4
    on_message("maldan", string.format("rs pull 409 %.0f %.0f %.0f %s %.0f %.0f %.0f %.0f %.0f %.0f m1 none", st.x, st.y - 50, st.z, he.guid, st.x, st.y - 50, st.z, st.x, st.y - 75, st.z))
    decide(look(tick, 5, { map = 409, x = st.x, y = st.y - 75, z = st.z, units = { he, whelp } }))
  end
  local m = done("move")
  expect(m and math.abs(m[1] - st.x) < 1 and math.abs(m[2] - (st.y - 35)) < 1, "the first healer waits in reach of where he is met", m and m[1] .. " " .. m[2])
  st.before, st.careful, st.wait = was[1], was[2], was[3]
end

-- Vaelastrasz is fetched with Firemaw in sight a floor above: no healer sets out for a place of
-- Firemaw's. And held still by his tank, off his own place, he is struck once settled, not half a minute on.
do
  local D = include("data")
  local v
  for _, s in ipairs(D.instances.bwl.stops) do if s.boss == 13020 then v = s end end
  local function him_at(x, y, target, px, py)
    local him = foe(9, target, 999300, 13020)
    him.guid, him.max_health, him.x, him.y, him.z, him.reach = "vael", 3331000, x, y, v.z, 13
    him.distance = math.sqrt((x - px) ^ 2 + (y - py) ^ 2)
    return him
  end
  local function word(phase) on_message("maldan", string.format("rs %s 469 %.1f %.1f %.1f vael %.1f %.1f %.1f %.1f %.1f %.1f m1 maldan=vael", phase, v.stand.x, v.stand.y, v.z, v.stand.x, v.stand.y, v.z, v.wait.x, v.wait.y, v.z)) end
  follower("Malmir", 5, { "Greater Heal", "Renew" })
  did = {}
  local astray
  for tick = 1, 40 do
    memory.now = tick / 4
    word("pull")
    local above = foe(8, nil, 999300, 11983)
    above.guid, above.x, above.y, above.z, above.distance = "firemaw", -7534, -1036, 449, 70
    decide(look(tick, 5, { map = 469, x = v.wait.x, y = v.wait.y, z = v.z, units = { him_at(-7484, -1016, nil, v.wait.x, v.wait.y), above } }))
    local m = done("move")
    if m and (m[1] - v.wait.x) ^ 2 + (m[2] - v.wait.y) ^ 2 > 12 ^ 2 then astray = m[1] .. " " .. m[2] end
  end
  expect(not astray, "no healer sets out for another's place while he is fetched", astray)
  follower("Maltok", 8, { "Frostbolt" })
  local C = include("combat")
  local was, first = C.fight, nil
  C.fight = function() first = first or memory.now * 4 end
  for tick = 1, 100 do
    memory.now = tick / 4
    word("fight")
    decide(look(tick, 8, { map = 469, in_combat = true, x = v.wait.x, y = v.wait.y, z = v.z, units = { him_at(v.stand.x - 1, v.stand.y + 15, "m1", v.wait.x, v.wait.y) } }))
  end
  expect(first and first <= 45, "held still off his place, he is struck once settled", first)
  C.fight = was
end

-- Held and let go again below the ramp of Blackwing Lair: gathered at the way in, not at the top of
-- the ramp, whose pack may live. Set down at the top, the place is there.
for _, at in ipairs({ { x = -7495, y = -996, z = 408.6, up = false }, { x = -7505, y = -965, z = 424, up = true } }) do
  follower("Maldan", 1, {})
  on_input("place bwl")
  local D = include("data").instances.bwl
  did = {}
  for tick = 1, 500 do
    memory.now = tick / 4
    for i = 2, 40 do on_message(include("data").members[i], string.format("rh 469 %.0f %.0f %.0f 100 100 0 0 g%d 90", at.x, at.y, at.z, i)) end
    decide(look(tick, 1, { map = 469, x = at.x, y = at.y, z = at.z, units = {} }))
  end
  local m = done("move")      -- (from the room below only after two minutes: `stranded`)
  local to = at.up and D.arrive_too or D.arrive
  expect(m and (m[1] - to.x) ^ 2 + (m[2] - to.y) ^ 2 < 19 ^ 2, at.up and "set down at the top of the ramp we gather there" or "from the room below we gather at the way in", m and m[1] .. " " .. m[2])
end

-- Told "pull" in the room below the ramp, some still without a buff: nobody walks off to gather first.
-- And a boss who lies dead in a crowd, not among the twenty-four shown, is known dead.
do
  follower("Maldan", 1, {})
  on_input("place bwl") on_input("pull")
  local walked
  for tick = 1, 60 do
    memory.now = tick / 4
    if memory.begun then break end
    for i = 2, 40 do on_message(include("data").members[i], string.format("rh 469 -7495 -996 408.6 100 100 0 0 g%d 90", i)) end
    did = {}
    decide(look(tick, 1, { map = 469, x = -7505, y = -965, z = 424, units = {} }))
    walked = walked or done("move")
  end
  expect(not walked, "told pull, we begin from where we are", walked and walked[1])
  follower("Maldan", 1, {})
  on_input("place bwl") on_input("stop 4") on_input("unbuffed") on_input("pull")
  local st = include("data").instances.bwl.stops[4]
  said = {}
  rawset(wb, "foes", function() return { { guid = "lord", entry = st.boss, x = st.x, y = st.y, z = st.z, distance = 13, health = 0, max_health = 916025, dead = true, hostile = true } } end)
  for tick = 1, 40 do
    memory.now = tick / 4
    for i = 2, 40 do on_message(include("data").members[i], string.format("rh 469 %.0f %.0f %.0f 100 100 0 0 g%d 90", st.x, st.y, st.z, i)) end
    decide(look(tick, 1, { map = 469, x = st.x, y = st.y + 13, z = st.z, units = {} }))
  end
  rawset(wb, "foes", nil)
  expect(string.find(table.concat(said, "|"), "boss down Broodlord", 1, true) and memory.run.down[st.boss], "dead in a crowd, out of the twenty-four shown, he is known dead", table.concat(said, "|"))
end

-- Set upon by one we never pulled, tanks holding him out of the leader's sight: the fight is not over.
for _, way in ipairs({ "none", "fight", "ready", "walk" }) do
  local held = way ~= "none"
  start("Maldan", 1, { "Defensive Stance", "Taunt" })
  local h = include("data")
  members = {}
  for i = 2, 40 do members[i - 1] = { guid = "g" .. i, name = h.members[i] } end
  include("raid/buffs").lacking = function() return 0 end
  memory.begun, memory.run, memory.stop = true, { n = 1, at = 0 }, 1
  memory.phase, memory.since, memory.fighting = held and way or "fight", 1, (not held or way == "fight") and 0 or nil
  local was = rawget(wb, "foes")
  local u = foe(1, "g5", 61503, 15355)
  u.x, u.y, u.z, u.distance, u.in_combat = 1070, -900, -180, 70, true
  wb.foes = function() return held and { u } or {} end
  local to
  for tick = 2, 14 do
    memory.now = tick / 4
    for i = 2, 40 do on_message(h.members[i], "rh 409 1000 -900 -180 100 100 0 0 g" .. i .. " 90") end
    did = {}
    decide(look(tick, 1, { x = 1000, y = -900, units = {} }))
    local m = done("move")
    if m and m[1] == 1070 then to = m[1] end
  end
  wb.foes = was
  if held then expect(to == 1070 and memory.fighting, "one who set upon us and is held out of sight is gone to", tostring(to))
  else expect(not to and not memory.fighting, "with none left the fight is over", tostring(to)) end
end

-- One who is led a long way is woken with a shot from where he is in sight, and walked up to if that fails.
for _, seen in ipairs({ true, false }) do
  start("Maldan", 1, { "Defensive Stance", "Taunt", "Shoot", "Throw" })
  local h = include("data")
  local st = h.instances.mc.stops[1]
  local was = { st.escort, st.stand }
  st.escort, st.stand = true, { x = 900, y = -900, z = -180 }
  members = {}
  for i = 2, 40 do members[i - 1] = { guid = "g" .. i, name = h.members[i] } end
  include("raid/buffs").lacking = function() return 0 end
  memory.begun, memory.run, memory.stop = true, { n = 1, at = 0 }, 1
  memory.phase, memory.since = "pull", 1
  local sight = rawget(wb, "sight")
  rawset(wb, "sight", function() return seen end)
  local shots, early, late = 0, false, false
  for tick = 2, 40 do
    memory.now = tick / 4
    for i = 2, 40 do on_message(h.members[i], "rh 409 1000 -900 -180 100 100 0 0 g" .. i .. " 90") end
    local he = foe(1, nil, 333000, st.boss)
    he.x, he.y, he.z, he.distance = 1026, -900, -180, 26
    memory.pulling = he.guid
    memory.anchor, memory.behind = memory.anchor or { x = 1000, y = -900, z = -180 }, memory.behind or { x = 990, y = -900, z = -180 }
    did = {}
    decide(look(tick, 1, { x = 1000, y = -900, units = { he } }))
    if done("cast", "Shoot") or done("cast", "Throw") then shots = shots + 1 end
    if done("approach") then if tick < 24 then early = true else late = true end end
  end
  rawset(wb, "sight", sight)
  st.escort, st.stand = was[1], was[2]
  if seen then expect(shots >= 2 and not early and late, "in sight at 26 yards: shot at first, then walked up to", shots .. " " .. tostring(early) .. " " .. tostring(late))
  else expect(shots == 0 and early, "not in sight: walked up to", shots .. " " .. tostring(early)) end
end

-- On the road to one who is led a long way all are as ready as for a boss: buffs, and a healer's mana.
for _, c in ipairs({ { true, 0.5, 100 }, { true, 0, 80 }, { true, 0, 100 }, { false, 0.5, 100 }, { false, 0, 80 } }) do
  start("Maldan", 1, { "Defensive Stance", "Taunt" })
  local h = include("data")
  local st = h.instances.mc.stops[1]
  local was = st.escort
  st.escort = c[1] or nil
  members = {}
  for i = 2, 40 do members[i - 1] = { guid = "g" .. i, name = h.members[i] } end
  include("raid/buffs").lacking = function() return c[2] end
  memory.begun, memory.run, memory.stop = true, { n = 1, at = 0 }, 1
  memory.phase, memory.since = "walk", 1
  local walked = 0
  for tick = 2, 14 do
    memory.now = tick / 4
    for i = 2, 40 do on_message(h.members[i], "rh 409 1000 -900 -180 100 " .. c[3] .. " 0 0 g" .. i .. " 90") end
    did = {}
    decide(look(tick, 1, { x = 1000, y = -900, units = {} }))
    if done("move") then walked = walked + 1 end
  end
  st.escort = was
  local go = not c[1] or c[2] == 0 and c[3] == 100
  expect((walked > 0) == go, "on that road only when all are ready", string.format("escort %s, lacking %.1f, mana %d: walked %d", tostring(c[1]), c[2], c[3], walked))
end

-- On the road to one who is led a long way, the leader's wall is not spent on a Guardian.
for _, led in ipairs({ false, true }) do
  start("Maldan", 1, { "Defensive Stance", "Taunt", "Shield Wall" })
  local h = include("data")
  local st = h.instances.mc.stops[1]
  local was = st.escort
  st.escort = led or nil
  members = {}
  for i = 2, 40 do members[i - 1] = { guid = "g" .. i, name = h.members[i] } end
  include("raid/buffs").lacking = function() return 0 end
  memory.begun, memory.run, memory.stop = true, { n = 1, at = 0 }, 1
  memory.phase, memory.since = "pull", 1
  local walls = 0
  for tick = 2, 40 do
    memory.now = tick / 4
    for i = 2, 40 do on_message(h.members[i], "rh 409 1000 -900 -180 100 100 0 0 g" .. i .. " 90") end
    local u = foe(1, "0000000000000001", 61503, 15355)
    u.x, u.y, u.z, u.distance = 1003, -900, -180, 3
    memory.pulling = u.guid
    memory.anchor, memory.behind = memory.anchor or { x = 960, y = -900, z = -180 }, memory.behind or { x = 940, y = -900, z = -180 }
    did = {}
    decide(look(tick, 1, { in_combat = true, x = 1000, y = -900, units = { u } }))
    if done("cast", "Shield Wall") then walls = walls + 1 end
  end
  st.escort = was
  if led then expect(walls == 0, "the wall is kept for the one who is led", walls)
  else expect(walls > 0, "else a Guardian is met with the wall", walls) end
end

-- One who is walked from place to place: his tank follows him, and is not kept at our place.
for _, led in ipairs({ false, true }) do
  start("Maldan", 1, { "Defensive Stance", "Taunt" })
  local h = include("data")
  local st = h.instances.mc.stops[1]
  local was = { st.escort, st.from }
  st.escort, st.from = led or nil, nil
  members = {}
  for i = 2, 40 do members[i - 1] = { guid = "g" .. i, name = h.members[i] } end
  include("raid/buffs").lacking = function() return 0 end
  memory.begun, memory.run = true, { n = 1, at = 0 }
  memory.phase, memory.since, memory.fighting = "fight", 1, 1
  local back = false
  for tick = 2, 24 do
    memory.now = tick / 4
    for i = 2, 40 do on_message(h.members[i], "rh 409 1040 -900 -180 100 100 0 0 g" .. i .. " 90") end
    local he = foe(1, "g2", 333000, st.boss)
    he.x, he.y, he.z, he.distance = 1048, -900, -180, 8
    memory.anchor, memory.behind = { x = 1000, y = -900, z = -180 }, { x = 990, y = -900, z = -180 }
    memory.holds = { [he.guid] = "maldan" }
    did = {}
    decide(look(tick, 1, { x = 1040, y = -900, in_combat = true, units = { he } }))
    local m = done("move")
    if m and m[1] < 1030 then back = true end
  end
  st.escort, st.from = was[1], was[2]
  if led then expect(not back, "one who is walked is followed by his tank")
  else expect(back, "any other is brought back to our place") end
end

-- The crystals' boss comes down after his tank: until that tank is struck a healer goes before them to
-- where he is met, not up to the tank, however far off; struck, it stands and heals.
do
  follower("Malmir", 5, { "Greater Heal", "Flash Heal", "Power Word: Shield" })
  local st = include("data").instances.mc.stops[1]
  local was, place = st.ruins, st.stand
  st.ruins, st.stand = "crystals", { x = 960, y = -900, z = -180 }
  members = { { guid = "m1", name = "Maldan" }, { guid = "0000000000000001", name = "Malmir" } }
  local ahead, back, healed, late, shield, big = 0, false, false, false, nil, nil
  for tick = 80, 150 do
    memory.now = tick / 4
    on_message("maldan", "rs pull 409 1036 -900 -180 f130000000000001 1000 -900 -180 1000 -900 -180 m1 maldan=f130000000000001")
    local he = foe(1, "m1", 333000, st.boss)
    he.in_combat, he.distance, he.x = true, 50, 1050
    local maldan = { guid = "m1", name = "Maldan", class = 1, x = 1036, y = -900, z = -180, distance = 36, health = tick < 130 and 6800 or 3000, max_health = 6800, is_player = true, hostile = false }
    if tick >= 130 then maldan.x, maldan.distance = 1020, 20 he.health = he.max_health - 200 end      -- the tank's own first blow
    did = {}
    decide(look(tick, 5, { units = tick < 100 and {} or { he, maldan }, in_combat = tick >= 100 }))
    local heal, m = done("cast", "Greater Heal") or done("cast", "Flash Heal"), done("move")
    if tick >= 101 and tick < 130 then
      if m and m[1] < 1000 then ahead = ahead + 1 elseif m or done("approach") then back = true end
      if heal then healed = true end
    elseif tick >= 130 and heal then late = true big = big or tick end
    if done("cast", "Power Word: Shield") then shield = shield or tick end
  end
  st.ruins, st.stand = was, place
  expect(ahead > 0 and not back and not healed, "he comes after his tank: a healer goes before them", string.format("%d %s %s", ahead, tostring(back), tostring(healed)))
  expect(late, "his tank struck: it heals", late)
  expect(shield and shield >= 130 and shield <= 132 and big and shield < big, "and a shield first, at that blow and not before", tostring(shield) .. " " .. tostring(big))
end
-- Their boss just awake: five seconds without a heal but a shield, unless one is under two fifths.
for _, case in ipairs({ { 0.6, false }, { 0.3, true }, { 0.6, false, "whole" } }) do
  follower("Malmir", 5, { "Greater Heal", "Flash Heal", "Power Word: Shield" })
  local st = include("data").instances.mc.stops[1]
  local was = st.ruins
  st.ruins = "crystals"
  members = { { guid = "m1", name = "Maldan" }, { guid = "0000000000000001", name = "Malmir" } }
  local first, later, shield
  for tick = 80, 135 do
    memory.now = tick / 4
    order("fight", "f130000000000001")
    local he = foe(1, "m1", 333000, st.boss)
    he.in_combat, he.distance, he.x = true, 20, 1020
    if not case[3] then he.health = he.max_health - 1 end
    local maldan = { guid = "m1", name = "Maldan", class = 1, x = 1010, y = -900, z = -180, distance = 10, health = 6800 * case[1], max_health = 6800, is_player = true, hostile = false }
    did = {}
    decide(look(tick, 5, { units = tick < 100 and {} or { he, maldan }, in_combat = tick >= 100 }))
    local heal = done("cast", "Greater Heal") or done("cast", "Flash Heal")
    if done("cast", "Power Word: Shield") and tick >= 100 and tick < 120 then shield = true end
    if heal and tick >= 100 and tick < 120 then first = true elseif heal and tick >= 120 then later = true end
  end
  st.ruins = was
  expect((first or false) == case[2], "just awake, his tank at " .. case[1] .. " of his health: heals " .. tostring(case[2]), tostring(first))
  expect(later, "and after it he is healed", later)
  if case[3] then expect(not shield, "nobody has struck him yet: no shield either", shield)
  elseif not case[2] then expect(shield, "a shield he may have at once", shield) end
end

-- Thrown out of the crystals' boss's fight by his stomp (out of combat, he beyond our own reach): one
-- who was in it goes on with it; one who was not, or with him not fighting, does not.
for _, case in ipairs({ { true, true, true }, { false, true, false }, { true, false, false } }) do
  follower("Hoxbel", 1, { "Mortal Strike" })
  local st = include("data").instances.mc.stops[1]
  local was, keep = st.ruins, rawget(wb, "foes")
  st.ruins = "crystals"
  local ran, old = 0, include("raid/ruins").run
  include("raid/ruins").run = function() ran = ran + 1 return true end
  local he = foe(82, "m1", 200000, st.boss)
  he.in_combat = case[2]
  wb.foes = function(r) return r >= 82 and { he } or {} end
  if case[1] then memory.his_fight = he.guid end
  for tick = 1, 40 do memory.now = tick / 4 order("fight", he.guid) decide(look(tick, 1, { in_combat = false })) end
  include("raid/ruins").run, wb.foes, st.ruins = old, keep, was
  expect((ran > 0) == case[3], "thrown out of the crystals' fight", string.format("was in it %s, he fights %s: %d", tostring(case[1]), tostring(case[2]), ran))
end
-- With a Guardian alive on a way between the crystals their boss is not pulled: we go to that one.
for _, alive in ipairs({ true, false }) do
  start("Maldan", 1, { "Defensive Stance", "Taunt" })
  local h = include("data")
  local st = h.instances.mc.stops[1]
  local was = { st.ruins, st.stand }
  st.ruins, st.stand = "crystals", { x = -9407, y = 1960, z = -180 }
  members = {}
  for i = 2, 40 do members[i - 1] = { guid = "g" .. i, name = h.members[i] } end
  include("raid/buffs").lacking = function() return 0 end
  memory.begun, memory.run = true, { n = 1, at = 0 }
  memory.phase, memory.since = "ready", 1
  local keep = rawget(wb, "foes")
  local g = { guid = "f77", entry = 15355, name = "Anubisath Guardian", x = -9280, y = 1890, z = -180, health = 60000, max_health = 60000, hostile = true, distance = 119 }
  wb.foes = function(r) return alive and r >= 119 and { g } or {} end
  local went, pulled = nil, false
  for tick = 2, 60 do
    memory.now = tick / 4
    for i = 2, 40 do on_message(h.members[i], "rh 409 -9388 1940 -180 100 100 0 0 g" .. i .. " 90") end
    local he = foe(1, nil, 333000, st.boss)
    he.x, he.y, he.z, he.distance = -9420, 1950, -180, 33
    did = {}
    decide(look(tick, 1, { x = -9388, y = 1940, units = { he } }))
    local m = done("move")
    if m and m[1] == -9280 then went = m[1] end
    if memory.phase == "pull" then pulled = true end
  end
  wb.foes, st.ruins, st.stand = keep, was[1], was[2]
  if alive then expect(went and not pulled, "a Guardian on the runner's way is gone to first", tostring(went) .. " " .. tostring(pulled))
  else expect(pulled and not went, "none there: he is pulled", tostring(went) .. " " .. tostring(pulled)) end
end

-- With one of ours far behind a Guardian is not gone up to: a minute waited, then back towards that one.
do
  start("Maldan", 1, { "Defensive Stance", "Taunt" })
  local h = include("data")
  local st = h.instances.mc.stops[1]
  local was = { st.ruins, st.stand }
  st.ruins, st.stand = "crystals", { x = -9407, y = 1960, z = -180 }
  members = {}
  for i = 2, 39 do members[i - 1] = { guid = "g" .. i, name = h.members[i] } end
  include("raid/buffs").lacking = function() return 0 end
  memory.begun, memory.run = true, { n = 1, at = 0 }
  memory.phase, memory.since = "ready", 1
  local keep = rawget(wb, "foes")
  local g = { guid = "f77", entry = 15355, name = "Anubisath Guardian", x = -9280, y = 1890, z = -180, health = 60000, max_health = 60000, hostile = true, distance = 119 }
  wb.foes = function(r) return r >= 119 and { g } or {} end
  local up, back, joined
  for tick = 1200, 2100 do
    memory.now = tick / 4
    -- The fortieth is of the other half, on another map: never waited for.
    for i = 2, 40 do on_message(h.members[i], string.format("rh %d %d 1940 -180 100 100 0 0 g%d 90", i == 40 and 0 or 409, i == 5 and tick < 2000 and -9000 or -9388, i)) end
    local he = foe(1, nil, 333000, st.boss)
    he.x, he.y, he.z, he.distance = -9420, 1950, -180, 33
    did = {}
    decide(look(tick, 1, { x = -9388, y = 1940, units = { he } }))
    local m = done("move")
    if m and m[1] == -9280 then if tick < 1900 then up = up or tick else joined = true end end
    if m and m[1] == -9000 then back = back or tick end
  end
  wb.foes, st.ruins, st.stand = keep, was[1], was[2]
  expect(back, "one far behind: we go back towards them", tostring(back))
  expect(not up or up >= 1200 + 720, "and not up to the Guardian meanwhile", tostring(up))
  expect(joined, "all here: gone up to", tostring(joined))
end

-- Two of them near each other: waited for at ninety yards, and gone to when they have parted or after a while.
for _, apart in ipairs({ 40, 150 }) do
  start("Maldan", 1, { "Defensive Stance", "Taunt" })
  local h = include("data")
  local st = h.instances.mc.stops[1]
  local was = { st.ruins, st.stand }
  st.ruins, st.stand = "crystals", { x = -9407, y = 1960, z = -180 }
  members = {}
  for i = 2, 40 do members[i - 1] = { guid = "g" .. i, name = h.members[i] } end
  include("raid/buffs").lacking = function() return 0 end
  memory.begun, memory.run = true, { n = 1, at = 0 }
  memory.phase, memory.since = "ready", 1
  local keep = rawget(wb, "foes")
  local function one(guid, x) return { guid = guid, entry = 15355, name = "Anubisath Guardian", x = x, y = 1940, z = -180, health = 60000, max_health = 60000, hostile = true, distance = x + 9388 } end
  wb.foes = function(r) return r >= 200 and { one("f77", -9300), one("f78", -9300 + apart) } or {} end
  local early, late
  for tick = 2, 420 do
    memory.now = tick / 4
    for i = 2, 40 do on_message(h.members[i], "rh 409 -9388 1940 -180 100 100 0 0 g" .. i .. " 90") end
    local he = foe(1, nil, 333000, st.boss)
    he.x, he.y, he.z, he.distance = -9420, 1950, -180, 33
    did = {}
    decide(look(tick, 1, { x = -9388, y = 1940, units = { he } }))
    local m = done("move")
    if m and m[1] == -9300 then if tick < 340 then early = true else late = true end end
  end
  wb.foes, st.ruins, st.stand = keep, was[1], was[2]
  if apart < 100 then expect(not early and late, "a second near it: not gone up to for a minute and a half, then all the same", tostring(early) .. " " .. tostring(late))
  else expect(early, "the second far from it: gone to at once", tostring(early)) end
end

-- And one that is seen only from further in: the leader goes there and looks before the pull, once.
for _, alive in ipairs({ true, false }) do
  start("Maldan", 1, { "Defensive Stance", "Taunt" })
  local h = include("data")
  local st = h.instances.mc.stops[1]
  local was = { st.ruins, st.stand, st.look }
  st.ruins, st.stand, st.look = "crystals", { x = -9407, y = 1960, z = -180 }, { x = -9406, y = 1880, z = -180 }
  members = {}
  for i = 2, 40 do members[i - 1] = { guid = "g" .. i, name = h.members[i] } end
  include("raid/buffs").lacking = function() return 0 end
  memory.begun, memory.run = true, { n = 1, at = 0 }
  memory.phase, memory.since = "ready", 1
  local keep = rawget(wb, "foes")
  local x, y, looked, went, pulled = -9388, 1940, false, nil, false
  local g = { guid = "f77", entry = 15355, name = "Anubisath Guardian", x = -9300, y = 1760, z = -180, health = 60000, max_health = 60000 }
  wb.foes = function(r) return alive and r >= 119 and y < 1900 and { g } or {} end
  for tick = 2, 90 do
    memory.now = tick / 4
    for i = 2, 40 do on_message(h.members[i], string.format("rh 409 %d %d -180 100 100 0 0 g%d 90", x, y, i)) end
    local he = foe(1, nil, 333000, st.boss)
    he.x, he.y, he.z, he.distance = -9420, 1950, -180, 33
    did = {}
    decide(look(tick, 1, { x = x, y = y, units = y > 1900 and { he } or {} }))
    local m = done("move")
    if m and m[1] == -9406 then looked, x, y = true, -9406, 1880 end
    if m and m[1] == -9300 then went = m[1] end
    if memory.route_looked and not went then x, y = -9388, 1940 end
    if memory.phase == "pull" then pulled = true end
  end
  wb.foes, st.ruins, st.stand, st.look = keep, was[1], was[2], was[3]
  if alive then expect(looked and went and not pulled, "a Guardian seen from further in is gone to before the pull", tostring(looked) .. " " .. tostring(went) .. " " .. tostring(pulled))
  else expect(looked and pulled and not went, "looked, and none there: he is pulled", tostring(looked) .. " " .. tostring(went) .. " " .. tostring(pulled)) end
end

-- The ground burns on after the fight: off it. One blow, or one who is well, is no reason.
do
  local function scene(blows)
    follower("Malmir", 5, { "Flash Heal" })
    local hp, moved = 3400, false
    for tick = 1, 40 do
      memory.now = tick / 4 order("ready", "none")
      if blows[tick] then hp = hp - 700 end
      did = {}
      decide(look(tick, 5, { health = hp, max_health = 3400 }))
      moved = moved or done("move") ~= nil
    end
    return moved
  end
  expect(scene({ [20] = true, [24] = true }), "burnt twice after the fight: off that spot")
  expect(not scene({ [20] = true }), "one blow moves nobody")
  expect(not scene({}), "and none")
end

-- Not fetched in half a minute: those beside it are left alone too, others are not.
do
  start("Maldan", 1, { "Defensive Stance" })
  local h = include("data")
  members = {}
  for i = 2, 40 do members[i - 1] = { guid = "g" .. i, name = h.members[i] } end
  include("raid/buffs").lacking = function() return 0 end
  memory.begun, memory.run, memory.phase, memory.since, memory.pulling = true, { n = 1, at = 0 }, "pull", 1, "f130000000000001"
  memory.anchor, memory.behind = { x = 1000, y = -900, z = -180 }, { x = 990, y = -900, z = -180 }
  local pulled = {}
  for tick = 100, 220 do
    memory.now = tick / 4
    for i = 2, 40 do on_message(h.members[i], "rh 409 1000 -900 -180 100 100 0 0 g" .. i .. " 90") end
    local a, b, c = foe(1, nil, 5000, 11661), foe(2, nil, 5000, 11661), foe(3, nil, 5000, 11661)
    a.guid, b.guid, c.guid = "f130000000000001", "f130000000000002", "f130000000000003"
    a.x, a.distance, b.x, b.distance = 1041, 41, 1043, 43
    c.x, c.distance = 958, 42
    decide(look(tick, 1, { units = { a, b, c } }))
    if memory.pulling then pulled[memory.pulling] = true end
  end
  expect(memory.skip and (memory.skip["f130000000000002"] or 0) > 2000 and not (memory.skip["f130000000000003"] and memory.skip["f130000000000003"] > 2000), "its neighbour is left alone, the one across is not", tostring(memory.skip and memory.skip["f130000000000002"]))
  expect(pulled["f130000000000003"] and not pulled["f130000000000002"], "and the next pull is the one across")
end

-- Left behind on a spot no way leads from: a step aside, then another way.
do
  local function scene(gap, rooted)
    follower("Malmir", 5, { "Flash Heal" })
    local steps = {}
    for tick = 1, 160 do
      memory.now = tick / 4 order("ready", "none")
      did = {}
      decide(look(tick, 5, { x = 1000 + gap, rooted = rooted }))
      local m = done("move")
      if m then local d = math.sqrt((m[1] - 1000 - gap) ^ 2 + (m[2] + 900) ^ 2) if math.abs(d - 10) < 0.1 then steps[string.format("%.0f %.0f", m[1], m[2])] = true end end
    end
    local n = 0
    for _ in pairs(steps) do n = n + 1 end
    return n
  end
  expect(scene(50) >= 2, "left behind: steps aside, each time another way", scene(50))
  expect(scene(5) == 0, "beside the leader: none", scene(5))
  expect(scene(50, true) == 0, "rooted: no step, it is told")
end

-- On a mount: down at a fight, a refusal or a stand; not while riding.
do
  local down = 0
  local function scene(o)
    follower("Malmir", 5, { "Flash Heal" })
    down = 0
    wb.mounted = function() return true end
    wb.dismount = function() down = down + 1 return true end
    for tick = 1, 40 do memory.now = tick / 4 order("ready", "none") decide(look(tick, 5, o)) end
    return down
  end
  expect(scene({ moving = true }) == 0, "riding on: stays up", scene({ moving = true }))
  expect(scene({ moving = true, in_combat = true }) >= 1, "in a fight: down", scene({ moving = true, in_combat = true }))
  local refused = { moving = true, presses = { { id = 1, spell = 0, stage = "failed", reason = 64, age = 0.2 } } }
  expect(scene(refused) >= 1, "a press refused for it: down", scene(refused))
  wb.mounted, wb.dismount = nil, nil
end

-- Those behind: once stopped for, they come well up before the leader goes on.
do
  follower("Maldan", 1, {})
  local h = include("data")
  memory.begun, memory.stop, memory.run = true, 5, { n = 1, at = 0 }
  members = {}
  for i = 2, 40 do members[i - 1] = { guid = "g" .. i, name = h.members[i] } end
  local function scene(from, to, gap)
    for tick = from, to do
      memory.now = tick / 4
      for i = 2, 40 do on_message(h.members[i], string.format("rh 409 %d -900 -180 100 100 0 0 g%d 90", i == 5 and 1000 + gap or 1000, i)) end
      decide(look(tick, 1, { units = {} }))
    end
    return memory.phase
  end
  scene(1, 30, 0)
  expect(scene(31, 60, 44) == "walk", "44 yards behind: on he goes", memory.phase)
  expect(scene(61, 80, 47) == "ready", "47: he stops", memory.phase)
  expect(scene(81, 100, 40) == "ready", "and still at 40", memory.phase)
  expect(scene(101, 130, 20) == "walk", "well up: on", memory.phase)

  -- Arlokk and her panthers without end: she, until four of them are up.
  h.instances.mc.stops[#h.instances.mc.stops + 1] = { boss = 14515, name = "Arlokk", small = { [15101] = true }, x = 0, y = 0, z = 0 }
  local function chosen(n)
    memory.target, memory.phase = nil, "fight"
    local units = { foe(1, ME, 300000, 14515) }
    for i = 2, n + 1 do units[i] = foe(i, "g3", 6000, 15101) end
    for tick = 131, 150 do memory.now = tick / 4 decide(look(tick, 1, { in_combat = true, units = units })) end
    return memory.target
  end
  expect(chosen(2) == "f130000000000001", "two panthers: Arlokk", memory.target)
  expect(chosen(5) ~= "f130000000000001", "five: the panthers", memory.target)
  table.remove(h.instances.mc.stops)
end

-- Jin'do's shades: whoever sees one strikes it, whatever the leader's target.
for _, case in ipairs({ { "Maltok", 8, true }, { "Malmir", 5, false } }) do
  follower(case[1], case[2], { "Frostbolt", "Flash Heal" })
  local hit = {}
  include("combat").fight = function(_, u) hit[u.guid] = true end
  for tick = 1, 30 do
    memory.now = tick / 4
    order("fight", "f130000000000001")
    decide(look(tick, case[2], { in_combat = true, units = { foe(1, "m1", 300000, 11380), foe(2, ME, 3000, 14986) } }))
  end
  expect((hit["f130000000000002"] or false) == case[3], case[3] and "its shade is its own to kill" or "a healer heals on")
end

-- Where nothing burns the tanks wear stamina, not fire resistance; no one else changes.
do
  local was = { somebody = "Fire Resistance Aura" }
  local function dressed(name, class, aura)
    follower(name, class, {})
    include("data").instances.mc.aura = aura
    local worn = {}
    wb.items = function() return { { entry = 12905, guid = "fire", worn = true, slot = 14, count = 1 }, { entry = 13397, guid = "cape", count = 1, slot = 24 },
      { entry = 17982, guid = "core", count = 1, slot = 25 }, { entry = 13373, guid = "band", count = 1, slot = 26 } } end
    wb.equip = function(g, slot) worn[#worn + 1] = g .. slot return true end
    for tick = 1, 60 do memory.now = tick / 4 order("ready", "none") decide(look(tick, class, { units = {} })) end
    return table.concat(worn, " ")
  end
  expect(string.find(dressed("Vendan", 1, {}), "^cape14") and not string.find(dressed("Vendan", 1, {}), "core"), "no fire: the cape", dressed("Vendan", 1, {}))
  expect(string.find(dressed("Vendan", 1, was), "core10"), "fire: the core", dressed("Vendan", 1, was))
  expect(dressed("Maltok", 8, {}) == "", "a mage: nothing", dressed("Maltok", 8, {}))
end
-- The Onyxia Scale Cloak: on inside Blackwing Lair, our own again outside it, whatever we had on.
do
  local names, facts = { fire = "Wildfire Cape", purple = "Cloak of Draconic Might", onyxia = "Onyxia Scale Cloak", worse = "a cape" }, wb.item
  local on, changes
  local held = { fire = { 12905, 3, 56 }, purple = { 19436, 4, 70 }, onyxia = { 15138, 3, 60 }, worse = { 999, 2, 30 } }
  local function walk(name, class, bags, from, to, map, over)
    for tick = from, to do
      memory.now = tick / 4
      order("ready", "none")
      wb.items = function()
        local list = {}
        for i, g in ipairs(bags) do list[i] = { entry = held[g][1], guid = g, name = names[g], quality = held[g][2], inventory_type = 16, required_level = 55, count = 1, worn = on == g, bag = 255, slot = on == g and 14 or 23 + i } end
        return list
      end
      wb.item = function(e)
        for g, h in pairs(held) do if h[1] == e then return { name = names[g], class = 4, subclass = 1, inventory_type = 16, quality = h[2], item_level = h[3], required_level = 55, armor = h[3], stats = { [7] = h[3] } } end end
        return facts(e)
      end
      wb.equip = function(g) on = g changes = changes + 1 return true end
      local o = look(tick, class, { units = {}, map = map })
      for k, v in pairs(over or {}) do o[k] = v end
      decide(o)
    end
    return on .. " " .. changes
  end
  local here = 469
  for _, own in ipairs({ "fire", "purple" }) do
    follower("Nordan", 11, {})
    memory.instance = "bwl"
    on, changes = own, 0
    local got = walk("Nordan", 11, { own, "onyxia", "worse" }, 1, 80, here, { in_combat = true })
    expect(got == own .. " 0", "in a fight nothing is changed", got)
    got = walk("Nordan", 11, { own, "onyxia", "worse" }, 81, 400, here)
    expect(got == "onyxia 1", "inside: the cloak goes on once and stays, over " .. own, got)
    got = walk("Nordan", 11, { own, "onyxia", "worse" }, 401, 720, 0)
    expect(got == own .. " 2", "outside: our own again, once", got)
    memory.cloak_own, on, changes = nil, "onyxia", 0
    got = walk("Nordan", 11, { "worse", own, "onyxia" }, 721, 800, 0)
    expect(got == own .. " 1", "forgotten which it was: the best we hold", got)
    on, changes = own, 0
    got = walk("Nordan", 11, { own, "worse" }, 801, 900, here)
    expect(got == own .. " 0", "who carries none keeps his own", got)
  end
  wb.item = facts
end
-- What his breath did to us is counted: the cloak, the burn, and the lowest health.
do
  local cloak, say, seen = include("raid/cloak"), wb.log, {}
  local auras_of = wb.auras
  wb.log = function(t) if string.find(t, "^BREATH") then seen[#seen + 1] = t end end
  local his = { breath = 22539, flame = 22682 }
  local function breath(mine, dies, casts)
    memory.flame, seen = nil, {}
    for tick = 1, 70 do
      wb.auras = function() local list = {} for _, a in ipairs(mine) do if a ~= 22682 or tick > 9 and tick < 50 then list[#list + 1] = { spell = a } end end return list end
      cloak.watch({ tick = tick, guid = "me", health = dies and tick > 20 and 0 or tick > 9 and 4000 or 7000, max_health = 8000, dead = dies and tick > 20 or false },
                  { target = "me", casting_spell = tick <= 8 and casts or 0 }, his)
    end
    return #seen .. " " .. (seen[1] or "")
  end
  local got = breath({ 22683 }, false, 22539)
  expect(got == "1 BREATH 22539: cloak=on burn=no dead=no held=yes health 7000, lowest 4000 of 8000", "the cloak held", got)
  got = breath({ 22682 }, true, 22539)
  expect(got == "1 BREATH 22539: cloak=none burn=yes dead=yes held=yes health 7000, lowest 0 of 8000", "burnt without one", got)
  got = breath({ 22683, 22682 }, false, 22539)
  expect(string.find(got, "^1 .*cloak=on burn=yes"), "a cloak that does not help is told as well", got)
  got = breath({ 22683 }, false, 0)
  expect(got == "0 ", "no breath, no line", got)
  wb.log, wb.auras, memory.flame = say, auras_of, nil
end
-- Once a second at one with a breath: how far he is, who is before him, and whether a healer reaches the tank.
do
  local breath, say, seen, listed = include("raid/breath"), wb.log, {}, nil
  local allies = include("allies")
  local list = allies.list
  allies.list = function() return listed end
  wb.log = function(t) if string.find(t, "^AHEAD") then seen[#seen + 1] = t end end
  memory.breath_trace = nil
  local him = { guid = "b", target = "me", x = 0, y = 0, facing = 2, casting_spell = 0 }      -- his facing is old: he looks at his target
  listed = { { guid = "h", name = "Malmir", x = 60, y = 0 }, { guid = "d", name = "Ventok", x = 0, y = 20 }, { guid = "r", name = "Paxtok", x = -20, y = 1 } }
  local function at(from, to) for tick = from, to do breath.trace({ tick = tick, guid = "me", x = 8, y = 0 }, him, { breath = 22539 }, function(n) return n == "Malmir" end) end end
  at(1, 8)
  expect(#seen == 2 and string.find(seen[2], "8.0 yards; healers in reach 0, nearest 52, none for 2 s", 1, true) and string.find(seen[2], "Ventok 90/20", 1, true) == nil
    and string.find(seen[2], "ventok 90/20", 1, true) and not string.find(seen[2], "paxtok"), "his distance, who is before him, and seconds without a healer", #seen .. " " .. tostring(seen[2]))
  listed[1].x, him.casting_spell = 30, 22539
  at(9, 9)
  expect(#seen == 3 and string.find(seen[3], "^AHEAD BREATH") and string.find(seen[3], "in reach 1", 1, true), "the tick he draws breath is written besides", tostring(seen[3]))
  him.x, him.y, him.moving, him.facing = 0, 0, true, math.pi / 2
  local got = breath.off({ guid = "me", x = 8, y = 0 }, him, 0, 20)
  expect(got < 1, "walking, he looks along his way", got)
  wb.log, allies.list, memory.breath_trace = say, list, nil
end
-- A tank beside a Gurubashi Berserker as it dies says so once, and that it is rooted.
do
  follower("Vendan", 1, {})
  local it = foe(4, "0000000000000001", 60000, 11352)
  auras["0000000000000001"] = { { spell = 16508, name = "Intimidating Roar", harmful = true } }
  for tick = 1, 30 do memory.now = tick / 4 it.dead = tick > 20 order("fight", it.guid) decide(look(tick, 1, { rooted = tick > 20, units = { it } })) end
  local _, n = string.gsub(table.concat(said, "|"), "died beside me, it was on me; rooted=true, on me: 16508 Intimidating Roar", "")
  expect(n == 1, "the tank says how it stands as the Berserker dies", n)
end
-- Jin'do's ward and totems look at nobody: the leader names one, and it is struck though no tank has it.
do
  start("Maldan", 1, { "Defensive Stance" })
  on_input("raid first") on_input("pull")
  local him, ward = foe(1, "0000000000000001", 319800, 11380), foe(2, nil, 1000, 14987)
  data = include("data")
  members = {}
  for i, n in ipairs(data.members) do if n ~= "maldan" then members[#members + 1] = { guid = "m" .. i, name = n } end end
  local function lead(units, from, to)
    for tick = from, to do
      memory.now = tick / 4
      for _, m in ipairs(members) do on_message(m.name, string.format("rh 309 1000 -900 -180 100 100 0 0 g%s 90", m.name)) end
      decide(look(tick, 1, { map = 309, in_combat = true, units = units }))
    end
  end
  memory.begun = true
  lead({ him, ward }, 1, 40)
  expect(memory.target == ward.guid, "the ward is named first", memory.target)
  expect(not (memory.holds or {})[ward.guid] and (memory.holds or {})[him.guid], "and is no tank's")
  follower("Maltok", 8, { "Frostbolt" })
  local at = {}
  include("combat").fight = function(_, u) at[u.guid] = (at[u.guid] or 0) + 1 end
  him.target = "m1"
  for tick = 1, 40 do memory.now = tick / 4 order("fight", ward.guid) decide(look(tick, 8, { in_combat = true, units = { him, ward } })) end
  expect((at[ward.guid] or 0) > 10, "a mage strikes the ward", at[ward.guid])
  at = {}
  for tick = 41, 80 do memory.now = tick / 4 order("ready", "none") decide(look(tick, 8, { units = { ward } })) end
  expect(not at[ward.guid], "with nobody at us it is left", at[ward.guid])
end
-- Hakkar's poison: a hunter fetches a son in time, it is kept, dies shortly before he drinks, and all step in.
do
  follower("Malbel", 3, { "Arcane Shot" })
  data = include("data")
  local blood, b = include("raid/blood"), nil
  for _, s in ipairs(data.instances.zg.stops) do b = s.blood or b end
  local left, n = blood.due(4 * 75 + 100, 100, b)
  expect(left == 15 and n == 1, "a quarter minute before the first", left)
  left, n = blood.due(4 * 100 + 100, 100, b)
  expect(left == 80 and n == 2, "and after it the second is next", left)
  local him, son = foe(1, "m1", 700000, 14834), foe(2, "m2", 15260, 11357)
  expect(#blood.order({ him, son }, b, 60) == 1 and blood.order({ him, son }, b, 60)[1] == him, "sixty seconds before, the son is left")
  expect(blood.order({ him, son }, b, 15)[1] == son, "fifteen before, it goes first")
  expect(blood.order({ son }, b, 60)[1] == son, "alone it is fought")
  him.x, him.y, him.z = 1000, -900, -180
  local went, how = nil, nil
  how = { me = "malbel", go = function(p) went = p end, stand = function() end, say = function() end, alive = function() return true end }
  local function at(sec, x, y, foes, more)
    went, did = nil, {}
    local o = look(100 + sec * 4, 3, { x = x, y = y, z = -180, units = foes })
    for k, v in pairs(more or {}) do o[k] = v end
    return blood.run(o, foes, him, b, 100, how)
  end
  local posts, fetchers = b.posts, b.fetchers
  b.fetchers = { "malbel", "paxsyn" }
  b.posts = { { x = 1080, y = -900, z = -180 } }
  local turn = b.fetchers[2] == "malbel" and 0 or 90      -- the first is the second one's
  expect(not at(turn + 5, 1000, -900, { him }), "eighty-five before nobody goes")
  expect(at(turn + 50, 1000, -900, { him }) and went and went.x == b.posts[1].x, "forty before, one goes for it", went and went.x)
  local kept = memory.fetch
  how.me = "paxsyn"
  expect(not at(turn + 51, 1000, -900, { him }), "the other stays")
  how.me, memory.fetch = "malbel", kept
  son.distance, son.target, son.x = 25, nil, 1092
  local all = { him, son }
  local o = look(100 + (turn + 55) * 4, 3, { x = 1070, y = -900, z = -180, units = all })
  did = {}
  expect(blood.run(o, { him }, him, b, 100, how) and #did > 0 and did[#did].what ~= "move", "one in reach is shot at", #did)
  -- One seen from afar on the way there does not turn us aside; from the place itself we go after it.
  son.distance, son.x, memory.fetch.shot, memory.fetch.there = 40, 1110, nil, nil
  expect(at(turn + 55, 1070, -900, { him }, { units = all }) and went and went.x == 1080, "one far off on the way: to the place first", went and went.x)
  expect(at(turn + 56, 1078, -900, { him }, { units = all }) and went == son, "at the place, after the one that walked off", went and went.x)
  son.distance, son.x, memory.fetch.there = 25, 1092, nil
  -- Not one on the floor below, nor one with others beside it.
  local z = son.z
  son.z, did = -200, {}
  went = nil
  expect(blood.run(o, { him }, him, b, 100, how) and #did == 0 and went and went.x == 1080, "one on the floor below is left: on to the place", went and went.x)
  son.z, went = z, nil
  local beside = foe(3, nil, 40000, 11359)
  beside.x, beside.y, beside.z = son.x + 4, son.y, son.z
  o.units = { him, son, beside }
  expect(blood.run(o, { him }, him, b, 100, how) and #did == 0, "nor one with company", #did)
  o.units = all
  son.target = "0000000000000001"
  expect(at(turn + 58, 1070, -900, all) and went == him, "and led back to him")
  son.target, son.dead = "m2", false
  -- A corpse from the try before, in sight on the way: no cloud, on to the place.
  local other = foe(6, nil, 15260, 11357)
  other.x, other.y, other.z, other.dead, other.distance = 1040, -900, -180, true, 20
  memory.son_up = { guid = other.guid, tick = 40, met = 60 }
  how.me = b.fetchers[turn == 0 and 2 or 1]
  memory.fetch, went = nil, nil
  o = look(100 + (turn + 52) * 4, 3, { x = 1020, y = -900, z = -180, units = { him, other } })
  expect(blood.run(o, { him }, him, b, 100, how) and went and went.x == 1080, "a corpse from before is no cloud", went and went.x)
  at(turn + 76, 1005, -900, all)
  son.dead, son.x, son.y = true, 1010, -900
  went = nil
  o = look(100 + (turn + 78) * 4, 3, { x = 1000, y = -900, z = -180, units = all })
  expect(blood.run(o, { him }, him, b, 100, how) and went and went.x == 1010, "it is dead: into the cloud", went and went.x)
  auras["0000000000000001"] = { { spell = 24321, name = "Poisonous Blood", harmful = true } }
  expect(not blood.run(o, { him }, him, b, 100, how), "with the poison on us we fight on")
  auras["0000000000000001"], how.holds = nil, true
  expect(not blood.run(o, { him }, him, b, 100, how), "his tank stays with him")
  b.posts, b.fetchers = posts, fetchers
end

-- A place near by with a long way to it is on another floor: to the leader instead, or nowhere.
do
  local function walk(long, more)
    start("Vensyn", 8, { "Frostbolt" })
    include("data")
    local asked = {}
    wb.path = function(x, y)
      local key = math.floor(x) .. " " .. math.floor(y)
      if asked.last ~= key then asked.last = key return nil, "planning" end
      asked.last = nil
      return { length = (x == 1020 and y == -900) and long.leader or long.place, points = {} }
    end
    for tick = 1, 60 do
      memory.now = tick / 4
      on_message("maldan", "rs walk 409 1020 -900 -180 none 1020 -900 -180 1020 -900 -180 m1 none")
      decide(look(tick, 8, more))
    end
    local at
    for _, d in ipairs(did) do if d.what == "move" then at = d end end
    return at
  end
  local at = walk({ place = 25, leader = 22 })
  expect(at and at[1] ~= 1020, "a fair way: to our own place", at and at[1])
  at = walk({ place = 480, leader = 22 })
  expect(at and at[1] == 1020 and at[2] == -900, "a long way round: to the leader himself", at and at[1])
  expect(string.find(table.concat(said, "\n"), "480 to walk", 1, true), "and it is said")
  expect(not walk({ place = 480, leader = 480 }), "both a long way: we stand")
end

-- Two lie dead far behind while a boss is in reach: back to them, no pull; stood by until up; then on to him.
do
  start("Maldan", 1, { "Defensive Stance", "Taunt", "Sunder Armor" })
  on_input("raid first")
  local D = include("data")
  local buffs = include("raid/buffs")
  buffs.lacking, buffs.missing = function() return 0 end, function() return "" end
  members = {}
  for i, n in ipairs(D.members) do if n ~= "maldan" then members[#members + 1] = { guid = "m" .. i, name = n } end end
  local at = #D.instances.zg.stops
  local stop = D.instances.zg.stops[at]
  on_input("stop " .. at) on_input("unbuffed") on_input("pull")
  local down = { malmir = true, garmir = true }
  local function scene(from, to, dx)
    did = {}
    for tick = from, to do
      memory.now = tick / 4
      for _, m in ipairs(members) do
        local lies = down[m.name]
        on_message(m.name, string.format("rh 309 %.0f %.0f %.0f 100 100 %d 0 g%s 90", stop.x + (lies and 200 or dx), stop.y, stop.z, lies and 1 or 0, m.name))
      end
      local him = foe(9, nil, 700000, stop.boss)
      him.x, him.y, him.z, him.distance = stop.x, stop.y, stop.z, dx
      decide(look(tick, 1, { map = 309, x = stop.x + dx, y = stop.y, z = stop.z, units = dx < 100 and { him } or {} }))
    end
    local last
    for _, d in ipairs(did) do if d.what == "move" then last = d end end
    return last, table.concat(said, "|")
  end
  local last, all = scene(1, 60, 40)
  expect(memory.begun and memory.phase == "walk" and last and math.abs(last[1] - stop.x - 200) < 1, "two dead far behind: back to them", tostring(memory.phase) .. " " .. tostring(last and last[1]))
  expect(not string.find(all, "pulling", 1, true), "and the boss in reach is left alone", all)
  last, all = scene(61, 300, 190)
  expect(memory.phase == "ready" and not last, "there we stand by them", memory.phase)
  down = {}
  last, all = scene(301, 330, 190)
  expect(memory.phase == "walk" and last and last[1] < stop.x + 100, "up again: on to him", tostring(memory.phase) .. " " .. tostring(last and last[1]))
  -- He has a last round before him: along the edge, and only then he.
  last = scene(331, 520, 40)
  expect(last and math.abs(last[1] - stop.sweep.x) < 1 and not string.find(table.concat(said, "|"), "pulling", 1, true), "first the round to where the pack comes from", last and last[1])
  memory.cleared = stop.boss
  scene(521, 600, 40)
  expect(string.find(table.concat(said, "|"), "pulling foe9", 1, true), "then he is pulled", table.concat(said, "|"))
end
-- Everyone who can raise is dead beside us. Each of the dead is told by name to release; where the
-- way in is closed to a ghost that is said too, and we stay, also when their ghosts are out of
-- sight; up again, we go on. With so many alive nobody asks to be fetched.
for _, closed in ipairs({ false, true }) do
  start("Maldan", 1, { "Defensive Stance", "Taunt", "Sunder Armor" })
  on_input("raid first")
  local D = include("data")
  local zg = D.instances.zg
  zg.bridge = closed and { map = 230, door = { x = 0, y = 0, z = 0 }, back = { x = 9, y = 0, z = 0 } } or nil
  local buffs = include("raid/buffs")
  buffs.lacking, buffs.missing = function() return 0 end, function() return "" end
  members = {}
  for i, n in ipairs(D.members) do if n ~= "maldan" then members[#members + 1] = { guid = "m" .. i, name = n, online = true, class = D.role[n] == "healer" and 5 or 1, dead = D.role[n] == "healer" } end end
  wb.roster = function() return { raid = true, members = members } end
  local rx = {}
  wb.tell = function(n, t) if t == "rx" then rx[#rx + 1] = n end return true end
  local stop = zg.stops[1]
  on_input("stop 1") on_input("unbuffed") on_input("pull")
  local moved, after = 0, 0
  for tick = 1, 1600 do
    memory.now = tick / 4
    for _, m in ipairs(members) do
      if tick == 1500 then m.dead = false end
      local gone = closed and m.dead and tick > 300
      on_message(m.name, string.format("rh %d %.0f %.0f %.0f 100 100 %d %d g%s 90", gone and 0 or 309, stop.x + 200, stop.y, stop.z, m.dead and not gone and 1 or 0, gone and 1 or 0, m.name))
    end
    did = {}
    decide(look(tick, 1, { map = 309, x = stop.x + 200, y = stop.y, z = stop.z }))
    if tick > 100 and tick < 1500 and done("move") then moved = moved + 1 end
    if tick > 1500 and done("move") then after = after + 1 end
  end
  local all = table.concat(said, "|")
  local asked = string.find(all, "regroup needed: %d+ dead, no try begun") ~= nil
  expect(#rx >= 2 and not asked, "all who raise are dead: each is told to release, and no fetching asked for", #rx .. " " .. tostring(asked))
  if closed then
    expect(moved == 0 and after > 0, "no way in for a ghost: nobody goes on until they are up", moved .. " " .. after)
    expect(string.find(all, "to be set down at the door", 1, true), "and that is said")
  end
  zg.bridge = nil
end
-- He who is to be spoken to is not among the nearest seen: up to his place first, then spoken of.
do
  start("Maldan", 1, { "Defensive Stance", "Taunt", "Sunder Armor" })
  on_input("raid forty")
  local D = include("data")
  local buffs = include("raid/buffs")
  buffs.lacking, buffs.missing = function() return 0 end, function() return "" end
  members = {}
  for i, n in ipairs(D.members) do if n ~= "maldan" then members[#members + 1] = { guid = "m" .. i, name = n } end end
  local at, stop
  for i, s in ipairs(D.instances.mc.stops) do if s.name == "Ragnaros" then at, stop = i, s end end
  on_input("place mc") on_input("stop " .. at) on_input("unbuffed") on_input("pull")
  local went
  local function scene(from, to, dx)
    for tick = from, to do
      memory.now = tick / 4
      for _, m in ipairs(members) do on_message(m.name, string.format("rh 409 %.0f %.0f %.0f 100 100 0 0 g%s 90", stop.x + dx, stop.y, stop.z, m.name)) end
      did = {}
      decide(look(tick, 1, { map = 409, x = stop.x + dx, y = stop.y, z = stop.z }))
      local m = done("move") if m then went = m end
    end
  end
  scene(1, 60, 58)
  local all = table.concat(said, "|")
  expect(went and math.abs(went[1] - stop.x) < 1 and math.abs(went[2] - stop.y) < 1 and not string.find(all, "cannot call", 1, true), "not seen from afar: up to his place", tostring(went and went[1]) .. " " .. string.sub(all, -200))
  scene(61, 100, 1)
  expect(string.find(table.concat(said, "|"), "cannot call Ragnaros: nobody there to talk to", 1, true), "there and nobody: that is said")
end
-- He takes the leader's mind: for some seconds no foe is seen, and the fight goes on. Whole again: over.
do
  start("Maldan", 1, { "Defensive Stance", "Taunt", "Sunder Armor" })
  on_input("raid first")
  local D = include("data")
  local buffs = include("raid/buffs")
  buffs.lacking, buffs.missing = function() return 0 end, function() return "" end
  members = {}
  for i, n in ipairs(D.members) do if n ~= "maldan" then members[#members + 1] = { guid = "m" .. i, name = n } end end
  local at = #D.instances.zg.stops
  local stop = D.instances.zg.stops[at]
  on_input("stop " .. at) on_input("unbuffed") on_input("pull")
  local function scene(from, to, target, shown, health, dx)
    for tick = from, to do
      memory.now = tick / 4
      for _, m in ipairs(members) do on_message(m.name, string.format("rh 309 %.0f %.0f %.0f 100 100 0 0 g%s 90", stop.x, stop.y, stop.z, m.name)) end
      local him = foe(9, target, 700000, stop.boss)
      him.x, him.y, him.z, him.health = stop.x, stop.y, stop.z, health or 500000
      decide(look(tick, 1, { map = 309, x = stop.x + (dx or 4), y = stop.y, z = stop.z, in_combat = target ~= nil, units = shown and { him } or {} }))
    end
    return string.find(table.concat(said, "|"), "over seconds", 1, true) ~= nil
  end
  scene(1, 60, nil, false, nil, 90)
  expect(memory.begun, "begun")
  expect(not scene(61, 80, "0000000000000001", true) and memory.phase == "fight", "he is fought", memory.phase)
  expect(not scene(81, 116, nil, false) and memory.phase == "fight", "nine seconds of nobody: still the fight", memory.phase)
  expect(not scene(117, 130, "0000000000000001", true) and memory.phase == "fight", "and on")
  expect(scene(131, 145, nil, true, 700000), "home and whole: over", memory.phase)
end
-- General Rajaxx's officers: his fight already, and mana is spared in it (24 Dec 14:43)
do
  start("malmir", 5, {})
  local ruins, data = include("raid/ruins"), include("data")
  local lots, stop = data.instances.aq.stops, nil
  for _, s in ipairs(lots) do if s.boss == 15341 then stop = s end end
  expect(stop.comes and stop.thrift == 0.4 and stop.stand and stop.wait and true, "Rajaxx comes by himself, to a place of ours", stop.thrift)
  local n = 0
  for _ in pairs(stop.lots) do n = n + 1 end
  expect(n == 7, "seven officers before him", n)
  expect(ruins.lot({ { entry = 15391, in_combat = true } }) == nil, "elsewhere nothing of it", "a lot")
  data.rosters.first.place = "aq"
  on_input("raid first")
  local s, u = ruins.lot({ { entry = 15391, in_combat = true } })
  expect(s and s.name == "General Rajaxx" and u.entry == 15391, "an officer in the fight counts as his", s and s.name)
  expect(ruins.lot({ { entry = 15391, in_combat = false } }) == nil, "not one who still stands there", "a lot")
  expect(ruins.lot({ { entry = 15391, in_combat = true, dead = true } }) == nil, "nor a dead one", "a lot")
  expect(ruins.thrift({ power = 5, max_power = 10, units = { { entry = 15341, in_combat = true } } }) == 0.4, "mana is spared at him too", "no")
  expect(ruins.thrift({ power = 9, max_power = 10, units = { { entry = 15341, in_combat = true } } }) == nil, "not while there is plenty", "yes")
  expect(ruins.thrift({ power = 5, max_power = 10, units = { { entry = 15348, in_combat = true } } }) == nil, "not at Kurinnaxx", "yes")
end

-- "free" and "raid": only the sign that world/raider.lua reads.
on_input("free")
expect(memory.free == true, "free: the sign is set")
on_input("raid")
expect(memory.free == nil, "raid: the sign is gone")

-- A hold in the middle of a run keeps the stop for when we go on.
memory.begun, memory.stop, memory.run = true, 3, { n = 1, at = 1 }
on_input("hold")
expect(memory.held_stop == 3 and memory.on_hold == true, "hold: the stop is kept", tostring(memory.held_stop))
memory.begun, memory.run = nil, { n = 1 }
on_input("hold")
expect(memory.held_stop == nil, "hold before any run: nothing kept")

-- A rule that ends the tick with a walk: who is struck at arm's length on that walk strikes back (raid/strike.lua).
follower("Ventok", 4, { "Sinister Strike" })
do
  data = include("data")
  include("data").instances.mc.map = 409
  on_input("raid first")
  local swung, walked, attack = 0, 0, wb.attack
  wb.attack = function() swung = swung + 1 return true end
  include("raid/hide").run = function() walked = walked + 1 return true end
  local it = foe(1, "0000000000000001", 3000)
  it.distance = 3
  for tick = 1, 2 do
    memory.now = tick / 4
    decide(look(tick, 4, { in_combat = true, moving = true, units = { it } }))
  end
  expect(walked == 2 and swung > 0, "struck on a walk a rule ordered: he strikes back", walked .. " " .. swung)
  wb.attack = attack
end
-- The leader believes that nothing has begun, far inside, and his boss is on another tank: no order to gather at the door.
start("Maldan", 1, { "Defensive Stance" })
do
  data = include("data")
  on_input("raid first")
  local him, group = foe(1, "m6", 300000, data.instances.mc.stops[1].boss), wb.group
  for _, s in ipairs(data.instances.mc.stops) do if s.boss > 0 then him.entry = s.boss break end end
  members = { { guid = "m6", name = "Vendan" } }
  wb.group = function() return { { name = "Vendan", guid = "m6" } } end
  local roster, asked = wb.roster, {}
  wb.roster = function() return { raid = true, members = { { guid = "m6", name = "Vendan", in_view = true, distance = 5, class = 1, health = 9, max_health = 9, x = 1, y = 1, z = -180 } } } end
  memory.phase, memory.begun, memory.run = "fight", nil, { n = 1, at = 1 }
  local holds = include("raid/begun").holds
  include("raid/begun").holds = function(...) local r = holds(...) asked[#asked + 1] = { select(3, ...), r } return r end
  decide(look(1, 1, { map = 409, x = 5000, y = -900, in_combat = true, units = { him } }))
  expect(#asked > 0 and asked[#asked][1] == "door" and memory.phase == "fight", "his boss on Vendan: no gathering at the door", #asked .. " " .. tostring(memory.phase))
  wb.group, wb.roster = group, roster
end
-- Nefarian's call makes a totem by a healer, 25 yards off: a rogue stays on him, a hunter takes it.
for _, who in ipairs({ { "Ventok", 4, 11583 }, { "Malbel", 3, 14664 } }) do
  follower(who[1], who[2], {})
  data = include("data")
  include("data").instances.mc.map = 409
  on_input("raid first")
  local at, group = {}, wb.group
  include("combat").fight = function(_, u) at[#at + 1] = u.entry end
  wb.group = function() return { { name = "Maldan", guid = "m1" }, { name = "Malmir", guid = "h1" } } end
  local nef, totem = foe(1, "m1", 400000, 11583), foe(2, "h1", 5, 14664)
  nef.max_health, nef.x, nef.y, nef.z = 2165150, -7558, -1268, 477
  for _, other in ipairs({ "hide", "aside", "home", "rain", "bones" }) do include("raid/throne")[other] = function() return false end end      -- checked elsewhere
  totem.distance, totem.x, totem.y, totem.z = 27, -7572, -1243, 477
  for tick = 1, 40 do
    memory.now = tick / 4
    on_message("maldan", string.format("rs fight 469 -7549 -1255 477 %s -7549 -1255 477 -7562 -1268 477 m1 maldan=%s", nef.guid, nef.guid))
    decide(look(tick, who[2], { map = 469, x = -7561, y = -1268, z = 477, in_combat = true, attacking = true, units = { totem, nef } }))
  end
  expect(#at > 0 and at[#at] == who[3], who[1] .. (who[2] == 4 and ": the blades stay on him" or ": who shoots takes the totem"), tostring(at[#at]) .. " of " .. #at)
  wb.group = group
end

-- Broodlord: nobody but his holder above nine tenths of the holder's threat in blade's reach.
follower("Malbel", 3, { "Auto Shot" })
do
  data = include("data")
  include("data").instances.mc.map = 409
  on_input("raid first")
  local hit, blows = 0, 0
  include("combat").fight = function() hit = hit + 1 end
  wb.stop_attack = function() blows = blows + 1 return true end
  local him = foe(1, "m1", 300000, 12017)
  local mine, age = 250, 0      -- no other tank on the list: the measure is half the holder's
  wb.threat = function(guid) return { holder = "m1", age = age, { guid = "m1", threat = 1000 }, { guid = "0000000000000001", threat = mine } } end
  local function scene(from, to)
    for tick = from, to do
      memory.now = tick / 4
      on_message("maldan", string.format("rs fight 469 1000 -900 -180 %s 1000 -900 -180 1000 -900 -180 m1 maldan=%s", him.guid, him.guid))
      decide(look(tick, 3, { map = 469, in_combat = true, attacking = true, units = { him } }))
    end
  end
  scene(1, 40)
  expect(hit == 0, "the first fifteen seconds he is on his list: the tanks alone", hit)
  blows = 0
  memory.careful_at = { guid = him.guid, tick = -100 }
  scene(41, 50)
  local before = hit
  expect(before > 0 and blows == 0, "threat at a quarter of the holder's: it strikes", before .. " " .. blows)
  mine = 950
  scene(51, 60)
  expect(hit == before and blows > 0 and memory.over_threat ~= nil, "above nine tenths in blade's reach: it stops", hit .. " " .. blows)
  mine = 400
  scene(61, 64)
  expect(hit == before, "at two fifths it stops too: room for the shots in the air", hit)
  mine = 250
  scene(65, 80)
  expect(hit > before and memory.over_threat == nil, "under it again: it goes on", hit)
  mine, age = 950, 10
  local again = hit
  scene(81, 100)
  expect(hit > again, "an old list holds nobody back", hit)
  -- Two more tanks: at 900 and 500. He who has him dead and the second thrown off, 500 is the most: 450.
  mine, age, memory.over_threat = 600, 0, nil
  local group = wb.group
  wb.group = function() return { { name = "Maldan", guid = "m1" }, { name = "Vendan", guid = "v1" }, { name = "Gardan", guid = "g1" }, { name = "Malmir", guid = "h1" } } end
  wb.threat = function(guid) return { holder = "m1", age = age, { guid = "m1", threat = 1000 }, { guid = "v1", threat = 900 }, { guid = "g1", threat = 500 }, { guid = "0000000000000001", threat = mine } } end
  local held = hit
  scene(101, 112)
  expect(hit == held and memory.over_threat ~= nil, "above nine tenths of the third tank's: it stops", hit - held)
  -- A whelp of his at a healer: not a hunter's, who stays on him; but his while he must stop.
  local at = {}
  include("combat").fight = function(_, u) at[#at + 1] = u.entry end
  local whelp = foe(2, "h1", 3000, 14022)
  whelp.distance = 10
  memory.now = 28
  on_message("maldan", string.format("rs fight 469 1000 -900 -180 %s 1000 -900 -180 1000 -900 -180 m1 maldan=%s", him.guid, him.guid))
  decide(look(112, 3, { map = 469, in_combat = true, attacking = true, units = { whelp, him } }))
  expect(at[1] == 14022, "over it: his small ones meanwhile", at[1])
  mine = 250
  for tick = 113, 130 do
    memory.now = tick / 4
    on_message("maldan", string.format("rs fight 469 1000 -900 -180 %s 1000 -900 -180 1000 -900 -180 m1 maldan=%s", him.guid, him.guid))
    decide(look(tick, 3, { map = 469, in_combat = true, attacking = true, units = { whelp, him } }))
  end
  expect(#at > 0 and at[#at] == 12017, "a careful boss's small one at a healer: the hunter stays on him", at[#at])
  -- One no taunt turns (`untaunted`): the measure is the second tank's 900, whole, and not 110% of the holder's.
  do
    local st
    for _, inst in pairs(include("data").instances) do for _, s in ipairs(inst.stops or {}) do if s.boss == 12017 then st = s end end end
    local keeps = st.keeps
    st.keeps, st.untaunted = true, true
    memory.over_threat, mine = nil, 700
    local was = #at
    scene(131, 138)
    expect(#at > was and memory.over_threat == nil, "at 70% it strikes: under the second tank", #at - was)
    mine = 850
    scene(139, 139)
    was = #at
    scene(140, 146)
    expect(#at == was and memory.over_threat ~= nil, "at 85% it stops: he would come to it when his tank dies", #at - was)
    st.keeps, st.untaunted, memory.over_threat = keeps, nil, nil
    -- Broodlord as he is: his other tanks at 200 and 100, a hunter at 300 would be next, though it has less than half of his holder's.
    local threat = wb.threat
    wb.threat = function() return { holder = "m1", age = age, { guid = "m1", threat = 1000 }, { guid = "v1", threat = 200 }, { guid = "g1", threat = 100 }, { guid = "0000000000000001", threat = mine } } end
    mine = 300
    scene(147, 147)
    was = #at
    scene(148, 154)
    expect(#at == was and memory.over_threat ~= nil, "above his second tank it stops, under half of his holder's as well", #at - was)
    mine, memory.over_threat = 20, nil
    was = #at
    scene(155, 162)
    expect(#at > was, "under the second tank it strikes", #at - was)
    wb.threat, memory.over_threat = threat, nil
  end
  wb.group, wb.threat = group, nil
  -- He is whole and awake: no mana is won back, which draws him; at nine tenths it is again.
  local function awake(tick, health)
    him.health = health
    memory.now, memory.no_mana = tick / 4, nil
    on_message("maldan", string.format("rs fight 469 1000 -900 -180 %s 1000 -900 -180 1000 -900 -180 m1 maldan=%s", him.guid, him.guid))
    decide(look(tick, 3, { map = 469, in_combat = true, attacking = true, units = { him } }))
    return memory.no_mana
  end
  -- On the march a Hatcher burns the ground and a whelp is at a healer: the Hatcher, and out of the fire first.
  wb.group = function() return { { name = "Maldan", guid = "m1" }, { name = "Malmir", guid = "h1" } } end
  local hatcher = foe(4, "m1", 60000, 12468)
  hatcher.x, hatcher.y = 1015, -900
  at = {}
  local function march(from, to)
    for tick = from, to do
      memory.now = tick / 4
      on_message("maldan", string.format("rs fight 469 1000 -900 -180 %s 1000 -900 -180 1000 -900 -180 m1 maldan=%s", hatcher.guid, hatcher.guid))
      decide(look(tick, 3, { map = 469, in_combat = true, attacking = true, units = { whelp, hatcher } }))
    end
  end
  march(131, 140)
  expect(at[#at] == 12468, "a Hatcher before a whelp at a healer", at[#at])
  local spell = wb.spell
  wb.spell = function(id) return id == 22275 and { id = id, name = "Flamestrike", cost = 0, cost_percent = 0, power_type = 0, cast_time = 0, range = 0 } or spell(id) end
  auras["0000000000000001"] = { { spell = 22275, name = "Flamestrike", harmful = true, stacks = 1 } }
  memory.off_fire = nil
  hatcher.dead = true      -- none but the whelp: it is not gone to from within the fire
  march(141, 142)
  expect(memory.off_fire ~= nil, "in a Flamestrike with a whelp at a healer: out of it first", memory.off_fire)
  auras["0000000000000001"], wb.spell, memory.off_fire = nil, spell, nil
  wb.group = group
  him.max_health = 300000
  expect(awake(151, 300000) == 151, "a careful boss whole and awake: no mana won back", memory.no_mana)
  expect(awake(152, 270000) == nil, "at nine tenths: it is again", memory.no_mana)
end

-- Ayamiss hanging four yards over us at 90%, eight of her swarm about the tank: a mage with
-- Blizzard and Arcane Explosion known casts at her, not at the swarm (three tries, 25 Dec).
do
  follower("Norbel", 8, { "Frostbolt", "Blizzard", "Arcane Explosion" })
  memory.instance = "aq"
  members = { { guid = "g1", name = "Maldan" }, { guid = "0000000000000001", name = "Norbel" } }
  local rained, at = false, {}
  local was = wb.cast_at
  wb.cast_at = function() rained = true return true end
  include("combat").fight = function(_, u) at[u.guid] = (at[u.guid] or 0) + 1 return true end
  -- This swarm has been about for a while: chasing it one by one is what lost the fight. One that
  -- has just come down together is the opposite case, and is gathered for (below).
  memory.swarm = { boss = "ayamiss", seen = {}, seen_at = -100 }
  for i = 1, 8 do memory.swarm.seen["swarm" .. i] = -100 end
  for tick = 1, 16 do
    memory.now = tick / 4
    on_message("maldan", "rs fight 509 -9690 1548 21 swarm1 -9690 1548 21 -9690 1548 21 g1 none")
    local units = {}
    for i = 1, 8 do
      local u = foe(i, "g1", 1500, 15546)
      u.guid, u.name, u.x, u.y, u.z, u.distance = "swarm" .. i, "Hive'Zara Swarmer", -9690 + i, 1548, 21, 6 + i
      units[i] = u
    end
    local her = foe(9, "g1", 100000, 15369)
    her.guid, her.name, her.health, her.x, her.y, her.z, her.distance = "ayamiss", "Ayamiss the Hunter", 90000, -9689, 1548, 25, 14
    units[9] = her
    decide(look(tick, 8, { map = 509, in_combat = true, x = -9700, y = 1540, z = 21, units = units }))
  end
  wb.cast_at = was
  local swarm = 0
  for g, n in pairs(at) do if g ~= "ayamiss" then swarm = swarm + n end end
  expect((at.ayamiss or 0) > 0 and swarm == 0 and not rained, "a mage is at Ayamiss in the air, not at her swarm",
         string.format("her %d swarm %d rained %s", at.ayamiss or 0, swarm, tostring(rained)))
  local line
  for _, t in ipairs(said) do if string.find(t, "^AIR ") then line = t end end
  -- Nothing has launched in this scene (no press is answered): the line says that, not "on her".
  expect(line and string.find(line, "at her, nothing launched", 1, true), "and says what has happened, not what is meant", line)
  -- The same eight, seen now for the first time, come down together.
  memory.swarm, at.ayamiss = nil, 0
  for tick = 17, 24 do
    memory.now = tick / 4
    on_message("maldan", "rs fight 509 -9690 1548 21 swarm1 -9690 1548 21 -9690 1548 21 g1 none")
    local units = {}
    for i = 1, 8 do
      local u = foe(i, "g1", 1500, 15546)
      u.guid, u.name, u.x, u.y, u.z, u.distance = "swarm" .. i, "Hive'Zara Swarmer", -9690 + i, 1548, 21, 6 + i
      units[i] = u
    end
    local her = foe(9, "g1", 100000, 15369)
    her.guid, her.name, her.health, her.x, her.y, her.z, her.distance = "ayamiss", "Ayamiss the Hunter", 90000, -9689, 1548, 25, 14
    units[9] = her
    decide(look(tick, 8, { map = 509, in_combat = true, x = -9700, y = 1540, z = 21, units = units }))
  end
  local gathered
  for _, t in ipairs(said) do if string.find(t, "SWARM: gathering", 1, true) then gathered = t end end
  -- Not by one who casts at her: every twenty seconds she is longer in the air costs a Stinger
  -- Spray more in the instant she lands (25 Dec 04:15). The blades and the healers gather.
  expect(not gathered and at.ayamiss > 0, "a mage stays on her through a swarm come down together", gathered)
end

-- Units in sight carry the bit alone, as the client gives them: who is in a fight is read from it,
-- and when a boss woke is known from it.
do
  start("Maldan", 1, { "Defensive Stance", "Taunt", "Sunder Armor" })
  local up, still = foe(8, nil, 5000), foe(9, nil, 5000)
  still.unit_flags = 0
  pcall(decide, look(9001, 1, { map = 0, units = { up, still } }))
  expect(up.in_combat == true and still.in_combat == false, "in a fight or not, by the bit", tostring(up.in_combat) .. " " .. tostring(still.in_combat))
  local ruins = include("ruins")
  ruins.woke({ tick = 9001 }, up)
  expect(ruins.woke({ tick = 9009 }, up) == 8, "and since when he is awake", ruins.woke({ tick = 9009 }, up))
end
-- Rebirth in a boss fight (raid/rebirth.lua): the leader names a druid for a dead tank, from its own body
-- too; the druid does nothing else then; its hello says whether it could.
do
  follower("Maldan", 1, { "Defensive Stance" })
  local h = include("data")
  h.instances.mc.arrive = { x = 1000, y = -900, z = -180 }
  include("raid/buffs").lacking = function() return 0 end
  memory.begun, memory.stop, memory.run, memory.phase, memory.since = true, 1, { n = 1, at = 0, down = {} }, "fight", 1
  members = {}
  for i = 2, 40 do members[i - 1] = { guid = "g" .. i, name = h.members[i] } end
  local rz = {}
  wb.tell = function(n, t) if string.find(t, "^rz ") then rz[n] = t end return true end
  local function scene(from, to, dead, units, more)
    rz = {}
    for tick = from, to do
      memory.now, memory.now_tick = tick / 4, tick
      for i = 2, 40 do
        local name = h.members[i]
        on_message(name, string.format("rh 409 1000 -900 -180 %s 0 g%d 100 999%s", name == dead and "0 0 1" or "100 100 0", i, name == "garmir" and " yes" or ""))
      end
      local o = look(tick, 1, more)
      o.in_combat, o.units = true, units
      decide(o)
    end
  end
  local him = foe(1, ME, 800000, 12118)
  scene(2, 12, "vendan", { foe(2, ME, 90000) })
  expect(next(rz) == nil, "a pack is no reason for a Rebirth")
  wb.self_raise, wb.raise_self, include("class").lay_stone = function() return nil end, function() end, function() return false, "unknown" end
  scene(13, 24, "vendan", { him })
  local pull = 0
  for _, t in ipairs(said) do if string.find(t, "STONE at the pull of .*: none") then pull = pull + 1 end end
  expect(pull == 1, "and the log says once what soulstone there is", pull)
  expect(rz.garmir and string.find(rz.garmir, " vendan ", 1, true), "against a boss the druid is told whom to raise", rz.garmir)
  memory.rebirth = nil
  scene(25, 40, nil, { him }, { dead = true, health = 0 })
  expect(rz.garmir and string.find(rz.garmir, "^rz " .. ME .. " maldan "), "the leader dead: it names its druid for itself", rz.garmir)

  follower("Garmir", 11, { "Healing Touch" })
  local class, pressed = include("class"), nil
  class.raise_in_fight = function(_, guid) if guid then pressed = guid end return true end
  local hello
  wb.tell = function(n, t) if string.find(t, "^rh ") then hello = t end return true end
  did = {}
  for tick = 1, 8 do
    memory.now, memory.now_tick = tick / 4, tick
    order("fight", him.guid)
    on_message("maldan", "rz m6 vendan 1010.0 -900.0 -180.0")
    decide(look(tick, 11, { in_combat = true, units = { foe(1, "m1", 800000, 12118) } }))
  end
  expect(pressed == "m6" and not done("cast"), "the druid named raises, and heals nobody meanwhile", tostring(pressed))
  expect(hello and string.find(hello, " yes$"), "and says in its hello that it could", hello)
end
-- Saved to the old copy: at the door, all there, and nobody goes in before the server makes it anew.
start("Maldan", 1)
do
  on_input("raid first") on_input("place zg") on_input("opens zg 30")
  data = include("data")
  members = {}
  for i = 2, 20 do members[#members + 1] = { guid = "m" .. i, name = data.members[i] } end
  local z = data.instances.zg.outside.meet
  local early
  for tick = 1, 140 do
    memory.now = tick / 4
    for _, m in ipairs(members) do on_message(m.name, string.format("rh 0 %.0f %.0f %.0f 100 100 0 0 g%s 90", z.x, z.y, z.z, m.name)) end
    decide(look(tick, 1, { map = 0, x = z.x, y = z.y, z = z.z }))
    if tick <= 120 and memory.phase == "enter" then early = early or tick end
  end
  expect(not early, "the leader waits while the door is shut to us", early)
  expect(memory.phase == "enter" and memory.opens.zg == nil, "and goes in when it opens", memory.phase)
end
-- One of the others, told to go in: it stays by the meeting place, and goes when it opens.
follower("Maltok", 8, { "Frostbolt" })
do
  on_input("raid first") on_input("place zg") on_input("opens zg 30") on_input("opens aq 9000")
  data = include("data")
  local z, d = data.instances.zg.outside.meet, data.instances.zg.outside.door
  local function run(from, to)
    did = {}
    for tick = from, to do
      memory.now = tick / 4
      on_message("Maldan", string.format("rs enter 0 %.1f %.1f %.1f none 0 0 0 0 0 0 m1 none", z.x, z.y, z.z))
      decide(look(tick, 1, { map = 0, x = z.x, y = z.y, z = z.z }))
    end
  end
  memory.orders = nil
  run(1, 100)
  local heard = memory.orders and memory.orders.phase
  expect(heard == "enter" and not done("move"), "told to enter, it takes no step to a shut door", heard)
  memory.opens.zg.at = 0
  run(101, 110)
  expect(done("move"), "and goes in when it opens", heard)
  expect(type(memory.opens.aq) == "table", "the other place's door is counted by itself")
  memory.opens = 5
  run(111, 112)
end
-- A druid who tanks (raid/tank.lua, guard): a bear at the call of the pull, with nothing near yet.
follower("Sevdan", 11, { "Dire Bear Form", "Growl" })
do
  local form
  for tick = 1, 12 do
    memory.now = tick / 4
    order("ready", "none")
    decide(look(tick, 11, {}))
  end
  expect(not done("cast", "Dire Bear Form"), "no pull called: the druid tank is no bear")
  for tick = 13, 16 do
    memory.now = tick / 4
    order("pull", "none")
    decide(look(tick, 11, {}))
    form = form or done("cast", "Dire Bear Form") and tick
  end
  expect(form == 13, "the pull is called: a bear at once", form)
end
-- Its talents taken back while it stands in a town with whole gear: they are spent there.
follower("Garmir", 11, { "Rejuvenation" })
do
  local asked = 0
  include("talents").spend = function() asked = asked + 1 return true end
  for tick = 1, 20 do memory.now = tick / 4 decide(look(tick, 11, { map = 1, x = -6857, y = 752, z = 42, items = {} })) end
  expect(asked > 0, "points free in a town: spent there", asked)
end
-- In a town, far from every raid's door: on "hold" the leader makes the raid there, and one in a five of the
-- day before leaves it, so that the invitation can land. Without the word nobody is called.
do
  local place = { map = 1, x = -6868, y = 730, z = 46, items = {} }
  local function town(word)
    start("Maldan", 1, { "Defensive Stance", "Taunt", "Sunder Armor" })
    on_input("raid forty") on_input("place bwl")
    if word then on_input(word) end
    members, did = {}, {}
    for tick = 1, 60 do
      memory.now = tick / 4
      for _, n in ipairs({ "malmir", "vendan" }) do hear(n, 1, place.x, place.y, place.z) end
      decide(look(tick, 1, place))
      if done("invite") and #members == 0 then members = { { guid = "02", name = "Malmir" } } end
    end
  end
  town("hold")
  expect(done("invite", "Malmir") and done("invite", "Vendan") and done("raid"), "on hold in a town: called, and made a raid")
  expect(not done("move"), "and the leader stays where it stands")
  town()
  expect(not done("invite") and not done("raid"), "in a town without the word: nobody is called")
  for _, with in ipairs({ "Tibmir", "Maldan" }) do
    follower("Vendan", 1, { "Defensive Stance", "Taunt" })
    on_input("raid forty") on_input("place bwl")
    members, did = { { guid = "02", name = with } }, {}
    for tick = 1, 40 do memory.now = tick / 4 decide(look(tick, 1, place)) end
    expect((done("leave") ~= nil) == (with ~= "Maldan"), "in a town, grouped with " .. with .. ": the old five is left, the leader's group is not")
  end
  members = {}
end
-- Our leader dead 175 yards from the living, the boss dead (Ossirian, 30 Dec 03:39:54): a healer goes to him
-- from any distance unless a boss lives by him; the others open the boss's body and tell the leader of it.
do
  local boss, far
  local function scene(name, class, spells, by_him, down, fighting, by_us)
    follower(name, class, spells)
    on_input("raid second") on_input("place aq")
    data = include("data")
    boss, far = data.instances.aq.stops[6].boss, { x = -9339, y = 1769, z = 86 }
    local me = { x = -9314, y = 1945, z = 85 }
    local body = { guid = "oss", entry = boss, name = "Ossirian the Unscarred", dead = true, lootable = true, hostile = true, is_player = false,
                   health = 0, max_health = 1, x = -9314, y = 1935, z = 85, distance = 10, bearing = 0, unit_flags = 0, level = 63 }
    rawset(wb, "foes", function()
      local l = { body }
      if by_him then l[2] = { guid = "him", entry = by_him, dead = false, level = 63, health = 9, max_health = 9, casting_spell = 0, cast_remaining = 0, in_combat = false, is_player = false, x = by_us and me.x + 40 or far.x + 30, y = by_us and me.y or far.y, z = far.z, distance = 160, hostile = true } end
      return l
    end)
    did, told = {}, {}
    for tick = 1, 40 do
      memory.now = tick / 4
      on_message("tibdan", string.format("rs ready 509 %.0f %.0f %.0f none 0 0 0 0 0 0 m1 none none %d none", far.x, far.y, far.z, down))
      decide(look(tick, class, { map = 509, x = me.x, y = me.y, z = me.z, units = { body }, in_combat = fighting or false }))
    end
    rawset(wb, "foes", nil)
  end
  local kuri = include("data").instances.aq.stops[1].boss
  scene("Tibmir", 5, { "Resurrection" }, nil, 1)
  local m = done("move")
  expect(m and (m[1] - far.x) ^ 2 + (m[2] - far.y) ^ 2 < 21 ^ 2, "our leader dead 175 yards off, no boss by him: a healer goes to him", m and m[1] .. " " .. m[2])
  scene("Tibmir", 5, { "Resurrection" }, kuri, 1)
  expect(not done("move"), "a boss alive by him: no healer goes", done("move") and done("move")[1])
  scene("Tibmir", 5, { "Resurrection" }, kuri, 1, false, true)
  expect(not done("move"), "nor on so long a way past one alive forty yards from us", done("move") and done("move")[1])
  scene("Tibbel", 8, { "Frostbolt" }, nil, 1)
  expect(done("approach", "oss"), "the others open the boss's body meanwhile")
  expect(told.tibdan == string.format("rfell %d 509", boss), "and tell him the boss is dead", tostring(told.tibdan))
  scene("Tibbel", 8, { "Frostbolt" }, nil, 1, true)
  expect(not string.find(tostring(told.tibdan), "rfell", 1, true), "in a fight nobody says so: some rise again", tostring(told.tibdan))

  -- The leader, dead: he takes their word once, and only from this map and of a boss of this place.
  start("Tibdan", 1, { "Taunt" })
  on_input("raid second") on_input("place aq") on_input("stop 6")
  memory.run.at = 1
  local function lead(from, to, word)
    for tick = from, to do
      memory.now = tick / 4
      if word then on_message("tibbel", word) end
      on_message("tibmir", string.format("rh 509 %.0f %.0f %.0f 100 100 0 0 g2 90", far.x, far.y, far.z))
      decide(look(tick, 1, { map = 509, x = far.x, y = far.y, z = far.z, dead = true, health = 0 }))
    end
  end
  local function times() local _, n = string.gsub(table.concat(said, "|"), "boss down Ossirian", "") return n end
  lead(1, 4, string.format("rfell %d 1", boss))
  lead(5, 8, "rfell 12345 509")
  expect(times() == 0 and not memory.run.down[boss], "from another map, or of no boss of the place, it says nothing", times())
  lead(9, 20, string.format("rfell %d 509", boss))
  expect(times() == 1 and memory.run.down[boss], "the dead leader counts him dead, and says so once", times())
  memory.body_word = 5
  lead(21, 22)
end
if bad > 0 then error("failed: " .. bad) end
