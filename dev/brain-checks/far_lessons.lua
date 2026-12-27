-- A resident's side of lessons over the sea (world/far_lessons.lua), with the real ride.lua; errands is a stand-in: this shows who
-- may set out, not that the trip works.
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local errands, ride = {}, nil
memory, wb = {}, setmetatable({ name = "Zulgor", log = function() end }, { __index = function() return function() end end })
function include(n)
  if n == "ride" then ride = ride or assert(loadfile(BRAINS .. "/world/ride.lua"))() return ride end
  if n == "errands" then return errands end
  local f = loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua")
  return assert(f, n)()
end
local M = assert(loadfile(BRAINS .. "/world/far_lessons.lua"))()
local side = function(o) return o.race == 2 and "horde" or "alliance" end
local o = { race = 2, map = 0 }
expect(not M.step(o, side) and not errands.far_gate(o) and not ride.allowed(), "nobody sets out unasked")
expect(M.input("far lessons on") and errands.far_gate(o) and ride.allowed() and ride.side == "horde", "switched on: the gate says yes, the ride may be taken", ride.side)
M.step(o, side)
expect(not ride.allowed(), "yes said and no trip begun: the ride is shut again")
errands.far_gate(o) memory.errands = { far = { from = 0 } }
expect(M.step(o, side) and ride.allowed(), "on the way")
M.input("far lessons off")
expect(not errands.far_gate(o) and M.step(o, side) and ride.allowed(), "switched off on the way: comes home all the same")
memory.errands.far = nil
expect(not M.step(o, side) and not ride.allowed(), "home: the ride is shut")
memory.errands = { far = { from = 0 } } ride.allow = { Dunbel = true }
M.step(o, side) memory.errands.far = nil M.step(o, side)
expect(type(ride.allow) == "table" and ride.allow.Dunbel, "what somebody else allowed stays")
expect(not M.input("far lessons") and not M.input("glance now") and not M.input("far lessons no"), "other words are not ours")
if bad > 0 then error(bad .. " wrong") end
