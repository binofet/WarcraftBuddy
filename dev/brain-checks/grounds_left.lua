-- Why hunting grounds are left, told once an hour with the minutes they cost (world/quest.lua, settle).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, t, places = {}, 1000, {}
for i = 1, 40 do places[i] = { x = 5000 + i * 50, y = 0, z = 0 } end
wb = setmetatable({ name = "Barmir", log = function(s) said[#said + 1] = s end, spawns = function() return places end }, { __index = function() return function() end end })
local units = {}
local function obs() return { tick = t, map = 0, x = 0, y = 0, z = 0, level = 40, class = 1, race = 3, health = 100, max_health = 100, units = units, objects = {}, quests = {}, party = {}, presses = {}, items = {}, auras = {}, moving = true, move_remaining = 0 } end
memory = { stats = { xp = 0, deaths = 0 } }
local quest = include("quest")
quest.contest(obs(), 9e5, 9e5, 1, 1)
memory.quest.spots = { [77] = { level = 40, wild = true } }
local function one(ticks, state, before)          -- a ground walked to for so many ticks, then the answer
  local first = t + 1
  for _ = 1, ticks do t = t + 1 quest.graze(obs(), function(_, g)
    if t - first < ticks - 1 then return "going" end
    if before then before(g) end
    return state
  end) end
end
one(24, "there")                                                                     -- nobody
units = { { guid = "u", entry = 77, level = 40, hostile = true, dead = false, distance = 90, bearing = 0, x = 90, y = 0, z = 0, health = 100, unit_flags = 0, npc_flags = 0 } }
one(24, "there")
units = {}
one(48, "stuck", function(g) memory.travel = { too_hot = { map = 0, x = g.x, y = g.y, at = t } } end)
memory.travel = nil
one(24, "stuck")
one(24, "there") memory.stats.xp = 50
expect(memory.quest.grounds.why["experience"] == nil and #said > 0, "judged when the next is chosen, not before")
one(24, "stuck") memory.stats.deaths = 1
for _, s in ipairs(said) do expect(not s:find("grounds left", 1, true), "not told before the hour is over") break end
t = t + 14400
one(1, "going")
local line
for _, s in ipairs(said) do line = s:find("grounds left", 1, true) and s or line end
expect(line and line:find("experience 1 0.1/", 1, true) and line:find("killed 1 0.1/60.1", 1, true) and line:find("no way 1 0.1/0.1", 1, true) and
       line:find("there, nobody in sight 1 0.1/0.1", 1, true) and line:find("there, some in sight 1 0.1/0.1", 1, true) and line:find("way too strong 1 0.2/0.2", 1, true),
       "after it: each reason, how many, minutes walking and in all", line)
expect(memory.quest.grounds == nil, "and begun afresh")
memory.quest.graze_open, memory.quest.grounds, memory.quest.graze = 5, "x", nil
expect(pcall(one, 3, "stuck"), "another shape in the memory: no error")
if bad > 0 then error(bad .. " wrong") end
