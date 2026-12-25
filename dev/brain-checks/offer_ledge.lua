-- Givers no way leads to are left for longer each time (world/quest.lua,
-- offered): Ebru and Nalpak, five yards apart on a ledge.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
memory = { life = {}, stats = {} }
local said, route, asks = {}, nil, 0
wb = setmetatable({ name = "Larbel", log = function(t) said[#said + 1] = t end, path = function() asks = asks + 1 return route end },
                  { __index = function() return function() end end })
local quest = include("quest")
local function obs(t, x, level)
  return { tick = t, map = 1, x = x, y = 0, z = 86, level = level or 18, class = 5, moving = true, health = 100, max_health = 100,
           units = {}, objects = {}, quests = {}, party = {}, items = {}, presses = {}, auras = {}, errands = {} }
end
local to, answer
local function go(_, g) to = g.name return answer or "going" end
local function fresh(...)
  memory.quest.offer_out, memory.quest.called, memory.quest.offer_pin, memory.quest.offer_vain = nil, nil, nil, nil
  answer, asks, said = nil, 0, {}
  memory.quest.givers = { [5768] = { name = "Ebru", mark = "offer", map = 1, x = 0, y = 0, z = 97 }, [5767] = { name = "Nalpak", mark = "offer", map = 1, x = 5, y = 0, z = 97 } }
end
quest.offered(obs(1, 5000), go)
-- The way ends below the ledge: fourteen yards short.
local short = { partial = true, points = { { 9, 0, 86 }, { 0, 4, 83.5 } } }
fresh()
route = short
local busy = 0
for t = 1, 14400 do if quest.offered(obs(t, t % 6 < 3 and 1 or 4), go) then busy = busy + 1 end end
expect(busy < 60, "an hour under the ledge: not spent going for them", busy)
expect(#said > 0 and #said <= 6 and said[1]:find("cannot reach .* for its quests: the way ends 1%d yards short"), "said, a few times", #said .. " " .. tostring(said[1]))
fresh()
quest.offered(obs(1, 1), go) quest.offered(obs(2, 1), go)
expect(quest.offered(obs(2000, 1), go) == false, "eight minutes on: not yet")
said = {}
expect(quest.offered(obs(2500, 1), go) == false and #said == 1, "ten minutes on: asked again", #said)
quest.offered(obs(2501, 1), go)
said = {}
quest.offered(obs(6000, 1), go)
expect(#said == 0, "and then not for an hour", #said)
quest.offered(obs(17000, 1), go)
expect(#said == 1, "an hour on: again", #said)
-- A level up: counted afresh.
fresh()
for _, t in ipairs({ 1, 2, 2500, 2501 }) do quest.offered(obs(t, 1), go) end
quest.offered(obs(17000, 1, 19), go)
said = {}
quest.offered(obs(17000 + 2401, 1, 19), go) quest.offered(obs(17000 + 2402, 1, 19), go)
expect(#said >= 1, "a level up: ten minutes again", #said)
-- Far off, a way cut short says nothing.
fresh()
expect(quest.offered(obs(1, 300), go) == true and asks == 0, "300 yards off: gone to, the way not asked", asks)
-- A way that comes to within reach, or is still being planned: gone to.
fresh()
route = { partial = true, points = { { 9, 0, 97 }, { 3, 0, 97 } } }
expect(quest.offered(obs(1, 30), go) == true, "a counter between: three yards short is there")
route = nil
fresh()
expect(quest.offered(obs(1, 30), go) == true, "still planned: gone to")
for t = 2, 41 do quest.offered(obs(t, 30), go) end
expect(asks <= 3, "asked once in five seconds", asks)
-- Got there: what failed before is forgotten.
fresh()
answer = "stuck"
quest.offered(obs(1, 300), go)
expect(memory.quest.offer_vain[5767] or memory.quest.offer_vain[5768], "no way on: counted")
answer = "there"
quest.offered(obs(2402, 300), go) quest.offered(obs(2403, 300), go)
expect(next(memory.quest.offer_vain) == nil, "reached: forgotten")
if bad > 0 then error(bad .. " wrong") end
