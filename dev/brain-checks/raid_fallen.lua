-- raid/fallen.lua and raid/arrows.lua: which bosses are dead, told by the leader; a boss beyond the nearest
-- twenty-four; arrows set before a shot. Against a stand-in.
local function load(n) return assert(loadfile(BRAINS .. "/raid/" .. n .. ".lua"))() end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local here = { map = 469, stops = { { boss = 1 }, { boss = 2 }, { boss = 0 }, { boss = 3 } } }
memory, wb = {}, {}
local f, a = load("fallen"), load("arrows")
expect(f.told(here, { down = { [1] = true, [2] = true, [99] = true, ["guid"] = true } }) == "1,2", "the dead of this place are told, nothing else")
expect(f.told(here, {}) == "none" and f.told(here, nil) == "none", "none dead, none told")
f.heard(here, "1,2", 469)
expect(memory.run.down[1] and memory.run.down[2] and not memory.run.down[3], "heard by one who began with nothing: both are dead")
memory.run.down[3], memory.run.down.other = true, true
f.heard(here, "1", 469)
expect(memory.run.down[1] and not memory.run.down[2] and not memory.run.down[3] and memory.run.down.other, "whom he counts alive lives; what is no boss of ours stays")
f.heard(here, "none", 1)
expect(memory.run.down[1], "his word from another map says nothing")
memory.run = 5
f.heard(here, "2", 469)
expect(memory.run.down[2], "a memory of another shape is begun anew")
wb.foes = function() return { { entry = 2, guid = "far", x = 1, distance = 105 }, { entry = 3, guid = "dead", dead = true, x = 1, distance = 5 }, { entry = 2, guid = "near", x = 1, distance = 80 } } end
expect((f.seen({}, here.stops[2]) or {}).guid == "near" and not f.seen({}, here.stops[4]) and not f.seen({}, here.stops[3]), "the living boss of the stop is seen however many are nearer; a dead one is not")
-- One who walks a round.
do
  local at, told = nil, {}
  wb.foes = function() return at and { { entry = 2, guid = "him", x = at, y = 0, distance = 105 } } or {} end
  local function wait(from, to) local ok, u for t = from, to do ok, u = f.walks({ tick = t }, here.stops[2], function(s) told[#told + 1] = s end) end return ok, u end
  expect(wait(1, 1599) and #told == 0, "waited for through two of his rounds")
  at = 50
  expect(wait(1600, 3100), "seen again: the wait begins anew")
  at = 90
  expect(wait(3101, 4600) and #told == 0, "as long as he walks, without end")
  local ok, u = wait(4601, 4800)
  expect(not ok and u and u.guid == "him" and #told == 1 and string.find(told[1], "stands at 90 0", 1, true), "standing for two rounds: said once, and he is gone to", told[1])
  memory.passer_wait, told, at = nil, {}, nil
  ok, u = wait(1, 1700)
  expect(not ok and not u and #told == 1 and string.find(told[1], "nowhere", 1, true), "never seen: said, and we go on", told[1])
  expect(wait(1800, 1801), "after a fight or a walk the wait is a new one")
end
local set, said = 0, nil
wb.set_ammo = function(id) set = id end
local function say(t) said = t end
expect(not a.load({ tick = 1 }, { { entry = 5 } }, say) and set == 0, "no arrows in the bags: nothing set")
expect(a.load({ tick = 1 }, { { entry = 18042 } }, say) and set == 18042 and said, "arrows in the bags are set")
expect(not a.load({ tick = 5 }, { { entry = 18042 } }, say), "once, not at every look")
expect(a.shot({ items = { { worn = true, slot = 17, inventory_type = 26 } } }, "Throw") == "Shoot", "a crossbow is never thrown")
expect(a.shot({ items = { { worn = true, slot = 17, inventory_type = 25 } } }, "Shoot") == "Throw", "a throwing knife is")
expect(a.shot({}, "Throw") == "Throw", "not known: by turns, as before")
if bad > 0 then error(bad .. " wrong") end
