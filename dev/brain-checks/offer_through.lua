-- A giver we have set out for is seen through (world/quest.lua, offered): the
-- 500 yards it is chosen within are no line to pace on, when the road to it
-- first leads away and another goal takes us back.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
memory = { life = {}, stats = {} }
wb = setmetatable({ name = "Dungor", log = function() end }, { __index = function() return function() end end })
local quest = include("quest")
local function obs(t, x)
  return { tick = t, map = 1, x = x, y = 0, z = 0, level = 29, class = 7, moving = true, health = 100, max_health = 100,
           units = {}, objects = {}, quests = {}, party = {}, items = {}, presses = {}, auras = {}, errands = {} }
end
local to, answer
local function go(_, g) to = g.name return answer or "going" end
local function fresh()
  memory.quest.offer_out, memory.quest.called, memory.quest.offer_pin, answer = nil, nil, nil, nil
  memory.quest.givers = { [1] = { name = "Mebok", mark = "offer", map = 1, x = 0, y = 0, z = 0 }, [2] = { name = "Ziz", mark = "offer", map = 1, x = 994, y = 0, z = 0 } }
end
quest.offered(obs(1, 5000), go)
fresh()
memory.quest.givers[2] = nil
expect(quest.offered(obs(10, 501), go) == false, "over 500 yards: not set out for")
expect(quest.offered(obs(11, 497), go) == true and to == "Mebok", "within: set out", to)
expect(quest.offered(obs(12, 501), go) == true, "the road leads away, past 500: still on the way")
expect(quest.offered(obs(13, 800), go) == true, "and at 800")
expect(quest.offered(obs(14, 1001), go) == false, "past 1,000: given up")
expect(quest.offered(obs(60, 490), go) == false, "and not at once begun again")
expect(quest.offered(obs(14 + 2401, 490), go) == true, "ten minutes on: again")
fresh()
quest.offered(obs(10, 496), go)
expect(to == "Mebok", "between two: the nearer", to)
for t = 11, 20 do quest.offered(obs(t, t % 2 == 0 and 496 or 499), go) end
expect(to == "Mebok", "a step past the middle: not the other", to)
quest.offered(obs(300, 499), go)
expect(to == "Ziz", "a minute of something else between: chosen afresh", to)
fresh()
quest.offered(obs(10, 496), go)
memory.quest.givers[1].mark = "none"
quest.offered(obs(11, 496.5), go)
expect(to == "Ziz", "nothing for us there any more: the next", to)
fresh()
answer = "stuck"
quest.offered(obs(10, 496), go)
answer = nil
quest.offered(obs(11, 496), go)
expect(to == "Ziz", "no way there: left for five minutes", to)
-- With six quests to do a giver is the last resort (M.step), after the search for a quest with no place
-- known. Set out for it, we go on though the search has somewhere to go again: else to and fro.
do
  inc = {}
  memory = { life = {}, stats = { idle = 0, stuck = 0 } }
  quest = include("quest")
  local reach
  quest.explore = function(_, g) if reach then g(nil, { name = "search" }) end return reach end
  local function step(t, can, n)
    local o = obs(t, 0)
    for i = 1, n do o.quests[i] = { id = i, objectives = {} } end
    to, reach = nil, can
    quest.step(o, function(_, g) to = g.name return "going" end)
    return to
  end
  step(1000, true, 6)
  memory.quest.givers = { [1] = { name = "Millstipe", mark = "offer", map = 1, x = -100, y = 0, z = 0 } }
  expect(step(1001, true, 6) == "search", "six to do and somewhere to search: the search", to)
  expect(step(1002, false, 6) == "Millstipe", "nowhere: the giver", to)
  local turns, was = 0, to
  for t = 1003, 1042 do
    local now = step(t, t % 4 < 2, 6)
    if now ~= was then turns, was = turns + 1, now end
  end
  expect(turns == 0 and was == "Millstipe", "somewhere again and nowhere again: on to the giver", turns .. " changes, " .. tostring(was))
  memory.quest.offer_out = nil                     -- come there, and asked
  expect(step(1044, true, 6) == "search", "been there: back to the search", to)
  memory.quest.offer_out = { entry = 1, tick = 1045 - 241 }
  expect(step(1045, true, 6) == "search", "a minute of something else between: no more on the way", to)
end
if bad > 0 then error(bad .. " wrong") end
