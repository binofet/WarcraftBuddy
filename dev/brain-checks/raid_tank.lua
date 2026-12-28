-- raid/tank.lua: a druid takes the bear first, then taunts what is on
-- another; without the form it leaves the fight to the class file; out of a
-- fight it leaves the bear. A paladin puts up Righteous Fury, then taunts.
-- And the raid's parties: eight, whole, nobody in two, druid healers named.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

local NAMES, book, auras, cast, cancelled = {}, {}, {}, nil, nil
local function setup(spells)
  book, auras, cast, cancelled, NAMES, memory = {}, {}, nil, nil, {}, {}
  for i, name in ipairs(spells) do NAMES[i] = name book[i] = { id = i, name = name, level = 1 } end
  for k in pairs(inc) do inc[k] = nil end
  return include("raid/tank")
end
local none = function() end
wb = setmetatable({
  name = "Sevdan",
  spellbook = function() return book end, spell_count = function() return #book + (memory.n or 0) end,
  spell = function(id) return { name = NAMES[id], cost = 0, cost_percent = 0, power_type = 0, cast_time = 0, range = 30 } end,
  auras = function() return auras end,
  cast = function(id) cast = NAMES[id] return true end,
  cancel_aura = function(id) cancelled = NAMES[id] end,
}, { __index = function() return none end })

local ME = "0000000000000001"
local function look(tick, class, target)
  local foe = { guid = "f130000000000001", hostile = true, dead = false, distance = 3, bearing = 0, target = target }
  return { tick = tick, time = tick / 4, guid = ME, class = class, health = 100, max_health = 100, power = 900, max_power = 1000, power_type = 1,
           base_mana = 0, units = { foe }, party = {}, presses = {}, items = {}, in_combat = true, moving = false }, foe
end

local t = setup({ "Dire Bear Form", "Growl", "Maul" })
local obs, foe = look(100, 11, "0000000000000002")
expect(t.fight(obs, foe) and cast == "Dire Bear Form", "a druid tank takes the bear first", cast)
auras = { { spell = 1 } }
obs, foe = look(120, 11, "0000000000000002")
expect(t.fight(obs, foe) and cast == "Growl", "then growls at what is on another", cast)
obs, foe = look(140, 11, ME)
expect(t.fight(obs, foe) and cast == "Maul", "and mauls what is on it", cast)
obs = look(160, 11, ME)
obs.in_combat = false
expect(t.rest(obs) and cancelled == "Dire Bear Form", "out of a fight it leaves the bear", cancelled)

t = setup({ "Dire Bear Form", "Moonkin Form" })
auras = { { spell = 2 } }
obs, foe = look(100, 11, ME)
expect(t.fight(obs, foe) and cancelled == "Moonkin Form" and cast == nil, "from another form it leaves that first", tostring(cancelled) .. " " .. tostring(cast))
auras = {}
obs, foe = look(101, 11, ME)
expect(t.fight(obs, foe) and cast == "Dire Bear Form", "and takes the bear on the next tick", cast)

