-- A town whose way travel's judge refused for ground over us: not again before
-- the next level, four hours at most; one missed otherwise, ten minutes as
-- before; so with the first refusal (world/life.lua, not_reached and next_hub).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said = {}
wb = setmetatable({ log = function(t) said[#said + 1] = t end }, { __index = function() return function() end end })
memory = {}
local life = include("life")
local post = { name = "Freewind Post", map = 1, x = -5478, y = -2460, z = 89, from = 25, to = 35 }
local side = { hubs = { post } }
local function obs(t, level) return { tick = t, map = 1, x = -2400, y = -1900, z = 92, level = level or 30 } end
local function goes(t, level) return life.next_hub(obs(t, level), side) == post end
local function missed(t, hot_x) memory = { life = {}, travel = hot_x and { too_hot = { map = 1, x = hot_x, y = -2460, at = t - 2 } } or {} } life.not_reached(obs(t), post) end
missed(1000)
expect(not goes(3399) and goes(3400), "no way there, the ground not at fault: ten minutes")
missed(1000, -5478)
expect(goes(3400) and #said == 0, "refused once for its ground: ten minutes")
memory.travel.too_hot.at = 3990
life.not_reached(obs(4000), post)
expect(#said == 1 and said[1]:find("for level 30", 1, true) ~= nil, "twice: said", said[1])
expect(not goes(6400) and not goes(30000), "and not again at our level")
expect(goes(6400, 31), "a level up: tried again")
expect(goes(4000 + 57600), "four hours on: tried again")
memory.life.hubs = nil
expect(goes(10), "the ticks begun afresh: tried again")
missed(1000, -1593)
expect(goes(3400), "another place was refused: ten minutes")
memory = { life = { hot_hubs = 5 }, travel = 5 }
expect(goes(1000) and pcall(life.not_reached, obs(1000), post), "odd values in memory: no fault")
-- A leave from it is on: not back to it, though it is the only town we know.
local function left(over)
  local L = { till = 15400, map = 1, from = "Freewind Post", to = { name = "Camp Taurajo" } }
  for k, v in pairs(over or {}) do L[k] = v end
  memory = { life = { leave = L } }
end
left()
expect(not goes(2000), "a leave from it on: not back")
expect(goes(15400), "the leave over: again")
expect(life.next_hub(obs(2000), side, nil, true) == post, "sick: as ever")
left({ to = false })
expect(goes(2000), "with nowhere else to go: still ours")
left({ from = "Gadgetzan" })
expect(goes(2000), "a leave from another town: goes")
if bad > 0 then error(bad .. " wrong") end
