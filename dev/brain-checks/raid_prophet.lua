-- The Prophet Skeram (raid/prophet.lua): the true one among his images, a sheep of whom he takes from us, and who
-- fills with our mana before him. The numbers are those of the first try, 31 Dec 2026.
local bad, inc = 0, {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua") or loadfile(BRAINS .. "/raid/" .. n .. ".lua") or loadfile(BRAINS .. "/dungeon/" .. n .. ".lua"))() end
  return inc[n]
end
local logs, near, cancelled = {}, nil, nil
memory, wb = {}, { log = function(t) logs[#logs + 1] = t end, approach = function(g) near = g end, cancel = function(id) cancelled = id end,
  spell = function(id) return ({ [1] = { name = "Polymorph" }, [2] = { name = "Frostbolt" } })[id] end, channeling = function() return 0 end }
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local prophet, data, ruins = include("raid/prophet"), include("raid/data"), include("raid/ruins")
local temple = data.instances.temple
expect(temple and temple.map == 531 and temple.stops[1].images and temple.sheep and temple.broken["Arcane Explosion"], "the Temple has a row, he is its first stop")
expect(ruins.past({ z = 428.2 }, { z = 440 }) and not ruins.past({ z = 428.2 }, { z = 430 }), "past the ramp is above it")
local drones for _, s in ipairs(temple.stops) do if s.boss == 15510 then drones = s.march end end
expect(ruins.past(drones, { z = -40 }) and not ruins.past(drones, { z = -29 }), "past the tunnel's mouth is below it")
-- The Guardians' hall: a pack in it is fought in the tunnel before it, near enough to its place for the pull (100 yards).
do
  local list = {}
  for _, f in ipairs(ruins.open(temple, { z = 3 })) do
    for _, p in ipairs({ { -8395.5, 1942.8 }, { -8397.2, 2058.1 }, { -8344.9, 1919.0 }, { -8357.0, 1822.8 }, { -8586.8, 1985.7 }, { -8636.3, 2090.4 }, { -8541.6, 2134.8 }, { -8566.9, 2177.2 }, { -8598.5, 2165.3 } }) do
      list[#list + 1] = (p[1] - f.x) ^ 2 + (p[2] - f.y) ^ 2 < f.wide ^ 2 and "1" or "0"
    end
  end
  expect(table.concat(list) == "110000000" .. "001000000" .. "000100000" .. "000010000" .. "000001000" .. "000000100" .. "000000000", "each pack of the hall has its place", table.concat(list))
  local f = temple.open[#temple.open]
  for _, p in ipairs({ { -8824.8, 1504.4 }, { -8850.7, 1524.0 }, { -8887.6, 1503.2 } }) do
    local far = math.sqrt((p[1] - f.anchor.x) ^ 2 + (p[2] - f.anchor.y) ^ 2)
    expect((p[1] - f.x) ^ 2 + (p[2] - f.y) ^ 2 < f.wide ^ 2 and far > 150 and far < f.reach + 45, "a Defender is led far from the others", far)
  end
end
local function row_of(e) for _, s in ipairs(temple.stops) do if s.boss == e then return s end end end
local function him(guid, hp, max) return { guid = guid, entry = 15263, health = hp, max_health = max or 466375 } end

expect(prophet.pick({ { guid = "s", entry = 15264, health = 1, max_health = 1 } }, row_of) == nil, "Sentinels alone: nothing of ours")
expect(prophet.pick({ him("true", 466375) }, row_of) == nil and memory.prophet.guid == "true", "alone: remembered, the kill order as ever")
local a, b, c = him("img1", 345000), him("true", 345000), him("img2", 345000)
expect(prophet.pick({ c, b, a }, row_of) == a, "three of him: an image, not he")
memory.target = "img2"
expect(prophet.pick({ a, b, c }, row_of) == c, "the one under way until it is dead")
memory.target = "true"
expect(prophet.pick({ him("late", 9000, 93275), b, him("early", 9000, 46637) }, row_of).guid == "early", "those of the first time before those of the second")
memory.target = nil
expect(prophet.pick({ a, c }, row_of) == nil and memory.prophet.guid == "true", "two images, he out of sight: not named, not forgotten")
expect(prophet.pick({ a }, row_of) == nil and memory.prophet.guid == "true", "an image alone, hurt: not taken for him")
prophet.pick({ him("again", 466375) }, row_of)
expect(memory.prophet.guid == "again", "whole and alone: another try")
memory.prophet = nil
expect(prophet.pick({ him("x", 20000, 60000), him("y", 150000) }, row_of) == nil, "never seen alone: the kill order as ever")

-- A sheep.
memory = {}
local pressed, held = nil, {}
local act = { known = function(n) return n == "Polymorph" and 1 or n == "Drain Mana" and 3 end, press = function(_, n, g) pressed = n .. " " .. g return true end,
  aura = function(g) return held[g] end, mages = { "m1", "m2" }, say = function(t) logs[#logs + 1] = t end }
local function obs(me, tick, units, more) local o = { guid = me, class = 8, tick = tick, units = units, presses = {} } for k, v in pairs(more or {}) do o[k] = v end return o end
local t1 = { guid = "t1", in_party = true, is_player = true, hostile = true, distance = 20, name = "Turned" }
local t2 = { guid = "t2", in_party = true, is_player = true, hostile = true, distance = 20, name = "Too" }
local friend = { guid = "f", in_party = true, is_player = true, hostile = false, distance = 5 }
expect(not prophet.hold(obs("m1", 100, { friend }), act) and not pressed, "nobody turned: nothing")
expect(prophet.hold(obs("m1", 100, { friend, t1 }), act) and pressed == "Polymorph t1", "one turned: the first mage", pressed)
memory, pressed = {}, nil
expect(not prophet.hold(obs("m2", 100, { t1 }), act) and not pressed, "the second goes on fighting")
expect(prophet.hold(obs("m2", 111, { t1 }), act) and pressed == "Polymorph t1", "still no sheep after a cast's time: the second")
memory, pressed = {}, nil
expect(prophet.hold(obs("m2", 100, { t1, t2 }), act) and pressed == "Polymorph t2", "two turned: one each", pressed)
memory, pressed, held = {}, nil, { t1 = true }
expect(not prophet.hold(obs("m1", 100, { t1 }), act) and not pressed, "a sheep already: nothing")
held, memory = {}, {}
prophet.hold(obs("m1", 100, { t1 }, { casting_spell = 2 }), act)
expect(cancelled == 2, "a Frostbolt under way is broken off")
memory, cancelled, pressed = {}, nil, nil
expect(prophet.hold(obs("m1", 100, { t1 }, { casting_spell = 1 }), act) and not cancelled and not pressed, "the Polymorph under way is not")
memory, t1.distance = {}, 40
expect(prophet.hold(obs("m1", 100, { t1 }), act) and near == "t1", "too far: gone to")
act.mages = { "m1" } memory = {} t1.distance = 20
local m1 = { guid = "m1", in_party = true, is_player = true, hostile = true }
expect(not prophet.hold(obs("m1", 100, { m1 }), act), "the only mage turned itself: no error")

-- His mana.
memory, pressed = {}, nil
local e = { guid = "e", entry = 15262, power = 9000, max_power = 24340, distance = 25 }
local lock = obs("w", 100, {}, { class = 9 })
expect(prophet.drain(lock, e, act) and pressed == "Drain Mana e", "a warlock takes his mana")
lock.presses = { { id = 1, stage = "launched", spell = 3, age = 0.1 } } e.power = 9500 prophet.drain(lock, e, act)
lock.presses = { { id = 2, stage = "launched", spell = 3, age = 0.1 } } e.power = 9900 pressed = nil
expect(not prophet.drain(lock, e, act) and not pressed, "twice and his mana never lower: struck instead")
memory = {} prophet.drain(lock, e, act) e.power = 9000 lock.presses = { { id = 3, stage = "launched", spell = 3, age = 0.1 } }
expect(prophet.drain(lock, e, act), "it goes down: we go on")
memory, e.power = {}, 0
expect(not prophet.drain(lock, e, act), "none left: struck")
local other = { guid = "o", entry = 15262, power = 23000, max_power = 24340 }
expect(prophet.fullest({ { guid = "s", entry = 1 }, { guid = "e", entry = 15262, power = 100, max_power = 24340 }, other }, data.mana) == other, "of two, the one nearer to bursting")
expect(prophet.fullest({ { guid = "s", entry = 1 } }, data.mana) == nil, "nobody of that kind")
-- Out before he bursts, healers too; his tank stays.
local went
local how = { role = "healer", healer = 2, holds = false, say = function() end, go = function(p) went = p end, stand = function() end, strike = function() end }
local row = data.mana[15262]
local at = { x = 0, y = 0, z = 0, tick = 5 }
local he = { guid = "e", entry = 15262, x = 10, y = 0, power = 17000, max_power = 24340, distance = 10 }
memory = {}
expect(ruins.run(at, { he }, he, row, how) and went and math.sqrt((went.x - 10) ^ 2 + went.y ^ 2) >= 43, "over two thirds: a healer goes out too, beyond forty yards")
memory, he.power = {}, 15000
expect(not ruins.run(at, { he }, he, row, how), "under two thirds: fought")
he.power, how.holds = 20000, true
expect(not ruins.run(at, { he }, he, row, how), "his tank stays")
if bad > 0 then error("failed: " .. bad) end
