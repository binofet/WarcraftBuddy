-- Told from our own steps: set down somewhere, or walked (whole.lua).
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
function include(n) return assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
memory, wb = {}, setmetatable({}, { __index = function() return function() end end })
local M = include("whole")
local function at(t, x, map) M.watch({ time = t, map = map or 0, x = x, y = 0 }) return M.just_placed(t) end
expect(not at(10, 0) and not at(10.25, 4), "a step: walked", memory.set_down)
expect(at(10.5, 700), "seven hundred yards in a quarter of a second: set down", memory.set_down)
expect(M.just_placed(30) and not M.just_placed(31), "for twenty seconds", memory.set_down)
memory = {} at(10, 0)
expect(not at(20, 700), "ten seconds not looked: not told", memory.set_down)
memory = { spot_was = "x", set_down = "x" }
expect(not at(10, 0) and not at(10.25, 1), "another shape in memory: no error", memory.set_down)
if bad > 0 then error("failed: " .. bad) end
