-- Killed by players twice near a town closes it and its ground for an hour,
-- but only two deaths within an hour of each other (Thrall: two days apart
-- is no reason to leave); a count of the old shape (a number) is started
-- afresh.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said = {}
memory = {}
wb = setmetatable({ log = function(t) said[#said + 1] = t end, spell = function() return nil end },
  { __index = function() return function() end end })
local life = include("life")
local quest = include("quest")
life.side = { hubs = { { name = "Tarren Mill", map = 0, x = -6, y = -942 } } }
local function closed() return memory.life.hubs and memory.life.hubs["Tarren Mill"] end
local function death(t)
  memory.life = memory.life or {}
  memory.life.fight = { players = true, at = t - 40, n = 1, hp = 100, mp = 100, doing = "quest", x = -400, y = -500, most = "1: 0 38 (player)" }
  life.witness({ tick = t, dead = true, map = 0, x = -400, y = -500, z = 0, level = 30, presses = {}, units = {}, quests = {}, objects = {}, items = {} })
end
quest.round({ tick = 1, map = 0, x = 0, y = 0, z = 0, level = 30, moving = false, units = {}, objects = {}, party = {}, quests = {}, items = {}, presses = {}, errands = {} }, function() return "going" end)
death(1000)
death(1000 + 14400 * 24)                     -- a day later
expect(not closed(), "two deaths a day apart: the town stays open", closed())
death(1000 + 14400 * 24 + 1700)              -- seven minutes after the last
expect(closed() and closed() > 1000 + 14400 * 24, "two within the hour: closed", closed())
expect(quest.deadly({ tick = 1000 + 14400 * 24 + 1800, map = 0, level = 30 }, { x = -400, y = -500 }), "and its ground")
-- The old shape, a number, after a reload: started afresh, no error.
memory.life.hubs, memory.life.pvp_deaths = nil, { ["Tarren Mill"] = 1 }
death(500000)
expect(not closed(), "an old count of one: started afresh, one death is not two", closed())
if bad > 0 then error(bad .. " wrong") end
