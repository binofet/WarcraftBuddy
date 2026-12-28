-- The trip to a class's own quest giver (world/class_trip.lua): once per
-- chain, to the nearest giver of our side on our map; one line per step.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local client = assert(loadfile(BRAINS .. "/../../dev/brain-checks/client/strict.lua"))()
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, book, spawns, ground, talked
cur_map = 1
local function has(t) for _, l in ipairs(said) do if l:find(t, 1, true) then return true end end return false end
local function setup()
  inc, memory, said, book, talked = {}, { quest = {} }, {}, {}, nil
  spawns = { [3169] = { { map = 1, x = 1000, y = 0, z = 0 } }, [913] = { { map = 0, x = 50, y = 50, z = 0 } } }
  ground = {}
  wb = setmetatable({ name = "Gromtok", log = function(t) said[#said + 1] = t end,
    spellbook = function() return book end,
    spell = function(id) return id == 8121 and { name = "Defensive Stance" } or nil end,
    spawns = function(entry)                 -- as the binary: our map only, no map field
      local out = {}
      for _, p in ipairs(spawns[entry] or {}) do if p.map == cur_map then out[#out + 1] = { x = p.x, y = p.y, z = p.z } end end
      return out
    end,
    ground_levels = function(map, x, y) assert(type(map) == "number", "ground_levels: map") return 0, ground[x] or 10 end },
    { __index = function() return function() end end })
  inc["class_chains"] = { warrior = {
    { head = 1505, ends = 1498, teach = 8121, min = 10, by = { { kind = "creature", entry = 3169 } } },
    { head = 1638, ends = 1665, teach = 8121, min = 10, by = { { kind = "creature", entry = 913 } } } } }
  local quest = include("quest")
  quest.talk_to = function(o, u) talked = u.entry return false end
  return include("class_trip")
end
local function obs(tick, x, quests, units)
  return { tick = tick, map = 1, x = x or 0, y = 0, z = 0, level = 30, class = 1, race = 2, health = 100, max_health = 100,
           in_combat = false, quests = quests or {}, units = units or {}, objects = {}, party = {} }
end
local state = "going"
local function go() return state end

local ct = setup()
expect(ct.step(obs(1000), go) == true and has("class trip set out for quest 1505 (spell 8121): giver 3169 at 1000 0, 1000 yd"),
       "a warrior without Defensive Stance: sets out to the giver on our map", said[#said])
expect(memory.quest.class_enders and memory.quest.class_enders[3169], "the giver marked: its offers are class quests")
state = "there"
ct.step(obs(1001, 995, {}, { { guid = "g", entry = 3169, hostile = false, distance = 3, x = 998, y = 0, z = 0 } }), go)
expect(has("class trip arrived at 1000 0") and talked == 3169, "arrived: said, talked to the giver", talked)
ct.step(obs(1002, 995, { { id = 1505, objectives = {} } }), go)
expect(has("class trip: quest 1505 taken") and memory.class_trip.trip == nil, "the quest in our log: taken, the trip done")
book = { { id = 71, name = "Defensive Stance" } }
memory.class_trip.book_at = -99999
ct.step(obs(4000), go)
expect(has("class trip: learned spell 8121 (quest 1505)"), "the spell ours later: said once")

-- Knows it already: no trip.
ct = setup()
book = { { id = 71, name = "Defensive Stance" } }
expect(ct.step(obs(1000), go) == false and not has("set out") and has("class trip: none for the warrior now: 8121 known"), "Defensive Stance known: no trip, said why", said[#said])

-- Nothing offered there: given up after half a minute, that head tried.
ct = setup()
state = "going"
ct.step(obs(1000), go)
state = "there"
ct.step(obs(1001, 995), go)
ct.step(obs(1200, 995), go)
expect(has("class trip for quest 1505 gave up: nothing offered at the giver") and memory.class_trip.tried[1505], "nothing offered: given up, not again")

-- An enemy town's giver is not chosen; on another map only: said, not walked.
ct = setup()
ground[1000] = 70
state = "going"
expect(ct.step(obs(1000), go) == false and has("1 in hot ground") and not has("set out"), "the only giver here in an enemy town: not walked, said why", said[#said])
-- No giver on our map at all: across the sea, said as transport.
ct = setup()
spawns = { [3169] = { { map = 0, x = 1, y = 1, z = 0 } }, [913] = { { map = 0, x = 50, y = 50, z = 0 } } }
expect(ct.step(obs(1000), go) == false and has("givers only on another map: not walked (transport)"), "no giver on our map: transport, said", said[#said])

-- Died twice on the way: given up.
ct = setup()
ct.step(obs(1000), go)
local d = obs(1100) d.dead = true
ct.step(d, go) ct.step(obs(1101), go)
d = obs(1200) d.dead = true
ct.step(d, go)
expect(has("gave up: died twice on the way"), "died twice: given up")

-- Not at a busy moment: in combat or hurt.
ct = setup()
local o = obs(1000) o.health = 50
expect(ct.step(o, go) == false and not has("set out"), "hurt: not now")
-- A giver inside the other side's capital (Ironforge for the Horde): not chosen.
ct = setup()
cur_map = 0
spawns = { [3169] = { { map = 0, x = -4900, y = -950, z = 0 } }, [913] = {} }
local io = obs(1000) io.map = 0
expect(ct.step(io, go) == false and has("1 in hot ground"), "a giver in Ironforge for a Horde warrior: not chosen", said[#said])
cur_map = 1
-- A giver inside Undercity: waits on transport (the lift), not tried.
ct = setup()
cur_map = 0
spawns = { [3169] = { { map = 0, x = 1712, y = 57, z = -60 } }, [913] = {} }
local uc = obs(1000) uc.map = 0
expect(ct.step(uc, go) == false and has("givers only on a lift's (Undercity) map: not walked (transport)") and not memory.class_trip.tried[1505],
       "a giver in Undercity: waits on transport, not tried", said[#said])
cur_map = 1
-- Defensive Stance (71) from the trainer, looked for as 8121 "Path of Defense": known, no trip.
ct = setup()
book = { { id = 71, name = "Defensive Stance" } }
wb.spell = function(id) return id == 8121 and { name = "Path of Defense" } or nil end
expect(ct.step(obs(1000), go) == false and has("8121 known"), "Defensive Stance from the trainer: 8121 known by what it grants", said[#said])
-- travel's "stuck" is for now: a minute off, then on; the third ends it, and
-- that giver is not chosen again by another chain.
ct = setup()
spawns = { [3169] = { { map = 1, x = 1000, y = 0, z = 0 } }, [913] = { { map = 1, x = 1200, y = 0, z = 0 } } }
inc["class_chains"].warrior[2].by = { { kind = "creature", entry = 3169 } }
state = "going"
ct.step(obs(1000), go)
state = "stuck"
expect(ct.step(obs(1001), go) == false and has("no way on just now (stuck 1)") and memory.class_trip.trip ~= nil, "stuck once: on again later, the trip kept", said[#said])
expect(ct.step(obs(1100), go) == false and not has("stuck 2"), "within the minute: nothing", said[#said])
ct.step(obs(1300), go)
ct.step(obs(1600), go)
expect(has("gave up: no way on (stuck three times)") and memory.class_trip.trip == nil, "stuck three times: given up", said[#said])
said = {}
memory.class_trip.looked = nil
state = "going"
ct.step(obs(1900), go)
expect(not has("set out for quest 1638"), "the same giver by another chain: not chosen", said[#said])
-- A giver in the other side's starting lands (a Dwarf's lodge in Dun Morogh): not chosen.
ct = setup()
cur_map = 0
spawns = { [3169] = { { map = 0, x = -5335, y = 255, z = 0 } }, [913] = {} }
local dm = obs(1000) dm.map = 0
expect(ct.step(dm, go) == false and has("1 in hot ground") and not has("set out"), "a Horde warrior, the giver in Dun Morogh: not chosen", said[#said])
cur_map = 1
-- Nothing offered at a giver: that giver is not asked again by another chain.
ct = setup()
inc["class_chains"].warrior[2].by = { { kind = "creature", entry = 3169 } }
spawns = { [3169] = { { map = 1, x = 1000, y = 0, z = 0 } } }
state = "going"
ct.step(obs(1000), go)
state = "there"
ct.step(obs(1001, 995), go)
ct.step(obs(1200, 995), go)
said = {}
memory.class_trip.looked = nil
state = "going"
ct.step(obs(1500), go)
expect(has("nothing offered") == false and not has("set out for quest 1638"), "nothing offered: the same giver not asked by another chain", said[#said])
-- Forty minutes on the way: that giver closed too.
ct = setup()
inc["class_chains"].warrior[2].by = { { kind = "creature", entry = 3169 } }
spawns = { [3169] = { { map = 1, x = 1000, y = 0, z = 0 } } }
state = "going"
ct.step(obs(1000), go)
memory.class_trip.trip.walked = 9601
ct.step(obs(1000 + 9601), go)
said = {}
memory.class_trip.looked = nil
ct.step(obs(1000 + 9900), go)
expect(not has("set out for quest 1638"), "forty minutes: the same giver not walked to by another chain", said[#said])
-- The clock counts walking only: an hour away from the walk (dead, fighting,
-- on another map) does not end the trip.
ct = setup()
state = "going"
ct.step(obs(1000), go)
local fight = obs(1001) fight.in_combat = true
for k = 1, 10 do ct.step(fight, go) end
local bg = obs(12000) bg.map = 489
state = "stuck"
expect(ct.step(bg, go) == false and not has("stuck") and not has("forty minutes"), "on another map: the trip held, no stuck counted, no clock", said[#said])
state = "going"
expect(ct.step(obs(12001), go) == true and memory.class_trip.trip ~= nil and not has("forty minutes"), "back on our map an hour later: still on the way", said[#said])
-- At the giver, half a minute ends it even while talking says busy.
ct = setup()
state = "going"
ct.step(obs(1000), go)
state = "there"
inc["quest"].talk_to = function() return true end
local u = { guid = "g", entry = 3169, hostile = false, distance = 3, x = 998, y = 0, z = 0 }
ct.step(obs(1001, 995, {}, { u }), go)
ct.step(obs(1200, 995, {}, { u }), go)
expect(has("gave up: nothing offered at the giver"), "talking busy for a minute at the giver: given up all the same", said[#said])
-- Nothing offered: posted for our race; another of our race skips that chain,
-- one of another race does not.
local board = {}
local function boards()
  wb.post = function(b, e) board[b] = board[b] or {} board[b][string.lower(wb.name)] = client.board(b, e) return true end
  wb.posters = function(b) local n = {} for k in pairs(board[b] or {}) do n[#n + 1] = k end return n end
  wb.posted = function(b, name) return (board[b] or {})[name] or {} end
end
ct = setup() boards()
state = "going"
local o1 = obs(1000) o1.race = 3
ct.step(o1, go)
state = "there"
local o2 = obs(1001, 995) o2.race = 3 ct.step(o2, go)
local o3 = obs(1200, 995) o3.race = 3 ct.step(o3, go)
expect(board.classchainclosed and board.classchainclosed.gromtok and board.classchainclosed.gromtok.closed["1505:3"],
       "nothing offered: chain 1505 closed for race 3 on the board")
ct = setup() boards() wb.name = "Other"
state = "going"
local o4 = obs(1000) o4.race = 3
ct.step(o4, go)
expect(has("set out for quest 1505"), "one of race 3 offered nothing: another of race 3 still tries 1505", said[#said])
board.classchainclosed.second = { closed = { ["1505:3"] = true } }
ct = setup() boards() wb.name = "Fourth"
local o6 = obs(1000) o6.race = 3
ct.step(o6, go)
expect(not has("set out for quest 1505"), "two of race 3 offered nothing: 1505 skipped", said[#said])
ct = setup() boards() wb.name = "Third"
local o5 = obs(1000) o5.race = 2
ct.step(o5, go)
expect(has("set out for quest 1505"), "one of race 2: 1505 still tried", said[#said])
-- A chain for other races is not walked to: the Dwarves' (mask 4) skipped by
-- an Orc (race 2), taken by a Dwarf (race 3).
ct = setup()
inc["class_chains"].warrior[1].races = 4
local orc = obs(1000) orc.race = 2
ct.step(orc, go)
expect(not has("set out for quest 1505"), "a Dwarf chain, an Orc: not walked to", said[#said])
ct = setup()
inc["class_chains"].warrior[1].races = 4
local dwarf = obs(1000) dwarf.race = 3
ct.step(dwarf, go)
expect(has("set out for quest 1505"), "a Dwarf chain, a Dwarf: walked to", said[#said])
expect(ct.race_ok({ races = 690 }, 2) and not ct.race_ok({ races = 690 }, 1) and ct.race_ok({ races = 0 }, 1) and ct.race_ok({}, 7),
       "masks: 690 takes an Orc, not a Human; 0 or none any race")
-- A finished step of a class chain in the log, its ender far off: a trip
-- there by the same road; handed in when it leaves the log (Ardtok, 6085).
ct = setup()
book = { { id = 71, name = "Defensive Stance" } }       -- the spell known: only the hand-in is left
wb.quest = function(id) return ({ [1505] = { next = 1506 }, [1506] = { next = 1498 } })[id] end
wb.quest_givers = function(id) return id == 1506 and { { kind = "creature", entry = 3169, ender = true } } or {} end
state = "going"
local done = { { id = 1506, complete = true, objectives = {} } }
expect(ct.step(obs(1000, 0, done), go) == true and has("class trip set out to hand in quest 1506: ender 3169 at 1000 0, 1000 yd"),
       "a finished middle step: sets out to its ender", said[#said])
state = "there"
ct.step(obs(1001, 995, done, { { guid = "g", entry = 3169, hostile = false, distance = 3, x = 998, y = 0, z = 0 } }), go)
expect(talked == 3169 and memory.class_trip.trip ~= nil, "at the ender: talked to it, the quest not counted as taken", talked)
ct.step(obs(1002, 995, {}), go)
expect(has("class trip: quest 1506 handed in") and memory.class_trip.trip == nil and not memory.class_trip.tried[1505], "gone from the log: handed in, the chain not closed")
-- Not taken at the ender: rests four hours, the chain is not closed for the race.
ct = setup()
book = { { id = 71, name = "Defensive Stance" } }
wb.quest = function(id) return ({ [1505] = { next = 1506 }, [1506] = { next = 1498 } })[id] end
wb.quest_givers = function(id) return id == 1506 and { { kind = "creature", entry = 3169, ender = true } } or {} end
state = "going"
ct.step(obs(1000, 0, done), go)
state = "there"
ct.step(obs(1001, 995, done), go)
ct.step(obs(1200, 995, done), go)
expect(has("gave up: not taken at the ender") and memory.class_trip.handin_off[1506] and not memory.class_trip.tried[1505],
       "not taken: rests four hours, the head not closed", said[#said])
-- A middle step of the chain in the log (Mertok held 6084, 6064 done): the
-- chain is under way, no trip to its head; and our own wrong post for it
-- is taken back (Wyntok's and Fustok's 6064:3 closed it for every Dwarf).
do
  ct = setup()
  wb.quest = function(id) return ({ [1505] = { next = 1506 }, [1506] = { next = 1498 } })[id] end
  local posted
  wb.posted = function() return { closed = { ["1505:2"] = true, ["9:2"] = true } } end
  wb.post = function(b, v) posted = client.board(b, v) end
  wb.posters = function() return {} end
  state = "going"
  local mid = { { id = 1506, complete = false, objectives = {} } }
  expect(ct.step(obs(1000, 0, mid), go) == false and not has("set out") and has("a class chain under way"),
         "the second step held: under way, no trip to the head", said[#said])
  expect(posted and posted.closed["1505:2"] == nil and posted.closed["9:2"] == true and has("took back our post"),
         "our post for that chain taken back, others kept", posted and tostring(posted.closed["1505:2"]))
end
-- A hunter with Tame Beast but neither Revive Pet nor Feed Pet: for the last quest alone.
do
  local function hunter(spells)
    ct = setup()
    cur_map = 0
    state = "going"
    spawns[1231] = { { map = 0, x = 900, y = 0, z = 0 } }
    inc["class_chains"].warrior = nil
    inc["class_chains"].hunter = {
      { head = 6064, ends = 6085, teach = 1579, min = 10, races = 4, by = { { kind = "creature", entry = 1231 } } },
      { head = 6064, ends = 6086, teach = 5300, min = 10, races = 4, by = { { kind = "creature", entry = 1231 } } } }
    wb.quest_givers = function(id) return id == 6086 and { { kind = "creature", entry = 1231 }, { kind = "creature", entry = 10090, ender = true } } or {} end
    book = spells
  end
  local function at(t, quests) local o = obs(t, 0, quests) o.map, o.class, o.race, o.level = 0, 3, 3, 37 return o end
  local tame, revive, feed = { id = 1515, name = "Tame Beast" }, { id = 982, name = "Revive Pet" }, { id = 6991, name = "Feed Pet" }
  hunter({ tame })
  memory.class_trip = { done = { [1579] = true, [5300] = true }, tried = { [6064] = true } }     -- as an older load left it
  expect(ct.step(at(1000), go) == true and has("set out for quest 6086 (spell 5300): giver 1231"),
         "Tame Beast alone, marked done and the head tried: sets out for the last quest", said[#said])
  ct.step(at(1001, { { id = 6086, complete = true, objectives = {} } }), go)
  expect(has("class trip: quest 6086 taken"), "the last quest in the log: taken", said[#said])
  hunter({ tame, revive, feed })
  expect(ct.step(at(1000), go) == false and not has("set out") and has("5300 known"), "Revive and Feed Pet known: no trip", said[#said])
  hunter({})
  expect(ct.step(at(1000), go) == true and has("set out for quest 6064 (spell 1579)"), "nothing known: the chain from its head", said[#said])
  cur_map = 1
end
-- The table itself: a chain begins at the quest its giver offers to one who has done nothing of it.
do
  local C = assert(loadfile(BRAINS .. "/world/class_chains.lua"))()
  local function head(cls, ends, race)
    local out = {}
    for _, c in ipairs(C[cls]) do if c.ends == ends and ct.race_ok(c, race) then out[#out + 1] = c.head end end
    return table.concat(out, " ")
  end
  expect(head("warlock", 1504, 2) == "1501", "an orc's Voidwalker: Gan'rul's own quest, not the one that shows the way", head("warlock", 1504, 2))
  expect(head("warlock", 1513, 2) == "1507", "the Succubus: the quest the next one asks for", head("warlock", 1513, 2))
  expect(head("hunter", 6085, 3) == "6064", "a hunter's: as it was", head("hunter", 6085, 3))
end
-- The paladin's Redemption (7329) is taught by a class quest to every race that has
-- one: a Dwarf walks to 1647, a Human to 1643 (job 6: before, only blood elves and
-- draenei had a chain, so no dwarf or human ever set out).
do
  local C = assert(loadfile(BRAINS .. "/world/class_chains.lua"))()
  local function heads_teaching(cls, spell, race)
    local out = {}
    for _, c in ipairs(C[cls] or {}) do if c.teach == spell and ct.race_ok(c, race) then out[#out + 1] = c.head end end
    return table.concat(out, " ")
  end
  expect(heads_teaching("paladin", 7329, 3) == "1647", "a Dwarf paladin's Redemption: the chain from 1647", heads_teaching("paladin", 7329, 3))
  expect(heads_teaching("paladin", 7329, 1) == "1643", "a Human paladin's Redemption: the chain from 1643", heads_teaching("paladin", 7329, 1))
end
if bad > 0 then error(bad .. " wrong") end
