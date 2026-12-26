-- An heir that passes over a creature because of its nerve says so, and its record tells a
-- gene from lost fights and both from a rule of ours (world/quest.lua, world/lineage.lua).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, kept, clock = {}, {}, 0
local function copy(t) if type(t) ~= "table" then return t end local c = {} for k, v in pairs(t) do c[k] = copy(v) end return c end
wb = setmetatable({ name = "Ann", log = function(t) said[#said + 1] = t end, creature = function() return { type = 1, rank = 0 } end, spawns = function() return {} end, skills = function() return {} end,
  xp = function() return 0, 1000 end, played = function() return clock end, map_kind = function() return "world" end, keep = function(t) kept = copy(t) return true end, kept = function() return copy(kept) end },
  { __index = function() return function() end end })
local function wolf(guid, x, level) return { guid = guid, entry = 299, name = "Wolf", level = level or 1, hostile = true, distance = x, x = x, y = 0, z = 0, health = 40, max_health = 40,
  npc_flags = 0, unit_flags = 0, dynamic_flags = 0, faction = 32 } end
local tick = 0
local function obs(units, more)
  tick = tick + 1
  local o = { tick = tick, time = tick / 4, guid = "00000000000008ff", level = 1, class = 8, race = 1, money = 0, map = 0, x = 0, y = 0, z = 0, health = 60, max_health = 60, power = 100, max_power = 100, power_type = 0,
    units = units or {}, objects = {}, party = {}, auras = {}, items = {}, presses = {}, errands = {}, free_slots = 10, dead = false, ghost = false,
    quests = { { id = 1, objectives = { { kind = "creature", id = 299, have = 0, need = 8 } } } } }
  for k, v in pairs(more or {}) do o[k] = v end
  return o
end
local quest = include("quest")
local function lines() local n, last = 0, nil for _, l in ipairs(said) do if l:find("passes over", 1, true) then n, last = n + 1, l end end return n, last end
local function fresh(nerve) memory = { genes = nerve and { nerve = nerve } or nil, stats = { idle = 0 } } said = {} end

fresh(0.4)
expect(quest.target(obs({ wolf("A", 20) })) == nil, "nerve 0.4, in cloth: a lone wolf of its level is refused, and nothing takes that away")
local n, last = lines()
expect(n == 1 and last == "passes over Wolf (1): 1.00 is more than the 0.60 it dares, by its gene (nerve 0.40, born with 0.40; with 1 it would dare 1.50)", "said, with the number", last)
for _ = 1, 20 do quest.target(obs({ wolf("A", 20) })) end
quest.target(obs({ wolf("A", 20), wolf("B", -24) }))
expect(lines() == 1 and memory.quest.no.gene == 2 and memory.quest.no.losses == 0, "each wolf counted once, the kind told once", memory.quest.no.gene)
fresh(0.4)
quest.target(obs({ wolf("A", 20), wolf("B", 26) }))
expect(lines() == 0, "two together: nobody takes those, so it is no matter of its nerve")
quest.target(obs({ wolf("C", 20) }, { health = 10, power = 5 }))
expect(lines() == 0, "nor hurt")
fresh(1.2)
expect(quest.target(obs({ wolf("A", 20) })) and lines() == 0, "a bold one: takes it")
fresh(nil)
quest.target(obs({ wolf("A", 20), wolf("B", 26) }))
expect(lines() == 0 and memory.quest.no == nil, "nobody's heir: nothing kept")
-- Born with 0.7, enough for one; lost fights brought it to 0.65.
fresh(0.7)
expect(quest.target(obs({ wolf("A", 20) })) ~= nil, "nerve 0.7: takes a lone one")
quest.fought(obs(), false, 2)
expect(quest.target(obs({ wolf("A", 20) })) == nil and memory.quest.no.losses == 1 and memory.quest.no.gene == 0, "after a lost fight: refused, by its losses", select(2, lines()))
expect(memory.quest.no.gene == 0, "it would have dared this one as it was born")
quest.target(obs({ wolf("H", 20, 2) }))
expect(memory.quest.no.gene == 1 and memory.quest.no.losses == 1, "one a level higher it would have refused as born too: its gene, lost fight or not", memory.quest.no.gene)
fresh(0.7)
expect(quest.target(obs({ wolf("A", 20), wolf("H", -40, 2) })) ~= nil and memory.quest.no == nil, "passed over for another: no refusal")

-- And in its record.
kept = { born = { guid = "00000000000008ff", generation = 1, parents = { { guid = "a" }, { guid = "b" } }, genes = { nerve = 0.4 } } }
memory, said = { stats = { idle = 0 } }, {}
local lineage = include("lineage")
local function minute(units) clock = clock + 60 for _ = 1, 241 do local o = obs(units) lineage.step(o) quest.target(o) end end
minute()
minute({ wolf("A", 20) })
quest.fought(obs(), true, 1)
minute({ wolf("B", 20) })
minute()
local r = kept.lineage.record
expect(r.passed_over and r.passed_over.gene == 2 and r.passed_over.losses == 0 and r.passed_over.born == 0.4 and math.abs(r.passed_over.nerve - 0.42) < 1e-9, "the record: two passed over by its gene, with the number", r.passed_over and r.passed_over.gene)
expect(r.held_up and r.held_up.seconds == 0 and r.held_up.times == 0, "no time lost to planning ways", r.held_up and r.held_up.seconds)
expect(r.fights.won == 1 and r.fights.lost == 0, "and one fight won", r.fights.won)
memory = { stats = { idle = 0 } }
inc.lineage, inc.quest = nil, nil
quest, lineage = include("quest"), include("lineage")
minute()
minute({ wolf("C", 20) })
memory.travel = memory.travel or {}
memory.travel.lost, memory.travel.losses = 95, 2
minute()
minute()
expect(kept.lineage.record.held_up.seconds == 95 and kept.lineage.record.held_up.times == 2, "time lost to planning ways: in the record, once", kept.lineage.record.held_up.seconds)
expect(kept.lineage.record.passed_over.gene == 3 and kept.lineage.record.fights.won == 1, "over a restart: it goes on", kept.lineage.record.passed_over.gene)
kept, memory = {}, { stats = { idle = 0 } }
minute() minute({ wolf("D", 20) }) minute()
expect(kept.lineage.record.passed_over == nil and kept.lineage.record.fights, "generation 0: only its fights")
for _, l in ipairs(said) do if l:find("cannot count", 1, true) then expect(false, "no error in the counting", l) end end
if bad > 0 then error(bad .. " wrong") end
