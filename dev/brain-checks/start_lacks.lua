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
if bad > 0 then error("failed: " .. bad) end
