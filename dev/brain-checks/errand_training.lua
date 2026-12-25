-- Escapes are learned like heals, from a thin purse, keeping back level^2
-- copper for repairs and water; a trip comes due as soon as a worthy lesson
-- seen at the trainer is reachable, not only every other level. No resident
-- shaman knew Earthbind Totem or Ghost Wolf and no resident mage Blink (0 of
-- 25, 23 Dec).
local inc = {}
function include(n)
  if inc[n] == nil then
    local f = loadfile(BRAINS .. "/world/" .. n .. ".lua") or assert(loadfile(BRAINS .. "/" .. n .. ".lua"))
    inc[n] = f()
  end
  return inc[n]
end
memory = {}
local TG = "F130000000000099"
local SPELLS = {
  [2484] = { name = "Earthbind Totem", effects = { 28 }, auras = {} },
  [131] = { name = "Water Breathing", effects = { 6 }, auras = { 153 } },
  [8005] = { name = "Healing Wave", effects = { 10 }, auras = {} },
  [2645] = { name = "Ghost Wolf", effects = { 6 }, auras = { 56 } },
  [546] = { name = "Water Walking", effects = { 6 }, auras = { 104 } },
  [403] = { name = "Lightning Bolt", effects = { 2 }, auras = {} },
}
local list, learned = {}, {}
wb = setmetatable({ log = function() end, name = "Ardmir",
  spell = function(id) return SPELLS[id] end,
  trainer_spells = function() return { npc = TG, spells = list } end,
  learn = function(id)
    learned[#learned + 1] = SPELLS[id].name
    for _, s in ipairs(list) do if s.spell == id then s.state = "known" end end
    return true
  end,
  creature_name = function() return "Searn Firewarder" end },
  { __index = function() return function() end end })
local errands = include("errands")

local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local bags = { { entry = 5175, guid = 7 } }          -- the Earth Totem
local function obs(t, money, level)
  return { map = 0, x = -850, y = -540, z = 10, tick = t, level = level or 30, class = 7, money = money, objects = {}, items = bags,
           units = { { guid = TG, entry = 3344, distance = 2, x = -851, y = -540, z = 10, npc_flags = 49 } },
           quests = {}, errands = {}, free_slots = 10, health = 100, max_health = 100, power = 100, max_power = 100 }
end
local function visit(money, level)
  learned = {}
  errands.see(obs(1, money, level))
  local m = memory.errands
  m.npcs[3344] = { entry = 3344, map = 0, x = -851, y = -540, z = 10, teaches = true, met = true }
  m.cool = {}
  m.job = { entry = 3344, name = "Searn Firewarder", wanted = { train = "strong" }, since = 1 }
  for t = 2, 300 do
    errands.step(obs(t, money, level), {}, 900)
    if not m.job then return m end
  end
  return m
end
local function names() return table.concat(learned, ", ") end

-- 30 silver; 9 kept back. Earthbind first (cheapest of the worthy), Healing
-- Wave not reached, Water Breathing (neither) never from a thin purse.
list = { { spell = 2484, cost = 2000, level = 30, state = "available" },
         { spell = 131, cost = 1500, level = 30, state = "available" },
         { spell = 8005, cost = 2500, level = 30, state = "available" },
         { spell = 2645, cost = 2200, level = 32, state = "unavailable" },
         { spell = 546, cost = 1800, level = 28, state = "unavailable" },
         { spell = 403, cost = 30000, level = 44, state = "unavailable" } }
local m = visit(3000)
expect(learned[1] == "Earthbind Totem" and #learned == 1, "a poor level 30 learns Earthbind Totem, and nothing past the floor", names())
local ahead = {}
for _, a in ipairs(m.ahead or {}) do ahead[a.spell] = a end
expect(ahead[8005] and ahead[2645], "Healing Wave and Ghost Wolf (level 32) kept for the next trip")
expect(not ahead[131] and not ahead[546], "neither Water Breathing nor a lesson closed at our level is kept")
expect(not ahead[403], "a lesson fourteen levels on is not kept: the next visit lists it anew")

list = { { spell = 2484, cost = 2000, level = 30, state = "available" } }
visit(2500)
expect(#learned == 0, "2000 of 2500 would leave under 900 for repairs: not learned", names())

-- The order: the escape first, then the heal, damage last, however cheap
-- (a priest of 19 had bought Smite and still had no Psychic Scream).
list = { { spell = 403, cost = 500, level = 30, state = "available" },
         { spell = 8005, cost = 2500, level = 30, state = "available" },
         { spell = 2484, cost = 2000, level = 30, state = "available" } }
visit(9000)
expect(names() == "Earthbind Totem, Healing Wave, Lightning Bolt", "escape, then heal, then the cheaper damage", names())

-- Earthbind only with the Earth Totem in the bags (Jaina, 23 Dec): without
-- it, Healing Wave is bought instead.
bags = {}
list = { { spell = 8005, cost = 2500, level = 30, state = "available" },
         { spell = 2484, cost = 2000, level = 30, state = "available" } }
visit(9000)
expect(names() == "Healing Wave", "no Earth Totem: no Earthbind, Healing Wave", names())
bags = { { entry = 5175, guid = 7 } }

-- When the next trip is due: trained at 30, Healing Wave (2500) and Ghost Wolf (level 32) seen.
m.trained, m.owed, m.next_level, m.next_cost = 30, nil, 32, 2200
m.ahead = { { spell = 8005, level = 30, cost = 2500 }, { spell = 2645, level = 32, cost = 2200 } }
expect(errands.lessons_due(obs(1, 3500, 30), m), "Healing Wave affordable above the floor: due the same level")
expect(not errands.lessons_due(obs(1, 3300, 30), m), "300 short of it with the floor: not due")
m.ahead = { { spell = 2645, level = 32, cost = 2200 } }
expect(not errands.lessons_due(obs(1, 9000, 31), m), "Ghost Wolf before level 32: not due")
expect(errands.lessons_due(obs(1, 4000, 32), m), "Ghost Wolf at 32 with 22 silver and the floor: due")
m.ahead = nil
expect(errands.lessons_due(obs(1, 1100, 30), m), "trained before the list was kept: one look")
if bad > 0 then error("failed: " .. bad) end
