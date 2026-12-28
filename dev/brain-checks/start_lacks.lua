-- dungeon/camp.lua, what a run may not begin without (Thrall, 2026-12-25):
-- "a" a ranged weapon worn and under two stacks of ammunition, "b" a worn
-- piece under a fifth of its durability, "r" fewer than four free slots,
-- "t" a level past the last training; "-" with none.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local ITEMS = {}
local INFO = { [2504] = { class = 2, subclass = 2 }, [2515] = { class = 6, subclass = 2 }, [100] = { class = 4, subclass = 3 } }
wb = setmetatable({ log = none, items = function() return ITEMS end, item = function(e) return INFO[e] end, spell = function() return nil end,
                    spellbook = function() return {} end, services = function() return {} end }, { __index = function() return none end })
memory = {}
local camp = include("camp")
local function obs(free) return { tick = 100, time = 25, level = 21, class = 3, money = 0, free_slots = free, items = ITEMS, auras = {}, units = {}, party = {} } end
local function bow() return { entry = 2504, worn = true, slot = 17, count = 1, durability = 40, max_durability = 50 } end
ITEMS = { bow(), { entry = 2515, count = 800 }, { entry = 2515, count = 199 } }
expect(camp.start_lacks(obs(10)) == "a", "a bow worn and 999 arrows: a", camp.start_lacks(obs(10)))
ITEMS = { bow(), { entry = 2515, count = 800 }, { entry = 2515, count = 200 } }
expect(camp.start_lacks(obs(10)) == "-", "1,000 arrows, gear sound, ten slots free: nothing", camp.start_lacks(obs(10)))
do   -- shots on the way, a restart, and those who only draw with a bow
  local function lacks(n, class) ITEMS = { bow(), { entry = 2515, count = n } } local o = obs(10) o.class = class or 3 return camp.start_lacks(o) end
  local kept, was_keep, was_kept = { other = 7 }, rawget(wb, "keep"), rawget(wb, "kept")
  rawset(wb, "keep", function(k) kept = k return true end) rawset(wb, "kept", function() return kept end)
  memory.quiver_full = "x"
  expect(lacks(950) == "a", "a hunter never seen with 1,000: 950 are too few", lacks(950))
  expect(lacks(1000) == "-" and lacks(990) == "-", "begun with 1,000, ten shot: enough", lacks(990))
  memory.quiver_full = nil
  expect(lacks(990) == "-" and kept.other == 7, "the same after a restart", lacks(990))
  expect(lacks(899) == "a" and lacks(950) == "a", "under 900: too few, until 1,000 again", lacks(950))
  expect(lacks(999, 4) == "-" and lacks(401, 4) == "-" and lacks(399, 4) == "a", "a rogue with 999 or 401: enough; 399: a", lacks(401, 4))
  expect(lacks(999, 1) == "-", "a warrior with 999: enough", lacks(999, 1))
  rawset(wb, "keep", was_keep) rawset(wb, "kept", was_kept)
