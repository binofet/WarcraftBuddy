-- What each store costs, and whether it only ever grows: the memory job's
-- measurement (Thrall, 28 December: a character takes 24 MB fresh and 62-75 MB
-- after 12 to 16 hours; ~3-4 MB an hour). Each store below is filled with the
-- shape the real code gives it — the quest knowledge of world/quest.lua, the
-- roll list of combat.lua, the boards of quest.lua, the kept notes — and
-- collectgarbage("count") is read before and after, so the table says what a
-- store costs per entry and whether it grows without end. Run against any code;
-- it measures, it does not mend. The numbers go in DELAS-REPORT.md.
local inc = {}
function include(n)
  if inc[n] == nil then
    local f = loadfile(BRAINS .. "/world/" .. n .. ".lua") or assert(loadfile(BRAINS .. "/" .. n .. ".lua"))
    inc[n] = f()
  end
  return inc[n]
end
wb = setmetatable({ log = function() end, item_name = tostring, roll = function() end,
                    quests_of = function() return {} end, quest = function() return nil end },
  { __index = function() return function() end end })
memory = {}
collectgarbage()
local base = collectgarbage("count")
print(string.format("baseline after stubs: %.1f KB", base))

-- The quest store the real code makes (world/quest.lua store()): from, givers,
-- spots, drops, cells, skip, opened, done, wrong, and the kept-fed falls, fatal,
-- finished, beaten. board_has calls store(), so the real one is made here.
local quest = include("world/quest")
quest.board_has({ quests = {} }, 1)
local q = memory.quest
assert(type(q) == "table", "the real store() made memory.quest")
q.falls = q.falls or {}
print(string.format("after loading quest.lua and its store(): %.1f KB", collectgarbage("count")))

local function measure(name, fill)
  collectgarbage()
  local before = collectgarbage("count")
  fill()
  collectgarbage()
  local after = collectgarbage("count")
  print(string.format("%-28s %+9.1f KB", name, after - before))
  return after - before
end

-- N distinct creature entries, as a leveling journey meets them: spots (a list of
-- up to 12 places per entry, the real remember() shape), givers (one table per
-- entry), things (a set), drops (item -> entry set).
local N = 2000
measure("quest spots x" .. N, function()
  for i = 1, N do
    local spots = {}
    for j = 1, 12 do spots[j] = { map = 0, x = j, y = i, z = 0 } end
    q.spots[1000 + i] = spots
  end
end)
measure("quest givers x" .. N, function()
  for i = 1, N do
    q.givers[1000 + i] = { map = 0, x = i, y = i, z = 0, mark = "q" .. i, name = "Creature " .. i }
  end
end)
measure("quest things x" .. N, function()
  q.things = q.things or {}
  for i = 1, N do q.things[2000 + i] = true end
end)
measure("quest drops nested x" .. N, function()
  for i = 1, N do
    local set = {}
    for j = 1, 3 do set[3000 + j] = true end
    q.drops[4000 + i] = set
  end
end)
-- The append-only stores: falls (a table per death, quest.lua:1666) and the
-- roll list (combat.lua, appended per loot offer, removed after the vote).
measure("quest falls append x1000", function()
  for i = 1, 1000 do q.falls[#q.falls + 1] = { map = 0, x = i, y = i, level = 30, times = 1 } end
end)
local combat = include("combat")
measure("combat rolls append x1000", function()
  for i = 1, 1000 do combat.offered("source" .. i, 1, 5000 + i, 7) end
end)
-- The boards cache (quest.lua local boards): one list per board entry seen.
measure("quest boards x" .. N, function()
  for i = 1, N do quest.board_has({ quests = {} }, 6000 + i) end
end)
-- A full collect and a second pass: what remains is what the stores hold.
collectgarbage()
collectgarbage()
local final = collectgarbage("count")
print(string.format("after full collect: %.1f KB total; grew %.1f KB over baseline", final, final - base))
print(string.format("per-entry costs above are what a 12-hour journey multiplies: %d distinct entries is one hour of questing at the profiles' rate", N))