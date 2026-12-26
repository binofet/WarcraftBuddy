-- Inside a dungeon, one of a party of five steps aside for a quest's plant or a
-- hand-in close by, and for nothing else (world/quest.lua, M.inside).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local W, quest, t
local function start(w)
  W = { x = 0, objects = {}, units = {}, used = 0, said = {}, turned = {}, quests = { { id = 962, objectives = {} } }, path = { length = 20 } }
  for k, v in pairs(w or {}) do W[k] = v end
  inc, memory, t = {}, {}, 1000
  wb = setmetatable({ name = "Ann", log = function(l) W.said[#W.said + 1] = l end, stop = function() W.to = nil W.stopped = true end,
    path = function(x, y, z) if W.path then W.path.points = W.points or { { x, y, z } } return W.path end return nil, W.no end,
    move_to = function(x) W.to = x return true end, approach = function(g) for _, l in ipairs({ W.objects, W.units }) do for _, u in ipairs(l) do if u.guid == g then W.to = u.x end end end return true end,
    use_object = function(g) W.used = W.used + 1 if not W.stays then W.objects = {} end end,
    quest_hello = function(g) W.dialog = { npc = g, quests = { { id = 5722 } } } end, dialog = function() return W.dialog end,
    quest_turn_in = function(_, id) W.turned[#W.turned + 1] = id W.quests, W.units = {}, {} end }, { __index = function() return function() end end })
  quest = include("quest")
end
local function step()
  t = t + 1
  local moving = W.to ~= nil and math.abs(W.to - W.x) > 2
  if moving then W.x = W.x + (W.to > W.x and 1.75 or -1.75) else W.to = nil end
  for _, l in ipairs({ W.objects, W.units }) do for _, u in ipairs(l) do u.distance = math.abs(u.x - W.x) + math.abs((u.z or 0)) end end
  return quest.inside({ tick = t, map = 43, x = W.x, y = 0, z = 0, level = 21, class = 5, race = 8, health = 100, max_health = 100, free_slots = 9, units = W.units, objects = W.objects,
    quests = W.quests, items = {}, errands = {}, presses = {}, party = {}, auras = {}, in_combat = false, moving = moving, move_remaining = 0 })
end
local function run(n) local at = 0 for _ = 1, n do if step() then at = at + 1 end end return at end
local function plant(more) local p = { guid = "P", entry = 13891, name = "Serpentbloom", type = 3, marked = true, ready = true, x = 22, y = 0, z = 0 } for k, v in pairs(more or {}) do p[k] = v end return p end
local function foe(x, more) local u = { guid = "F", entry = 3636, hostile = true, health = 100, x = x, y = 0, z = 0 } for k, v in pairs(more or {}) do u[k] = v end return u end

start({ objects = { plant() } })
local n = run(80)
expect(W.used == 1 and n > 5 and n < 60, "a plant of ours at 22 yd: gone to and picked, then on", W.used .. " " .. n)
expect(#W.said == 1, "said once", table.concat(W.said, " | "))
expect(not step(), "and nothing more wanted")
for _, c in ipairs({ { "one not marked for us", { marked = false } }, { "one 40 yd off", { x = 40 } }, { "one on another level", { z = 15 } } }) do
  start({ objects = { plant(c[2]) } })
  n = run(40)
  expect(n == 0 and W.used == 0, c[1] .. ": left", n)
end
start({ objects = { plant() }, units = { foe(35) } })
expect(run(40) == 0, "a beast 13 yd from it: left")
start({ objects = { plant() }, units = { foe(35, { dead = true }) } })
run(80)
expect(W.used == 1, "a dead one there: picked", W.used)
start({ objects = { plant() }, path = { length = 90 } })
expect(run(40) == 0, "ninety yards of way to it: left")
start({ objects = { plant() }, path = { length = 20, partial = true } })
expect(run(40) == 0, "a way that ends short of it: left")
start({ objects = { plant() }, path = false, no = "planning" })
expect(run(10) == 0, "the way not planned yet: not held up")
W.path = { length = 20 }
run(80)
expect(W.used == 1, "and gone to once it is", W.used)
-- Beside the way (Bolvar: a plant 28 yd off, a bend, a foe two yards from the bend and 23 from the plant).
local BEND = { { 12, 18, 0 }, { 28, 0, 0 } }
start({ objects = { plant({ x = 28 }) }, points = BEND, path = { length = 43 }, units = { foe(12, { y = 20 }) } })
expect(run(40) == 0 and W.to == nil, "a foe beside the bend of the way: left", W.to)
start({ objects = { plant({ x = 28 }) }, points = { { 0, 25, 0 }, { 28, 0, 0 } }, path = { length = 44 }, units = { foe(-5, { y = 13 }) } })
expect(run(40) == 0, "one beside a piece between two points: left")
start({ objects = { plant({ x = 28 }) }, points = BEND, path = { length = 43 }, units = { foe(12, { y = 20, z = 15 }) } })
expect(run(5) == 5, "one on the floor above: gone to all the same")
start({ objects = { plant({ x = 28 }) } })
run(4)
local before = W.x
W.units = { foe(before + 8, { y = -5 }) }
expect(before > 0 and not step() and W.stopped, "one that comes by while we walk: we stop and leave it", before)
start({ objects = { plant({ x = 29 }) }, units = { foe(-14) } })
expect(run(80) > 5 and W.used == 1, "one 14 yd behind us: none of the way's", W.used)
start({ quests = { { id = 5722, complete = true, objectives = {} } }, units = { { guid = "M", entry = 11834, name = "Maur Grimtotem", quest = "reward", npc_flags = 2, x = 18, y = 0, z = 0 } } })
run(120)
expect(W.turned[1] == 5722 and #W.turned == 1, "who takes the lost satchel, 18 yd off: handed in there", #W.turned)
expect(run(20) == 0, "then on with the party")
start({ objects = { plant() }, stays = true })
n = run(1200)
expect(W.used <= 4, "a plant that gives nothing: three or four tries, then left", W.used .. " " .. n)
start({ units = { foe(10) } })
expect(run(20) == 0, "a foe alone is none of its business")
start({})
include("life")
expect(type(include("dungeon/chance").inside) == "function" and include("dungeon/chance").inside({ tick = 1, map = 43, x = 0, y = 0, z = 0, quests = {}, units = {}, objects = {} }) == false,
       "the dungeon party has it from life.lua, on either side")
if bad > 0 then error(bad .. " wrong") end
