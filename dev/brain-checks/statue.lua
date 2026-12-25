-- An object that answers no opening but takes the quest (the Old Lion Statue,
-- quest 94) is handed it outright (world/quest.lua, talk_to).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local used, handed, said, dialog
wb = setmetatable({ log = function(t) said[#said + 1] = t end, use_object = function() used = used + 1 return 1 end, dialog = function() return dialog end,
  quest_turn_in = function(guid, id) handed[#handed + 1] = guid .. ":" .. id return 1 end,
  quests_of = function(entry, kind)
    if entry == 31 and kind == "object" then return { { quest = 94, ender = true }, { quest = 248, ender = false } } end
    if entry == 32 and kind == "object" then return { { quest = 500, ender = false } } end
    return {}
  end, quest = function() return { level = 20 } end }, { __index = function() return function() end end })
memory = {}
local quest = include("quest")
local function obs(t, entry, done)
  return { tick = t, level = 20, map = 0, x = 0, y = 0, z = 0, moving = false, units = {}, items = {}, party = {}, errands = {}, presses = {},
           quests = done and { { id = 94, complete = true, objectives = {} } } or {},
           objects = { { guid = "statue", entry = entry, type = 2, distance = 3, x = 3, y = 0, z = 0, name = "Old Lion Statue" } } }
end
local function fresh() memory = {} used, handed, said, dialog = 0, {}, {}, nil end
fresh()
quest.round(obs(1, 31, true), function() return "going" end)
fresh()
for t = 10, 12 do quest.talk(obs(t, 31, true)) end
expect(used == 2 and handed[1] == "statue:94", "opened twice, no word of it: handed in", used .. " / " .. tostring(handed[1]))
for t = 13, 25 do quest.talk(obs(t, 31, true)) end
expect(#handed == 1, "its answer waited for, not handed in again at once", #handed)
-- It never takes it: three times, then left for twenty minutes.
for t = 26, 1200 do quest.talk(obs(t, 31, true)) end
expect(#handed == 3, "never taken: three times and no more", #handed)
local was = used
for t = 1201, 1300 do quest.talk(obs(t, 31, true)) end
expect(used == was, "and not opened again meanwhile", used - was)
for t = 6100, 6110 do quest.talk(obs(t, 31, true)) end
expect(#handed == 4, "twenty minutes on: again", #handed)
-- An opening that is answered goes by the dialog, as before.
fresh()
quest.talk(obs(10, 31, true))
dialog = { npc = "statue", reward = 94, quests = {} }
quest.talk(obs(11, 31, true))
expect(used == 1 and handed[1] == "statue:94" and #handed == 1, "a dialog comes: by it", used)
-- One that only offers, and does not answer: left, nothing handed in.
fresh()
for t = 10, 30 do quest.talk(obs(t, 32, false)) end
expect(#handed == 0 and used == 2, "an offer and no word: left as before", #handed .. " / " .. used)
if bad > 0 then error(bad .. " wrong") end
