-- After a death on an errand walk, no errand's way passes within 150 yd of the
-- place for 30 minutes, whichever the trader (Thrall's rule, 24 Dec: Dunbel,
-- 18, died four times in twenty minutes in the Sludge Fen, each on the way to
-- a different trader). Death on the way to A; B's way passes the spot: refused.
local inc = {}
function include(n)
  if inc[n] == nil then
    local f = loadfile(BRAINS .. "/world/" .. n .. ".lua") or assert(loadfile(BRAINS .. "/" .. n .. ".lua"))
    inc[n] = f()
  end
  return inc[n]
end
memory = {}
local said = {}
wb = setmetatable({ log = function(t) said[#said + 1] = t end, name = "Dunbel" },
                  { __index = function() return function() end end })
local errands = include("errands")

local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local function obs(t)
  local o = { map = 1, x = 900, y = -300, z = 0, tick = 1000, level = 18, units = {}, objects = {}, items = {},
              money = 2105, health = 100, max_health = 100, power = 100, max_power = 100, class = 5 }
  for k, v in pairs(t or {}) do o[k] = v end
  return o
end

-- Walking to trader A (7731) across the fen: killed at 1257 -298, 1279 yd short.
memory.errands = memory.errands or {}
errands.see(obs({ tick = 900 }))                     -- sets up the module's state
local m = memory.errands
m.npcs = m.npcs or {}
m.npcs[7731] = { entry = 7731, map = 1, x = 2400, y = 300, z = 0 }
m.job = { entry = 7731, name = "7731", wanted = { drink = "urgent" }, since = 900 }
errands.see(obs({ tick = 1000, x = 1257, y = -298, z = 5, dead = true }))
expect(m.job == nil, "the walk to A ends at the death", m.job and m.job.entry)

-- B's way from the Crossroads side runs through the same fen.
local through = { { 1100, -320, 0 }, { 1300, -330, 0 }, { 1700, -200, 0 } }
local round = { { 900, 100, 0 }, { 1300, 160, 0 }, { 1700, 120, 0 } }   -- about 400 yd north of the spot
local near = { { 1250, -150, 0 } }                                       -- ends 148 yd from it
local alive = obs({ tick = 1240, x = 900, y = -300 })
expect(errands.way_past_death(alive, through) ~= nil, "B's way through the fen, a minute later: refused")
expect(errands.way_past_death(alive, near) ~= nil, "a way within 150 yd of the spot: refused")
expect(errands.way_past_death(alive, round) == nil, "a way 400 yd round it: taken")
expect(errands.way_past_death(obs({ tick = 1000 + 7100 }), through) ~= nil, "29 minutes on: still refused")
expect(errands.way_past_death(obs({ tick = 1000 + 7201 }), through) == nil, "after half an hour: taken again")
expect(errands.way_past_death(obs({ tick = 1240, map = 0 }), through) == nil, "the same numbers on another map: taken")

-- A repair since (which zeroes an older counter) must not break the next record.
m.deaths = 0
m.job = { entry = 3577, name = "Krond", wanted = { food = "urgent" }, since = 1300 }
m.npcs[3577] = { entry = 3577, map = 1, x = 2500, y = 200, z = 0 }
errands.see(obs({ tick = 1500, x = 1193, y = -340, z = 2, dead = true }))
expect(#(m.way_deaths or {}) == 2, "a second errand death is kept beside the first", #(m.way_deaths or {}))
if bad > 0 then error("failed: " .. bad) end
