-- A child behind the middle one of its kind takes its numbers back, one for each level
-- it is behind, and its record says which, when and why (world/kin.lua).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local GUID = "00000000000008ff"
local kept, said, clock = {}, {}, 0
local function copy(t) if type(t) ~= "table" then return t end local c = {} for k, v in pairs(t) do c[k] = copy(v) end return c end
wb = setmetatable({ log = function(t) said[#said + 1] = t end, xp = function() return 0, 1000 end, played = function() return clock end,
  keep = function(t) kept = copy(t) return true end, kept = function() return copy(kept) end, map_kind = function() return "world" end, skills = function() return {} end },
  { __index = function() return function() end end })
local genes, hours = include("genes"), include("kin_hours")

-- The table itself: every kind goes up level by level.
local rising, kinds = true, 0
for _, k in pairs(hours) do
  kinds = kinds + 1
  for l = 3, 80 do if k[l] and not (k[l - 1] and k[l] >= k[l - 1]) then rising = false end end
end
expect(rising and kinds >= 28, "the middle of every kind: later for every level", kinds)
for class = 1, 11 do if class ~= 6 and class ~= 10 and not hours["0:" .. class] then expect(false, "a table for class " .. class) end end

-- A child of two of today's, by the same road as a real one.
local lives = {}
for n = 1, 2 do
  local g = string.format("%016x", n)
  lives[n] = { population = "lifecycle", life = { guid = g, name = "P" .. n, faction = "horde", generation = 0 }, record = {}, genes = genes.first(g) }
end
local file = genes.child(lives, { guid = GUID, name = "Slow", faction = "horde", at = 5 })
expect(file.born.from and file.born.from.danger == 90 and file.born.genes.danger ~= 90, "born with what its parents gave beside its own")
local born = copy(file.born.genes)

local tick = 0
local function restart() inc.lineage = nil memory = { stats = { idle = 0 }, quest = { done = 0 } } end
local function minute(level, seconds, map)
  clock = seconds
  for _ = 1, 241 do
    tick = tick + 1
    include("lineage").step({ tick = tick, guid = GUID, race = 8, class = 1, level = level, money = 0, map = map or 1, x = 0, y = 0, z = 0, units = {}, party = {} })
  end
end
local kind = hours["0:1"]                       -- A troll warrior: nobody of its race began, so all warriors.
kept = copy(file)
restart()
minute(1, 60)
minute(1, kind[2])
local function rec() return kept.lineage end
expect(rec().record.returned == nil and memory.genes.danger == genes.play(born).danger, "as quick as the middle one: it keeps its own numbers")
said = {}
minute(1, kind[2] + 1)
local r = rec().record.returned
expect(r and #r == 1, "still level 1 when the middle one had level 2: one number back", r and #r)
local far, most = nil, -1
local own, from = genes.play(born), genes.play(file.born.from)
for _, g in ipairs(genes.GENES) do
  local d = own[g[1]] ~= from[g[1]] and genes.distance(g, born[g[1]], file.born.from[g[1]]) or -1
  if d > most then far, most = g[1], d end
end
expect(r[1].gene == far and r[1].had == born[far] and r[1].now == file.born.from[far], "the one farthest from its parents'", r[1].gene .. " not " .. tostring(far))
expect(math.abs(r[1].hours * 3600 - kind[2] - 1) < 1e-6 and r[1].at == kind[2] + 1 and r[1].level == 1 and
       r[1].why == string.format("level 1 after %.1f h, the middle one of its kind had level 2 after %.1f h", (kind[2] + 1) / 3600, kind[2] / 3600), "with the hour and the reason", r[1].why)
expect(rec().genes[far] == file.born.from[far] and memory.genes[far] == genes.play(file.born.from)[far], "and it plays by it at once")
expect(rec().born_genes[far] == born[far], "what it was born with is kept apart")
expect(said[1] and said[1]:find("kin: takes back " .. far, 1, true), "one line in the log", said[1])
said = {}
minute(1, kind[2] + 60)
expect(#rec().record.returned == 1 and #said == 0, "a minute later: no second one")
restart()
minute(1, kind[2] + 120)
expect(#rec().record.returned == 1 and memory.genes[far] == genes.play(file.born.from)[far], "nor after a restart, and it still plays by the parents'")
minute(1, kind[3] + 1)
expect(#rec().record.returned == 2 and rec().record.returned[2].gene ~= far, "two levels behind: another", #rec().record.returned)
minute(4, kind[4])
minute(4, kind[5] + 1)
expect(#rec().record.returned == 2, "caught up, then one behind again: two are back already")
-- Hours in battlegrounds are left out, as in the table.
kept.lineage.record.field_minutes = 600
restart()
minute(5, kind[8] + 1)
expect(#rec().record.returned == 2, "ten hours of battlegrounds: not behind for them", #rec().record.returned)
kept.lineage.record.field_minutes = 0
restart()
for _ = 1, 20 do minute(1, 1e9) end
local all = true
own = genes.play(rec().genes)
for k, v in pairs(from) do if own[k] ~= v then all = false end end
expect(all and #rec().record.returned <= #genes.GENES, "hopelessly behind: at last it plays as its parents gave it, and no further", #rec().record.returned)
expect(rec().genes.step == born.step, "its step is not touched")
-- Its own children get what it plays by now.
local twin = copy(rec())
twin.life.guid = "0000000000000900"
local child = genes.child({ copy(rec()), twin }, { guid = "0000000000000901", name = "Next", faction = "horde", at = 6 })
expect(child.born.from[far] == file.born.from[far] and child.born.from[far] ~= born[far], "and hands that on, not what it was born with")
-- Too timid to fight: its nerve begins anew with what its parents gave.
kept = copy(file)
kept.born.genes = copy(file.born.from)
kept.born.genes.nerve = 0.05
restart()
memory.quest.nerve, memory.quest.nerve_level = 0.05, 1
minute(1, kind[2] + 1)
expect(rec().record.returned[1].gene == "nerve" and memory.quest.nerve == nil and memory.quest.nerve_level == nil and memory.genes.nerve == 0.9, "too timid to fight: its nerve begins anew")

-- Nobody else: a life without parents, one born before this was kept, one above the table.
kept = {}
restart()
minute(1, 1e9)
expect(rec().record.returned == nil and memory.genes == nil, "generation 0: never")
kept = copy(file)
kept.born.from = nil
restart()
minute(1, 1e9)
expect(rec().record.returned == nil, "born before parents' numbers were kept (Oranar): left as it is")
kept = copy(file)
restart()
minute(79, 1e9)
expect(rec().record.returned == nil, "above the levels the newcomers have reached: not judged")
for _, l in ipairs(said) do if l:find("cannot count", 1, true) then expect(false, "no error in the counting", l) end end
if bad > 0 then error(bad .. " wrong") end
