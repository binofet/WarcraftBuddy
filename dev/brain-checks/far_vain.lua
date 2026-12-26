-- Far work reached and nothing gained by it (world/quest.lua, M.far_work): not
-- gone for again within the hour, unless the quest has come on since.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
memory = {}
wb = setmetatable({ name = "Dunzin", log = function() end, quest = function() return { level = 26 } end, quest_givers = function() return {} end,
  quest_poi = function() return { { objective = 0, map = 1, x = -892, y = -3776, points = {} } } end }, { __index = function() return function() end end })
local quest = include("quest")
quest.far_work = true
local have = 0
local function at(tick, x, y, go)
  local o = { tick = tick, map = 1, x = x, y = y, z = 0, level = 27, moving = false, units = {}, objects = {}, party = {}, items = {},
    quests = { { id = 1221, objectives = { { kind = "item", id = 5876, have = have, need = 6 } } } } }
  quest.round(o, go)
  local g = memory.quest.goal
  return g and g.quest
end
local function going() return "going" end
local function there() return "there" end
at(1, 2307, -2525, going)
memory.quest.goal, memory.quest.pin = nil, nil
expect(at(100, 2307, -2525, going) == 1221, "work 3,400 yd off and nothing nearer: gone for")
at(900, -892, -3776, there)
expect(memory.quest.goal == nil, "there: looked at")
expect(at(2000, 2307, -2525, going) == nil, "back home, nothing gained: not again")
memory.quest.goal, memory.quest.pin = nil, nil
have = 2
expect(at(2400, 2307, -2525, going) == 1221, "two of six gained since: again")
memory.quest.goal, memory.quest.pin = nil, nil
have = 0
expect(at(900 + 14500, 2307, -2525, going) == 1221, "an hour on: again")
if bad > 0 then error(bad .. " wrong") end
