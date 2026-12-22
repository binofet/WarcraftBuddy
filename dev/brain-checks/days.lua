-- A resident's days (world/days.lua): a temperament of its own, stretches
-- of questing and of Arathi Basin, and a stretch that ends leaves no queue
-- behind it. Against a stand-in for the harness and for arathi_play.lua.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

local said, left = {}, {}
local none = function() end
wb = setmetatable({
  log = function(t) said[#said + 1] = t end,
  bg_leave = function(t) left[#left + 1] = t return true, 1 end,
}, { __index = function() return none end })
memory = {}
local days = include("days")

-- Temperaments: the same guid always the same; all four among a hundred.
local count = {}
for i = 1, 100 do
  local guid = string.format("%016x", 0x160 + i * 7)
  local t = days.temperament(guid)
  count[t.name] = (count[t.name] or 0) + 1
  expect(days.temperament(guid) == t, "a guid's temperament is the same every time", guid)
end
for _, t in ipairs(days.TEMPERAMENTS) do
  expect((count[t.name] or 0) >= 3, "a hundred residents include some " .. t.name .. "s", count[t.name] or 0)
end

-- A stand-in battleground: queue() records whether it was held; play() counts ticks.
local queued, held, played = 0, 0, 0
local arathi = { name = "Arathi Basin", map = 529, play = {
  queue = function(obs, hold) queued = queued + 1 if hold then held = held + 1 end end,
  play = function(obs) played = played + 1 return true end,
} }
local fields = { arathi }
local function at(tick, map, queues)
  return { tick = tick, guid = "00000000000001ff", map = map or 0, battlefields = queues or {}, in_combat = false, dead = false, ghost = false }
end

-- A duelist: one of its first few stretches goes to Arathi.
local duelist
for i = 1, 400 do
  local g = string.format("%016x", 0x200 + i)
  if days.temperament(g).name == "duelist" then duelist = g break end
end
local tick, stretches = 1, {}
memory = {}
local function run(n, map, queues, fit)
  for _ = 1, n do
    local o = at(tick, map, queues)
    o.guid = duelist
    local used = days.step(o, fields, fit ~= false)
    tick = tick + 1
    local d = memory.resident.days
    if stretches[#stretches] ~= d.n then stretches[#stretches + 1] = d.n end
    if used and map ~= 529 then return "used outside" end
  end
end
run(1)
expect(memory.resident.days.kind == "quest" or memory.resident.days.kind == "bg", "the first stretch is one or the other",
       memory.resident.days.kind)
local guard = 0
while memory.resident.days.kind ~= "bg" and guard < 20 do
  tick = memory.resident.days.till
  run(1)
  guard = guard + 1
end
expect(memory.resident.days.kind == "bg" and memory.resident.days.field == "Arathi Basin", "a duelist goes to Arathi within a few stretches", guard)

-- Queued: questing goes on (step answers false) and the queue is asked each tick.
local before = queued
expect(run(40, 0, { { type = 3, status = "queued", time = 10 } }) == nil, "while queued the day goes on", "step took the tick")
expect(queued - before == 40, "and the queue is kept each tick", queued - before)

-- Unfit (broken gear): the queue is held.
local h = held
run(10, 0, { { type = 3, status = "invited" } }, false)
expect(held - h == 10, "unfit, the invitation is held", held - h)

-- In the match: play takes every tick; back out, the match is counted.
local p = played
run(30, 529, { { type = 3, status = "in_progress", map = 529 } })
expect(played - p == 30, "in Arathi every tick is the match's", played - p)
run(1, 0, {})
expect(memory.resident.days.matches == 1 or memory.resident.days.kind == "quest", "back from the match, it is counted",
       memory.resident.days.matches)

-- No match within fifteen minutes: the queue is left and questing resumes.
while memory.resident.days.kind ~= "bg" do tick = memory.resident.days.till run(1) end
left = {}
run(1, 0, { { type = 3, status = "queued", time = 30 } })
tick = tick + 15 * 240 + 1
run(1, 0, { { type = 3, status = "queued", time = 30 } })
expect(#left == 1 and left[1] == 3, "a stretch that ends leaves the queue", #left)
expect(memory.resident.days.kind ~= "bg" or memory.resident.days.asked == tick - 1, "and the next stretch begins",
       memory.resident.days.kind)

-- The end of a match is told once, with the score and our own line.
memory = {}
said = {}
local ended = nil
wb.match_ended = function() return ended end
wb.world_state = function(id) return ({ [1776] = 1600, [1777] = 1210 })[id] end
wb.scores = function() return { players = { { guid = duelist, killing_blows = 3, honorable_kills = 9, deaths = 2, damage = 5000, healing = 0, objectives = { 1, 0 } } } } end
arathi.res = { 1776, 1777 }
local results = {}
days.on_end = function(r) results[#results + 1] = r end
local function tells() local n = 0 for _, t in ipairs(said) do if string.find(t, "match end") then n = n + 1 end end return n end
for i = 1, 20 do local o = at(i, 529) o.guid, o.race = duelist, 2 days.step(o, fields, true) end
ended = "alliance"
for i = 21, 60 do local o = at(i, 529) o.guid, o.race = duelist, 2 days.step(o, fields, true) end
expect(tells() == 1, "the end of a match is told once", tells())
local line = ""
for _, t in ipairs(said) do if string.find(t, "match end") then line = t end end
expect(string.find(line, "winner=alliance side=horde", 1, true) and string.find(line, "score=1600-1210", 1, true) and
       string.find(line, "kb=3", 1, true), "with the winner, our side, the score and our own line", line)
expect(#results == 1 and results[1].won == false and results[1].killing_blows == 3 and results[1].field == "Arathi Basin",
       "and handed once to the life's record: a loss, three killing blows", #results)
days.on_end = nil
ended = nil

-- Two battlegrounds: over a duelist's stretches, both are chosen.
local warsong = { name = "Warsong Gulch", map = 489, play = { queue = function() end, play = function() return true end } }
memory = {}
local seen = {}
for i = 1, 60 do
  local o = at(i * 100000)
  o.guid = duelist
  local d = memory.resident and memory.resident.days
  if d and d.kind then d.till, d.want, d.matches, d.asked, d.since = 0, 0, 0, i * 100000, i * 100000 end
  days.step(o, { arathi, warsong }, true)
  d = memory.resident.days
  if d.field then seen[d.field] = (seen[d.field] or 0) + 1 end
end
expect((seen["Arathi Basin"] or 0) > 3 and (seen["Warsong Gulch"] or 0) > 3, "with two battlegrounds, both are chosen",
       tostring(seen["Arathi Basin"]) .. "/" .. tostring(seen["Warsong Gulch"]))

-- A stretch remembered from before Warsong came ("arathi") carries on as Arathi Basin.
memory = { resident = { days = { n = 3, kind = "arathi", since = 1, till = 99999, matches = 0, want = 2, asked = 1 } } }
local q0 = queued
local o = at(10)
o.guid = duelist
days.step(o, fields, true)
expect(memory.resident.days.kind == "bg" and queued == q0 + 1, "an old Arathi stretch is kept", memory.resident.days.kind)

-- No battleground module: only questing.
memory = {}
for i = 1, 30 do
  local o = at(i)
  o.guid = duelist
  days.step(o, {}, true)
  if memory.resident.days.till then i = memory.resident.days.till end
end
expect(memory.resident.days.kind == "quest", "without a battleground it only quests", memory.resident.days.kind)

-- Winding down before a restart: a match under way plays out; out of it, the
-- queue is left and no battleground stretch is chosen again until told.
memory = { resident = { days = { n = 3, kind = "bg", field = "Arathi Basin", since = 1, till = 99999, matches = 0, want = 3, asked = 1 } } }
days.wind_down(true)
local p0, l0 = played, #left
for i = 1, 5 do local o = at(i, 529) o.guid = duelist days.step(o, fields, true) end
expect(played == p0 + 5, "winding down: the match under way is played to the end", played - p0)
local o = at(6, 0, { { status = "queued", type = 3 } })
o.guid = duelist
days.step(o, fields, true)
expect(#left == l0 + 1 and memory.resident.days.kind == "quest", "back from it: the queue is left and it goes questing", memory.resident.days.kind)
local again = 0
for i = 1, 40 do
  local d = memory.resident.days
  d.till = 0
  local o = at(1000 + i)
  o.guid = duelist
  days.step(o, fields, true)
  if memory.resident.days.kind == "bg" then again = again + 1 end
end
expect(again == 0, "a duelist winding down chooses no battleground in forty stretches", again)
days.wind_down(false)
for i = 1, 40 do
  local d = memory.resident.days
  if d.kind == "quest" then d.till = 0 end
  local o = at(2000 + i)
  o.guid = duelist
  days.step(o, fields, true)
  if memory.resident.days.kind == "bg" then again = again + 1 end
end
expect(again > 0, "and after battlegrounds again, it goes back to them", again)

if bad > 0 then error(bad .. " wrong") end
