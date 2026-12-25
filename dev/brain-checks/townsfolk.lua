-- Our own townspeople are no prey, and a giver is out of reach only after
-- fifteen seconds of asking for it without a step (world/quest.lua).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, asked = {}, 0
memory = { life = {}, stats = {} }
wb = setmetatable({ name = "Elnsyn", log = function(t) said[#said + 1] = t end, spell = function() return nil end,
                    friendly = function(f) asked = asked + 1 return f == 55 end },
                  { __index = function() return function() end end })
local quest = include("quest")
local function unit(guid, faction, hostile)
  return { guid = guid, entry = 1, faction = faction, hostile = hostile or false, level = 20, health = 400, max_health = 400, npc_flags = 0, unit_flags = 0,
           dynamic_flags = 0, distance = 10, x = 10, y = 0, z = 0 }
end
local function obs(t, moving)
  return { tick = t, map = 0, x = 0, y = 0, z = 0, level = 20, class = 4, moving = moving or false, health = 100, max_health = 100, power = 100, max_power = 100,
           units = {}, objects = {}, quests = {}, party = {}, items = {}, presses = {}, auras = {}, errands = {} }
end
expect(quest.fair(obs(10), unit("a", 55)) == false, "one of our own town: no prey")
expect(quest.fair(obs(10), unit("b", 7)) == true, "a neutral creature: prey")
expect(quest.fair(obs(10), unit("c", 90, true)) == true, "a hostile one: prey")
asked = 0
for t = 11, 60 do quest.fair(obs(t), unit("a", 55)) end
expect(asked == 0, "asked once a faction in five minutes", asked)
-- A giver we walk to: "going" without a step.
memory.quest.givers = { [9] = { name = "Karl Boran", mark = "offer", map = 0, x = 60, y = 0, z = 0 } }
local function going() return "going" end
quest.offered(obs(1000), going)
expect(quest.offered(obs(1070), going) == true and #said == 0, "seventeen seconds of something else between: still asked for", said[1])
for t = 1071, 1125 do quest.offered(obs(t), going) end
expect(#said == 0, "fourteen seconds without a step: not yet", said[1])
for t = 1126, 1135 do quest.offered(obs(t), going) end
expect(#said == 1 and said[1]:find("cannot reach Karl Boran", 1, true), "over fifteen: out of reach, as before", said[1])
if bad > 0 then error(bad .. " wrong") end
