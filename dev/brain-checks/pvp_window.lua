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
-- Three within the hour to players of any level: a leave (Thrall, 25 Dec). Two is play.
local function deaths_by(level, ticks)
  memory.life = {}
  for _, t in ipairs(ticks) do
    memory.life.fight = { players = true, plevel = level, at = t - 40, n = 1, hp = 100, mp = 100, doing = "quest", x = -400, y = -500, most = "1: 0 30 (player)" }
    life.witness({ tick = t, dead = true, map = 0, x = -400, y = -500, z = 0, level = 30, presses = {}, units = {}, quests = {}, objects = {}, items = {} })
  end
  return memory.life.leave
end
expect(deaths_by(30, { 600000, 601000 }) == nil, "killed twice by players of our level: closed, no leave", "a leave")
local L = deaths_by(30, { 700000, 701000, 702000 })
expect(type(L) == "table" and L.from == "Tarren Mill" and L.till == 702000 + 14400 and L.map == 0 and L.level == 30,
       "killed three times within the hour by players of our level: a leave from the town for the hour", L and L.from)
expect(deaths_by(30, { 800000, 801000, 820000 }) == nil, "three, the third more than an hour after the first: no leave", "a leave")
L = deaths_by(38, { 900000, 901000 })
expect(type(L) == "table" and L.level == 38 and L.till == 901000 + 14400, "killed twice by players eight levels over: a leave, as before", L and L.level)
L = deaths_by(38, { 900000, 901000, 902000 })
expect(type(L) == "table" and L.till == 901000 + 14400, "and a third death in that hour does not begin the leave anew", L and L.till)
-- A leave on from another town, and the third death here: the leave is from this town now.
memory.life = { leave = { till = 960000 + 14400, map = 0, from = "The Sepulcher", level = 38, to = false, there = true } }
for _, t in ipairs({ 960000, 961000, 962000 }) do
  memory.life.fight = { players = true, plevel = 32, at = t - 40, n = 1, hp = 100, mp = 100, doing = "quest", x = -400, y = -500, most = "1: 0 32 (player)" }
  life.witness({ tick = t, dead = true, map = 0, x = -400, y = -500, z = 0, level = 30, presses = {}, units = {}, quests = {}, objects = {}, items = {} })
end
L = memory.life.leave
expect(L.from == "Tarren Mill" and L.till == 962000 + 14400 and L.to == nil and L.there == nil,
       "a leave on from another town, the third death here: the leave is from this town, its town chosen anew", L.from)
-- A count of another shape: started afresh, no error.
memory.life = { pvp_thrice = { ["Tarren Mill"] = 2 } }
memory.life.fight = { players = true, plevel = 30, at = 1, n = 1, hp = 100, mp = 100, doing = "quest", x = -400, y = -500, most = "1: 0 30 (player)" }
local ok = pcall(life.witness, { tick = 950000, dead = true, map = 0, x = -400, y = -500, z = 0, level = 30, presses = {}, units = {}, quests = {}, objects = {}, items = {} })
expect(ok and memory.life.leave == nil and type(memory.life.pvp_thrice["Tarren Mill"]) == "table", "a count of another shape: started afresh, no error", tostring(ok))
-- Within 1,500 yd counts, the ground a closure covers; the nearest town only.
do
  memory.life = {}
  life.side = { hubs = { { name = "Tarren Mill", map = 0, x = -6, y = -942 }, { name = "Southshore inn", map = 0, x = -857, y = -571 } } }
  local function at(t, x, y)
    memory.life.fight = { players = true, at = t - 40, n = 1, hp = 100, mp = 100, doing = "quest", x = x, y = y, most = "1: 0 36 (player)" }
    life.witness({ tick = t, dead = true, map = 0, x = x, y = y, z = 0, level = 30, presses = {}, units = {}, quests = {}, objects = {}, items = {} })
  end
  at(900000, 900, -1300)                      -- 975 yd east of the town
  at(900700, 500, -1700)                      -- 911 yd south-east
  expect(closed() and closed() > 900700, "two deaths 900 to 1,000 yd from the town within the hour: closed", closed())
  expect(not (memory.life.hubs and memory.life.hubs["Southshore inn"]), "and not laid to the further town as well")
  memory.life = {}
  at(910000, 1600, -942)
  at(910700, 1600, -942)
  expect(not closed(), "1,606 yd off: laid to no town", closed())
  memory.life = {}
  at(920000, -700, -700)                      -- 204 yd from the second town, 735 from the first
  at(920700, -700, -700)
  expect(memory.life.hubs and memory.life.hubs["Southshore inn"] and not closed(), "between two towns: counted for the nearer one only")
  -- A resident: one hub, and the other side's inn 840 yd off (side.theirs).
  memory.life = {}
  life.side = { hubs = { { name = "Southshore inn", map = 0, x = -857, y = -571 } }, theirs = { { name = "Tarren Mill", map = 0, x = -6, y = -942 } } }
  at(930000, -23, -994)                       -- at their door, 934 yd from home
  at(930700, -23, -994)
  at(931400, -23, -994)
  expect(not (memory.life.hubs and memory.life.hubs["Southshore inn"]) and memory.life.leave == nil, "three deaths at the enemy inn's door: not laid to home, no leave")
  at(932000, -700, -600)                      -- 160 yd from home
  at(932700, -700, -600)
  expect(memory.life.hubs and memory.life.hubs["Southshore inn"], "two by home, nearer than their inn: laid to home")
  memory.life = {}
  life.side.theirs = "bad"
  at(940000, -700, -600)
  at(940700, -700, -600)
  expect(memory.life.hubs and memory.life.hubs["Southshore inn"], "a theirs of another shape: ignored")
  life.side = { hubs = { { name = "Tarren Mill", map = 0, x = -6, y = -942 } } }
end
if bad > 0 then error(bad .. " wrong") end
