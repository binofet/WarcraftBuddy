-- A quest with no known place is searched for round where it was taken, and
-- only from near there (world/quest.lua M.step).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said
local function count(t) local n = 0 for _, l in ipairs(said) do if l:find(t, 1, true) then n = n + 1 end end return n end
local function run(from, ticks)
  inc, memory, said = {}, {}, {}
  wb = setmetatable({ name = "Mergor", log = function(t) said[#said + 1] = t end, quest = function() return { level = 30, needs = {} } end,
    spawns = function() return {} end, object_spawns = function() return {} end, quest_givers = function() return {} end, quest_poi = function() return {} end },
    { __index = function() return function() end end })
  local quest = include("quest")
  local asked = 0
  for t = 1, ticks do
    local o = { tick = 1000 + t, map = 0, x = 0, y = 0, z = 0, level = 30, class = 1, race = 1, moving = false, units = {}, objects = {}, party = {}, items = {},
                quests = { { id = 3636, objectives = { { kind = "creature", id = 9, have = 0, need = 1, done = false } } } }, presses = {}, auras = {}, errands = {}, free_slots = 10 }
    if t > 1 then memory.quest.from[3636] = from end
    quest.step(o, function() asked = asked + 1 return "going" end)
    if memory.quest.busy == "search" then memory.searched = (memory.searched or 0) + 1 end
  end
  return memory.searched or 0
end
expect(run({ map = 0, x = 400, y = 0 }, 60) > 40 and count("searching for quest 3636") == 1, "taken 400 yd off: searched for", said[#said])
local n = run({ map = 0, x = 5000, y = 0 }, 60)
expect(n <= 1 and count("not searching for quest 3636 from here: taken 5000 yd off") == 1, "taken 5,000 yd off: not, and said once", n)
expect(not (memory.quest.sought[3636] or {}).till, "and not set down as in vain: searched for when near")
n = run({ map = 1, x = 10, y = 0 }, 60)
expect(n <= 1, "taken on another map: not", n)
if bad > 0 then error(bad .. " wrong") end
