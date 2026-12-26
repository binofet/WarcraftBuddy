-- To raise the dead: the druid's Revive is bought before all else like the others', from the last
-- copper, and one who lacks it goes to a trainer for it, not four levels later. A hunters' pet
-- trainer is nobody's class trainer, at level 20 and over too.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = (loadfile(BRAINS .. "/world/" .. n .. ".lua") or assert(loadfile(BRAINS .. "/" .. n .. ".lua")))() end
  return inc[n]
end
memory = {}
local TG = "F130000000000099"
local SPELLS = { [50769] = { name = "Revive", effects = { 18 }, auras = {} }, [8936] = { name = "Regrowth", effects = { 10 }, auras = { 8 } },
                 [5232] = { name = "Mark of the Wild", effects = { 6 }, auras = {} }, [1515] = { name = "Charm (Possess)", effects = { 6 }, auras = {} } }
local list, learned, money, book = {}, {}, 0, {}
wb = setmetatable({ log = function() end, name = "Dulmir", spell = function(id) return SPELLS[id] end, creature_name = function() return "Teacher" end,
  spellbook = function() return book end, trainer_spells = function() return { npc = TG, spells = list } end,
  learn = function(id)
    learned[#learned + 1] = SPELLS[id].name
    for _, s in ipairs(list) do if s.spell == id then s.state, money = "known", money - s.cost end end
    return true
  end }, { __index = function() return function() end end })
local errands = include("errands")
local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local function obs(t, class, near)
  return { map = 0, x = -10000, y = 0, z = 10, tick = t, level = 21, class = class, race = 4, money = money, objects = {}, items = {},
           units = near and { { guid = TG, entry = 7, distance = 2, x = -9999, y = 0, z = 10, npc_flags = 49 } } or {}, quests = {}, errands = {}, party = {}, auras = {},
           free_slots = 10, health = 100, max_health = 100, power = 100, max_power = 100 }
end
local function begin(class, coins, x)
  memory, learned, money = {}, {}, coins
  errands.see(obs(1, class))
  local m = memory.errands
  m.npcs = { [7] = { entry = 7, map = 0, x = x or -9999, y = 0, z = 10, teaches = true, met = true } }
  m.cool = {}
  return m
end
local function visit(coins, spells)
  local m = begin(11, coins)
  list = spells
  m.job = { entry = 7, name = "Teacher", wanted = { train = "strong" }, since = 1 }
  for t = 2, 300 do errands.step(obs(t, 11, true), {}, 900) if not m.job then break end end
  return m
end
local function a(id, cost, state) return { spell = id, cost = cost, level = 12, state = state or "available" } end

visit(1154, { a(8936, 760), a(50769, 760), a(5232, 100, "known") })
expect(learned[1] == "Revive", "money for one: Revive, not Regrowth", table.concat(learned, ", "))
visit(760, { a(8936, 760), a(50769, 760), a(5232, 100, "known") })
expect(learned[1] == "Revive", "with the last copper", table.concat(learned, ", "))

-- Trained at this level and without it: a trip all the same; with it none.
for class, name in pairs({ [5] = "Resurrection", [7] = "Ancestral Spirit", [11] = "Revive" }) do
  local m = begin(class, 900, -8000)
  m.trained, m.next_level, m.ahead = 21, 22, {}
  expect(errands.lacking(obs(8, class), m) == name, name .. " is lacked", errands.lacking(obs(8, class), m))
  errands.step(obs(8, class), {}, 900)
  expect(m.job and m.job.trip, "a trip for it with 9 silver, two thousand yards", m.job)
  local low = obs(8, class)
  low.level = 9
  expect(errands.lacking(low, m) == nil, "not at 9", errands.lacking(low, m))
end
local m = begin(2, 900, -8000)
expect(errands.lacking(obs(8, 2), m) ~= "Redemption", "a paladin's comes of a quest: no trip", errands.lacking(obs(8, 2), m))

m = visit(4509, { { spell = 1515, cost = 3800, level = 20, state = "available" } })
expect(m.bad[7] and m.trained ~= 21 and #learned == 0, "a pet trainer: not ours, and no training noted", tostring(m.trained) .. " " .. table.concat(learned, ","))
if bad > 0 then error(bad .. " wrong") end
