-- Killed by players twice near a town: its ground (800 yd) is closed to
-- fights, quest goals and places for an hour, and the hearthstone does not
-- go home there (Duntok, 30: nine deaths to players round Tarren Mill in
-- one hour, the town closed but its quests still worked, 24 Dec).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
memory = {}
wb = setmetatable({ log = function() end }, { __index = function() return function() end end })
local quest = include("quest")
local function obs(t) return { tick = t, map = 0, x = -500, y = -500, z = 0, level = 30, quests = {}, units = {}, objects = {}, items = {}, party = {}, errands = {}, presses = {} } end
quest.round(obs(1), function() return "going" end)
local mill = { x = -30, y = -500 }
expect(not quest.deadly(obs(10), mill), "before: Tarren Mill's ground open")
quest.contest(obs(10), -30, -500, 800, 14400)
expect(quest.deadly(obs(20), mill) and quest.deadly(obs(20), { x = -600, y = -900 }), "killed twice there: its ground closed, 800 yd round")
expect(not quest.deadly(obs(20), { x = -2000, y = -500 }), "ground beyond: open")
expect(not quest.deadly(obs(10 + 14401), mill), "an hour later: open again")
if bad > 0 then error(bad .. " wrong") end
