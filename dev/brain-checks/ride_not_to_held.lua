-- A ride goes to no town where ours saw an enemy player this hour, one just
-- landed heads for a calm town first, and a town whose spot cannot be walked
-- to rests an hour (life.lua).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, board = {}, {}
memory = {}
wb = setmetatable({ log = function(t) said[#said + 1] = t end, spell = function() return nil end,
  posters = function() local l = {} for n in pairs(board) do l[#l + 1] = n end return l end,
  posted = function(_, n) return board[n] end }, { __index = function() return function() end end })
local life = include("life")
include("ride").route = function(obs, to)
  local m = type(to) == "table" and to.map or to
  if m ~= obs.map then return { name = "zeppelin", from = { map = obs.map }, to = { map = m } } end
end
local mill = { name = "Tarren Mill", map = 0, x = -6, y = -942, z = 57, from = 19, to = 30 }
local sep = { name = "The Sepulcher", map = 0, x = 505, y = 1550, z = 125, from = 10, to = 28 }
local side = { hubs = { mill, sep, { name = "Freewind Post", map = 1, x = -5478, y = -2460, z = 89, from = 25, to = 35 } } }
local function o(t, map, x, y)
  return { tick = t, time = 100000 + t / 4, map = map, x = x, y = y, z = 0, level = 27, units = {}, objects = {}, items = {}, quests = {}, party = {}, presses = {}, errands = {} }
end
local function name(h) return h and h.name end
side.hubs[3] = nil                               -- nothing of our level on this side of the sea
memory.life = {}
expect(name(life.worked_out(o(1000, 1, 0, 0), side, true)) == "Tarren Mill", "nobody saw a foe: the town whose levels fit best", name(life.worked_out(o(1000, 1, 0, 0), side, true)))
board.dunhil = { seen = { ["Tarren Mill"] = 100000 } }
memory.life = {}
expect(name(life.worked_out(o(1400, 1, 0, 0), side, true)) == "The Sepulcher", "a foe seen by it this hour: the other town", name(life.worked_out(o(1400, 1, 0, 0), side, true)))
board.dunhil.seen["The Sepulcher"] = 100000
memory.life = {}
expect(life.worked_out(o(1800, 1, 0, 0), side, true) == nil, "both seen: no ride")
memory.life = {}
expect(name(life.worked_out(o(1000 + 14800, 1, 0, 0), side, true)) == "Tarren Mill", "over an hour ago: open again")
-- Just landed, by Tarren Mill's side of the map.
board.dunhil = { seen = { ["Tarren Mill"] = 100000 } }
memory.life = {}
expect(name(life.next_hub(o(1000, 0, 100, -600), side, nil, true)) == "The Sepulcher", "landed: the calm town though further")
expect(name(life.next_hub(o(1000, 0, 100, -600), side)) == "Tarren Mill", "in general: the nearest, as before")
board.dunhil.seen["The Sepulcher"] = 100000
memory.life = {}
expect(name(life.next_hub(o(1400, 0, 100, -600), side, nil, true)) == "Tarren Mill", "landed and both seen: the nearest")
-- A town with no way to it.
memory.life, memory.travel = {}, {}
life.rest_hub(o(5000, 0, 0, 0), mill)
expect(memory.life.hubs["Tarren Mill"] == 7400 and #said == 0, "no way for now: ten minutes", memory.life.hubs["Tarren Mill"])
memory.travel.no_way = { x = -6, y = -942, at = 4995 }
life.rest_hub(o(5000, 0, 0, 0), mill)
expect(memory.life.hubs["Tarren Mill"] == 19400 and #said == 1, "its spot unwalkable: an hour, and said", memory.life.hubs["Tarren Mill"])
memory.travel.no_way.at = 4000
life.rest_hub(o(5000, 0, 0, 0), mill)
expect(memory.life.hubs["Tarren Mill"] == 7400, "an old refusal: ten minutes", memory.life.hubs["Tarren Mill"])
memory.travel.no_way = { x = 900, y = 900, at = 4995 }
life.rest_hub(o(5000, 0, 0, 0), mill)
expect(memory.life.hubs["Tarren Mill"] == 7400, "another place's refusal: ten minutes", memory.life.hubs["Tarren Mill"])
if bad > 0 then error(bad .. " wrong") end
