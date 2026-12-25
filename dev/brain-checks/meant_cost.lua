-- A kill with no spawn on this map is looked for among every kind we know, by
-- the objective's own text: the quest's record is asked for once a kind, not
-- each time the quest is placed (world/quest.lua).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
memory = {}
local asked, told = 0, false
local TEXT = { [91] = "Mine Assaulted", [92] = "Lumber Mill Assaulted", [93] = "Nestlewood Owlkin inoculated" }
wb = setmetatable({ name = "Mergor", log = function() end, quest_poi = function() return {} end, quest_givers = function() return {} end,
  spawns = function(entry) if entry == 7 then return { { map = 1, x = 300, y = 0, z = 0 } } end return {} end,
  quest = function(id)
    asked = asked + 1
    if not told then return nil end
    return { title = "Quest", objectives = "", level = 20, needs = { { kind = "creature", target = 91, text = TEXT[91] }, { kind = "creature", target = 92, text = TEXT[92] },
             { kind = "creature", target = 93, text = TEXT[93] } } }
  end }, { __index = function() return function() end end })
local quest = include("quest")
local function obs(t)
  local o = {}
  for i, id in ipairs({ 91, 92, 93 }) do o[i] = { kind = "creature", id = id, have = 0, need = 1, done = false } end
  return { tick = t, map = 1, x = 0, y = 0, z = 0, level = 20, class = 1, race = 2, moving = false, units = {}, objects = {}, party = {}, items = {}, presses = {},
           auras = {}, errands = {}, free_slots = 10, quests = { { id = 8167, complete = false, failed = false, objectives = o } } }
end
local went
local function go(_, g) went = g return "going" end
local function place(t) memory.quest.goal = nil quest.round(obs(t), go) end
quest.round(obs(1), go)
memory.quest.spots = { [7] = { name = "Nestlewood Owlkin", level = 18, { map = 1, x = 10, y = 0, z = 0 } } }
for e = 1, 100 do memory.quest.spots[1000 + e] = { name = "Defias Trapper " .. e, level = 17, { map = 1, x = 900, y = 900, z = 0 } } end
went = nil
place(2)
expect(not (went and went.x == 300), "the record not told yet: nothing placed by it")
told, asked = true, 0
place(3)
expect(went and went.x == 300, "told: to the Nestlewood Owlkin the text speaks of", went and went.x)
expect(asked <= 330, "each kind asked once for each objective", asked)
asked = 0
for t = 4, 103 do place(t) end
expect(asked <= 100 * 10, "a hundred times more: not once a kind again", asked)
expect(went and went.x == 300, "and the same place")
if bad > 0 then error(bad .. " wrong") end