end
ITEMS = { { entry = 100, worn = true, slot = 5, count = 1, durability = 19, max_durability = 100 } }
expect(camp.start_lacks(obs(10)) == "b", "a worn piece at 19 of 100: b", camp.start_lacks(obs(10)))
ITEMS = { { entry = 100, worn = true, slot = 5, count = 1, durability = 20, max_durability = 100 } }
expect(camp.start_lacks(obs(10)) == "-", "at 20 of 100: nothing", camp.start_lacks(obs(10)))
expect(camp.start_lacks(obs(3)) == "-", "three free slots, nothing a smith buys: nothing (a round would free none)", camp.start_lacks(obs(3)))
INFO[200] = { class = 15, subclass = 0 }
ITEMS[#ITEMS + 1] = { entry = 200, count = 5, sell_price = 38 }
expect(camp.start_lacks(obs(3)) == "r", "three free slots and one stack to sell: r", camp.start_lacks(obs(3)))
expect(camp.start_lacks(obs(2)) == "-", "two free slots and one stack to sell: nothing (still under four after it)", camp.start_lacks(obs(2)))
expect(camp.start_lacks(obs(4)) == "-", "four free slots: nothing", camp.start_lacks(obs(4)))
ITEMS = { bow(), { entry = 100, worn = true, slot = 5, count = 1, durability = 0, max_durability = 100 } }
expect(camp.start_lacks(obs(0)) == "ab", "no arrows, a broken piece, no room and nothing to sell: ab", camp.start_lacks(obs(0)))
local o = obs(10) o.free_slots = nil
ITEMS = {}
expect(camp.start_lacks(o) == "-", "free slots not told: no error, nothing", camp.start_lacks(o))
-- A hunter with no pet out says "h"; with one, or where the client has no
-- pet call at all, nothing.
local h = obs(10) h.class = 3
rawset(wb, "pet", function() return nil end)
rawset(wb, "spell_count", function() return 0 end)
expect(camp.start_lacks(h) == "-", "a hunter, no pet, Tame Beast not known: nothing to wait for", camp.start_lacks(h))
rawset(wb, "spell_count", function() return 1 end)
rawset(wb, "spellbook", function() return { { id = 1515, name = "Tame Beast", level = 10 } } end)
expect(camp.start_lacks(h) == "h", "a hunter, no pet: h", camp.start_lacks(h))
rawset(wb, "pet", function() return "f140000000000001" end)
expect(camp.start_lacks(h) == "-", "a hunter with its pet out: nothing", camp.start_lacks(h))
h.class = 1
rawset(wb, "pet", function() return nil end)
expect(camp.start_lacks(h) == "-", "a warrior: nothing", camp.start_lacks(h))
-- A tank's own sword and shield broken in the bags, a whole two-hander on for them
-- (Guxdan, 2026-12-26 22:44): "b", and a smith is due; spare arms are nobody's lack.
do
  local class = { skill = { { name = "Shield", id = 1, level = 1 }, { name = "Two-Handed Axes", id = 2, level = 1 }, { name = "One-Handed Swords", id = 3, level = 1 } } }
  rawset(wb, "spellbook", function() return class.skill end) rawset(wb, "spell_count", function() return 3 end)
  INFO[301], INFO[302] = { class = 4, subclass = 6, inventory_type = 14, armor = 528 }, { class = 2, subclass = 1, inventory_type = 17, dps = 22 }
  INFO[303], INFO[304] = { class = 2, subclass = 7, inventory_type = 13, dps = 14 }, { class = 4, subclass = 6, inventory_type = 14, armor = 100 }
  local function gear(shield, old)
    ITEMS = { { guid = "axe", entry = 302, worn = true, slot = 15, count = 1, inventory_type = 17, durability = 95, max_durability = 95 },
              { guid = "shield", entry = 301, worn = false, slot = 25, count = 1, inventory_type = 14, durability = shield, max_durability = 80 },
              { guid = "old", entry = 304, worn = false, slot = 26, count = 1, inventory_type = 14, durability = old or 50, max_durability = 50 } }
    memory.traded = nil
    return obs(12)
  end
  local function lack(o) o.class = 1 return camp.start_lacks(o) end
  camp.tank = true
  expect(lack(gear(0)) == "b" and camp.needs(gear(0)), "a tank's shield broken in the bags: b, and to a smith", lack(gear(0)))
  expect(lack(gear(80)) == "-" and not camp.needs(gear(80)), "whole in the bags: nothing", lack(gear(80)))
  expect(lack(gear(80, 0)) == "-" and not camp.needs(gear(80, 0)), "a worse one broken beside it: nothing", lack(gear(80, 0)))
  camp.tank = false
  expect(lack(gear(0)) == "-" and not camp.needs(gear(0)), "one who is no tank: only what is worn counts", lack(gear(0)))
end
-- As many places as bosses (places.lua; Thrall, 2026-12-28).
do
  camp.tank = false
  local function bag(n) ITEMS = {} for i = 1, n do ITEMS[i] = { guid = "j" .. i, entry = 200, count = 5, sell_price = 38 } end memory.traded = nil end
  local function lack(free, n) bag(n) local o = obs(free) o.class = 1 return camp.start_lacks(o), camp.needs(o) end
  camp.places = 7
  local s, trip = lack(5, 2)
  expect(s == "r" and trip, "five places for seven bosses, two stacks to sell: r, and the smith buys", s .. " " .. tostring(trip))
  s, trip = lack(5, 1)
  expect(s == "-" and not trip, "one stack: seven not reached, no round for it", s .. " " .. tostring(trip))
  expect(lack(2, 2) == "r", "two places, two stacks: four reached, as before", (lack(2, 2)))
  s, trip = lack(7, 3)
  expect(s == "-", "seven for seven: nothing", s)
  camp.keep_all = true
  s, trip = lack(1, 9)
  expect(s == "-" and not trip, "a raid's five sells nothing: no round for room", s .. " " .. tostring(trip))
  camp.keep_all, camp.places = false, nil
  expect(lack(5, 2) == "-", "inside, or no dungeon named: four, as before", (lack(5, 2)))
  local places = include("places")
  local here = { map = 229, stops = { { boss = 1 }, { x = 1 }, { boss = 2 }, { boss = 2 }, { boss = 3 } } }
  local said = {}
  rawset(wb, "log", function(t) said[#said + 1] = t end)
  local function at(map, free, ghost) return places.step({ map = map, free_slots = free, ghost = ghost }, here) end
  memory.places_map = nil
  expect(at(0, 1) == 3 and #said == 0, "outside: three bosses, one with two stops; no line yet", #said)
  expect(at(229, 1) == nil and #said == 1 and said[1]:find("1 free places for 3 bosses", 1, true), "in with one place: a line, and in", said[1])
  at(229, 1) at(229, 0)
  expect(#said == 1, "once", #said)
  at(0, 1) at(229, 1, true)
  expect(#said == 1, "a ghost on the way back: no line", #said)
  at(0, 3) at(229, 3)
  expect(#said == 1, "three for three: no line", #said)
  memory.places_map = "x"
  expect(at(229, 3) == nil, "memory of another shape: no error")
end
if bad > 0 then error("failed: " .. bad) end
