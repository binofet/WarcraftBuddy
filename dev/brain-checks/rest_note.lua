-- The note on a rogue's rests (world/rest_note.lua): a line when one begins, when
-- it is attacked within thirty seconds and when it dies; nothing for another class,
-- and nothing pressed.
function include(n) return assert(loadfile(BRAINS .. "/world/" .. n .. ".lua"))() end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, other = {}, {}
wb = setmetatable({ log = function(t) said[#said + 1] = t end, auras = function() return { { spell = 1 }, { spell = 2, harmful = true } } end, spell = function(id) return { name = id == 1 and "Vanish" or "Poison" } end },
                  { __index = function(_, k) return function() other[#other + 1] = k end end })
local note = include("rest_note")
local function obs(t, over)
  local o = { tick = t, class = 4, guid = "me", health = 30, max_health = 100, units = { { name = "Thief", distance = 3, level = 33, hostile = true, targeting_me = true } } }
  for k, v in pairs(over or {}) do o[k] = v end
  return o
end
memory = { fled = 996, errands = {} }
note.step(obs(999))
expect(#said == 0, "no rest: nothing")
memory.errands.resting = { since = 1000 }
for t = 1000, 1010 do note.step(obs(t)) end
expect(#said == 1 and said[1] == "rest note: begins after 0.0 s, health 30%, vanished 1 s ago, hidden true, ill true, nearest Thief 3 yd level 33 after us", "a rest begins: once, with what matters", said[1])
memory.errands.resting = nil
for t = 1011, 1020 do note.step(obs(t, { in_combat = true })) end
expect(#said == 2 and said[2]:find("attacked after 2.8 s", 1, true), "attacked: once", said[2])
note.step(obs(1021, { dead = true })) note.step(obs(1022, { dead = true }))
expect(#said == 3 and said[3]:find("dead after 5.2 s", 1, true), "dead: once", said[3])
memory = { errands = { resting = { since = 2000 } } }
note.step(obs(2000)) said = {}
note.step(obs(2200, { in_combat = true }))
expect(#said == 0, "fifty seconds later: another fight, not the rest's", said[1])
memory = { errands = { resting = { since = 3000 } } }
note.step(obs(3000, { class = 1 }))
expect(#said == 0 and #other == 0, "a warrior: nothing; and nothing pressed at all", other[1])
if bad > 0 then error(bad .. " wrong") end
