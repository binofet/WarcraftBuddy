-- The training trip (Thrall, 24 Dec): lessons overdue and no trainer within
-- the usual 900 yd, the nearest trainer of our class on our map up to 6,000
-- yd. Never into an enemy capital or what only a lift reaches (Undercity: the
-- next nearest), never dead, sick, in a battleground, in a party or with a
-- rally call open; one per two levels; a failed one not again for an hour.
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
  local r = { map = 0, x = 1650, y = 2250, z = 50, tick = t, level = o.level or 39, class = 1, race = 2,
              money = o.money or 665581, objects = {}, items = {}, units = o.units or {}, quests = {}, errands = {},
              party = o.party or {}, auras = o.auras or {}, free_slots = 10, health = 100, max_health = 100,
              power = 0, max_power = 100 }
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

if bad > 0 then error(bad .. " wrong", 0) end
