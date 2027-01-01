-- Givers who show an offer we do not take are left for longer each time (world/quest.lua, offered): four of
-- Stormwind's, each rested five minutes, were a tour without end (28 Dec).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
memory = { life = {}, stats = { idle = 0, stuck = 0 } }
local starts = { [900] = { { entry = 2, kind = "creature" }, { entry = 3, kind = "creature", ender = true } } }
wb = setmetatable({ name = "Renbel", log = function() end,
                    quest = function(id) return id == 899 and { next = 900, level = 20, needs = {} } or nil end,
                    quest_givers = function(id) return starts[id] or {} end },
                  { __index = function() return function() end end })
local quest = include("quest")
local at = { x = 0, y = 0 }
local present = true
local function beside()       -- the givers in sight; none has a mark for talk: they were asked, and rest there
  local list = {}
  for entry, g in pairs(memory.quest and memory.quest.givers or {}) do
    local d = math.sqrt((g.x - at.x) ^ 2 + (g.y - at.y) ^ 2)
    if d < 60 then list[#list + 1] = { entry = entry, guid = "g" .. entry, name = g.name, x = g.x, y = g.y, z = 0, distance = d, npc_flags = 2, unit_flags = 0 } end
  end
  return list
end
local function obs(t, level)
  return { tick = t, map = 0, x = at.x, y = at.y, z = 0, level = level or 26, class = 5, moving = true, health = 100, max_health = 100,
           units = present and beside() or {}, objects = {}, quests = {}, party = {}, items = {}, presses = {}, auras = {}, errands = {} }
end
quest.offered(obs(1), function() return "going" end)
local q = memory.quest
-- A body that runs seven yards a second.
local met = {}
local function go(_, g)
  local dx, dy = g.x - at.x, g.y - at.y
  local d = math.sqrt(dx * dx + dy * dy)
  if d < 6 then met[g.name] = (met[g.name] or 0) + 1 return "there" end
  at.x, at.y = at.x + dx / d * 1.75, at.y + dy / d * 1.75
  return "going"
end
local function town()
  at.x, at.y, met = 0, 0, {}
  q.called, q.offer_out, q.offer_pin, q.offer_vain, q.offer_none = nil, nil, nil, nil, nil
  q.givers = { [1] = { name = "Clavicus", mark = "offer", map = 0, x = 400, y = 0, z = 0 }, [2] = { name = "Shaw", mark = "offer", map = 0, x = 400, y = 400, z = 0 },
               [3] = { name = "Mauren", mark = "offer", map = 0, x = 0, y = 400, z = 0 }, [4] = { name = "Shoni", mark = "offer", map = 0, x = 0, y = 0, z = 0 } }
end
town()
local busy, last = 0, 0
for t = 100, 100 + 28800 do if quest.offered(obs(t), go) then busy = busy + 1 if t > 14500 then last = last + 1 end end end
expect(met.Clavicus and met.Shaw and met.Mauren and met.Shoni, "each of the four is gone to")
expect(busy < 28800 / 4, "two hours with four who have nothing for us: not a tour of two hours", busy .. " ticks of 28800")
expect(met.Clavicus == 3, "ten minutes, an hour, four hours", met.Clavicus)
-- One of them.
local function one() town() for i = 1, 3 do q.givers[i] = nil end end
one()
quest.offered(obs(100), go)
expect(quest.offered(obs(2400), go) == false, "come to and nothing taken: not for ten minutes")
expect(quest.offered(obs(2501), go) == true, "ten minutes on: again")
expect(quest.offered(obs(2501 + 14399), go) == false, "then not for an hour")
expect(quest.offered(obs(2501 + 14401), go) == true, "an hour on: again")
one()
for _, t in ipairs({ 100, 2501 }) do quest.offered(obs(t), go) end
quest.offered(obs(17000, 27), go)
expect(quest.offered(obs(17000 + 2401, 27), go) == true, "a level up: ten minutes again")
expect(q.offer_vain == nil or next(q.offer_vain) == nil, "not counted as one we could not get to (quest_places.lua)")
-- Away from its place when we come: it refused nothing.
one()
present = false
quest.offered(obs(100), go)
expect(quest.offered(obs(1299), go) == false and quest.offered(obs(1301), go) == true, "not in sight there: five minutes, as ever")
expect(q.offer_none == nil or q.offer_none[1 + 3] == nil, "and not counted")
present = true
-- Six open quests: the giver we came to is asked all the same, and what it has is taken. So a visit in vain is one.
do
  one()
  local took, hello
  local was = { wb.quest_accept, wb.quest_hello, wb.dialog }
  rawset(wb, "quest_accept", function(_, id) took = id end)
  rawset(wb, "quest_hello", function(guid) hello = guid end)
  rawset(wb, "dialog", function() return hello and { npc = hello, offered = 950, quests = {} } or nil end)
  local o = obs(5000)
  o.moving = false
  for i = 1, 6 do o.quests[i] = { id = i, objectives = {} } end
  o.units = { { entry = 4, guid = "g4", name = "Shoni", quest = "offer", x = 0, y = 0, z = 0, distance = 1, npc_flags = 2, unit_flags = 0 } }
  for t = 5000, 5003 do o.tick = t if not took then quest.talk(o) end end
  expect(took == 950, "with six open quests an offer is still taken", took)
  rawset(wb, "quest_accept", nil) rawset(wb, "quest_hello", nil) rawset(wb, "dialog", nil)
  o.tick = 5010 q.asked, q.skip, q.givers[4].mark = {}, { g4 = 99999 }, "offer"
  quest.offered(o, function() return "there" end)
  expect(q.offer_none and q.offer_none[4] and q.offer_none[4].n == 1, "so one who has nothing then rests longer too")
end
-- The next of a chain handed in: who begins it is asked at once, the others rest on.
town() q.givers[3], q.givers[4] = nil, nil
at.x, at.y = 400, 0 quest.offered(obs(100), go)
at.x, at.y = 400, 400 quest.offered(obs(101), go)
expect(quest.offered(obs(102), go) == false, "both rest")
q.offer_none[2].n = 2
q.handing = { id = 899, tick = 102 }
quest.step(obs(103), function() return "there" end)
expect(q.finished and q.finished[899] and q.handing == nil, "the hand-in is noted by the step itself")
local to
quest.offered(obs(104), function(_, g) to = g.name return "going" end)
expect(q.called[1] and q.called[1] > 104, "a quest handed in: who has nothing to do with it rests on", q.called[1])
expect(q.offer_none[2] == nil or q.offer_none[2].n == 1, "who begins the next is asked anew", q.offer_none[2] and q.offer_none[2].n)
-- Something else in its place, from an older memory.
one()
q.offer_none = 5
expect(quest.offered(obs(100), go) == true, "a memory of another shape: begun afresh")
if bad > 0 then error(bad .. " wrong") end
