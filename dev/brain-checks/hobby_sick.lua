-- Fishing while Resurrection Sickness is waited out (world/life.lua sit_out, M.hobby), only for
-- one told "hobby on" (horde.lua), and the half hour in which lesson and pole are bought.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local kept, sits, stops = {}, 0, 0
memory = { life = {} }
wb = setmetatable({ log = function() end, kept = function() return kept end, keep = function(k) kept = k end,
                    sit = function() sits = sits + 1 end, stop = function() stops = stops + 1 end },
  { __index = function() return function() end end })
local told, water, fished, ended = {}, true, 0, 0
inc.fishing = { input = function(t) told[#told + 1] = t return true end, may = function() return water end,
                hobby = function() fished = fished + 1 return true end, stop = function() ended = ended + 1 end }
local life = include("life")
local function sick(tick, moving, well)
  return life.sit_out({ tick = tick, map = 0, x = 0, y = 0, z = 0, level = 20, moving = moving or false, units = {}, objects = {}, party = {},
                        auras = well and {} or { { spell = 15007 } } }, memory.life)
end
expect(sick(10) and sits == 1 and fished == 0, "not told: sat out as before", fished)

life.hobby("on")
expect(told[1] == "fish now" and kept.life.hobby == true, "told: first the half hour for the lesson, and it is kept", told[1])
sick(20)
expect(fished == 0, "not while that half hour is owed", fished)
life.hobby("learnt")
expect(told[2] == "fish off", "then no hours by the clock", told[2])

fished, sits, stops = 0, 0, 0
expect(sick(30) and fished == 1 and sits == 0, "sick by the water: fishing, not sitting", fished .. " " .. sits)
sick(31, true)
expect(fished == 2 and stops == 0, "the steps to the water are not stopped", fished .. " " .. stops)
sick(40, true)
expect(fished == 2 and stops == 1, "other steps are", fished .. " " .. stops)
water = false
sick(41)
expect(fished == 2 and sits == 1, "no water: sat down", sits)
water = true
sick(42)
expect(sick(43, false, true) == false and ended == 1, "well again: the line is left", ended)
sick(44, false, true)
expect(ended == 1, "once", ended)

memory = { life = {} }                             -- the process started anew
fished = 0
sick(5)
expect(fished == 1, "known after a restart", fished)
life.hobby("off")
sick(6)
expect(fished == 1 and kept.life.hobby == nil, "told off: no more", fished)
if bad > 0 then error(bad .. " wrong") end
