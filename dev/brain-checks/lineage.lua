-- A life's record (world/lineage.lua): begun once, counted across a restart,
-- written under its own key without touching the other modules' keys, and a
-- death laid at a player's door only when a player was hurting us just then.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

local GUID = "00000000000001ff"
local kept, writes, said, clock, names = {}, 0, {}, nil, { ["0000000000000aaa"] = "Rival" }
local none = function() end
local function copy(t)
  if type(t) ~= "table" then return t end
  local c = {}
  for k, v in pairs(t) do c[k] = copy(v) end
  return c
end
local KINDS = { [533] = "raid", [615] = "raid", [616] = "raid", [603] = "raid", [649] = "raid", [631] = "raid", [724] = "raid" }
local skills = {}
local function harness(with_keep)
  local w = {
    log = function(t) said[#said + 1] = t end,
    xp = function() return 250, 1000 end,
    player_name = function(g) return names[g] end,
    map_kind = function(m) return KINDS[m] or (m == 389 and "dungeon") or "world" end,
    skills = function() return skills end,
  }
  if with_keep then
    w.keep = function(t) kept = copy(t) writes = writes + 1 return true end
    w.kept = function() return copy(kept) end
  end
  if clock then w.played = function() return clock end end
  wb = setmetatable(w, { __index = function() return none end })
end
local function fresh()                     -- A restart: the Lua state and memory start over.
  inc.lineage = nil
  memory = { stats = { idle = 0 }, quest = { done = 0 } }
  return include("lineage")
end
local tick = 0
local function obs(extra)
  tick = tick + 1
  local o = { tick = tick, guid = GUID, race = 2, class = 3, level = 12, money = 500, map = 0, x = 120, y = 340, z = 0,
              dead = false, ghost = false, units = {}, party = {} }
  for k, v in pairs(extra or {}) do o[k] = v end
  return o
end
local function run(lineage, n, extra) for _ = 1, n do lineage.step(obs(extra)) end end

-- Another module's keys are already there (errands' mailboxes, quest's falls).
kept = { errands = { mailboxes = { a = { map = 0, x = 1, y = 2, z = 3 } } }, quest = { falls = { { map = 0, x = 5, y = 5, level = 12, times = 2 } } } }
clock = 7200
harness(true)
local lineage = fresh()
run(lineage, 1)
local r = lineage.record()
expect(r and r.population == "lifecycle" and r.life.generation == 0, "a record begins: lifecycle, generation 0", r and r.population)
expect(r.life.faction == "horde" and r.life.lineage == GUID and r.life.born_played == 7200, "faction from the race, lineage from the guid, born at its played time", r.life.faction)
expect(math.abs(r.record.level_from - 12.25) < 1e-9, "the level it began at counts the part-level (console levels are not its own)", r.record.level_from)
expect(writes == 1 and kept.lineage and kept.errands and kept.errands.mailboxes.a and kept.quest.falls[1],
       "written under k.lineage, the errands and quest keys left as they were", writes)

-- A minute on: counts from life.lua's, money and played time.
memory.stats.idle, memory.quest.done = 40, 2
clock = 7200 + 60
run(lineage, 240, { money = 800, party = { { name = "Friend" } } })
r = kept.lineage.record
expect(r.quests == 2 and r.idle == 10, "quests and idle seconds from life.lua's counts", r.quests .. " " .. r.idle)
expect(r.money == 300 and r.played == 60 and r.minutes >= 1, "money and played time from where it began", r.money .. " " .. r.played)
expect(r.friends.Friend == 1, "grouped with: by minutes", r.friends.Friend)

-- A death to creatures: once, however long dead and as a ghost after.
run(lineage, 10, { dead = true })
run(lineage, 10, { ghost = true })
run(lineage, 2)
r = lineage.record().record
expect(r.deaths.creature == 1 and r.deaths.player == 0, "a death is counted once, dead then ghost", r.deaths.creature)
expect(r.died_at["0:1:3"] == 1, "where it died, in squares of 100 yards", next(r.died_at))

-- A player who hit us three ticks before: a death to a player and a rival named.
local foe = { guid = "0000000000000aaa", is_player = true, hostile = true, targeting_me = true, dead = false }
run(lineage, 1, { units = { foe } })
run(lineage, 3)
run(lineage, 1, { dead = true })
run(lineage, 2)
r = lineage.record().record
expect(r.deaths.player == 1 and r.rivals.Rival == 1, "a player who was hurting us takes the death, and is a rival", r.deaths.player)

-- On a way meant to be died on: apart, and nothing else of the record moves.
do
  local cells, dry = 0, r.dry and r.dry.deaths
  for _, n in pairs(r.died_at) do cells = cells + n end
  local creature, player, rival = r.deaths.creature, r.deaths.player, r.rivals.Rival
  memory.enemy_ground = { deaths = 0 }
  run(lineage, 1, { units = { foe } })
  run(lineage, 1, { dead = true })
  run(lineage, 2)
  memory.enemy_ground = nil
  r = lineage.record().record
  local after = 0
  for _, n in pairs(r.died_at) do after = after + n end
  expect(r.deaths.meant == 1 and r.deaths.creature == creature and r.deaths.player == player, "a death on a way meant to be died on stands apart", r.deaths.meant)
  expect(after == cells and r.rivals.Rival == rival and (r.dry and r.dry.deaths) == dry, "it marks no place, no rival and no stretch without gain", after .. " " .. tostring(r.dry and r.dry.deaths))
end

-- A name the harness learns only after it is first asked (a name query): asked
-- while the player is hurting us, so it is known by the time we die.
local asked = {}
names["0000000000000bbb"] = nil
local slow = { guid = "0000000000000bbb", is_player = true, hostile = true, targeting_me = true, dead = false }
local real = wb.player_name
wb.player_name = function(g)
  if g == "0000000000000bbb" then
    if asked[g] then return "Slowname" end
    asked[g] = true
    return nil
  end
  return real(g)
end
run(lineage, 3, { units = { slow } })
run(lineage, 1, { dead = true, units = { slow } })
run(lineage, 2)
wb.player_name = real
r = lineage.record().record
expect(r.rivals.Slowname == 1 and r.deaths.player == 2, "a name answered after the first ask is the rival's", r.rivals.Slowname)

-- One who hit us long before is not.
run(lineage, 1, { units = { foe } })
run(lineage, 40)
run(lineage, 1, { dead = true })
run(lineage, 2)
r = lineage.record().record
expect(r.deaths.player == 2 and r.deaths.creature == 2, "a player half a minute gone does not", r.deaths.creature)

lineage.match({ won = true, killing_blows = 3 })
lineage.match({ won = false, killing_blows = 1 })
r = lineage.record().record
expect(r.matches.played == 2 and r.matches.won == 1 and r.matches.killing_blows == 4, "matches, wins and killing blows", r.matches.played)

-- A restart: the same life goes on from the kept file; counts start over without going back.
run(lineage, 240)
local deaths_before = kept.lineage.record.deaths.creature
clock = 9000
harness(true)
lineage = fresh()
memory.quest.done = 1                       -- life.lua's own count began again
run(lineage, 1)
r = lineage.record()
expect(r.record.deaths.creature == deaths_before and r.life.born_played == 7200, "after a restart the kept life goes on", r.record.deaths.creature)
run(lineage, 240)
memory.quest.done = 3
run(lineage, 240)
r = kept.lineage.record
expect(r.quests == 4 and r.played == 1800, "quests after the restart add on; played time from the server's clock", r.quests .. " " .. r.played)

-- A file under this name from another life is not continued.
kept.lineage.life.guid = "00000000000000aa"
harness(true)
lineage = fresh()
run(lineage, 1)
r = lineage.record()
expect(r.life.guid == GUID and r.record.deaths.creature == 0, "another life's record under the same name is not ours", r.record.deaths.creature)

-- A harness without wb.keep or wb.played: counted, nothing kept, no error.
clock, kept, writes = nil, {}, 0
harness(false)
lineage = fresh()
local ok, err = pcall(run, lineage, 500)
expect(ok and writes == 0, "an older binary: no error and nothing written", err)
expect(lineage.record().life.born_played == nil and lineage.record().record.played == 0, "no played time without wb.played", lineage.record().record.played)

-- Genes: generation 0 writes today's numbers down and plays without any; an heir plays by its own.
kept, clock = {}, 100
harness(true)
lineage = fresh()
run(lineage, 1)
expect(kept.lineage and kept.lineage.genes and kept.lineage.genes.reach == 3 and memory.genes == nil, "generation 0: genes written down, played without", kept.lineage and kept.lineage.genes)
kept.lineage.life.generation, kept.lineage.genes.reach = 1, 2
lineage = fresh()
run(lineage, 1)
expect(memory.genes and memory.genes.reach == 2, "an heir: its own genes are in play", memory.genes and memory.genes.reach)

-- When each level was reached: hours in battlegrounds left out, kept over a restart, never moved.
kept, clock = {}, 7200
harness(true)
lineage = fresh()
run(lineage, 1)
clock = 10800
run(lineage, 260, { level = 13 })
expect(kept.lineage.record.reached and kept.lineage.record.reached[13] == 10800 and kept.lineage.record.reached[12] == nil, "level 13 reached at three hours; when 12 was, nobody saw", kept.lineage.record.reached and kept.lineage.record.reached[13])
kept.lineage.record.field_minutes = 30
clock = 18000
lineage = fresh()
run(lineage, 260, { level = 14 })
expect(kept.lineage.record.reached[13] == 10800 and kept.lineage.record.reached[14] == 18000 - 30 * 60, "level 14 after a restart: half an hour of battlegrounds left out", kept.lineage.record.reached[14])
-- A child's first file (genes.child): its parents and its genes are taken from it.
kept, clock = { born = { guid = GUID, at = 5000, generation = 3, lineage = "line", parents = { { guid = "a", name = "Ann" }, { guid = "b" } }, genes = { reach = 2 } } }, 0
harness(true)
lineage = fresh()
said = {}
run(lineage, 1)
r = kept.lineage
expect(r.life.generation == 3 and r.life.parents[1].name == "Ann" and r.life.born_at == 5000 and r.life.lineage == "line" and memory.genes and memory.genes.reach == 2, "a child: its generation, parents, birth and genes")
local told
for _, l in ipairs(said) do told = told or l:find("born to Ann and b, generation 3", 1, true) end
expect(told, "said once, for people")
said = {}
lineage = fresh()
run(lineage, 1)
expect(#said == 0 and memory.genes and memory.genes.reach == 2, "after a restart: the same genes, not said again", said[1])
kept = { born = { guid = string.upper(GUID), generation = 3, genes = { reach = 2 } } }
lineage = fresh()
run(lineage, 1)
expect(lineage.record().life.generation == 3 and memory.genes and memory.genes.reach == 2, "our guid in capitals: still ours", lineage.record().life.generation)
said = {}
kept = { born = { guid = "another", generation = 3, genes = { reach = 2 } } }
lineage = fresh()
run(lineage, 1)
expect(kept.lineage.life.generation == 0 and memory.genes == nil, "another's birth under our name: not ours")
local told
for _, l in ipairs(said) do if l:find("another's (another, we are " .. GUID .. "): set aside", 1, true) then told = true end end
expect(told, "and it says so", said[1])

-- Time in battlegrounds is counted apart; a record from before that says how many matches it had.
kept, clock = {}, 100
harness(true)
lineage = fresh()
run(lineage, 1)
kept.lineage.record.field_minutes, kept.lineage.record.field_before, kept.lineage.record.matches.played = nil, nil, 7
lineage = fresh()
run(lineage, 960, { map = 529 })
run(lineage, 480)
r = kept.lineage.record
expect(r.field_before == 7 and r.field_minutes == 4, "four minutes in Arathi Basin of six, and seven matches before", tostring(r.field_before) .. " " .. tostring(r.field_minutes))

-- Logged in dead (a restart while dead): not a new death.
kept, clock = {}, 100
harness(true)
lineage = fresh()
run(lineage, 5, { dead = true })
run(lineage, 5)
expect(lineage.record().record.deaths.creature == 0, "a brain that starts dead counts no death", lineage.record().record.deaths.creature)
run(lineage, 1, { dead = true })
expect(lineage.record().record.deaths.creature == 1, "and the next death counts", lineage.record().record.deaths.creature)

-- The heir's first file from the harness: its lineage carried.
kept, clock = { born = { after = "Oldname", lineage = "brawl-37" } }, 100
harness(true)
lineage = fresh()
run(lineage, 1)
r = lineage.record()
expect(r.life.lineage == "brawl-37" and r.life.after == "Oldname", "a born file names the lineage it continues", r.life.lineage)

-- Written every ten minutes where there are many: the first at once.
do
  kept, writes, clock = {}, 0, 7200
  lineage = fresh()
  lineage.every = 10
  run(lineage, 1)
  expect(writes == 1, "every ten: the first at once", writes)
  run(lineage, 240 * 30)
  expect(writes == 4, "then three in half an hour", writes)
  expect(lineage.record().record.minutes >= 30, "counted every minute all the same", lineage.record().record.minutes)
end
-- The last bosses of the last level: fought and then dead before our eyes, at 80.
do
  kept, clock = {}, 7200
  lineage = fresh()
  run(lineage, 1, { level = 80 })
  local function boss(entry, health) return { { entry = entry, name = "Boss", health = health, max_health = 1000, dead = health == 0, guid = "b" } } end
  local LAST = { [533] = 15990, [615] = 28860, [616] = 28859, [603] = 33288, [649] = 34564, [631] = 36597, [724] = 39863 }
  local function got() return lineage.record().record end
  clock = 10800
  run(lineage, 1, { level = 80, map = 533, units = boss(15990, 0) })
  expect(not (got().endgame or {})[15990], "found dead: not ours")
  run(lineage, 1, { level = 80, map = 533, units = boss(15990, 500) })
  run(lineage, 1, { level = 80, map = 533, units = boss(15990, 0) })
  expect(not (got().endgame or {})[15990], "hurt while we stood out of the fight: not ours")
  run(lineage, 1, { level = 79, map = 533, in_combat = true, units = boss(15990, 500) })
  run(lineage, 1, { level = 79, map = 533, in_combat = true, units = boss(15990, 0) })
  expect(not (got().endgame or {})[15990], "at 79: does not count")
  run(lineage, 1, { level = 80, map = 533, in_combat = true, units = boss(15990, 500) })
  run(lineage, 1, { level = 80, map = 533, units = boss(15990, 0) })
  expect(got().endgame[15990] == 10800 and not got().finished, "fought and dead: kept with our whole age, not yet finished", got().endgame[15990])
  clock = 14400
  for map, entry in pairs(LAST) do
    if entry ~= 15990 then
      run(lineage, 1, { level = 80, map = map, in_combat = true, units = boss(entry, 500) })
      run(lineage, 1, { level = 80, map = map, units = boss(entry, 0) })
    end
  end
  expect(got().finished == 14400, "all seven: finished, at the age of the last", got().finished)
  run(lineage, 240, { level = 80 })
  expect(kept.lineage.record.finished == 14400 and kept.lineage.record.endgame[36597] == 14400, "and kept")
end
-- Deeds: what a life did for the first time.
kept, clock, skills = {}, 5000, { { id = 164, name = "Blacksmithing", category = 11, value = 74 }, { id = 762, name = "Riding", category = 9, value = 75 }, { id = 95, name = "Defense", category = 6, value = 200 } }
harness(true)
lineage = fresh()
local function deeds(kind)
  local out = {}
  for _, d in ipairs(lineage.record().record.deeds or {}) do if not kind or d.kind == kind then out[#out + 1] = d end end
  return out
end
run(lineage, 240, { level = 19 })
expect(#deeds() == 0, "what it was already when the record began is no deed", #deeds())
skills[1].value = 80
run(lineage, 480, { level = 20 })
expect(#deeds("level") == 1 and deeds("level")[1].what == "level 20" and deeds("level")[1].age == 5000, "twenty reached: once, with its age", #deeds("level"))
expect(#deeds("craft") == 1 and deeds("craft")[1].what == "Blacksmithing 75" and lineage.record().record.craft.Blacksmithing == 80 and not lineage.record().record.craft.Riding, "a trade past 75; riding and defence are no trades", #deeds("craft"))
local function fell(entry, over)
  local o = { level = 20, map = 389, in_combat = true, party = { { name = "Ann" }, { name = "Bob" } }, units = { { guid = "b", entry = entry, name = "x", health = 5, max_health = 10 } } }
  for k, v in pairs(over or {}) do o[k] = v end
  run(lineage, 1, o)
  o.units = { { guid = "b", entry = entry, name = "x", health = 0, max_health = 10, dead = true } }
  run(lineage, 1, o)
end
fell(11517) fell(11517)
expect(#deeds("boss") == 1 and deeds("boss")[1].what == "Oggleflint" and deeds("boss")[1].with[2] == "Bob" and #deeds("dungeon") == 0, "a dungeon's first boss, twice killed: one deed, with whom", #deeds("boss"))
fell(11519)
expect(#deeds("dungeon") == 1 and deeds("dungeon")[1].what == "Ragefire Chasm", "its last boss: the dungeon too", #deeds("dungeon"))
fell(999)
expect(#deeds("boss") == 2, "any other creature there: none", #deeds("boss"))
fell(15990, { map = 533, level = 80 })
expect(#deeds("raid") == 1, "a raid's boss", #deeds("raid"))
lineage.match({ field = "Warsong Gulch", won = false }) lineage.match({ field = "Warsong Gulch", won = true }) lineage.match({ field = "Warsong Gulch", won = true })
expect(#deeds("match") == 1 and deeds("match")[1].what == "Warsong Gulch", "the first match won in a field, not the first played", #deeds("match"))
for n = 1, 60 do lineage.match({ field = "field " .. n, won = true }) end
expect(#deeds() == 40 and #deeds("raid") == 1 and #deeds("dungeon") == 1 and #deeds("craft") == 0 and #deeds("level") == 0, "forty at most: trades and levels go first, the raid stays", #deeds())

for _, line in ipairs(said) do expect(not line:find("cannot count", 1, true), "no error hidden by the guard", line) end

-- Half a record, and an error: neither stops the character, and it is said once.
kept, clock = { lineage = { life = { guid = GUID } } }, 100
harness(true)
lineage = fresh()
run(lineage, 1)
expect(kept.lineage.record and kept.lineage.record.age == 100, "half a record in the file: a new one begins", kept.lineage.record)
local count = lineage.count
lineage.count = function() error("on purpose") end
said = {}
expect(pcall(run, lineage, 600), "an error in the counting does not reach the policy")
local n = 0
for _, line in ipairs(said) do if line:find("cannot count", 1, true) then n = n + 1 end end
expect(n == 1, "and is said once", n)
lineage.count = count
clock = 400
run(lineage, 500)
expect(kept.lineage.record.age == 400, "and counting goes on once it can", kept.lineage.record.age)
-- The march to the Deadmines (company.lua tells of it): lost until won, and the winning one stays.
memory.lineage = nil
expect(pcall(lineage.deed, "march", "M", { won = true }), "a deed before there is a record: nothing, no error")
memory.lineage = { rec = { life = {}, record = {} } }
local r = memory.lineage.rec.record
clock = 1000 lineage.deed("march", "M", { won = false, level = 21 })
clock = 2000 lineage.deed("march", "M", { won = false, level = 22 })
expect(#r.deeds == 1 and r.deeds[1].level == 22 and memory.lineage.urgent, "lost twice: the later one, and kept at once", #r.deeds)
clock = 3000 lineage.deed("march", "M", { won = true, level = 23 })
expect(#r.deeds == 1 and r.deeds[1].won and r.deeds[1].age == 3000, "then won: that one, at its age", r.deeds[1].age)
clock = 4000 lineage.deed("march", "M", { won = false, level = 24 }) lineage.deed("march", "M", { won = true, level = 25 })
expect(#r.deeds == 1 and r.deeds[1].won and r.deeds[1].age == 3000, "lost or won after that: the first win stays", r.deeds[1].age)
-- Held dead by the server, and released at last (unreleased.lua): no new death.
do
  kept, clock = {}, 7200
  harness(true)
  lineage = fresh()
  run(lineage, 200)
  r = lineage.record().record
  local before = r.deaths.creature + r.deaths.player
  memory.unreleased = { at = 1 }
  run(lineage, 1, { ghost = true })
  r = lineage.record().record
  expect(r.deaths.creature + r.deaths.player == before, "a release after a death missed is no second death", r.deaths.creature + r.deaths.player)
  memory.unreleased = nil
  run(lineage, 2)
  run(lineage, 1, { dead = true })
  run(lineage, 2)
  r = lineage.record().record
  expect(r.deaths.creature + r.deaths.player == before + 1, "the next real one counts", r.deaths.creature + r.deaths.player)
end

if bad > 0 then error(bad .. " wrong") end
