-- A quest begun by a thing we carry (world/quest.lua, begin_held): taken from the item, once a level.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local HOOF, NOTE, GLOBE = 5099, 12564, 16408               -- quests 883, 4881, 1918
local taken, asked, facts, bags, quest
local function setup()
  inc, memory, taken, asked = {}, {}, {}, 0
  bags = { { entry = 4540, guid = "bread", count = 5 }, { entry = HOOF, guid = "hoof", count = 1, name = "Hoof of Lakota'mani" } }
  facts = { [883] = { level = 22, min_level = 10, needs = { { kind = "item", target = HOOF, count = 1 } } },
            [4881] = { level = 28, min_level = 23, needs = {} }, [1918] = { level = 27, min_level = 23, needs = { { kind = "creature", target = 3758, count = 3 } } } }
  wb = setmetatable({ name = "Dunmir", log = function() end, items = function() return bags end, item = function() return { class = 12 } end,
    quest = function(id) asked = asked + 1 return facts[id] end, quest_givers = function() return {} end, quest_poi = function() return {} end,
    spawns = function() return {} end, quest_accept = function(guid, id) taken[#taken + 1] = guid .. " " .. id end },
    { __index = function() return function() end end })
  quest = include("quest")
end
local function obs(t, o)
  local r = { tick = t, map = 1, x = 0, y = 0, z = 0, level = 26, class = 11, race = 6, moving = false, in_combat = false, units = {}, objects = {}, party = {},
              quests = {}, items = bags, presses = {}, auras = {}, errands = {}, free_slots = 5, health = 100, max_health = 100 }
  for k, v in pairs(o or {}) do r[k] = v end
  return r
end
local function step(t, o) quest.step(obs(t, o), function() return "going" end) return table.concat(taken, ",") end
local function log(n, unfinished)
  local l = {}
  for i = 1, n do l[i] = { id = 100 + i, complete = i > (unfinished or 0), objectives = {} } end
  return l
end
setup()
expect(step(1) == "hoof 883", "taken from the item", step(1))
expect(step(2) == "hoof 883" and step(2000, { items = {} }) == "hoof 883", "a no: not asked again at this level", step(3))
expect(step(3000, { level = 27 }) == "hoof 883,hoof 883", "a level on: asked again", step(3001))
setup()
expect(step(1, { in_combat = true }) == "" and step(2, { ghost = true }) == "", "not in a fight, not as a ghost")
expect(step(3, { errands = { { kind = "quest_accept", stage = "sent", age = 1 } } }) == "", "not while another is asked for")
expect(step(4, { quests = log(11) }) == "", "not with the log full")
expect(step(5, { quests = log(10) }) == "hoof 883", "one place free, all it asks for here: taken", step(5))
setup()
expect(step(1, { race = 1 }) == "" and step(2, { level = 28 }) == "", "not the other side's, nor a grey one", step(2))
setup()
expect(step(1, { quests = { { id = 883, complete = true, objectives = {} } } }) == "", "not one we have")
setup()
memory.quest = { from = {}, givers = {}, spots = {}, drops = {}, cells = {}, skip = {}, opened = {}, done = 0, wrong = {}, finished = { [883] = true }, held_seen = "x", held_asked = 3 }
expect(step(1) == "", "not one we have done; kept values of another shape: no fault")
setup()
include("over_sea").takers = function(_, map) return map == 0 and { [883] = {} } or {} end
expect(step(1) == "", "not one taken over the sea")
setup()
local f = facts[883] facts[883] = nil
step(1) step(2)
facts[883] = f
expect(step(200) == "" and step(260) == "hoof 883", "its record not here yet: a minute later", step(261))
setup()
bags[2] = { entry = GLOBE, guid = "globe", count = 1 }
expect(step(1, { quests = log(7, 7) }) == "", "work to do and seven unfinished: not taken", taken[1])
bags[2] = { entry = NOTE, guid = "note", count = 1 }
expect(step(250, { quests = log(7, 7) }) == "note 4881", "only to be brought: taken all the same", taken[1])
setup()
step(1, { level = 28 })
local before = asked
for t = 2, 200 do step(t, { level = 28 }) end
expect(asked == before, "nothing changed: the bags are not looked through again", asked - before)
if bad > 0 then error(bad .. " wrong") end