-- One in a rage strikes it: Barkskin at once, at full health; not for one that is calm, or that strikes another.
t = setup({ "Dire Bear Form", "Barkskin", "Maul", "Enrage", "Thorns", "Weakness" })
do
  local plain, spell, on = wb.auras, wb.spell, {}
  wb.auras = function(guid) return guid == ME and auras or on end
  wb.spell = function(id)
    local f = spell(id)
    if NAMES[id] == "Enrage" then f.auras, f.points = { 79, 138, 0 }, { 10, 30, 0 } end
    if NAMES[id] == "Thorns" then f.auras, f.points = { 15, 0, 0 }, { 20, 0, 0 } end
    if NAMES[id] == "Weakness" then f.auras, f.points = { 138, 0, 0 }, { -20, 0, 0 } end
    return f
  end
  auras = { { spell = 1 } }
  local function press_at(tick, what, target)
    on, cast = what and { { spell = what } } or {}, nil
    local o, one = look(tick, 11, target or ME)
    t.fight(o, one)
    return cast
  end
  expect(press_at(100, nil) == "Maul", "calm: no Barkskin", cast)
  expect(press_at(140, 5) == "Maul", "another mark on it is no rage", cast)
  expect(press_at(180, 6) == "Maul", "nor is one that slows its blows", cast)
  expect(press_at(220, 4, "0000000000000002") ~= "Barkskin", "raging, but on another: not yet", cast)
  local lines, log, cd = {}, wb.log, rawget(wb, "cooldown")
  wb.log = function(s) if string.find(s, "^RAGE") then lines[#lines + 1] = s end end
  expect(press_at(260, 4) == "Barkskin", "raging and on us: Barkskin at full health", cast)
  expect(#lines == 1 and string.find(lines[1], "Enrage 4, no end left: Barkskin pressed", 1, true), "written down: by what, for how long, pressed", lines[1])
  wb.cooldown = function(id) return NAMES[id] == "Barkskin" and 30 or 0 end
  memory.rage_said = nil
  press_at(300, 4) press_at(304, 4)
  expect(#lines == 2 and string.find(lines[2], "not ready", 1, true), "not ready: written once for each rage", table.concat(lines, "|"))
  wb.log, wb.cooldown = log, cd
  wb.auras, wb.spell = plain, spell
end

-- Two beside it: one roar, then Berserk, then Mangle before Swipe; the roar again only once it is gone.
t = setup({ "Dire Bear Form", "Demoralizing Roar", "Berserk", "Mangle (Bear)", "Swipe (Bear)", "Demoralizing Shout" })
do
  local plain, on, cools = wb.auras, {}, {}
  wb.auras = function(guid) return guid == ME and auras or on end
  wb.cooldown = function(id) return cools[NAMES[id]] or 0 end
  local function two(tick)
    local o, one = look(tick, 11, ME)
    o.units[2] = { guid = "f130000000000002", hostile = true, dead = false, distance = 4, bearing = 0, target = ME }
    cast = nil
    t.fight(o, one)
    return cast
  end
  auras = { { spell = 1 } }
  local first = two(100)
  expect(first == "Demoralizing Roar", "two beside it: the roar first", first)
  on = { { spell = 2 } }
  local second = two(110)
  expect(second == "Berserk", "it is on them: Berserk", second)
  cools.Berserk = 180
  local third = two(120)
  expect(third == "Mangle (Bear)", "then Mangle", third)
  cools["Mangle (Bear)"] = 6
  local fourth = two(130)
  expect(fourth == "Swipe (Bear)", "and Swipe while Mangle cools", fourth)
  on = { { spell = 6 } }
  local fifth = two(140)
  expect(fifth ~= "Demoralizing Roar", "a warrior's shout is on them: no roar over it", fifth)
  -- A third comes, without it; and one who never takes it is roared at once, not for ever.
  local bare = "f130000000000003"
  local worn = wb.auras
  wb.auras = function(guid) if guid == bare then return {} end return worn(guid) end
  local function three(tick)
    local o, one = look(tick, 11, ME)
    o.units[2] = { guid = bare, hostile = true, dead = false, distance = 4, bearing = 0, target = ME }
    cast = nil
    t.fight(o, one)
    return cast
  end
  local sixth, seventh = three(141), three(148)
  expect(sixth == "Demoralizing Roar", "one comes late without it: roared at", sixth)
  expect(seventh ~= "Demoralizing Roar", "it does not take: not roared at again and again", seventh)
  wb.auras = worn
  on, cools = {}, { Berserk = 0, ["Demoralizing Roar"] = 5, ["Mangle (Bear)"] = 0 }
  local o, one = look(150, 11, ME)
  cast = nil
  t.fight(o, one)
  expect(cast == "Mangle (Bear)", "one alone: Berserk is kept", cast)
  wb.auras, wb.cooldown = plain, nil
end

-- In a raid: a bear from the call of the pull on, and it stays one until the fight is over.
t = setup({ "Dire Bear Form", "Moonkin Form" })
local said = {}
wb.log = function(text) said[#said + 1] = text end
obs = look(100, 11, ME)
obs.in_combat = false
expect(not t.guard(obs, false) and cast == nil, "no pull called: no bear", cast)
obs = look(104, 11, ME)
obs.in_combat = false
expect(t.guard(obs, true) and cast == "Dire Bear Form", "the pull is called: a bear before anything strikes", cast)
auras = { { spell = 1 } }
obs = look(108, 11, ME)
obs.in_combat = false
expect(not t.guard(obs, true) and not t.rest(obs) and cancelled == nil, "and not out of it again while the pull is on its way", cancelled)
obs = look(112, 11, ME)
obs.health = 90
t.guard(obs, true)
expect(#said == 1 and string.find(said[1], "first blow: a bear, 90 of 100", 1, true), "what it was at the first blow is written", said[1])
obs = look(116, 11, ME)
obs.health = 80
t.guard(obs, true)
expect(#said == 1, "once in a fight", said[2])
obs = look(120, 11, ME)
obs.in_combat = false
expect(not t.guard(obs, false) and t.rest(obs) and cancelled == "Dire Bear Form", "the fight over, it leaves the bear", cancelled)
auras, cast = {}, nil
obs = look(124, 11, ME)
obs.casting_spell = 5
expect(not t.guard(obs, true) and cast == nil, "not in the middle of a cast", cast)
auras = { { spell = 2 } }
obs = look(128, 11, ME)
cancelled = nil
expect(t.guard(obs, true) and cancelled == "Moonkin Form" and cast == nil, "out of another form first", cancelled)
obs = look(132, 1, ME)
expect(not t.guard(obs, true), "a warrior is not asked")

t = setup({ "Wrath" })
obs, foe = look(100, 11, ME)
expect(not t.fight(obs, foe), "no bear form known: the class file fights", cast)

t = setup({ "Righteous Fury", "Hand of Reckoning" })
obs, foe = look(100, 2, "0000000000000002")
expect(t.fight(obs, foe) and cast == "Righteous Fury", "a paladin tank puts up Righteous Fury", cast)
auras = { { spell = 1 } }
obs, foe = look(120, 2, "0000000000000002")
expect(t.fight(obs, foe) and cast == "Hand of Reckoning", "then takes what is on another", cast)
obs, foe = look(140, 1, ME)
expect(not t.fight(obs, foe), "a warrior is left to party.lua")

-- What the tank talents teach is pressed.
t = setup({ "Righteous Fury", "Holy Shield", "Hammer of the Righteous" })
auras = { { spell = 1 } }
obs, foe = look(100, 2, ME)
expect(t.fight(obs, foe) and cast == "Holy Shield", "hit, a paladin puts up Holy Shield", cast)
auras = { { spell = 1 }, { spell = 2 } }
obs, foe = look(120, 2, ME)
expect(t.fight(obs, foe) and cast == "Hammer of the Righteous", "and hammers", cast)
t = setup({ "Defensive Stance", "Shield Slam", "Devastate", "Last Stand" })
auras = { { spell = 1 } }
obs, foe = look(100, 1, ME)
expect(t.raid(obs, foe) and cast == "Shield Slam", "a raid's warrior slams with the shield", cast)
obs, foe = look(102, 1, ME)
expect(t.raid(obs, foe) and cast == "Devastate", "then devastates", cast)
obs, foe = look(120, 1, ME)
obs.health = 30
expect(t.raid(obs, foe) and cast == "Last Stand", "and near death makes a last stand", cast)

obs, foe = look(140, 1, ME)
wb.cooldown = function(id) return NAMES[id] == "Shield Slam" and 4 or 0 end
expect(t.raid(obs, foe) and cast == "Devastate", "what is cooling down is passed over", cast)
wb.cooldown = nil

obs, foe = look(160, 1, ME)
obs.presses = { { spell = 3, stage = "launched", age = 0.5 } }
cast = nil
expect(t.raid(obs, foe) and cast == nil, "nothing is pressed into the shared second and a half", cast)
obs, foe = look(170, 1, ME)
expect(t.raid(obs, foe) and cast == "Shield Slam", "and it goes on after it", cast)

t = setup({ "Defensive Stance", "Shield Slam", "Shield Wall" })
auras = { { spell = 1 } }
obs, foe = look(180, 1, ME)
obs.health, t.keep_wall = 20, true
expect(t.raid(obs, foe) and cast == "Shield Slam", "the wall is kept for the boss ahead", cast)
obs, foe = look(200, 1, ME)
obs.health, t.keep_wall = 20, nil
expect(t.raid(obs, foe) and cast == "Shield Wall", "and used when none is kept", cast)
t = setup({ "Defensive Stance", "Shield Slam", "Bloodrage" })
auras = { { spell = 1 } }
obs, foe = look(200, 1, ME)
obs.power = 0
expect(t.raid(obs, foe) and cast == "Bloodrage", "with no rage it makes some first", cast)
obs, foe = look(220, 1, ME)
expect(t.raid(obs, foe) and cast == "Shield Slam", "with plenty it slams", cast)
obs, foe = look(240, 1, ME)
obs.power, obs.health, cast = 0, 50, nil
t.raid(obs, foe)
expect(cast ~= "Bloodrage", "hurt, it does not pay for rage in health", cast)

local data = assert(loadfile(BRAINS .. "/dungeon/instances.lua"))()
local seen, raid, wrong = {}, 0, {}
local RAID = { maldan = 1, vendan = 1, hoxdan = 1, gardan = 1, tibdan = 1, sevdan = 1, nordan = 1, paxdan = 1 }
for _, p in ipairs(data.parties) do
  if RAID[p[1]] then
    raid = raid + 1
    if #p ~= 5 or not data.instances[p.instance] then wrong[#wrong + 1] = p[1] end
  end
  for _, n in ipairs(p) do if seen[n] then wrong[#wrong + 1] = n .. " twice" end seen[n] = p end
end
expect(raid == 8 and #wrong == 0, "eight raid parties of five, nobody in two", raid .. " " .. table.concat(wrong, " "))
expect(seen.garmir.healer == "garmir" and seen.paxmir.healer == "paxmir", "the druid healers are named")
if bad > 0 then error("failed: " .. bad) end
