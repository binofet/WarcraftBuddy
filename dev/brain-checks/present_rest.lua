-- An object that answers but never takes the quest is left for twenty minutes,
-- for the hand-in too (world/quest.lua, turn_in): the present, quest 8768.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local handed = 0
wb = setmetatable({ log = function() end, use_object = function() return 1 end, dialog = function() return { npc = "present", reward = 8768, quests = {} } end,
  quest_turn_in = function() handed = handed + 1 return 1 end, quest = function() return { level = 10 } end,
  quests_of = function(e, kind) return e == 180747 and kind == "object" and { { quest = 8768, ender = true } } or {} end },
  { __index = function() return function() end end })
memory = {}
local quest = include("quest")
local function obs(t) return { tick = t, level = 31, map = 0, x = 0, y = 0, z = 0, moving = false, units = {}, items = {}, party = {}, errands = {}, presses = {},
  quests = { { id = 8768, complete = true, objectives = {} } },
  objects = { { guid = "present", entry = 180747, type = 2, distance = 3, x = 3, y = 0, z = 0, name = "Gaily Wrapped Present" } } } end
quest.round(obs(1), function() return "going" end)
for t = 10, 4000 do quest.talk(obs(t)) end
expect(handed == 3, "a quarter of an hour: handed in three times", handed)
for t = 4001, 6000 do quest.talk(obs(t)) end
expect(handed == 6, "after twenty minutes: three times more", handed)
if bad > 0 then error(bad .. " wrong") end
