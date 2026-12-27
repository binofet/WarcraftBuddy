-- A learned teleport that sets us down near the goal is a way like any other (world/jump.lua): Dunmir knew the way to
-- Moonglade, carried three finished quests for somebody there, and never cast it (26 Dec).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local MOON, STONE = 18960, 8690
local DENDRITE = { map = 1, x = 8020, y = -2679, z = 493 }
local o, said, casts, used, cool, book, planning, hot, version
local function start()
  inc, memory = {}, { stats = { idle = 0, stuck = 0 } }
  said, casts, used, cool, planning, hot = {}, {}, {}, {}, false, false
  version = (version or 1) + 1
  book = { { id = MOON, name = "Teleport: Moonglade" }, { id = 5176, name = "Wrath" } }
  o = { guid = "0x0000000000000a01", tick = 1000, time = 250, map = 1, x = -4920, y = -1095, z = 0, race = 6, class = 11, level = 31, health = 100, max_health = 100,
        units = {}, objects = {}, party = {}, items = { { entry = 6948, guid = "0x1", count = 1 } }, errands = {}, presses = {}, auras = {}, quests = {}, free_slots = 5 }
  wb = setmetatable({ name = "Dunmir", log = function(t) said[#said + 1] = t end, kept = function() return {} end,
    spell_count = function() return version end, spellbook = function() return book end,
    spell = function(id) return { cast_time = id == MOON and 10 or 0, effects = {}, range = 0 } end,
    cooldown = function(id) return cool[id] or 0 end, home = function() return 1, -5438, -2445 end,
    stop = function() o.moving = false end,
    cast = function(id) assert(type(id) == "number" and not o.moving and not o.in_combat, "refused") casts[#casts + 1] = id o.casting_spell = id return true end,
    use_item = function(g) used[#used + 1] = g return true end,
    ground_levels = function() return {} end,
    path_from = function() if planning then return nil, "planning" end return { points = { { 8020, -2679, 493 } } } end,
  }, { __index = function() return function() end end })
  local travel = include("travel")
  travel.hottest = function() if hot then return 8000, -2679, 55 end end
  include("life")
  return travel.jumps()
end
local jump = start()
expect(jump.serves(o, DENDRITE) == MOON, "13,000 yd off, the spell learned: it serves")
o.moving = true
expect(jump.to(o, DENDRITE) == "going" and #casts == 0 and not o.moving, "on the move: stands first")
o.tick = 1001
expect(jump.to(o, DENDRITE) == "going" and casts[1] == MOON, "then casts it")
for t = 1002, 1041 do o.tick = t if jump.to(o, DENDRITE) ~= "going" then expect(false, "held still for the whole cast", t) end end
o.casting_spell = nil
o.tick = 1042
expect(jump.to(o, DENDRITE) == "going" and #casts == 1, "cast, and not yet carried: waits")
o.tick, o.x, o.y, o.z = 1044, 7992, -2680, 512
expect(jump.to(o, DENDRITE) == nil and said[#said]:find("there", 1, true), "there: on by foot")
expect(jump.serves(o, DENDRITE) == nil, "30 yd from the goal: walked, not cast again")
memory.jump.no_ride = o.tick + 9            -- (the druids' ride out: moonglade_ride.lua)
expect(jump.back(o, { map = 1, x = 3000, y = -1000, z = 0 }) == true and used[1] == "0x1", "no way on: home by the hearthstone")
expect(jump.back(o, DENDRITE) == false and #used == 1, "once")
-- Only where it saves time, by the game's own figures: ten seconds' cast, a mount's one and a half and 60% more speed.
do
  local KODO = 64657
  local function near(yards, own, up)
    local jump = start()
    if own then book[#book + 1] = { id = KODO, name = "White Kodo" } end
    local plain = wb.spell
    wb.spell = function(id) if id == KODO then return { cast_time = 1.5, auras = { 78, 32 }, points = { 1, 60 } } end return plain(id) end
    wb.mounted = function() return up or false end
    o.x, o.y, o.z = DENDRITE.x, DENDRITE.y - yards, 490
    return jump.serves(o, DENDRITE)
  end
  expect(near(125, true, true) == nil, "125 yd, mounted: ridden, not cast (Dunmir, 26 Dec)")
  expect(near(125, true) == nil, "125 yd, a mount to get on: ridden too")
  expect(near(125) == MOON, "125 yd afoot, no mount: the cast is the quicker")
  expect(near(90) == nil, "90 yd afoot: walked")
  expect(near(400, true, true) == MOON, "400 yd, mounted: cast")
end
-- What it is not for.
jump = start() o.x, o.y = 7950, -2650
expect(jump.serves(o, DENDRITE) == nil, "nearer on foot than the cast takes: no")
jump = start() expect(jump.serves(o, { map = 1, x = -5000, y = -2000, z = 0 }) == nil, "a goal on our own side of the world: no")
jump = start() expect(jump.serves(o, { map = 0, x = 1773, y = 61, z = 0 }) == nil, "another continent: no")
jump = start() book = { { id = 5176, name = "Wrath" } } expect(jump.serves(o, DENDRITE) == nil, "not learned: no")
version = version + 1 book = { { id = MOON } } expect(jump.serves(o, DENDRITE) == MOON, "learned since: yes")
jump = start() cool[STONE] = 900 expect(jump.serves(o, DENDRITE) == nil and jump.to(o, DENDRITE) == nil, "no hearthstone ready to come back with: no")
jump = start() o.items = {} expect(jump.serves(o, DENDRITE) == nil, "no hearthstone at all: no")
jump = start() o.in_combat = true expect(jump.to(o, DENDRITE) == nil and #casts == 0, "in a fight: no")
jump = start() hot = true expect(jump.serves(o, DENDRITE) == nil and jump.serves(o, DENDRITE) == nil and #said == 1, "ground over us on from there: no, and said once", #said)
o.level = 60 hot = false expect(jump.serves(o, DENDRITE) == MOON, "another level: asked again")
jump = start() planning = true expect(jump.serves(o, DENDRITE) == nil, "the way on still planned: not yet")
planning = false expect(jump.serves(o, DENDRITE) == MOON, "planned: yes")
jump = start() book = { { id = 3567 } }
expect(jump.serves(o, { map = 1, x = 1500, y = -4200, z = 20 }) == nil, "a mage without its rune: no")
o.items[2] = { entry = 17031, guid = "0x2", count = 1 }
expect(jump.serves(o, { map = 1, x = 1500, y = -4200, z = 20 }) == 3567, "with one: yes")
-- With others: never.
jump = start() o.party = { { guid = "0x9", name = "Dunzin" } } expect(jump.serves(o, DENDRITE) == nil and jump.to(o, DENDRITE) == nil and #casts == 0, "in a party: walks with it")
o.party = {} memory.company = { co = { quest = next(include("company").OPEN), members = {}, caller = "x", phase = "go", till = 99999 } }
expect(include("company").on() and jump.serves(o, DENDRITE) == nil, "called to a company: no")
memory.company = nil memory.quest = { trip = { mates = { dunzin = true } } } expect(jump.serves(o, DENDRITE) == nil, "a hand-in trip together: no")
memory.quest = { trip = { leader = "dunzin" } } expect(jump.serves(o, DENDRITE) == nil, "joined another's: no")
memory.quest = { trip = {} } expect(jump.serves(o, DENDRITE) == MOON, "a trip alone: yes")
jump = start() jump.alone = nil expect(jump.serves(o, DENDRITE) == nil and include("travel").jumps().to(o, DENDRITE) == nil, "a policy that says nothing of it (dungeon party, artisan): never")
-- Held still for the cast, whoever asks, and the stone is not cast over by it.
jump = start() expect(not include("travel").homing(o), "nothing cast: not held")
include("travel").to(o, DENDRITE) expect(casts[1] == MOON and include("travel").homing(o), "held still while it is cast")
o.tick, o.casting_spell, o.x, o.y = 1003, nil, 7992, -2680
memory.travel = memory.travel or {} memory.travel.x = 5
jump.to(o, DENDRITE) expect(memory.travel.x == nil and not include("travel").homing(o), "there: the walk planned anew, held no more")
-- (Muradin's three.) No height: the way on cannot be judged, so no spell.
jump = start() hot = true expect(jump.serves(o, { map = 1, x = 2300, y = -2520 }) == nil, "a goal without a height: no")
-- life.lua ends its tick on homing() for the whole cast; M.to is asked again only after it.
jump = start() jump.to(o, DENDRITE)
for t = 1001, 1040 do o.tick = t if not include("travel").homing(o) then expect(false, "held for the whole cast", t) end end
o.tick, o.casting_spell = 1041, nil
expect(jump.to(o, DENDRITE) == "going" and jump.busy(), "the cast over, not yet carried: no failure booked", said[#said])
o.tick, o.x, o.y, o.z = 1043, 7992, -2680, 512
jump.to(o, { map = 1, x = 7950, y = -2600, z = 490 })            -- it is an errand that asks at that moment
expect(memory.jump.landed ~= nil, "and carried: the landing is known")
expect(jump.back(o, { map = 1, x = 7975, y = -2690, z = 490 }) == false and #used == 0, "a trader close by with no way to him: no reason to leave")
memory.jump.no_ride = o.tick + 9
expect(jump.back(o, DENDRITE) == true and #used == 1, "no way to the one it was cast for: home")
-- Refused, or struck while casting: left for ten minutes.
jump = start() jump.to(o, DENDRITE) o.casting_spell = nil o.tick = 1010
expect(jump.to(o, DENDRITE) == nil and jump.serves(o, DENDRITE) == nil, "it did not carry us: not again at once")
o.tick = 1010 + 2400
expect(jump.serves(o, DENDRITE) == MOON, "ten minutes on: again")
memory.jump = { cast = 1, rest = "x", judged = 3, landed = 5 }
expect(pcall(jump.to, o, DENDRITE) and pcall(jump.back, o, DENDRITE), "a memory of another shape: no error")
-- quest.lua takes the hand-in for it, however far.
jump = start()
wb.quest_givers = function(id) return id == 27 and { { kind = "creature", entry = 11802, ender = true } } or {} end
wb.spawns = function(e) return e == 11802 and { DENDRITE } or {} end
wb.quest_poi = function() return {} end
wb.move_to = function() return true end
wb.path = function() return nil, "no path" end
o.quests = { { id = 27, complete = true, objectives = {} } }
local quest, travel = include("quest"), include("travel")
for t = 1001, 1010 do o.tick = t quest.step(o, function(obs, place, within) return travel.to(obs, place, within) end) end
expect(casts[1] == MOON, "a finished quest for one who stands there: the spell is cast", table.concat(said, " | "))
-- From another folder (artisans, dungeon parties) the files are "world/...": found, and one copy of each.
inc = {}
local here = include
function include(n) assert(string.sub(n, 1, 6) == "world/" or loadfile(BRAINS .. "/" .. n .. ".lua"), "include: cannot read " .. n) return here(n) end
expect(pcall(function() local t = include("world/travel") assert(t.jumps().travel == t) assert(t.to(o, DENDRITE)) end), "included as world/travel: no error")
if bad > 0 then error(bad .. " wrong") end
