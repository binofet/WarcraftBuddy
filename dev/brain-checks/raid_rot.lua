-- raid/rot.lua: out of the poison where Lord Kri fell, tanks too, and nobody at his body before it is gone.
local bad, inc = 0, {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua") or loadfile(BRAINS .. "/raid/" .. n .. ".lua") or loadfile(BRAINS .. "/dungeon/" .. n .. ".lua"))() end
  return inc[n]
end
wb = { log = function() end }
memory = {}
local rot = include("raid/rot")
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local function kri(x, health, dead) return { guid = "k", entry = 15511, name = "Lord Kri", x = x, y = 0, health = health, dead = dead, target = "t" } end
local function me(x, tick, units) return { guid = "me", x = x, y = 0, tick = tick, in_combat = true, units = units or {} } end

rot.note(me(5, 100), { kri(0, 9000) })
expect(rot.from(me(5, 100)) == nil and not rot.near(me(5, 100)), "he lives: nobody goes")
rot.note(me(5, 101, { kri(0, 0, true) }), {})
local from, yards = rot.from(me(5, 101))
expect(from and from.x == 0 and yards == 12, "he fell five yards off: out of it", yards)
expect(rot.from(me(11, 101)) == nil and rot.near(me(11, 101)), "eleven yards off is out, and his body waits")
expect(rot.from(me(5, 101 + 480)) and not rot.from(me(5, 101 + 481)), "two minutes long")
rot.note(me(5, 700, { kri(0, 0, true) }), {})
expect(not rot.near(me(5, 700)), "his body still lies there: it does not begin anew")
memory.rots = nil
rot.note(me(5, 100), { kri(20, 9000) })
rot.note(me(15, 101), {})
expect(rot.from(me(15, 101)), "gone out of our sight in the fight: where he stood last")
rot.note(me(15, 102), { kri(40, 9000) })
expect(not rot.from(me(15, 102)), "seen alive again: struck out")
memory.rots = { 3 }
expect(rot.near(me(0, 1)) == false, "an older memory does no harm")
if bad > 0 then error("failed: " .. bad) end
