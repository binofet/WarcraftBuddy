-- Where players killed us is not closed ground, and one who earns nothing for
-- forty minutes has the places it died open again (quest.lua fell, reopen).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, xp = {}, 100
memory = { life = {}, stats = { deaths = 0 } }
wb = setmetatable({ log = function(t) said[#said + 1] = t end, xp = function() return xp, 10000 end },
                  { __index = function() return function() end end })
local life, quest = include("life"), include("quest")
local function o(t) return { tick = t, time = t / 4, map = 0, x = -312, y = -483, z = 60, level = 30, class = 3, units = {}, objects = {}, items = {},
                             quests = {}, party = {}, presses = {}, errands = {}, auras = {}, health = 100, max_health = 100 } end
local function falls() return #(memory.quest.falls or {}) end
quest.fell(o(10), 0, true) quest.fell(o(20), 0, true)
expect(falls() == 0, "twice to players: no closed ground", falls())
quest.fell(o(30), 3, true)
expect(falls() == 1, "to players among three creatures: the ground counts", falls())
quest.fell(o(40), 1)
expect(falls() == 1 and memory.quest.falls[1].times == 2, "to a creature at the same spot: closed", memory.quest.falls[1] and memory.quest.falls[1].times)
include("ride").allowed = function() return true end
local side = { hubs = {} }
life.ride_away(o(100), side)
xp = 5000
life.ride_away(o(100 + 9601), side)
expect(falls() == 1, "forty minutes and experience earned: still closed", falls())
life.ride_away(o(100 + 2 * 9601), side)
expect(falls() == 0, "forty minutes and none: open again", falls())
if bad > 0 then error(bad .. " wrong") end
