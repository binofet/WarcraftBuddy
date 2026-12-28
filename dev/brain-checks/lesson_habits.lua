-- Lessons by our own habits (world/errands.lua): kept back for the next repair is our largest late bill; what we press comes
-- before what we never pressed; and no rank is bought under one we have.
local inc, SAVED = {}, nil
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local TG = "F130000000000099"
local SPELLS = { [1] = { name = "Healing Wave", effects = { 10 } }, [2] = { name = "Healing Wave", effects = { 10 } }, [3] = { name = "Healing Wave", effects = { 10 } },
  [4] = { name = "Healing Wave", effects = { 10 } }, [10] = { name = "Lightning Bolt", effects = { 2 } }, [11] = { name = "Lightning Bolt", effects = { 2 } },
  [20] = { name = "Flame Shock", effects = { 2 } }, [21] = { name = "Flame Shock", effects = { 2 } }, [30] = { name = "Chain Heal", effects = { 10 } },
  [40] = { name = "Ghost Wolf", effects = { 6 } }, [50] = { name = "Far Sight", effects = { 6 } }, [60] = { name = "Mail", effects = { 60 } } }
for _, s in pairs(SPELLS) do s.auras = {} end
local list, learned, money
wb = setmetatable({ log = function() end, name = "Zulgor", spell = function(id) return SPELLS[id] end,
  kept = function() return SAVED or {} end, keep = function(k) SAVED = k return true end,
  trainer_spells = function() return { npc = TG, spells = list } end,
  learn = function(id)
    for _, s in ipairs(list) do if s.spell == id then s.state = "known" money = money - s.cost end end
    learned[#learned + 1] = SPELLS[id].name .. " " .. id
    return true
  end, creature_name = function() return "Tigor" end }, { __index = function() return function() end end })
local errands
local function obs(t, o)
  local r = { map = 1, x = 0, y = 0, z = 10, tick = t, time = 5000 + t / 4, level = 41, class = 7, race = 2, money = money, objects = {}, items = {}, presses = {},
              units = { { guid = TG, entry = 3031, distance = 2, x = 1, y = 0, z = 10, npc_flags = 49 } }, quests = {}, errands = {}, party = {}, auras = {},
              free_slots = 10, health = 100, max_health = 100, power = 100, max_power = 100 }
  for k, v in pairs(o or {}) do r[k] = v end
  return r
end
local function start() inc, memory = {}, {} errands = include("errands") end
local function press(...)
  local n = 0
  for i, id in ipairs({ ... }) do
    n = i
    errands.see(obs(i, { presses = { { id = i, spell = id, stage = "launched" }, { id = i - 1, spell = 99, stage = "launched" } } }))
    errands.see(obs(i, { presses = { { id = i, spell = id, stage = "launched" } } }))      -- the same press seen again
  end
  return n
end
local function visit(copper, spells)
  learned, list, money = {}, spells, copper
  errands.see(obs(500))
  local m = memory.errands
  m.npcs[3031] = { entry = 3031, map = 1, x = 1, y = 0, z = 10, teaches = true, met = true }
  m.cool, m.bad = {}, {}
  m.job = { entry = 3031, name = "Tigor", wanted = { train = "strong" }, since = 500 }
  for t = 501, 900 do errands.step(obs(t), {}, 900) if not m.job then break end end
  return table.concat(learned, ", "), m
end
local function l(id, cost, level, state) return { spell = id, cost = cost, level = level, state = state or "available" } end

-- Holes under a rank we have.
start() SAVED = nil
local got, m = visit(100000, { l(1, 95, 6), l(2, 760, 12), l(3, 7600, 32), l(4, 11400, 40, "unavailable") })
expect(got == "Healing Wave 3", "a dearer rank on offer: the ones under it are left out", got)
local due = false
for _, a in ipairs(m.ahead or {}) do due = due or a.spell == 1 or a.spell == 2 end
expect(not due, "nor is the trainer gone to for them")
got = visit(100000, { l(1, 95, 6), l(2, 760, 12, "known"), l(10, 95, 8) })
expect(got == "Lightning Bolt 10", "a higher rank known: likewise; the first rank of another is bought", got)

-- The order.
local function shop() return { l(10, 100, 8, "known"), l(11, 2000, 14), l(20, 100, 10, "known"), l(21, 2000, 18), l(3, 2000, 32), l(1, 10, 6, "known"), l(30, 2000, 40), l(40, 2000, 16), l(50, 2000, 26), l(60, 2000, 40) } end
start() SAVED = nil
local plain = visit(100000, shop())
expect(plain == "Mail 60, Ghost Wolf 40, Healing Wave 3, Chain Heal 30, Lightning Bolt 11, Flame Shock 21, Far Sight 50", "nothing pressed yet: the list's order", plain)
start() SAVED = nil
press(10, 10, 10, 1, 99)
expect(memory.errands.pressed["Lightning Bolt"] == 3 and memory.errands.pressed["Healing Wave"] == 1, "each press counted once", memory.errands.pressed["Lightning Bolt"])
got = visit(100000, shop())
expect(got == "Mail 60, Ghost Wolf 40, Lightning Bolt 11, Healing Wave 3, Chain Heal 30, Flame Shock 21, Far Sight 50", "armor, a new escape, the most pressed, what is new, what is never pressed", got)

-- What is kept back.
start() SAVED = { errands = { habits = { bills = { 2093, 4444, 3290 }, pressed = {} } } }
got = visit(6300, { l(3, 2000, 32), l(1, 95, 6, "known") })
expect(got == "", "bills up to 4,444: of 6,300 no 2,000 are spent", got)
got = visit(6500, { l(3, 2000, 32), l(1, 95, 6, "known") })
expect(got == "Healing Wave 3", "of 6,500 they are", got)
start() SAVED = nil
got = visit(3700, { l(3, 2000, 32), l(1, 95, 6, "known") })
expect(got == "Healing Wave 3", "no bill yet: level^2, 1,681", got)
start() SAVED = { errands = { habits = { bills = { 14 }, pressed = {} } } }
got = visit(3600, { l(3, 2000, 32), l(1, 95, 6, "known") })
expect(got == "", "one bill of 14: level^2 all the same, of 3,600 no 2,000 are spent", got)
start() SAVED = { errands = { habits = { bills = { 13, 12, 13, 12, 12, 12, 13, 12 }, pressed = {} } } }
got = visit(3600, { l(3, 2000, 32), l(1, 95, 6, "known") })
expect(got == "", "nor after eight small ones", got)
got = visit(3700, { l(3, 2000, 32), l(1, 95, 6, "known") })
expect(got == "Healing Wave 3", "of 3,700 they are", got)

-- Kept, and another shape.
start() SAVED = nil press(10, 10) visit(100000, { l(3, 2000, 32), l(4, 11400, 48, "unavailable") })
start() errands.see(obs(1))
visit(0, { l(3, 2000, 32), l(1, 95, 6, "known") })
expect(memory.errands.pressed["Lightning Bolt"] == 2, "kept over a restart", memory.errands.pressed["Lightning Bolt"])
start() SAVED = { errands = { habits = { bills = "x", pressed = { [3] = "y", Mail = -1 } } } }
expect(pcall(visit, 100000, shop()), "a kept value of another shape: no fault")
start() SAVED = { errands = { habits = 7 } } memory.errands = nil
expect(pcall(visit, 100000, shop()), "nor of none")
-- A visit to the smith writes the bill down: the last eight, the newest first.
start() SAVED = { errands = { habits = { bills = { 9000, 1, 1, 1, 1, 1, 1, 1 }, pressed = {} } } }
money = 5000 errands.see(obs(1))
errands.told_for_check({ bill = { pieces = 2, paid = 2678, guess = 0, unread = 0 } })
expect(#memory.errands.bills == 8 and memory.errands.bills[1] == 2678 and memory.errands.bills[2] == 9000, "a ninth bill: the oldest is dropped", table.concat(memory.errands.bills, " "))
-- With our price per point known: one full repair of what we wear, and not the bills. 100 points at item level 49: 5,000.
start() SAVED = { errands = { mending = { paid = 100, points = 100 }, habits = { bills = { 14 }, pressed = {} } } }
wb.item = function(e) return e == 9 and { item_level = 49, class = 4, subclass = 1, inventory_type = 5, quality = 2 } or nil end
local plain_obs = obs
obs = function(t, o) o = o or {} o.items = { { entry = 9, guid = "w", worn = true, slot = 4, bag = 255, count = 1, durability = 100, max_durability = 100 } } return plain_obs(t, o) end
got = visit(6900, { l(3, 2000, 32), l(1, 95, 6, "known") })
expect(got == "", "of 6,900 no 2,000 are spent: 5,000 stay for the smith", got)
got = visit(7000, { l(3, 2000, 32), l(1, 95, 6, "known") })
expect(got == "Healing Wave 3", "of 7,000 they are", got)
if bad > 0 then error(bad .. " wrong") end
