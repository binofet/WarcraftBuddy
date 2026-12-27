-- Plate and mail at 40: bought before the other lessons, and reason enough to go to a trainer
-- (world/errands.lua, ROLE). 62 of 74 residents of 40 and over were without (26 Dec).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = (loadfile(BRAINS .. "/world/" .. n .. ".lua") or assert(loadfile(BRAINS .. "/" .. n .. ".lua")))() end
  return inc[n]
end
memory = {}
local TG = "F130000000000099"
local SPELLS = { [750] = { name = "Plate Mail", effects = { 60 }, auras = {} }, [8737] = { name = "Mail", effects = { 60 }, auras = {} },
                 [10] = { name = "Execute", effects = { 2 }, auras = {} }, [11] = { name = "Hamstring", effects = { 2 }, auras = {} },
                 [12] = { name = "Attack", effects = { 2 }, auras = {} } }
local list, learned, money, book, count = {}, {}, 0, {}, 0
wb = setmetatable({ log = function() end, name = "Gilmir", spell = function(id) return SPELLS[id] end, creature_name = function() return "Teacher" end,
  spellbook = function() return book end, spell_count = function() count = count + 1 return count end,
  trainer_spells = function() return { npc = TG, spells = list } end,
  learn = function(id)
    learned[#learned + 1] = SPELLS[id].name
    for _, s in ipairs(list) do if s.spell == id then s.state, money = "known", money - s.cost end end
    return true
  end }, { __index = function() return function() end end })
local errands = include("errands")
local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local function obs(t, class, level, near)
  return { map = 0, x = -10000, y = 0, z = 10, tick = t, level = level, class = class, race = 1, money = money, objects = {}, items = {},
           units = near and { { guid = TG, entry = 7, distance = 2, x = -9999, y = 0, z = 10, npc_flags = 49 } } or {}, quests = {}, errands = {}, party = {}, auras = {},
           free_slots = 10, health = 100, max_health = 100, power = 100, max_power = 100 }
end
local function begin(class, level, coins, x)
  memory, learned, money, book = {}, {}, coins, {}
  for _, n in ipairs({ "Defensive Stance", "Berserker Stance", "Taunt", "Warhorse", "Ancestral Spirit" }) do book[#book + 1] = { id = 1000 + #book, name = n } end
  errands.see(obs(1, class, level))
  local m = memory.errands
  m.npcs = { [7] = { entry = 7, map = 0, x = x or -9999, y = 0, z = 10, teaches = true, met = true } }
  m.cool = {}
  return m
end
local function visit(class, level, coins, spells)
  local m = begin(class, level, coins)
  list = spells
  m.job = { entry = 7, name = "Teacher", wanted = { train = "strong" }, since = 1 }
  for t = 2, 400 do errands.step(obs(t, class, level, true), {}, 900) if not m.job then break end end
  return m
end
local function a(id, cost, level, state) return { spell = id, cost = cost, level = level, state = state or "available" } end

-- Each class at 40: what it lacks, and what the purse must hold (the published price and level squared).
for class, w in pairs({ [1] = { "Plate Mail", 22000 }, [2] = { "Plate Mail", 20000 }, [3] = { "Mail", 18000 }, [7] = { "Mail", 12000 } }) do
  local m = begin(class, 40, w[2] + 1600, -8000)
  local name, need = errands.lacking(obs(8, class, 40), m)
  expect(name == w[1] and need == w[2] + 1600, "class " .. class .. " at 40 lacks " .. w[1], tostring(name) .. " " .. tostring(need))
  expect(errands.lacking(obs(8, class, 39), m) == nil, "not at 39", errands.lacking(obs(8, class, 39), m))
  -- Trained at this level, its list kept without it (the 62): a trip all the same.
  m.trained, m.next_level, m.ahead = 40, 42, {}
  errands.step(obs(8, class, 40), {}, 900)
  expect(m.job and m.job.trip, "a trip for it, two thousand yards", m.job)
  m = begin(class, 40, w[2], -8000)
  m.trained, m.next_level, m.ahead = 40, 42, {}
  errands.step(obs(8, class, 40), {}, 900)
  expect(not (m.job and m.job.trip), "short of it: none")
  book[#book + 1] = { id = w[1] == "Mail" and 8737 or 750, name = w[1], passive = true }        -- as the client gives it
  expect(errands.lacking(obs(9, class, 40), m) == nil, "in the book: no more", errands.lacking(obs(9, class, 40), m))
end
for _, class in ipairs({ 4, 5, 8, 9, 11 }) do
  local name = errands.lacking(obs(8, class, 45), begin(class, 45, 90000))
  expect(name ~= "Mail" and name ~= "Plate Mail", "class " .. class .. ": cloth and leather", name)
end

visit(1, 40, 24000, { a(10, 19000, 40), a(11, 15000, 32), a(750, 20900, 40), a(12, 1, 1, "known") })
expect(learned[1] == "Plate Mail", "money for one: the armor", table.concat(learned, ", "))
visit(1, 40, 60000, { a(10, 19000, 40), a(750, 20900, 40), a(12, 1, 1, "known") })
expect(learned[1] == "Plate Mail" and learned[2] == "Execute", "money for both: the armor, then the rest", table.concat(learned, ", "))
local m = visit(1, 40, 9000, { a(11, 5000, 32), a(750, 20900, 40), a(12, 1, 1, "known") })
expect(#learned == 0 and m.owed == 20900, "short of it: saved for", tostring(m.owed) .. " " .. table.concat(learned, ", "))

-- A starting zone's teacher (to level 6) does not list it: that says nothing of the others.
m = visit(1, 40, 30000, { a(11, 50, 6), a(12, 1, 1, "known") })
expect(not (m.untaught and m.untaught["Plate Mail"]), "a teacher up to 6: still looked for")
m = visit(1, 40, 30000, { a(11, 50, 32), a(10, 90000, 80, "unavailable"), a(12, 1, 1, "known") })
expect(m.untaught and m.untaught["Plate Mail"], "a teacher up to 80 without it: not looked for again")

-- A paladin saving for plate and for the ride: the plate is no part of the ride's money.
m = begin(2, 40, 100000)
book = {}
errands.put_by = function() return 50000 end
m.trained, m.owed, m.prices = 40, 20000, { ["Summon Warhorse"] = 3500 }
expect(errands.purse(obs(8, 2, 40), m) == 30000, "both are put by", errands.purse(obs(8, 2, 40), m))
m.owed = 3500
expect(errands.purse(obs(8, 2, 40), m) == 50000, "the mount's own lesson: once", errands.purse(obs(8, 2, 40), m))
errands.put_by = nil
if bad > 0 then error(bad .. " wrong") end
