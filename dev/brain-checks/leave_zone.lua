-- Leaving the zone (world/life.lua leave_zone; Thrall, 24 Dec): a town
-- closed for players five or more levels over us means another town on the
-- map for the hour, chosen from the data: outside the closed ground, where
-- none of ours saw an enemy player this hour, one whose levels fit first,
-- else any town of ours rather than standing.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, board
local function has(t) for _, l in ipairs(said) do if l:find(t, 1, true) then return true end end return false end
local function setup()
  inc, memory, said, board = {}, { life = {}, stats = { stuck = 0, idle = 0 } }, {}, {}
  wb = setmetatable({ name = "Dunnus", log = function(t) said[#said + 1] = t end,
    move_to = function() return true end,
    post = function(b, t) board[b] = board[b] or {} board[b].dunnus = t end,
    posters = function(b) local o = {} for n in pairs(board[b] or {}) do o[#o + 1] = n end return o end,
    posted = function(b, n) return board[b] and board[b][n] end },
    { __index = function() return function() end end })
  return include("life"), include("quest")
end
local side = { hubs = {
  { name = "Tarren Mill", map = 0, x = 0, y = -900, z = 0, from = 19, to = 30 },
  { name = "The Sepulcher", map = 0, x = 500, y = 1600, z = 0, from = 10, to = 20 },
  { name = "Hammerfall", map = 0, x = -900, y = -3500, z = 0, from = 30, to = 40 },
  { name = "Splintertree Post", map = 1, x = 2300, y = -2500, z = 0, from = 19, to = 28 } } }
local function o(t, level, units)
  return { tick = t, time = 1000000 + t / 4, map = 0, x = -100, y = -800, z = 0, level = level or 31, in_combat = false, moving = false,
           units = units or {}, objects = {}, party = {}, quests = {}, items = {}, errands = {}, presses = {}, auras = {},
           health = 100, max_health = 100, power = 100, max_power = 100, power_type = 0 }
end

-- No leave asked: nothing.
local life, quest = setup()
expect(life.leave_zone(o(10), side) == false, "no town closed for stronger players: nothing")
-- Tarren Mill closed for players of 38, a character of 31: to Hammerfall, whose levels fit.
life, quest = setup()
quest.contest(o(10), 0, -900, 1500, 14400)
memory.life.leave = { till = 10 + 14400, map = 0, from = "Tarren Mill", level = 38 }
expect(life.leave_zone(o(20), side) == true and has("players of level 38 hold Tarren Mill: leaving for Hammerfall"), "31, Tarren Mill held by a 38: leaving for Hammerfall", said[#said])
expect(memory.life.leave.to and memory.life.leave.to.name == "Hammerfall", "chosen once")
-- At 28 Hammerfall (30-40) will do, two under its range, before a town that does not fit.
life, quest = setup()
quest.contest(o(10), 0, -900, 1500, 14400)
memory.life.leave = { till = 10 + 14400, map = 0, from = "Tarren Mill", level = 38 }
life.leave_zone(o(20, 28), side)
expect(memory.life.leave.to and memory.life.leave.to.name == "Hammerfall", "28: Hammerfall, two under its range", memory.life.leave.to and memory.life.leave.to.name)
-- One of ours saw an enemy player by Hammerfall this hour: out the far side, to any town of ours.
life, quest = setup()
quest.contest(o(10), 0, -900, 1500, 14400)
board.foesseen = { dunhil = { seen = { Hammerfall = 1000000 - 600 } } }
memory.life.leave = { till = 10 + 14400, map = 0, from = "Tarren Mill", level = 38 }
life.leave_zone(o(20), side)
expect(memory.life.leave.to and memory.life.leave.to.name == "The Sepulcher" and has("leaving for The Sepulcher"),
       "an enemy seen by Hammerfall ten minutes ago: the Sepulcher, rather than standing", memory.life.leave.to and memory.life.leave.to.name)
-- The sighting two hours old: Hammerfall again.
life, quest = setup()
quest.contest(o(10), 0, -900, 1500, 14400)
board.foesseen = { dunhil = { seen = { Hammerfall = 1000000 - 7200 } } }
memory.life.leave = { till = 10 + 14400, map = 0, from = "Tarren Mill", level = 38 }
life.leave_zone(o(20), side)
expect(memory.life.leave.to and memory.life.leave.to.name == "Hammerfall", "a sighting two hours old: no bar")
-- The hour over, or on another map: forgotten.
life, quest = setup()
memory.life.leave = { till = 10 + 14400, map = 0, from = "Tarren Mill", level = 38 }
expect(life.leave_zone(o(10 + 14401), side) == false and memory.life.leave == nil, "the hour over: forgotten")
-- A sighting is posted for the towns within 1,500 yd, once in five minutes.
life, quest = setup()
local foe = { guid = "p", is_player = true, hostile = true, level = 38, x = -90, y = -800, z = 0, distance = 10 }
life.sight(o(103, 31, { foe }), side)   -- not looked on this tick
life.sight(o(104, 31, { foe }), side)
expect(board.foesseen and board.foesseen.dunnus and board.foesseen.dunnus.seen["Tarren Mill"] and not board.foesseen.dunnus.seen["Hammerfall"],
       "an enemy player in sight 800 yd from Tarren Mill: posted for it, not for Hammerfall")
expect(life.sighted(o(105), side.hubs[1]) == true and life.sighted(o(105), side.hubs[3]) == false, "and read back: Tarren Mill sighted, Hammerfall not")
if bad > 0 then error(bad .. " wrong") end
