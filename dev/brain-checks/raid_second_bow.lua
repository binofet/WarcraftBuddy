-- A broken bow is changed for another of the same shot, the best one first, and nothing else is.
memory = {}
local bags, on, said = {}, {}, {}
local FACTS = { [1] = { class = 2, subclass = 3, dps = 40 }, [2] = { class = 2, subclass = 3, dps = 30 }, [3] = { class = 2, subclass = 2, dps = 50 },
                [4] = { class = 2, subclass = 3, dps = 60, required_level = 70 }, [5] = { class = 4, subclass = 0 }, [6] = { class = 2, subclass = 3, dps = 35 } }
wb = { items = function() return bags end, item = function(e) return FACTS[e] end, log = function(s) said[#said + 1] = s end, equip = function(g, slot) on[#on + 1] = g .. "@" .. slot end }
local bow = assert(loadfile(BRAINS .. "/raid/second_bow.lua"))()
local function has(e, worn, left) return { entry = e, guid = "i" .. e, worn = worn or false, bag = 255, slot = worn and 17 or 30, durability = left, max_durability = 75 } end
local function at(tick, class) return { tick = tick, class = class or 3, level = 60, in_combat = true } end
bags = { has(1, true, 20), has(2, false, 75) }
assert(not bow.take(at(2)) and #on == 0, "a whole one stays")
bags = { has(1, true, 0), has(2, false, 75), has(3, false, 75), has(4, false, 75), { entry = 5, guid = "i5" }, has(6, false, 75) }
assert(not bow.take(at(4, 1)) and #on == 0, "a warrior is not meant")
assert(bow.take(at(6)) and on[1] == "i6@17", "the best gun he may use, not the bow: " .. tostring(on[1]))
assert(bow.take(at(8)) and on[2] == "i2@17", "refused: the next")
assert(not bow.take(at(10)) and #on == 2 and said[#said]:find("no other"), "none left: said, once")
local n = #said
bow.take(at(12)) assert(#said == n, "once")
assert(bow.is(has(1)) and bow.is(has(3)) and not bow.is({ entry = 5 }), "a gun and a bow are kept, a cloak is none")
bags = { has(6, true, 75), has(1, false, 0) }
assert(not bow.take(at(14)) and memory.second_bow == nil, "a whole one in hand: over")
