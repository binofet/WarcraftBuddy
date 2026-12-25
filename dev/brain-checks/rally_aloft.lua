-- A defender on a flight path offers on no call (rally.aloft, set by the policy
-- from travel.flying): what rally last saw of it is where it took off.
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local inc = { combat = { fight = function() end }, travel = { to = function() return "going" end } }
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua"))() end
  return inc[n]
end
local told = {}
local none = function() end
memory = {}
wb = setmetatable({ name = "def", log = none, tell = function(peer, text) told[#told + 1] = text return true end,
                    kept = function() return {} end, kept_shared = function() return {} end, kept_list = function() return {} end },
                  { __index = function() return none end })
local rally = assert(loadfile(BRAINS .. "/world/rally.lua"))()
rally.defends = true
local function obs(tick) return { tick = tick, guid = "def", race = 1, level = 32, map = 0, x = 100, y = 0, z = 0, health = 1000, max_health = 1000,
                                  dead = false, ghost = false, in_combat = false, units = {}, party = {}, auras = {} } end
local function offers() local n = 0 for _, t in ipairs(told) do if string.find(t, "^rally coming ") then n = n + 1 end end return n end
rally.step(obs(1000))
expect(rally.aloft == false, "on the ground by default")
rally.heard("caller", "rally help caller:1 0 0 0 1 32 32")
expect(offers() == 1, "on the ground, a call 100 yd off: offered", table.concat(told, " | "))
told, memory.rally.offer, memory.rally.answer = {}, nil, nil
rally.step(obs(3000))
rally.aloft = true
rally.heard("caller", "rally help caller:2 0 0 0 1 32 32")
expect(offers() == 0 and memory.rally.offer == nil, "on a flight: no offer", table.concat(told, " | "))
rally.aloft = false
rally.heard("caller", "rally help caller:3 0 0 0 1 32 32")
expect(offers() == 1, "set down again: offered", table.concat(told, " | "))
if bad > 0 then error(bad .. " wrong") end
