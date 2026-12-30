-- Training's memory over a restart (Tirion, 24 Dec: after the 11:10 restart,
-- training trips went from 8 to 47 in the hour). The hour's marks and the
-- savings are kept under k.errands.training as obs.time, which carries on over
-- a restart, and read back once into fresh memory as ticks of the new process.
-- The other keys of the one kept table per character are left alone.
local inc = {}
function include(n)
  if inc[n] == nil then
    local f = loadfile(BRAINS .. "/world/" .. n .. ".lua") or assert(loadfile(BRAINS .. "/" .. n .. ".lua"))
    inc[n] = f()
  end
  return inc[n]
end
memory = {}
local kept = { quest = { spots = 1 }, resident = { home = true }, errands = { mailboxes = { a = { map = 0, x = 1, y = 2, z = 3 } } } }
wb = setmetatable({ log = function() end, name = "Calsyn",
  kept = function() return kept end, keep = function(k) kept = k end },
  { __index = function() return function() end end })
local errands = include("errands")
local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local function obs(tick, time)
  return { map = 0, x = 0, y = 0, z = 0, tick = tick, time = time, level = 30, class = 4, race = 1, money = 100,
           objects = {}, items = {}, units = {}, quests = {}, party = {}, auras = {}, free_slots = 10,
           health = 100, max_health = 100, power = 100, max_power = 100 }
end

-- Before: a trip failed 1,000 ticks ago, one quick failure, a trainer passed
-- for the hour, a short wait for food, and savings for a lesson.
errands.see(obs(5000, 90000))
local m = memory.errands
m.trip_failed, m.trip_quick, m.trip_level, m.trip_for = 4000, { 4800 }, 28, { Mail = true }
m.cool[7] = 5000 + 14000            -- "not this one for an hour"
m.cool[8] = 5000 + 400              -- a short wait: not kept
m.cool.food = 5000 + 14000          -- a need, not a trainer: not kept
m.trained, m.owed, m.next_level, m.next_cost = 30, 19000, 32, 2500
m.ahead = { { spell = 100, level = 32, cost = 2500 } }
errands.keep_training(obs(5000, 90000), m)
local t = kept.errands and kept.errands.training
expect(type(t) == "table" and t.trip_failed == 90000 - 250, "kept: the failure as a time, 250 s before", t and t.trip_failed)
expect(kept.quest and kept.quest.spots == 1 and kept.resident and kept.resident.home, "the other files' keys left alone", kept.quest)
expect(kept.errands.mailboxes and kept.errands.mailboxes.a, "the mailboxes beside it left alone", kept.errands.mailboxes)
expect(t and #t.cool == 1 and t.cool[1].entry == 7, "only the trainer's long mark kept", t and #t.cool)

-- Restart five minutes later: memory gone, ticks from 40.
memory = {}
errands.see(obs(40, 90300))
m = memory.errands
expect(m.trip_failed == 40 - 1200 - 1000, "the failure back, 1,000 ticks before the restart and 1,200 since", m.trip_failed)
expect(m.trip_quick and m.trip_quick[1] == 40 - 1200 - 200, "the quick failure back", m.trip_quick and m.trip_quick[1])
expect(m.trip_level == 28, "the trip's level back", m.trip_level)
expect(type(m.trip_for) == "table" and m.trip_for.Mail, "and what it was for", m.trip_for)
expect(m.cool[7] == 40 - 1200 + 14000, "the trainer passed for the rest of the hour", m.cool[7])
expect(m.cool[8] == nil and m.cool.food == nil, "the short waits not kept", m.cool[8])
expect(m.trained == 30 and m.owed == 19000 and m.next_level == 32 and m.next_cost == 2500, "the savings back", m.owed)
expect(m.ahead and m.ahead[1] and m.ahead[1].cost == 2500, "the lessons ahead back", m.ahead and #m.ahead)
expect(m.trip_reset == 1, "the once-only clearing of failed trips does not wipe them", m.trip_reset)

-- Read once a process: a change to the kept table later is not read again.
kept.errands.training.owed = 1
errands.see(obs(44, 90301))
expect(memory.errands.owed == 19000, "read once a process", memory.errands.owed)

-- An hour and more later, the marks have run out and are not brought back.
memory = {}
errands.see(obs(40, 90000 + 4000))
expect(memory.errands.cool[7] == nil, "an hour on: the trainer's mark run out", memory.errands.cool[7])

-- The clock set back 38 hours between two starts (Quasar, 30 Dec): marks that lie ahead are of before and say nothing.
do
  local BACK = 38 * 3600
  local was = kept
  local far = { from = 1, x = 0, y = 0, z = 0, to = 0, since = 90000 - 900, leg = 90000 - 300, rides = 1, back = 0, deaths = 0, tries = 0 }
  local function marks(shift)
    memory = {}
    kept = { errands = { training = { trip_failed = 90000 - 250, trip_quick = { 90000 - 50 }, trip_level = 28, cool = { { entry = 7, till = 90000 + 3500 } }, owed = 19000, far = far } } }
    errands.see(obs(40, 90000 + 60 - shift))
    return memory.errands, kept.errands.training
  end
  local m, k = marks(BACK)
  expect(m.trip_failed == nil and #m.trip_quick == 0, "set back: the failed trips of before are gone", m.trip_failed)
  expect(m.cool[7] == nil, "set back: a trainer passed for an hour is not passed for 39", m.cool[7])
  expect(k.trip_failed == nil and #k.trip_quick == 0 and #k.cool == 0, "and gone from the kept table: they do not come round again", k.trip_failed)
  expect(m.owed == 19000, "the savings stay", m.owed)
  local f = m.far
  expect(f and f.since == 90060 - BACK and f.leg == f.since, "under way over the sea: its time runs from now", f and f.leg)
  far.since, far.leg = 90000 - 900, 90000 - 300
  m = marks(0)
  expect(m.trip_failed == 40 - 1240 and #m.trip_quick == 1 and m.cool[7] == 40 + 3440 * 4 and m.far.leg == 89700, "not set back: all as before", m.trip_failed)
  kept = was
end

-- Odd shapes in the kept table, and no clock: nothing breaks.
for _, odd in ipairs({ "x", { training = "x" }, { training = { trip_failed = "x", cool = { 1, { entry = "a" } }, ahead = { 3 } } } }) do
  memory, kept = {}, { errands = odd }
  local ok, err = pcall(errands.see, obs(40, 90300))
  expect(ok, "an odd kept shape: no error", err)
end
memory, kept = {}, {}
local ok, err = pcall(errands.see, obs(40, nil))
expect(ok and next(kept) == nil, "no obs.time: nothing kept or read", err)

-- Memory from before the keeping (savings, a mark, nothing in the kept file):
-- written once at the first look, without waiting for a trip's end or a
-- visit, also where the kept file was already read before this loaded.
memory, kept = { errands = { trained = 30, owed = 19000, cool = { [7] = 1000 + 14000 }, kept_read = true } }, { quest = { spots = 1 } }
errands.see(obs(1000, 95000))
t = kept.errands and kept.errands.training
expect(t and t.owed == 19000 and t.cool[1] and t.cool[1].entry == 7, "memory from before: written at the first look", t and t.owed)
expect(kept.quest and kept.quest.spots == 1, "and the other keys left alone", kept.quest)
local writes = 0
local keep = wb.keep
wb.keep = function(k) writes = writes + 1 keep(k) end
errands.see(obs(1004, 95001))
expect(writes == 0, "once a process: not again at the next look", writes)
wb.keep = keep
if bad > 0 then error(bad .. " wrong", 0) end
