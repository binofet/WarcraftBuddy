-- Boards and objects that take quests (world/quest.lua board_has): a hand-in
-- comes first whatever order the rows come in (the Control Console, 4141,
-- starts 900 and 901 and ends 894).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
memory = {}
wb = setmetatable({ log = function() end,
  quests_of = function(entry, kind)
    if entry == 4141 and kind == "object" then
      return { { quest = 900, ender = false }, { quest = 901, ender = false }, { quest = 894, ender = true } }
    end
    return {}
  end,
  quest = function(id) return { level = 22 } end },
  { __index = function() return function() end end })
local quest = include("quest")
local function obs(quests) return { tick = 100, level = 20, map = 1, x = 0, y = 0, z = 0, quests = quests, units = {}, objects = {}, items = {}, party = {}, errands = {} } end
quest.round(obs({}), function() return "going" end)      -- the store made
expect(quest.board_has(obs({ { id = 894, complete = true, objectives = {} } }), 4141) == "reward", "894 done: a hand-in, though offers come first")
expect(quest.board_has(obs({ { id = 894, complete = false, objectives = {} } }), 4141) == "offer", "894 not done: the offers")
expect(quest.board_has(obs({}), 4142) == nil, "an object with no quests: nothing")
-- At such an object with 894 done: opened (as the game does), not greeted;
-- the server answers a greeting from creatures only (Dunbel, 24 Dec).
do
  local used, hello = {}, {}
  wb.use_object = function(g) used[#used + 1] = g return 1 end
  wb.quest_hello = function(g) hello[#hello + 1] = g return 1 end
  wb.dialog = function() return nil end
  wb.approach = function() return true end
  local o = obs({ { id = 894, complete = true, objectives = {} } })
  o.objects = { { guid = "console", entry = 4141, type = 2, distance = 3, x = 3, y = 0, z = 0, name = "Control Console" } }
  o.presses, o.moving = {}, false
  quest.talk(o)
  expect(used[1] == "console" and #hello == 0, "the console is opened, not greeted", tostring(used[1]) .. " / " .. #hello)
end
if bad > 0 then error(bad .. " wrong") end
