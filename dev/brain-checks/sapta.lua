-- "Drink the Earth Sapta": the taker of the quest is seen only after the
-- drink, so it is taken at the taker's spot (world/quest.lua, sip).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local used, bags = {}, nil
wb = setmetatable({ log = function() end, use_item = function(g) used[#used + 1] = g end, items = function() return bags end,
  quest = function(id) return id == 1520 and { level = 4, objectives = "Find Kodo Rock and drink the Earth Sapta." } or { level = 4, objectives = "Bring the water to Una." } end,
  quest_givers = function(id) return id == 1520 and { { entry = 5888, kind = "creature" }, { entry = 5891, kind = "creature", ender = true } } or {} end,
  spawns = function(e) return e == 5891 and { { map = 1, x = -3031, y = -720, z = 45 }, { map = 1, x = -877, y = -4290, z = 73 } } or {} end },
  { __index = function() return function() end end })
memory = {}
local quest = include("quest")
local SAPTA = { guid = "sapta", entry = 6635, name = "Earth Sapta", use_spell = 8202 }
local function obs(t, x, y, over)
  local o = { tick = t, level = 29, map = 1, x = x, y = y, z = 45, moving = false, units = {}, objects = {}, party = {}, errands = {}, presses = {},
              quests = { { id = 1520, complete = true, objectives = {} } } }
  for k, v in pairs(over or {}) do o[k] = v end
  return o
end
bags = { SAPTA, { guid = "water", name = "Refreshing Spring Water", use_spell = 430 } }
expect(quest.sip(obs(4, -2900, -720)) == false and #used == 0, "130 yd off: not yet", #used)
expect(quest.sip(obs(8, -3025, -716)) == true and used[1] == "sapta", "at Kodo Rock, no spirit in sight: drunk", used[1])
quest.sip(obs(12, -3025, -716))
expect(#used == 1, "once a minute at most", #used)
memory = {} used = {}
quest.sip(obs(8, -3025, -716, { units = { { entry = 5891, guid = "spirit" } } }))
expect(#used == 0, "the spirit in sight: talked to, not drunk again")
memory = {}
quest.sip(obs(8, -870, -4285, { z = 73 }))
expect(#used == 1, "its other place does too", #used)
memory = {} used = {} bags = { { guid = "water", name = "Refreshing Spring Water", use_spell = 430 } }
expect(quest.sip(obs(8, -3025, -716)) == false and #used == 0, "none in the bags: nothing")
bags = { SAPTA }
expect(quest.sip(obs(8, -3025, -716, { quests = { { id = 5, complete = true, objectives = {} } } })) == false and #used == 0, "another quest: nothing")
if bad > 0 then error(bad .. " wrong") end
