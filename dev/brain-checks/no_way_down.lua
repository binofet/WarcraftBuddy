-- Quests whose work lies where no way leads (world/quest.lua, M.NO_WAY): not taken, and dropped by who has one.
local inc, kept = {}, false
function include(n)
  if n == "company" then return { keeps = function() return kept end } end
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local dropped = {}
memory = {}
wb = setmetatable({ log = function() end, quest_drop = function(id) dropped[#dropped + 1] = id end, quest = function() return { level = 22, objectives = {} } end },
  { __index = function() return function() end end })
local quest = include("quest")
local function obs(t, log) return { map = 1, x = 4100, y = 750, z = 30, tick = t, time = t / 4, level = 22, class = 1, race = 2, quests = log or {}, units = {}, objects = {}, items = {}, party = {}, auras = {} } end
quest.work_far = function() return false end
expect(quest.acceptable ~= nil, "to be asked")
local takes = quest.acceptable or function() return true end
expect(not takes(obs(1), 6563, 22), "the sapphires in the cave: not taken")
expect(not takes(obs(1), 1275, 24), "the Alliance's quest there: not taken")
expect(takes(obs(1), 6562, 22), "the quest that leads there on foot: taken")
expect(takes(obs(1), 6563, 22, nil, true), "all it asks for in the bags already: taken")
kept = true expect(takes(obs(1), 1275, 24), "one a dungeon five keeps: taken") kept = false
memory.quest = memory.quest or {}
local q, log = memory.quest, { { id = 6562, objectives = {} }, { id = 6563, objectives = {} } }
q.on_map = { map = 1, since = 1 }
quest.make_room(obs(2000, log), q)
expect(table.concat(dropped, " ") == "6563", "held: dropped, with room in the log", table.concat(dropped, " "))
quest.make_room(obs(2100, { log[1] }), q)
expect(#dropped == 1, "the other stays", table.concat(dropped, " "))
dropped, q.failed_drop = {}, nil
quest.make_room(obs(3000, { { id = 6563, complete = true, objectives = {} } }), q)
expect(#dropped == 0, "one that is done is not dropped", table.concat(dropped, " "))
kept = true quest.make_room(obs(4000, log), q)
expect(#dropped == 0, "nor one kept for a dungeon", table.concat(dropped, " "))
if bad > 0 then error(bad .. " wrong") end
