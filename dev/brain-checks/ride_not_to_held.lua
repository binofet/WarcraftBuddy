-- A ride goes to no town where ours saw an enemy player this hour, and one just
-- landed heads for a calm town first (life.lua).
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
said = {}
expect(life.worked_out(o(1800, 1, 0, 0), side, true) == nil, "both seen: no ride")
expect(#said == 2 and said[1]:find("no ride to Tarren Mill", 1, true), "and said, once for each", said[1])
life.worked_out(o(1900, 1, 0, 0), side, true)
expect(#said == 2, "not again within the hour", #said)
said = {}
memory.life = {}
expect(name(life.worked_out(o(1000 + 14800, 1, 0, 0), side, true)) == "Tarren Mill", "over an hour ago: open again")
-- The trial's switch: seen towns last instead of never, here as there.
board.dunhil = { seen = { ["Tarren Mill"] = 100000 } }
local function with(t, map) memory.life = { seen_last = true } said = {} return name(life.worked_out(o(t, map or 1, 0, 0), side, true)) end
expect(life.input("seen towns last on") and memory.life.seen_last == true and life.input("seen towns last off") and memory.life.seen_last == false and not life.input("seen towns"), "the switch: on, off, and nothing else")
expect(with(1000) == "The Sepulcher", "switch on, one seen: the calm one first")
expect(#said == 1 and said[1]:find("no ride to Tarren Mill but for the trial:", 1, true), "and said whom the rule would have refused", said[1])
board.dunhil.seen["The Sepulcher"] = 100000
expect(with(1000) == "Tarren Mill" and #said == 3 and said[3]:find("a ride to Tarren Mill, though", 1, true), "both seen: the one whose levels fit best, and said", said[3])
local calm = { name = "Freewind Post", map = 1, x = -5478, y = -2460, z = 89, from = 25, to = 45 }
side.hubs[3] = calm
expect(with(1000) == nil, "a calm town on this side: no ride to a seen one", with(1000))
board.dunhil.seen["Freewind Post"] = 100000
expect(with(1000) == "Tarren Mill", "all seen: by levels again", with(1000))
side.hubs[3] = nil
-- The halves of the trial are held against each other from the same moment on: what is said with the switch on is what is said with it off.
do
  local function lines(on)
    memory.life, said = { seen_last = on }, {}
    life.worked_out(o(1000, 1, 0, 0), side, true)
    local l = {}
    for _, s in ipairs(said) do if s:find("^no ride to ") then l[#l + 1] = s:gsub(" but for the trial", "") end end
    return table.concat(l, "|")
  end
  for _, hub in ipairs({ false, calm }) do
    side.hubs[3] = hub or nil
    for _, seen in ipairs({ { "Tarren Mill" }, { "The Sepulcher" }, { "Tarren Mill", "The Sepulcher" }, { "Tarren Mill", "Freewind Post" }, {} }) do
      board.dunhil.seen = {}
      for _, n in ipairs(seen) do board.dunhil.seen[n] = 100000 end
      expect(lines(true) == lines(false), "seen: " .. table.concat(seen, ", ") .. (hub and ", a town here" or "") .. ": the same towns said", lines(true) .. " / " .. lines(false))
    end
  end
  side.hubs[3] = nil
end
-- The switch outlives a restart, and what else is kept stays.
do
  local store = { quest = 7 }
  rawset(wb, "kept", function() return store end) rawset(wb, "keep", function(k) store = k end)
  board.dunhil.seen = { ["Tarren Mill"] = 100000, ["The Sepulcher"] = 100000 }
  local function after(word) memory.life = {} life.input("seen towns last " .. word) memory.life, said = {}, {} return name(life.worked_out(o(1000, 1, 0, 0), side, true)) end
  expect(after("on") == "Tarren Mill" and store.quest == 7, "on, and a restart: still on", said[1])
  expect(after("off") == nil and store.quest == 7, "off, and a restart: still off", said[1])
  rawset(wb, "kept", nil) rawset(wb, "keep", nil)
end
-- A map all of whose towns are for lower levels (the Draenei's isles past 20): a seen town is better than staying.
do
  board.dunhil = { seen = { ["Tarren Mill"] = 100000, ["The Sepulcher"] = 100000 } }
  local function ask(t) memory.life, said = {}, {} return name(life.worked_out(o(t, 1, 0, 0), side, true)) end
  side.hubs[3] = { name = "Azure Watch", map = 1, x = 0, y = 0, z = 0, from = 5, to = 20 }
  expect(ask(1000) == "Tarren Mill" and said[1] and said[1]:find("a ride to Tarren Mill, though", 1, true), "every town here for lower levels, both over there seen: the ride all the same, and said", said[1])
  board.dunhil.seen["The Sepulcher"] = nil
  expect(ask(1000) == "The Sepulcher", "one of them calm: that one")
  board.dunhil.seen["The Sepulcher"] = 100000
  side.hubs[3].to = 27
  expect(ask(1000) == nil, "a town here still for our level: no ride to a seen one, as before")
  side.hubs[3].from, side.hubs[3].to = 30, 40
  expect(ask(1000) == nil, "a town here for a level to come: as before")
  side.hubs[3] = nil
end
-- In broken gear and earning nothing here: a seen town over there is better than staying (Kulnus, 29 Dec), a calm one better still.
do
  board.dunhil = { seen = { ["Tarren Mill"] = 100000, ["The Sepulcher"] = 100000 } }
  side.hubs[3] = { name = "Freewind Post", map = 1, x = -5478, y = -2460, z = 89, from = 30, to = 40 }      -- for a level to come
  local function ask(gear, stalled) memory.life, memory.errands, said = {}, gear, {} return name(life.worked_out(o(1000, 1, 0, 0), side, stalled)) end
  expect(ask({ ragged = true }, true) == "Tarren Mill" and said[1] and said[1]:find("a ride to Tarren Mill, though", 1, true), "in rags, nothing earned, both seen: the ride all the same", said[1])
  expect(ask({ broken = true }, true) == "Tarren Mill", "the weapon broken: the same")
  expect(ask({}, true) == nil and ask(nil, true) == nil, "whole gear: no ride to a seen town, as before")
  expect(ask({ ragged = true }, false) == nil, "in rags but earning here: as before")
  board.dunhil.seen["The Sepulcher"] = nil
  expect(ask({ ragged = true }, true) == "The Sepulcher", "one of them calm: that one")
  memory.errands, side.hubs[3] = nil, nil
end
-- Just landed, by Tarren Mill's side of the map.
board.dunhil = { seen = { ["Tarren Mill"] = 100000 } }
memory.life = {}
expect(name(life.next_hub(o(1000, 0, 100, -600), side, nil, true)) == "The Sepulcher", "landed: the calm town though further")
expect(name(life.next_hub(o(1000, 0, 100, -600), side)) == "Tarren Mill", "in general: the nearest, as before")
board.dunhil.seen["The Sepulcher"] = 100000
memory.life = {}
expect(name(life.next_hub(o(1400, 0, 100, -600), side, nil, true)) == "Tarren Mill", "landed and both seen: the nearest")
-- No round of towns already looked round, while one of our level is near.
memory.life = { surveyed = { ["Tarren Mill"] = 27, ["The Sepulcher"] = 27 } }
expect(life.rounds(o(1, 0, 300, 1200), side, mill) == true, "both looked round, the Sepulcher near: no walk to Tarren Mill")
expect(life.rounds(o(1, 0, 9000, 9000), side, mill) == false, "no town of our level near: to Tarren Mill as before")
memory.life.surveyed["Tarren Mill"] = 24
expect(life.rounds(o(1, 0, 300, 1200), side, mill) == false, "looked round three levels ago: to it again")
memory.life.surveyed = nil
expect(life.rounds(o(1, 0, 300, 1200), side, mill) == false, "never looked round: to it")
if bad > 0 then error(bad .. " wrong") end
