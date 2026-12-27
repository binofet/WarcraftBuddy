-- With no quest to do and the town of our level known, creatures here instead
-- of the walk to it: held for half an hour, so its 1,500 yards are no line to
-- pace on (world/life.lua, rounds).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
wb = setmetatable({ log = function() end }, { __index = function() return function() end end })
memory = {}
local life = include("life")
local hub = { name = "Menethil", map = 0, x = 0, y = 0, z = 0, from = 18, to = 30 }
local side = { hubs = { hub } }
local function obs(t, x, over) local o = { tick = t, map = 0, x = x, y = 0, z = 0, level = 20 } for k, v in pairs(over or {}) do o[k] = v end return o end
local function fresh() memory = { life = { surveyed = { Menethil = 20 } } } end
fresh()
expect(life.rounds(obs(1, 1501), side, hub) == false, "1,501 yd off: to the town")
expect(life.rounds(obs(2, 1499), side, hub) == true, "1,499: hunting here")
expect(life.rounds(obs(3, 1501), side, hub) == true, "a step back over the line: still hunting")
expect(life.rounds(obs(7000, 2100), side, hub) == true, "and at the hunting ground, 2,100 yd off")
expect(life.rounds(obs(2 + 7200, 2100), side, hub) == false, "half an hour from the town on: to it again")
expect(life.rounds(obs(8000, 1499), side, hub) == true and memory.life.hunting.at == 8000, "near it: hunting, for another half hour")
fresh()
life.rounds(obs(2, 1499), side, hub)
expect(life.rounds(obs(3, 1501, { level = 23 }), side, hub) == false, "three levels up: the town is worth a look again")
expect(life.rounds(obs(3, 1501, { map = 1 }), side, hub) == false, "on another map: not held")
expect(life.rounds(obs(3, 4600), side, hub) == false, "carried 3,100 yd off: to the town, as before")
-- Set down by a flight at Refuge Pointe, on the way to a hunting ground nearer than that (26 Dec).
fresh()
life.rounds(obs(2, 60), side, hub)
memory.quest = { graze = { map = 0, x = 2414, y = 0, z = 0 } }
expect(life.rounds(obs(3, 3085), side, hub) == true, "landed beyond the line, the hunting ground within it: hunting still")
expect(life.rounds(obs(2 + 7200, 3085), side, hub) == false, "for the same half hour")
memory.quest.graze.x = 3500
expect(life.rounds(obs(3, 3085), side, hub) == true, "a ground beyond the line too: hunting still (Ardhil, 26 Dec)")
memory.quest.graze.map = 1
expect(life.rounds(obs(3, 3085), side, hub) == false, "a ground on another map: to the town")
memory.quest = { look = { map = 0, x = 3500, y = 0, z = 0 } }
expect(life.rounds(obs(3, 3085), side, hub) == true, "a search over there: likewise")
memory.quest = { graze = {} }
memory.quest.graze = 5
expect(life.rounds(obs(3, 3085), side, hub) == false, "another shape: as without")
memory.quest = nil
expect(life.rounds(obs(1, 1501), side, hub) == false, "the ticks begun afresh: not held")
memory = { life = {} }
expect(life.rounds(obs(2, 100), side, hub) == false, "a town not yet looked round: to it")
if bad > 0 then error(bad .. " wrong") end
