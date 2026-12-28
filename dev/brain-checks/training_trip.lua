-- The training trip (Thrall, 24 Dec): lessons overdue and no trainer within
-- the usual 900 yd, the nearest trainer of our class on our map up to 6,000
-- yd. Never into an enemy capital or what only a lift reaches (Undercity: the
-- next nearest), never dead, sick, in a battleground, in a party or with a
-- rally call open; one per two levels; a failed one not again for an hour.
-- A trip given up at once tries the next nearest, three an hour.
-- One line when it sets out, one when it ends; at the trainer, what it offers
-- and what was spent and left unbought.
local inc = {}
function include(n)
  if inc[n] == nil then
    local f = loadfile(BRAINS .. "/world/" .. n .. ".lua") or assert(loadfile(BRAINS .. "/" .. n .. ".lua"))
    inc[n] = f()
  end
  return inc[n]
end
memory = {}
local said = {}
local TG = "F130000000000099"
local SPELLS = {
  [71] = { name = "Defensive Stance", effects = { 6 }, auras = { 17 } },
  [355] = { name = "Taunt", effects = { 114 }, auras = {} },
  [78] = { name = "Heroic Strike", effects = { 2 }, auras = {} },
  [5504] = { name = "Conjure Water", effects = { 24 }, auras = {} },
  [587] = { name = "Conjure Food", effects = { 24 }, auras = {} },
  [116] = { name = "Frostbolt", effects = { 2 }, auras = {} },
  [5506] = { name = "Conjure Water", effects = { 24 }, auras = {} },
}
local list, learned = {}, {}
wb = setmetatable({ log = function(t) said[#said + 1] = t end, name = "Caldan",
  spell = function(id) return SPELLS[id] end,
  trainer_spells = function() return { npc = TG, spells = list } end,
  learn = function(id)
    learned[#learned + 1] = SPELLS[id].name
    for _, s in ipairs(list) do if s.spell == id then s.state = "known" end end
    return true
  end,
  creature_name = function(e) return e == 1 and "Brill trainer" or e == 2 and "Undercity trainer" or "Ironforge trainer" end },
  { __index = function() return function() end end })
local errands = include("errands")

local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local function told(t) for _, l in ipairs(said) do if l:find(t, 1, true) then return l end end end

-- A Horde warrior of 39 with 66 gold in Hillsbrad-like ground; the trainers
-- are 2,000 yd off: one in Undercity (a lift), one in Brill.
local function obs(t, o)
  o = o or {}
  local r = { map = 0, x = 1650, y = 2250, z = 50, tick = t, level = o.level or 39, class = o.class or 1, race = o.race or 2,
              money = o.money or 665581, objects = {}, items = {}, units = o.units or {}, quests = {}, errands = {},
              party = o.party or {}, auras = o.auras or {}, free_slots = 10, health = 100, max_health = 100,
              power = 0, max_power = 100 }
  if o.health then r.health = o.health end
  return r
end
local trainers = {
  [1] = { entry = 1, map = 0, x = 2250, y = 270, z = 40, teaches = true, met = true },
  [2] = { entry = 2, map = 0, x = 1650, y = 260, z = -40, teaches = true, met = true },
}
local function fresh(o)
  memory, said = {}, {}
  errands.see(obs(4, o))
  local m = memory.errands
  m.npcs = {}
  for e, n in pairs(trainers) do local c = {} for k, v in pairs(n) do c[k] = v end m.npcs[e] = c end
  m.cool = {}
  return m
end
local function try(o, m)
  m = m or fresh(o)
  errands.step(obs(8, o), {}, 900)
  return m
end

local m = try()
expect(m.job and m.job.trip and m.job.entry == 1, "never trained, 66 gold, trainers 2,000 yd off: a trip to Brill", m.job and m.job.entry)
expect(told("training trip set out: Brill trainer, 2"), "the trip's first line: trainer, yards, level, money", said[#said])
expect(told("Undercity trainer waits on transport"), "the Undercity trainer: waits on transport, said", table.concat(said, " | "))

m = try({ money = 1000 })
expect(not (m.job and m.job.trip), "a purse under level^2 x 10: no trip", m.job and m.job.entry)
m = try({ party = { { guid = "x" } } })
expect(not (m.job and m.job.trip), "in a party: no trip", m.job and m.job.entry)
m = try({ auras = { { spell = 15007 } } })
expect(not (m.job and m.job.trip), "resurrection sickness: no trip", m.job and m.job.entry)
m = fresh()
memory.rally = { answer = { x = 1, y = 2 } }
try(nil, m)
expect(not (m.job and m.job.trip), "a rally call answered: no trip", m.job and m.job.entry)
m = fresh()
errands.trip_gate = function() return false end
try(nil, m)
errands.trip_gate = nil
expect(not (m.job and m.job.trip), "held by resident.lua's gate: no trip", m.job and m.job.entry)

-- Only Ironforge's trainer (an enemy capital for the Horde): no trip.
local keep = trainers
trainers = { [3] = { entry = 3, map = 0, x = -4900, y = -950, z = 500, teaches = true, met = true } }
m = try()
expect(not (m.job and m.job.trip), "the only trainer in an enemy capital: no trip", m.job and m.job.entry)
trainers = keep

-- One per two levels gained; a failed one not again for an hour.
m = try()
m.job.since = 8 - 9700                               -- forty minutes on the way
errands.step(obs(12), {}, 900)
expect(not m.job and told("training trip ended: failed (timed out (40 minutes))"), "forty minutes: given up, said", said[#said])
m.cool = {}
errands.step(obs(16), {}, 900)
expect(not (m.job and m.job.trip), "a failed trip: not again within the hour", m.job and m.job.entry)
m.trip_failed = nil
errands.step(obs(20), {}, 900)
expect(not (m.job and m.job.trip), "level 39 again: not a second trip before level 41", m.job and m.job.entry)
m.cool = {}
errands.step(obs(24, { level = 41 }), {}, 900)
expect(m.job and m.job.trip, "level 41: a trip again", m.job and m.job.entry)

-- A way far longer than the crow flies: past 2.5 times the 2,000 yd and the
-- usual 900, still a trip up to its 6,000 yd reach (Elnzin, aw, 24 Dec: 2,386
-- yd on foot to a trainer under 900 yd off, dropped).
local function walk(len)
  m = fresh()
  wb.path = function() return { length = len, points = { { 2250, 270, 40 } } } end
  errands.step(obs(8), {}, 900)
  errands.step(obs(9), {}, 900)
  wb.path = nil
  return m
end
m = walk(5800)
expect(m.job and m.job.trip and not told("dropped"), "a 5,800 yd way to a trainer 2,000 yd off: still on the trip", told("dropped"))
m = walk(7000)
expect(not m.job and told("yards on foot"), "a 7,000 yd way: dropped", table.concat(said, " | "))

-- Given up at once ("cannot get there": no ground to walk to): that trainer
-- passed for an hour and the next nearest tried, three an hour at most; the
-- two-level allowance not spent (the residents, 24 Dec: 12 of 22 so).
trainers[4] = { entry = 4, map = 0, x = 1650, y = -500, z = 40, teaches = true, met = true }
m = try()
local t = 8
local function walk_on(n)
  for _ = 1, n do t = t + 4 errands.step(obs(t), {}, 900) if not m.job then return end end
end
walk_on(10)
expect(not m.job and told("failed (cannot get there), 0 min; the next nearest"), "no way there, at once: the next nearest", said[#said])
expect(told("no way to 2250 270"), "the way's refusal said, with where", table.concat(said, " | "))
t = t + 724                                          -- past the lesson's three-minute cool
said = {}
errands.step(obs(t), {}, 900)
expect(m.job and m.job.trip and m.job.entry == 4, "the next nearest: a trip to it, the allowance not spent", m.job and m.job.entry)
walk_on(10)
t = t + 724
errands.step(obs(t), {}, 900)
expect(not (m.job and m.job.trip), "no trainer left: no trip", m.job and m.job.entry)
m.cool = {}
errands.step(obs(t + 4), {}, 900)
expect(m.job and m.job.trip, "the cool over, a third try", m.job and m.job.entry)
walk_on(10)
m.cool = {}
t = t + 724
errands.step(obs(t), {}, 900)
expect(not (m.job and m.job.trip) and told("no more trips for an hour"), "three quick failures: no more trips for an hour", m.job and m.job.entry)
trainers[4] = nil

-- Once, the failures before the planner's fix are forgotten: the hour's block
-- and the two levels; a trip that trained keeps its level.
m = fresh()
m.trip_failed, m.trip_level = 4, 39
try(nil, m)
expect(m.job and m.job.trip and m.trip_reset == 1, "a failure from before the fix: cleared once, a trip now", m.job and m.job.entry)
m = fresh()
m.trip_level, m.trip_for = 39, {}
errands.lacking(obs(8), m, m.trip_for)
try(nil, m)
expect(not (m.job and m.job.trip), "a trip that trained at 39: still none before 41", m.job and m.job.entry)
m = fresh()
m.trip_reset, m.trip_failed, m.trip_level = 1, 4, 39
try(nil, m)
expect(not (m.job and m.job.trip), "after the once: a failure blocks as before", m.job and m.job.entry)

-- A role lesson has a trip of its own: one made for others, at this level or the last, does not hold it (Calmir, 26 Dec).
do
  local calmir = { class = 2, level = 50, race = 10, money = 111944 }
  local travel, both = include("travel"), { ["Plate Mail"] = true, ["Summon Warhorse"] = true }
  local function plate(change)
    local n = fresh(calmir)
    n.trip_reset, n.trip_level, n.trained = 1, 49, 49
    if change then change(n) end
    return try(calmir, n)
  end
  m = plate()
  expect(m.job and m.job.trip, "Plate Mail lacked and paid for, a trip at 49 for other lessons: a trip", m.job and m.job.entry)
  expect(m.trip_for["Plate Mail"] and m.trip_for["Summon Warhorse"] and m.trip_level == 50, "and it is written down what for", m.trip_level)
  m = plate(function(n) n.trip_for = { ["Summon Warhorse"] = true } end)
  expect(m.job and m.job.trip, "the last trip could pay for the horse only: a trip for the plate", m.job and m.job.entry)
  m = plate(function(n) n.trip_for = 5 end)
  expect(m.job and m.job.trip, "a memory of another shape: as without", m.job and m.job.entry)
  m = plate(function(n) n.trip_for = both end)
  expect(not (m.job and m.job.trip), "the last trip was for it: two levels, as ever", m.job and m.job.entry)
  m = plate(function(n) n.trip_failed = 4 end)
  expect(not (m.job and m.job.trip), "a trip failed within the hour: not yet", m.job and m.job.entry)
  -- Dropped before a step was walked: the two levels are not spent, and what the last one was for comes back.
  m = plate(function() wb.path = function() return { length = 9000, points = { { 2250, 270, 40 } } } end end)
  errands.step(obs(9, calmir), {}, 900)
  expect(not m.job and told("failed (dropped on the way), 0 min; the next nearest") and m.trip_level == 49 and m.trip_for == nil and not m.trip_failed,
         "9,000 yd on foot, seen at once: the next nearest, nothing spent", tostring(m.trip_level) .. " " .. table.concat(said, " | "))
  -- By air: the way on foot is not asked; where it lands it is.
  local flies, to, up = travel.flies, travel.to, true
  travel.to = function() return "going" end
  travel.flies = function() return up end
  m = plate()
  errands.step(obs(9, calmir), {}, 900)
  expect(m.job and m.job.trip and not told("on foot"), "it flies: 9,000 yd on foot say nothing", table.concat(said, " | "))
  up = false
  for n = 10, 200 do errands.step(obs(n, calmir), {}, 900) if not m.job then break end end
  expect(not m.job and told("on foot"), "no flight from here: judged by the ground", table.concat(said, " | "))
  -- Set down on the way (Wyndan, 27 Dec: Menethil to Ironforge, 7,408 yd left, dropped as it landed): what can be walked in
  -- what is left of the forty minutes is walked, more is not.
  local function lands(len, late)
    up = true
    m = plate()
    errands.step(obs(9, calmir), {}, 900)
    wb.path = function() return { length = len, points = { { 2250, 270, 40 } } } end
    wb.flying = function() return true end
    errands.see(obs(9, calmir))
    up, wb.flying = false, nil
    m.job.since = m.job.since - (late or 0)
    for n = 10, 200 do errands.step(obs(n, calmir), {}, 900) if not m.job then break end end
    return m.job and m.job.trip and not told("on foot")
  end
  expect(lands(7408), "set down with 7,408 yd to go: walked", table.concat(said, " | "))
  expect(not lands(12495), "12,495 yd to go: more than the time allows", table.concat(said, " | "))
  expect(not lands(7408, 6000), "7,408 yd, and twenty-five of the forty minutes gone: not walked", table.concat(said, " | "))
  travel.flies, travel.to, wb.path = flies, to, nil
end

-- At the trainer: what it offers, what was bought, what is left.
m = try()
list = { { spell = 71, cost = 1000, level = 10, state = "available" }, { spell = 355, cost = 1000, level = 10, state = "available" },
         { spell = 78, cost = 14000, level = 40, state = "unavailable" } }
local here = { { guid = TG, entry = 1, distance = 2, x = 2250, y = 270, z = 40, npc_flags = 49 } }
for t = 28, 400 do
  errands.step(obs(t, { units = here }), {}, 900)
  if not m.job then break end
end
expect(told("trainer offers: Defensive Stance 1000, Taunt 1000"), "the trainer's offer said", told("trainer offers"))
expect(told("training visit: spent 2000 c on 2 lessons") and told("unbought: none"), "spent and left unbought said", told("training visit"))
expect(told("training trip ended: trained 2 for 2000 c"), "the trip's last line: trained", told("training trip ended"))

-- A role lesson we lack sends us when the purse covers it, not level^2 x 10:
-- a mage of 35 without Conjure Water, 9 silver (Thrall and Tirion, 24 Dec:
-- 13 of 16 resident mages, purses about 9 s). Water first, then food, ahead
-- of damage; neither keeps a floor back.
local mage = { class = 8, level = 35, money = 900 }
m = try(mage)
expect(m.job and m.job.trip, "a mage without its water, 9 s: a trip", m.job and m.job.entry)
expect(errands.lacking(obs(8, mage), m) == "Conjure Water", "the cheapest lacked: the water (level 4)", errands.lacking(obs(8, mage), m))
m = fresh(mage)
m.prices = { ["Conjure Water"] = 1000, ["Conjure Food"] = 1200 }
try(mage, m)
expect(not (m.job and m.job.trip), "the trainer's own price, 10 s, over the purse: no trip", m.job and m.job.entry)
m = try({ class = 1, level = 35, money = 900 })
expect(not (m.job and m.job.trip), "a warrior with 9 s: no trip (a stance and its floor cost more)", m.job and m.job.entry)
m = try(mage)
said, learned = {}, {}
list = { { spell = 116, cost = 100, level = 34, state = "available" }, { spell = 587, cost = 150, level = 6, state = "available" },
         { spell = 5504, cost = 600, level = 4, state = "available" } }
local here8 = { { guid = TG, entry = 1, distance = 2, x = 2250, y = 270, z = 40, npc_flags = 49 } }
local spent = 0
for t = 28, 400 do
  errands.step(obs(t, { units = here8, class = 8, level = 35, money = 900 - spent }), {}, 900)
  spent = 0
  for _, n in ipairs(learned) do spent = spent + (n == "Conjure Water" and 600 or n == "Conjure Food" and 150 or 100) end
  if not m.job then break end
end
expect(learned[1] == "Conjure Water" and learned[2] == "Conjure Food", "at the trainer: water, then food, before Frostbolt", table.concat(learned, ","))
expect(m.prices and m.prices["Conjure Water"] == 600, "the trainer's price kept", m.prices and m.prices["Conjure Water"])
-- A role lesson no trainer lists (a quest's reward) is not looked for again.
m = fresh({ class = 1, level = 35 })
said, learned = {}, {}
list = { { spell = 78, cost = 100, level = 8, state = "available" }, { spell = 116, cost = 10, level = 1, state = "known" },
         { spell = 587, cost = 9000, level = 40, state = "unavailable" } }
m.job = { entry = 1, since = 8, wanted = { train = "strong" }, name = "Brill trainer" }
for t = 28, 200 do
  errands.step(obs(t, { units = here8, level = 35 }), {}, 900)
  if not m.job then break end
end
expect(m.untaught and m.untaught["Defensive Stance"] and m.untaught["Taunt"], "stances and Taunt not listed: not looked for again", m.untaught and next(m.untaught))

-- Brill is a Horde town: an Alliance warrior is not sent to its trainer
-- (Gildan, 40, killed in Brill walking to Austil de Mon, 24 Dec).
list = {}
keep = trainers
trainers = { [1] = keep[1] }
m = try({ race = 1 })
expect(not (m.job and m.job.trip), "an Alliance warrior, only Brill's trainer: no trip", m.job and m.job.entry)
m = try()
expect(m.job and m.job.trip and m.job.entry == 1, "a Horde warrior: Brill's trainer still", m.job and m.job.entry)
trainers = keep

-- A trip not seen for over five minutes (a battleground: the resident walks
-- no errands there) ends as dropped, not failed, and may set out again (eight
-- residents died 5-20 times in Warsong Gulch and Arathi Basin with a trip
-- open, then "timed out (40 minutes)", 24 Dec). A minute was too short: a
-- rally call or a flee dropped it (Thrall).
m = try()
errands.see(obs(8 + 1000))
expect(m.job and m.job.trip, "unseen four minutes: still on the trip", m.job and m.job.entry)
said = {}
errands.see(obs(1008 + 1300))
expect(not m.job and told("training trip ended: dropped (away 5 min)"), "unseen over five minutes: dropped, said", said[#said])
expect(not m.trip_failed, "dropped is not failed: no hour's wait", m.trip_failed)
errands.step(obs(2312), {}, 900)
expect(m.job and m.job.trip, "back from the battleground: the trip sets out again", m.job and m.job.entry)

-- Once, everyone never met is struck from the kept list (the other side's
-- trainers came in by a look before our faction was known): the met stay.
memory = { errands = { npcs = { [1] = { entry = 1, map = 0, x = 2250, y = 270, teaches = true, met = true },
                                [9] = { entry = 9, map = 0, x = 2260, y = 280, teaches = true } } } }
errands.see(obs(4))
expect(memory.errands.npcs[1] and not memory.errands.npcs[9], "the kept list: the met trainer stays, the unmet one goes",
       memory.errands.npcs[9] and "9 kept")
memory.errands.npcs[9] = { entry = 9, map = 0, x = 2260, y = 280, teaches = true }
errands.see(obs(5))
expect(memory.errands.npcs[9], "once only: one looked up since stays", "9 struck again")

-- On a trip at 40% health, or sick: it waits.
m = try()
local walked = errands.step(obs(12), {}, 900)
local waited = errands.step(obs(16, { health = 40 }), {}, 900)
expect(walked and waited == false and m.job and m.job.trip, "a trip at 40% health: waits, still on it", tostring(walked) .. " " .. tostring(waited))
waited = errands.step(obs(20, { auras = { { spell = 15007 } } }), {}, 900)
expect(waited == false and m.job and m.job.trip, "a trip with resurrection sickness: waits", tostring(waited))

-- Conjure Water known, its next rank dear: Conjure Food is bought, not held
-- back saving for the rank (Calzin, mage 36, 138 c, 24 Dec).
m = fresh({ class = 8, level = 36 })
said, learned = {}, {}
list = { { spell = 5504, cost = 100, level = 4, state = "known" }, { spell = 5506, cost = 1900, level = 30, state = "available" },
         { spell = 587, cost = 95, level = 6, state = "available" } }
m.job = { entry = 1, since = 8, wanted = { train = "strong" }, name = "Brill trainer" }
for t = 28, 200 do
  errands.step(obs(t, { units = here8, class = 8, level = 36, money = 138 }), {}, 900)
  if not m.job then break end
end
expect(learned[1] == "Conjure Food", "water known, its next rank 1,900 c, 138 c held: Conjure Food bought", table.concat(learned, ",") .. " " .. tostring(told("saving for")))

-- The trainer's ground closed to us for its players (errands.closed): no trip there.
said = {}
errands.closed = function(_, place) return true end
m = try()
expect(not (m.job and m.job.trip), "the trainers' ground closed to us: no training trip into it", m.job and m.job.entry)
errands.closed = nil
m = try()
expect(m.job and m.job.trip and m.job.entry == 1, "open again: the trip to Brill", m.job and m.job.entry)

-- A route worked out before a flight, handed over after it (it starts where we
-- took off): asked once more, the trainer not dropped as out of reach.
do
  local m = fresh()
  local n = 0
  m.npcs[1].x, m.npcs[1].y = 1750, 2250                  -- a room away
  m.job = { entry = 1, since = 4, wanted = { train = "due" }, name = "Brill trainer" }
  wb.path = function(x, y, z)
    n = n + 1
    if n == 1 then return { points = { { -500, -500, 0 }, { 200, 900, 0 } }, length = 1700, partial = true } end
    return { points = { { 1650, 2250, 50 }, { x, y, z } }, length = 110, partial = false }
  end
  for t = 8, 12 do errands.step(obs(t), {}, 900) end
  expect(n == 2 and m.job and not told("dropped"), "a route from where we took off: asked again, the errand kept", told("dropped") or n)
  -- One that starts by us and ends short is dropped as before.
  m = fresh()
  m.npcs[1].x, m.npcs[1].y = 1750, 2250
  m.job = { entry = 1, since = 4, wanted = { train = "due" }, name = "Brill trainer" }
  wb.path = function() return { points = { { 1650, 2250, 50 }, { 1660, 2250, 50 } }, length = 10, partial = true } end
  for t = 8, 12 do errands.step(obs(t), {}, 900) end
  expect(told("the way ends"), "a route from here that ends short: dropped as before", said[#said])
  wb.path = nil
end

if bad > 0 then error(bad .. " wrong", 0) end
