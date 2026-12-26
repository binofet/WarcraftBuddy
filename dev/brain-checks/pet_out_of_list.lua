-- obs.units holds the nearest 24: what bites a beast of ours that has dropped
-- out of it is in the fight all the same (dungeon/field.lua; dg5a, the Blood
-- Furnace, 2026-12-25 21:36:38), and a creature's combat is told by its flag.
function include(n) return assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
memory = {}
wb = setmetatable({ log = function() end }, { __index = function() return function() end end })
local field = include("field")
local PET, ORC = "f140000389000001", "f1300044d8000085"
local function pet(dead) return { guid = PET, name = "Zhaathun", hostile = false, dead = dead or false, health = dead and 0 or 500, max_health = 900, x = -30, y = 0, z = 0, distance = 30, unit_flags = 0x80000 } end
local function orc(target) return { guid = ORC, name = "Laughing Skull Warden", hostile = true, dead = false, health = 900, max_health = 900, x = -28, y = 0, z = 0, distance = 28, target = target, unit_flags = 0x80000 } end
local function on(time, units) local o = { guid = "01", time = time, tick = time * 4, x = 0, y = 0, z = 0, units = units, party = {} } return #field.engaged(o, field.ours(o)) end
expect(on(10, { pet(), orc(PET) }) == 1, "the beast in view: what bites it is on us", "not")
expect(on(12, { orc(PET) }) == 1, "the beast out of the list: on us still", "not")
expect(on(38, { orc(PET) }) == 1, "for half a minute", "not")
expect(on(45, { orc(PET) }) == 0, "and no longer", "still")
expect(on(50, { pet(), orc(PET) }) == 1 and on(51, { pet(true), orc("0000000000000000") }) == 0 and on(52, { orc(PET) }) == 0, "seen dead: not ours to fight for", "still")
memory.our_beasts = 7
expect(on(60, { pet(), orc(PET) }) == 1, "memory of another shape: no fault", "not")
expect(field.in_fight(orc(PET)) and not field.in_fight({ unit_flags = 0 }) and not field.in_fight({ in_combat = true }), "combat is told by the flag", "not")
-- What a spell calls to our side has a creature's guid (dg5a, 2026-12-26 03:32:46).
memory = {}
local WATER = "f1300001fe0000c4"
local function water(entry, hostile) return { guid = WATER, entry = entry, name = "Water Elemental", hostile = hostile or false, dead = false, health = 500, max_health = 900, unit_flags = 0, x = 5, y = 0, z = 0 } end
expect(on(100, { water(510), orc(WATER) }) == 1, "what fights the mage's Water Elemental is on us", "not")
expect(on(110, { orc(WATER) }) == 1 and on(141, { orc(WATER) }) == 0, "out of the list: half a minute more", "not")
memory = {}
expect(on(200, { water(17395), orc(WATER) }) == 0, "any other creature is not ours", "it is")
expect(on(210, { water(510, true), orc(WATER) }) == 0, "nor one that is hostile", "it is")
if bad > 0 then error("failed: " .. bad) end
